package library

import (
	"context"
	"os"
	"path/filepath"
	"testing"

	"github.com/interset-wq/qilv/backend/internal/storage"
)

func TestScanIndexesAudioAndSkipsOtherFiles(t *testing.T) {
	ctx := context.Background()
	root := t.TempDir()
	audio := filepath.Join(root, "first song.mp3")
	if err := os.WriteFile(audio, []byte("not-a-real-mp3"), 0o600); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(root, "notes.txt"), []byte("ignore"), 0o600); err != nil {
		t.Fatal(err)
	}
	store, err := storage.Open(filepath.Join(t.TempDir(), "qilv.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer store.Close()

	count, err := NewScanner(store).Scan(ctx, root)
	if err != nil {
		t.Fatal(err)
	}
	if count != 1 {
		t.Fatalf("scan count = %d, want 1", count)
	}
	tracks, err := store.Tracks(ctx, "", 10)
	if err != nil {
		t.Fatal(err)
	}
	if len(tracks) != 1 || tracks[0].Title != "first song" {
		t.Fatalf("unexpected tracks: %#v", tracks)
	}
}

func TestScanStoresSidecarCoverForLocalTrack(t *testing.T) {
	ctx := context.Background()
	root := t.TempDir()
	audio := filepath.Join(root, "song.mp3")
	if err := os.WriteFile(audio, []byte("not-a-real-mp3"), 0o600); err != nil {
		t.Fatal(err)
	}
	png := []byte("\x89PNG\r\n\x1a\n" + "sidecar-cover-bytes")
	if err := os.WriteFile(filepath.Join(root, "folder.png"), png, 0o600); err != nil {
		t.Fatal(err)
	}
	store, err := storage.Open(filepath.Join(t.TempDir(), "qilv.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer store.Close()
	scanner := NewScanner(store)
	if _, err := scanner.Scan(ctx, root); err != nil {
		t.Fatal(err)
	}
	result, err := scanner.covers.ReadLocal(audio)
	if err != nil || string(result.Data) != string(png) || result.ContentType != "image/png" {
		t.Fatalf("stored cover = %+v, err = %v", result, err)
	}
}

func TestImportAcceptsContentURIAudioTracks(t *testing.T) {
	store, err := storage.Open(filepath.Join(t.TempDir(), "qilv.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer store.Close()
	scanner := NewScanner(store)
	count, err := scanner.Import(context.Background(),
		"content://com.android.providers.documents/tree/primary%3AMusic",
		[]storage.Track{{
			Path:   "content://com.android.providers.documents/document/primary%3AMusic%2Fsong.flac",
			Title:  "Song",
			Format: "flac",
			Size:   2048,
		}})
	if err != nil {
		t.Fatal(err)
	}
	if count != 1 {
		t.Fatalf("import count = %d, want 1", count)
	}
	tracks, err := store.Tracks(context.Background(), "", 10)
	if err != nil {
		t.Fatal(err)
	}
	if len(tracks) != 1 || tracks[0].Path != "content://com.android.providers.documents/document/primary%3AMusic%2Fsong.flac" {
		t.Fatalf("unexpected imported tracks: %#v", tracks)
	}
	roots, err := store.Roots(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	if len(roots) != 1 {
		t.Fatalf("root count = %d, want 1", len(roots))
	}
}

func TestImportRejectsOtherProviderURIs(t *testing.T) {
	store, err := storage.Open(filepath.Join(t.TempDir(), "qilv.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer store.Close()
	_, err = NewScanner(store).Import(context.Background(),
		"content://com.android.providers.documents/tree/primary%3AMusic",
		[]storage.Track{{
			Path:   "content://malicious.provider/document/song.mp3",
			Title:  "Song",
			Format: "mp3",
		}})
	if err == nil {
		t.Fatal("expected a track from another provider to be rejected")
	}
}

func TestAddRootRequiresDirectory(t *testing.T) {
	store, err := storage.Open(filepath.Join(t.TempDir(), "qilv.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer store.Close()
	file := filepath.Join(t.TempDir(), "track.mp3")
	if err := os.WriteFile(file, []byte("x"), 0o600); err != nil {
		t.Fatal(err)
	}
	if _, err := NewScanner(store).AddRoot(context.Background(), file); err == nil {
		t.Fatal("expected a file path to be rejected")
	}
}
