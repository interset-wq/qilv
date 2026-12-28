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
