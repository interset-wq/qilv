package playlist

import (
	"context"
	"database/sql"

	"github.com/interset-wq/qilv/backend/internal/storage"
)

// Service exposes playlist-core use cases over the local library store.
type Service struct {
	store *storage.Store
}

// NewService creates a playlist service backed by one local store.
func NewService(store *storage.Store) *Service {
	return &Service{store: store}
}

// Catalog returns unified playlist descriptors for persisted local playlists
// and read-only system playlists. It intentionally excludes transient queues
// and remote collections, which are resolved by their source references.
func (s *Service) Catalog(ctx context.Context) ([]Playlist, error) {
	lists := make([]Playlist, 0)
	local, err := s.store.Playlists(ctx)
	if err != nil {
		return nil, err
	}
	for _, item := range local {
		lists = append(lists, LocalPlaylist(item, nil))
	}
	favorites, err := s.store.Favorites(ctx)
	if err != nil {
		return nil, err
	}
	lists = append(lists, Favorites(favorites))

	history, err := s.store.History(ctx, 200)
	if err == nil {
		lists = append(lists, Recent(len(history)))
	}
	summary, err := s.store.Summary(ctx)
	if err == nil {
		lists = append(lists, AllTracks(summary.TrackCount))
	}
	return lists, nil
}

// Local resolves one persisted local playlist with its ordered track items.
func (s *Service) Local(ctx context.Context, id int64) (Playlist, error) {
	local, err := s.store.Playlists(ctx)
	if err != nil {
		return Playlist{}, err
	}
	var found *storage.Playlist
	for index := range local {
		if local[index].ID == id {
			found = &local[index]
			break
		}
	}
	if found == nil {
		return Playlist{}, sql.ErrNoRows
	}
	tracks, err := s.store.PlaylistTracks(ctx, id)
	if err != nil {
		return Playlist{}, err
	}
	if tracks == nil {
		tracks = []storage.Track{}
	}
	return LocalPlaylist(*found, tracks), nil
}

// FavoritesPlaylist resolves the favorites system playlist with its tracks.
func (s *Service) FavoritesPlaylist(ctx context.Context) (Playlist, error) {
	tracks, err := s.store.Favorites(ctx)
	if err != nil {
		return Playlist{}, err
	}
	if tracks == nil {
		tracks = []storage.Track{}
	}
	return Favorites(tracks), nil
}
