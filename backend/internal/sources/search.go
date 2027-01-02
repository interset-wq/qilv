package sources

import (
	"context"
	"errors"
	"strings"
	"sync"
	"time"

	"github.com/guohuiyuan/music-lib/model"
)

type SearchFunc func(string) ([]model.Song, error)

const (
	// sourceSearchTimeout bounds one provider search so a stalled upstream
	// cannot hold the whole cross-source response for the full request budget.
	sourceSearchTimeout = 5 * time.Second
	searchTotalTimeout  = 6 * time.Second
)

type Source struct {
	ID            string      `json:"id"`
	Name          string      `json:"name"`
	SearchEnabled bool        `json:"search"`
	Search        SearchFunc  `json:"-"`
	Provider      Provider    `json:"-"`
	Capabilities  *Capability `json:"-"`
}

type Group struct {
	Source string       `json:"source"`
	Name   string       `json:"name"`
	Songs  []model.Song `json:"songs"`
	Error  string       `json:"error,omitempty"`
}

type SearchResult struct {
	Query  string  `json:"query"`
	Groups []Group `json:"groups"`
	Total  int     `json:"total"`
}

type Service struct {
	sources       []Source
	mu            sync.RWMutex
	status        map[string]SourceStatus
	runtimes      map[string]*sourceRuntime
	discoverCache map[string]discoverCacheEntry
}

type discoverCacheEntry struct {
	value     any
	expiresAt time.Time
}

func NewService() *Service {
	return NewWithSources([]Source{
		{ID: "netease", Name: "网易云音乐", SearchEnabled: true, Provider: &neteaseAdapter{}},
		{ID: "qq", Name: "QQ 音乐", SearchEnabled: true, Provider: &qqAdapter{}},
		{ID: "kugou", Name: "酷狗音乐", SearchEnabled: true, Provider: &kugouAdapter{}},
		{ID: "kuwo", Name: "酷我音乐", SearchEnabled: true, Provider: &kuwoAdapter{}},
		{ID: "migu", Name: "咪咕音乐", SearchEnabled: true, Provider: &miguAdapter{}},
		{ID: "qianqian", Name: "千千音乐", SearchEnabled: true, Provider: &qianqianAdapter{}},
		{ID: "jamendo", Name: "Jamendo", SearchEnabled: true, Provider: &jamendoAdapter{}},
		{ID: "fivesing", Name: "5sing", SearchEnabled: true, Provider: &fivesingAdapter{}},
		{ID: "bilibili", Name: "Bilibili", SearchEnabled: true, Provider: &bilibiliAdapter{}},
		{ID: "joox", Name: "JOOX", SearchEnabled: true, Provider: &jooxAdapter{}},
		{ID: "soda", Name: "汽水音乐", SearchEnabled: true, Provider: &sodaAdapter{}},
		{ID: "apple", Name: "Apple Music", SearchEnabled: true, Provider: &appleAdapter{}},
		{ID: "spotify", Name: "Spotify", SearchEnabled: true, Provider: &spotifyAdapter{}},
	})
}

func NewWithSources(sources []Source) *Service {
	capabilities := defaultCapabilities()
	cloned := make([]Source, len(sources))
	status := make(map[string]SourceStatus, len(sources))
	runtimes := make(map[string]*sourceRuntime, len(sources))
	for i, source := range sources {
		if source.Capabilities == nil {
			if known, ok := capabilities[source.ID]; ok {
				copied := known
				if source.Name != "" {
					copied.Name = source.Name
				}
				source.Capabilities = &copied
			} else {
				fallback := minimalCapability(source)
				source.Capabilities = &fallback
			}
		}
		cloned[i] = source
		status[source.ID] = SourceStatus{State: "unknown"}
		runtimes[source.ID] = newSourceRuntime()
	}
	return &Service{sources: cloned, status: status, runtimes: runtimes}
}

func (s *Service) capabilityFor(source Source) Capability {
	if source.Capabilities != nil {
		return *source.Capabilities
	}
	return minimalCapability(source)
}

func (s *Service) Sources() []Source {
	out := make([]Source, len(s.sources))
	for i, source := range s.sources {
		capability := s.capabilityFor(source)
		out[i] = Source{ID: source.ID, Name: source.Name, SearchEnabled: capability.Search}
	}
	return out
}

// Catalog returns each source with its capability matrix and last health.
func (s *Service) Catalog() []SourceInfo {
	out := make([]SourceInfo, len(s.sources))
	for i, source := range s.sources {
		capability := s.capabilityFor(source)
		out[i] = SourceInfo{
			ID:           source.ID,
			Name:         source.Name,
			Search:       capability.Search,
			Capabilities: capability,
			Status:       s.statusFor(source.ID),
		}
	}
	return out
}

// Capability returns the published capability entry for one source.
func (s *Service) Capability(id string) (Capability, bool) {
	source, ok := s.findSource(id)
	if !ok {
		return Capability{}, false
	}
	return s.capabilityFor(source), true
}

func (s *Service) findSource(id string) (Source, bool) {
	id = strings.ToLower(strings.TrimSpace(id))
	for _, source := range s.sources {
		if strings.EqualFold(source.ID, id) {
			return source, true
		}
	}
	return Source{}, false
}

func (s *Service) searchSource(ctx context.Context, source Source, query, cookie string) ([]model.Song, error) {
	if source.Search != nil {
		return source.Search(query)
	}
	if source.Provider == nil {
		return nil, ErrUnsupported
	}
	sourceCtx, cancel := context.WithTimeout(ctx, sourceSearchTimeout)
	defer cancel()
	rt, err := s.beginSourceCall(sourceCtx, source.ID)
	if err != nil {
		return nil, err
	}
	songs, err := runWithContext(sourceCtx, func() ([]model.Song, error) {
		return source.Provider.Search(query, cookie)
	})
	rt.end()
	s.noteSourceOutcome(source.ID, err)
	return songs, err
}

func (s *Service) Search(ctx context.Context, query string, selected []string) SearchResult {
	return s.SearchWithCredentials(ctx, query, selected, nil)
}

// SearchWithCredentials performs a parallel search and keeps each provider's
// original order, metadata, and errors. Credentials are only forwarded to the
// matching provider and are never persisted here.
func (s *Service) SearchWithCredentials(ctx context.Context, query string, selected []string, credentials map[string]string) SearchResult {
	query = strings.TrimSpace(query)
	result := SearchResult{Query: query, Groups: make([]Group, 0)}
	if query == "" {
		return result
	}
	allow := make(map[string]bool, len(selected))
	for _, id := range selected {
		allow[strings.ToLower(strings.TrimSpace(id))] = true
	}
	requested := make([]Source, 0, len(s.sources))
	for _, source := range s.sources {
		if len(allow) == 0 || allow[strings.ToLower(source.ID)] {
			requested = append(requested, source)
		}
	}
	groups := make([]Group, len(requested))
	responded := make([]bool, len(requested))
	for index, source := range requested {
		groups[index] = Group{Source: source.ID, Name: source.Name, Songs: []model.Song{}}
	}
	if len(requested) == 0 {
		return result
	}

	type response struct {
		index int
		songs []model.Song
		err   error
	}
	responses := make(chan response, len(requested))
	var group sync.WaitGroup
	for index, source := range requested {
		group.Add(1)
		go func(index int, source Source) {
			defer group.Done()
			cookie := ""
			if credentials != nil {
				cookie = strings.TrimSpace(credentials[source.ID])
			}
			songs, err := s.searchSource(ctx, source, query, cookie)
			responses <- response{index: index, songs: songs, err: err}
		}(index, source)
	}
	go func() {
		group.Wait()
		close(responses)
	}()

	timer := time.NewTimer(searchTotalTimeout)
	defer timer.Stop()
	remaining := len(requested)
	finished := false
	for remaining > 0 && !finished {
		select {
		case <-ctx.Done():
			finished = true
		case <-timer.C:
			finished = true
		case res, ok := <-responses:
			if !ok {
				finished = true
				continue
			}
			remaining--
			responded[res.index] = true
			groups[res.index].Songs = res.songs
			if res.err != nil {
				groups[res.index].Error = publicErrorMessage(res.err)
			}
			s.recordStatus(requested[res.index].ID, res.err)
			result.Total += len(res.songs)
		}
	}
	for index := range groups {
		if !responded[index] {
			groups[index].Error = "搜索超时或已取消"
			s.recordStatus(requested[index].ID, errors.New("search timed out or cancelled"))
		}
	}
	result.Groups = groups
	return result
}

func (s *Service) statusFor(id string) SourceStatus {
	s.mu.RLock()
	status, ok := s.status[id]
	s.mu.RUnlock()
	if !ok {
		status = SourceStatus{State: "unknown"}
	}
	if until := s.cooldownUntil(id); until != "" {
		status.State = "cooldown"
		status.CooldownUntil = until
	}
	return status
}

func (s *Service) recordStatus(id string, err error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.status == nil {
		s.status = map[string]SourceStatus{}
	}
	checkedAt := time.Now().UTC().Format(time.RFC3339)
	if err == nil {
		s.status[id] = SourceStatus{State: "online", CheckedAt: checkedAt}
		return
	}
	message := strings.TrimSpace(publicErrorMessage(err))
	if len(message) > 300 {
		message = string([]rune(message)[:300])
	}
	state := "offline"
	if errors.Is(err, ErrSourceCooldown) {
		state = "cooldown"
	}
	s.status[id] = SourceStatus{State: state, LastError: message, CheckedAt: checkedAt}
}

func (s *Service) HasSource(id string) bool {
	_, ok := s.findSource(id)
	return ok
}

var ErrNoSources = errors.New("no music sources configured")
