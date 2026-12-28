package sources

import (
	"context"
	"errors"
	"testing"

	"github.com/guohuiyuan/music-lib/model"
)

func TestSearchPreservesProviderRowsAndOrder(t *testing.T) {
	service := NewWithSources([]Source{
		{ID: "one", Name: "One", Search: func(string) ([]model.Song, error) {
			return []model.Song{{ID: "a", Name: "first"}, {ID: "b", Name: "second"}}, nil
		}},
		{ID: "two", Name: "Two", Search: func(string) ([]model.Song, error) {
			return []model.Song{{ID: "c", Name: "third"}}, nil
		}},
	})
	result := service.Search(context.Background(), "query", nil)
	if result.Total != 3 || len(result.Groups) != 2 {
		t.Fatalf("unexpected result: %#v", result)
	}
	if result.Groups[0].Songs[0].ID != "a" || result.Groups[0].Songs[1].ID != "b" {
		t.Fatalf("provider order was not preserved: %#v", result.Groups[0].Songs)
	}
}

func TestSearchReportsProviderFailureWithoutDroppingOtherGroups(t *testing.T) {
	service := NewWithSources([]Source{
		{ID: "bad", Name: "Broken", Search: func(string) ([]model.Song, error) {
			return nil, errors.New("offline")
		}},
		{ID: "good", Name: "Ready", Search: func(string) ([]model.Song, error) {
			return []model.Song{{ID: "ok"}}, nil
		}},
	})
	result := service.Search(context.Background(), "query", nil)
	if len(result.Groups) != 2 || result.Groups[0].Error == "" || result.Total != 1 {
		t.Fatalf("partial results were not retained: %#v", result)
	}
}
