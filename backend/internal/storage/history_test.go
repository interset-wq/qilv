package storage

import (
	"context"
	"encoding/json"
	"path/filepath"
	"testing"
	"time"
)

func TestPlayHistoryRecordsOrdersAndIncrements(t *testing.T) {
	ctx := context.Background()
	store, err := Open(filepath.Join(t.TempDir(), "qilv.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer store.Close()

	base := time.Date(2026, 12, 29, 10, 0, 0, 0, time.UTC)
	local := []byte(`{"path":"/music/a.flac","title":"Alpha","artist":"Artist","favorite":true}`)
	remote := []byte(`{"path":"http://example.invalid/stream","title":"Beta","remoteSource":"netease","remoteId":"42","remotePayload":{"id":42}}`)

	if _, err := store.RecordPlay(ctx, local, base); err != nil {
		t.Fatal(err)
	}
	if _, err := store.RecordPlay(ctx, remote, base.Add(time.Second)); err != nil {
		t.Fatal(err)
	}
	entry, err := store.RecordPlay(ctx, local, base.Add(2*time.Second))
	if err != nil {
		t.Fatal(err)
	}
	if entry.PlayCount != 2 || entry.TrackKey != "local:/music/a.flac" {
		t.Fatalf("recorded entry = %+v", entry)
	}

	entries, err := store.History(ctx, 10)
	if err != nil {
		t.Fatal(err)
	}
	if len(entries) != 2 {
		t.Fatalf("history length = %d, want 2", len(entries))
	}
	if entries[0].TrackKey != "local:/music/a.flac" || entries[0].PlayCount != 2 {
		t.Fatalf("newest entry = %+v", entries[0])
	}
	if entries[1].TrackKey != "remote:netease:42" {
		t.Fatalf("remote entry key = %q", entries[1].TrackKey)
	}
	var payload map[string]any
	if err := json.Unmarshal(entries[1].Track, &payload); err != nil {
		t.Fatal(err)
	}
	if payload["remotePayload"] == nil {
		t.Fatalf("remote snapshot lost provider payload: %s", entries[1].Track)
	}

	limited, err := store.History(ctx, 1)
	if err != nil || len(limited) != 1 || limited[0].TrackKey != entries[0].TrackKey {
		t.Fatalf("limited history = %+v, err = %v", limited, err)
	}
	cleared, err := store.ClearHistory(ctx)
	if err != nil || cleared != 2 {
		t.Fatalf("cleared = %d, err = %v", cleared, err)
	}
	remaining, err := store.History(ctx, 10)
	if err != nil || len(remaining) != 0 {
		t.Fatalf("remaining history = %+v, err = %v", remaining, err)
	}
}

func TestPlayHistoryRejectsTracksWithoutIdentity(t *testing.T) {
	ctx := context.Background()
	store, err := Open(filepath.Join(t.TempDir(), "qilv.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer store.Close()
	for _, raw := range []string{``, `null`, `not-json`, `{"title":"No Path"}`} {
		if _, err := store.RecordPlay(ctx, []byte(raw), time.Now()); err == nil {
			t.Fatalf("RecordPlay(%q) succeeded, want validation error", raw)
		}
	}
}
