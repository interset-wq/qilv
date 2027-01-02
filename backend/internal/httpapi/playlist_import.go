package httpapi

import (
	"context"
	"database/sql"
	"errors"
	"net/http"
	"strings"

	"github.com/interset-wq/qilv/backend/internal/storage"
)

type m3uImportOutcome struct {
	playlist   storage.Playlist
	imported   int
	added      int
	duplicates int
	skipped    int
	missing    []string
	mode       string
	errStatus  int
	errCode    string
	errMessage string
}

// importM3UIntoPlaylist matches M3U entries against the local library and
// applies the requested same-name conflict mode without touching unmatched
// files or deleting existing playlist entries during merge.
func (s *Server) importM3UIntoPlaylist(
	ctx context.Context, name, conflictMode string, paths []string,
) m3uImportOutcome {
	existingPlaylist, lookupErr := s.store.PlaylistByName(ctx, name)
	conflict := lookupErr == nil
	if lookupErr != nil && !errors.Is(lookupErr, sql.ErrNoRows) {
		return m3uImportOutcome{
			errStatus: http.StatusInternalServerError, errCode: "storage_error",
			errMessage: lookupErr.Error(),
		}
	}
	var playlist storage.Playlist
	mode := "created"
	var err error
	switch {
	case conflict && conflictMode == "":
		return m3uImportOutcome{
			errStatus: http.StatusConflict, errCode: "playlist_exists",
			errMessage: "A playlist with the same name already exists",
		}
	case conflict && conflictMode == "rename":
		playlist, err = s.store.CreateUniquePlaylist(ctx, name)
		mode = "renamed"
	case conflict && conflictMode == "merge":
		playlist = existingPlaylist
		mode = "merged"
	case conflict && conflictMode == "replace":
		playlist = existingPlaylist
		mode = "replaced"
	case conflictMode == "rename":
		playlist, err = s.store.CreatePlaylist(ctx, name)
		mode = "created"
	default:
		playlist, err = s.store.CreatePlaylist(ctx, name)
		mode = "created"
	}
	if err != nil {
		return m3uImportOutcome{
			errStatus: http.StatusBadRequest, errCode: "playlist_create_failed",
			errMessage: err.Error(),
		}
	}

	existing, err := s.store.ExistingTrackPaths(ctx, paths)
	if err != nil {
		return m3uImportOutcome{
			errStatus: http.StatusInternalServerError, errCode: "storage_error",
			errMessage: err.Error(),
		}
	}
	missing, skipped := missingM3UPaths(paths, existing)

	added := len(existing)
	duplicates := 0
	switch mode {
	case "merged":
		before, err := s.store.PlaylistTracks(ctx, playlist.ID)
		if err != nil {
			return m3uImportOutcome{
				errStatus: http.StatusInternalServerError, errCode: "storage_error",
				errMessage: err.Error(),
			}
		}
		beforeSet := make(map[string]struct{}, len(before))
		for _, track := range before {
			beforeSet[track.Path] = struct{}{}
		}
		added = 0
		for _, path := range existing {
			if _, ok := beforeSet[path]; !ok {
				added++
			}
		}
		duplicates = len(existing) - added
		if err := s.store.AddPlaylistTracks(ctx, playlist.ID, existing); err != nil {
			return m3uImportOutcome{
				errStatus: http.StatusInternalServerError, errCode: "storage_error",
				errMessage: err.Error(),
			}
		}
		playlist.TrackCount = len(before) + added
	case "replaced":
		if len(existing) == 0 {
			return m3uImportOutcome{
				errStatus: http.StatusBadRequest, errCode: "no_matching_tracks",
				errMessage: "M3U file has no tracks matching the local library",
			}
		}
		if err := s.store.ReplacePlaylistTracks(ctx, playlist.ID, existing); err != nil {
			return m3uImportOutcome{
				errStatus: http.StatusInternalServerError, errCode: "storage_error",
				errMessage: err.Error(),
			}
		}
		playlist.TrackCount = len(existing)
	default:
		if len(existing) > 0 {
			if err := s.store.AddPlaylistTracks(ctx, playlist.ID, existing); err != nil {
				return m3uImportOutcome{
					errStatus: http.StatusInternalServerError, errCode: "storage_error",
					errMessage: err.Error(),
				}
			}
		}
		playlist.TrackCount = len(existing)
	}
	return m3uImportOutcome{
		playlist: playlist, imported: len(existing), added: added,
		duplicates: duplicates, skipped: skipped, missing: missing, mode: mode,
	}
}

func missingM3UPaths(paths, existing []string) ([]string, int) {
	existingSet := make(map[string]struct{}, len(existing))
	for _, path := range existing {
		existingSet[path] = struct{}{}
	}
	missing := make([]string, 0)
	seenMissing := make(map[string]struct{})
	for _, path := range paths {
		path = strings.TrimSpace(path)
		if path == "" {
			continue
		}
		if _, ok := existingSet[path]; ok {
			continue
		}
		if _, ok := seenMissing[path]; ok {
			continue
		}
		seenMissing[path] = struct{}{}
		if len(missing) < 20 {
			missing = append(missing, path)
		}
	}
	return missing, len(seenMissing)
}
