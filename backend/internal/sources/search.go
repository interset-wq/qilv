package sources

import (
	"context"
	"errors"
	"strings"
	"sync"
	"time"

	"github.com/guohuiyuan/music-lib/kugou"
	"github.com/guohuiyuan/music-lib/kuwo"
	"github.com/guohuiyuan/music-lib/model"
	"github.com/guohuiyuan/music-lib/netease"
	"github.com/guohuiyuan/music-lib/qq"
)

type SearchFunc func(string) ([]model.Song, error)

type Source struct {
	ID            string     `json:"id"`
	Name          string     `json:"name"`
	SearchEnabled bool       `json:"search"`
	Search        SearchFunc `json:"-"`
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
	sources []Source
}

func NewService() *Service {
	return NewWithSources([]Source{
		{ID: "netease", Name: "网易云音乐", SearchEnabled: true, Search: netease.Search},
		{ID: "qq", Name: "QQ 音乐", SearchEnabled: true, Search: qq.Search},
		{ID: "kugou", Name: "酷狗音乐", SearchEnabled: true, Search: kugou.Search},
		{ID: "kuwo", Name: "酷我音乐", SearchEnabled: true, Search: kuwo.Search},
	})
}

func NewWithSources(sources []Source) *Service {
	return &Service{sources: append([]Source(nil), sources...)}
}

func (s *Service) Sources() []Source {
	out := make([]Source, len(s.sources))
	for i, source := range s.sources {
		out[i] = Source{ID: source.ID, Name: source.Name, SearchEnabled: source.Search != nil}
	}
	return out
}

func (s *Service) Search(ctx context.Context, query string, selected []string) SearchResult {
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
		if len(allow) == 0 || allow[source.ID] {
			requested = append(requested, source)
		}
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
			songs, err := source.Search(query)
			responses <- response{index: index, songs: songs, err: err}
		}(index, source)
	}
	go func() {
		group.Wait()
		close(responses)
	}()

	groups := make([]Group, len(requested))
	for index, source := range requested {
		groups[index] = Group{Source: source.ID, Name: source.Name, Songs: []model.Song{}}
	}
	timer := time.NewTimer(18 * time.Second)
	defer timer.Stop()
	remaining := len(requested)
	for remaining > 0 {
		select {
		case <-ctx.Done():
			remaining = 0
		case <-timer.C:
			remaining = 0
		case response, ok := <-responses:
			if !ok {
				remaining = 0
				continue
			}
			remaining--
			groups[response.index].Songs = response.songs
			if response.err != nil {
				groups[response.index].Error = response.err.Error()
			}
			result.Total += len(response.songs)
		}
	}
	if ctx.Err() != nil {
		for i := range groups {
			if len(groups[i].Songs) == 0 && groups[i].Error == "" {
				groups[i].Error = "搜索超时或已取消"
			}
		}
	}
	result.Groups = groups
	return result
}

func (s *Service) HasSource(id string) bool {
	for _, source := range s.sources {
		if source.ID == id {
			return true
		}
	}
	return false
}

var ErrNoSources = errors.New("no music sources configured")
