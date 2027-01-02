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

func TestPruneTracksRemovesOnlyStaleEntriesUnderRoot(t *testing.T) {
	ctx := context.Background()
	store, err := Open(filepath.Join(t.TempDir(), "qilv.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer store.Close()

	root := "content://provider/tree/primary%3AMusic%2Fqilv"
	keepPath := root + "/document/song-a.mp3"
	stalePath := root + "/document/song-b.mp3"
	otherRootPath := "content://provider/tree/primary%3AMusic%2Fother/document/song-c.mp3"
	for _, path := range []string{keepPath, stalePath, otherRootPath} {
		if err := store.UpsertTrack(ctx, Track{
			Path: path, Title: "Title", Format: "mp3", Size: 10,
		}); err != nil {
			t.Fatal(err)
		}
	}
	playlist, err := store.CreatePlaylist(ctx, "Mix")
	if err != nil {
		t.Fatal(err)
	}
	if err := store.AddPlaylistTracks(ctx, playlist.ID, []string{stalePath, keepPath}); err != nil {
		t.Fatal(err)
	}

	removed, err := store.PruneTracks(ctx, root, []string{keepPath})
	if err != nil {
		t.Fatal(err)
	}
	if removed != 1 {
		t.Fatalf("removed = %d, want 1", removed)
	}
	tracks, err := store.Tracks(ctx, "", 50)
	if err != nil {
		t.Fatal(err)
	}
	if len(tracks) != 2 {
		t.Fatalf("remaining tracks = %d, want 2: %#v", len(tracks), tracks)
	}
	playlistTracks, err := store.PlaylistTracks(ctx, playlist.ID)
	if err != nil {
		t.Fatal(err)
	}
	if len(playlistTracks) != 1 || playlistTracks[0].Path != keepPath {
		t.Fatalf("playlist tracks after prune = %#v", playlistTracks)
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

func TestUpsertTrackPreservesUserEditedMetadata(t *testing.T) {
	ctx := context.Background()
	store, err := Open(filepath.Join(t.TempDir(), "qilv.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer store.Close()
	path := "/music/song.flac"
	if err := store.UpsertTrack(ctx, Track{
		Path: path, Title: "File Title", Artist: "File Artist",
		Album: "File Album", Format: "flac", Size: 100,
	}); err != nil {
		t.Fatal(err)
	}
	if _, err := store.UpdateTrackMetadata(ctx, path, "Edited Title", "Edited Artist", "Edited Album"); err != nil {
		t.Fatal(err)
	}
	if err := store.UpsertTrack(ctx, Track{
		Path: path, Title: "File Title", Artist: "File Artist",
		Album: "File Album", Format: "flac", Size: 200,
	}); err != nil {
		t.Fatal(err)
	}
	tracks, err := store.Tracks(ctx, "", 10)
	if err != nil || len(tracks) != 1 {
		t.Fatalf("tracks = %#v, err = %v", tracks, err)
	}
	track := tracks[0]
	if track.Title != "Edited Title" || track.Artist != "Edited Artist" ||
		track.Album != "Edited Album" || track.Size != 200 {
		t.Fatalf("track after rescan = %#v", track)
	}
}
