package sources

import (
	"context"
	"errors"
	"strings"
	"sync"
	"time"

	"github.com/guohuiyuan/music-lib/model"
)

const (
	CollectionKindAlbum    = "album"
	CollectionKindPlaylist = "playlist"
)

// CollectionGroup keeps one provider's album/playlist search rows in provider
// order. Skipped entries never call the provider and explain why.
type CollectionGroup struct {
	Source     string           `json:"source"`
	Name       string           `json:"name"`
	Playlists  []model.Playlist `json:"playlists"`
	Error      string           `json:"error,omitempty"`
	Skipped    bool             `json:"skipped,omitempty"`
	SkipReason string           `json:"skipReason,omitempty"`
}

// CollectionSearchResult is the typed search response for albums or
// playlists. Rows are preserved exactly as returned by music-lib.
type CollectionSearchResult struct {
	Query  string            `json:"query"`
	Type   string            `json:"type"`
	Groups []CollectionGroup `json:"groups"`
	Total  int               `json:"total"`
}

type albumSearchClient interface {
	SearchAlbum(keyword string) ([]model.Playlist, error)
}

type playlistSearchClient interface {
	SearchPlaylist(keyword string) ([]model.Playlist, error)
}

// AlbumSearchProvider optionally exposes album search directly on a Provider.
type AlbumSearchProvider interface {
	SearchAlbum(query, cookie string) ([]model.Playlist, error)
}

// PlaylistSearchProvider optionally exposes playlist search directly on a
// Provider.
type PlaylistSearchProvider interface {
	SearchPlaylist(query, cookie string) ([]model.Playlist, error)
}

func collectionCapability(capability Capability, kind string) bool {
	if kind == CollectionKindAlbum {
		return capability.SearchAlbum
	}
	return capability.SearchPlaylist
}

func (s *Service) searchCollectionSource(ctx context.Context, source Source, kind, query, cookie string) ([]model.Playlist, error) {
	sourceCtx, cancel := context.WithTimeout(ctx, sourceSearchTimeout)
	defer cancel()
	ctx = sourceCtx
	if kind == CollectionKindAlbum {
		if provider, ok := source.Provider.(AlbumSearchProvider); ok {
			rt, err := s.beginSourceCall(ctx, source.ID)
			if err != nil {
				return nil, err
			}
			items, err := runWithContext(ctx, func() ([]model.Playlist, error) {
				return provider.SearchAlbum(query, cookie)
			})
			rt.end()
			s.noteSourceOutcome(source.ID, err)
			s.recordStatus(source.ID, err)
			return items, err
		}
	} else if provider, ok := source.Provider.(PlaylistSearchProvider); ok {
		rt, err := s.beginSourceCall(ctx, source.ID)
		if err != nil {
			return nil, err
		}
		items, err := runWithContext(ctx, func() ([]model.Playlist, error) {
			return provider.SearchPlaylist(query, cookie)
		})
		rt.end()
		s.noteSourceOutcome(source.ID, err)
		s.recordStatus(source.ID, err)
		return items, err
	}
	client, ok := s.nativeClient(source, cookie)
	if !ok {
		return nil, ErrUnsupported
	}
	var call func() ([]model.Playlist, error)
	if kind == CollectionKindAlbum {
		albums, ok := client.(albumSearchClient)
		if !ok {
			return nil, ErrUnsupported
		}
		call = func() ([]model.Playlist, error) { return albums.SearchAlbum(query) }
	} else {
		playlists, ok := client.(playlistSearchClient)
		if !ok {
			return nil, ErrUnsupported
		}
		call = func() ([]model.Playlist, error) { return playlists.SearchPlaylist(query) }
	}
	rt, err := s.beginSourceCall(ctx, source.ID)
	if err != nil {
		return nil, err
	}
	items, err := runWithContext(ctx, call)
	rt.end()
	s.noteSourceOutcome(source.ID, err)
	s.recordStatus(source.ID, err)
	return items, err
}

// SearchCollections runs a typed album or playlist search across the selected
// sources in parallel. It preserves each provider's rows, order and errors.
func (s *Service) SearchCollections(ctx context.Context, kind, query string, selected []string, credentials map[string]string) CollectionSearchResult {
	kind = strings.ToLower(strings.TrimSpace(kind))
	result := CollectionSearchResult{Query: strings.TrimSpace(query), Type: kind, Groups: make([]CollectionGroup, 0)}
	if kind != CollectionKindAlbum && kind != CollectionKindPlaylist {
		return result
	}
	if result.Query == "" {
		return result
	}
	allow := make(map[string]bool, len(selected))
	for _, id := range selected {
		allow[strings.ToLower(strings.TrimSpace(id))] = true
	}
	type task struct {
		index  int
		source Source
	}
	tasks := make([]task, 0, len(s.sources))
	for _, source := range s.sources {
		explicit := len(allow) == 0 || allow[strings.ToLower(source.ID)]
		if !explicit {
			continue
		}
		if !collectionCapability(s.capabilityFor(source), kind) {
			if len(allow) == 0 {
				continue
			}
			// Explicitly selected but unsupported: report a skipped group
			// instead of calling the provider or inventing rows.
			kindLabel := "歌单"
			if kind == CollectionKindAlbum {
				kindLabel = "专辑"
			}
			result.Groups = append(result.Groups, CollectionGroup{
				Source: source.ID, Name: source.Name, Playlists: []model.Playlist{},
				Skipped: true, SkipReason: "该音源不支持" + kindLabel + "搜索。",
			})
			continue
		}
		index := len(result.Groups)
		result.Groups = append(result.Groups, CollectionGroup{
			Source: source.ID, Name: source.Name, Playlists: []model.Playlist{},
		})
		tasks = append(tasks, task{index: index, source: source})
	}
	if len(tasks) == 0 {
		return result
	}
	responded := make([]bool, len(tasks))

	type response struct {
		task  int
		items []model.Playlist
		err   error
	}
	responses := make(chan response, len(tasks))
	var wg sync.WaitGroup
	for taskIndex, item := range tasks {
		wg.Add(1)
		go func(taskIndex int, source Source) {
			defer wg.Done()
			cookie := ""
			if credentials != nil {
				cookie = strings.TrimSpace(credentials[source.ID])
			}
			items, err := s.searchCollectionSource(ctx, source, kind, result.Query, cookie)
			responses <- response{task: taskIndex, items: items, err: err}
		}(taskIndex, item.source)
	}
	go func() {
		wg.Wait()
		close(responses)
	}()

	timer := time.NewTimer(searchTotalTimeout)
	defer timer.Stop()
	remaining := len(tasks)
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
			responded[res.task] = true
			if res.items == nil {
				res.items = []model.Playlist{}
			}
			groupIndex := tasks[res.task].index
			result.Groups[groupIndex].Playlists = res.items
			if res.err != nil {
				result.Groups[groupIndex].Error = publicErrorMessage(res.err)
			}
			result.Total += len(res.items)
		}
	}
	for taskIndex, item := range tasks {
		if !responded[taskIndex] {
			result.Groups[item.index].Error = "搜索超时或已取消"
			s.recordStatus(item.source.ID, errors.New("search timed out or cancelled"))
		}
	}
	return result
}
