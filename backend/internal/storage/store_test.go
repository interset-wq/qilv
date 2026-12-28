package storage

import (
	"context"
	"path/filepath"
	"testing"
)

func TestFavoritesAndPlaylistsPersist(t *testing.T) {
	ctx := context.Background()
	store, err := Open(filepath.Join(t.TempDir(), "qilv.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer store.Close()

	if err := store.UpsertTrack(ctx, Track{
		Path: `C:\Music\song.flac`, Title: "Song", Artist: "Artist",
		Album: "Album", Format: "flac", Size: 100,
	}); err != nil {
		t.Fatal(err)
	}
	favorite, err := store.ToggleFavorite(ctx, `C:\Music\song.flac`)
	if err != nil || !favorite {
		t.Fatalf("toggle favorite = %v, %v", favorite, err)
	}
	playlist, err := store.CreatePlaylist(ctx, "Evening")
	if err != nil {
		t.Fatal(err)
	}
	if err := store.AddPlaylistTracks(ctx, playlist.ID, []string{`C:\Music\song.flac`}); err != nil {
		t.Fatal(err)
	}
	tracks, err := store.PlaylistTracks(ctx, playlist.ID)
	if err != nil || len(tracks) != 1 || tracks[0].Path != `C:\Music\song.flac` {
		t.Fatalf("playlist tracks = %#v, %v", tracks, err)
	}
}

func TestTrackSearchAndDuplicateCandidates(t *testing.T) {
	ctx := context.Background()
	store, err := Open(filepath.Join(t.TempDir(), "qilv.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer store.Close()
	for _, path := range []string{`C:\A\song.mp3`, `D:\B\copy.mp3`} {
		if err := store.UpsertTrack(ctx, Track{
			Path: path, Title: "Same Song", Artist: "Same Artist", Format: "mp3", Size: 42,
		}); err != nil {
			t.Fatal(err)
		}
	}
	tracks, err := store.Tracks(ctx, "same", 20)
	if err != nil || len(tracks) != 2 {
		t.Fatalf("search result = %d, %v", len(tracks), err)
	}
	groups, err := store.Duplicates(ctx)
	if err != nil || len(groups) != 1 || len(groups[0]) != 2 {
		t.Fatalf("duplicate candidates = %#v, %v", groups, err)
	}
}
