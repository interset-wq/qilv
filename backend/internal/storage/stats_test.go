package storage

import (
	"context"
	"path/filepath"
	"testing"
	"time"
)

func TestRecordPlaySessionUpsertsBySessionAndClearsWithHistory(t *testing.T) {
	ctx := context.Background()
	store, err := Open(filepath.Join(t.TempDir(), "qilv.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer store.Close()
	track := []byte(`{"path":"/music/a.flac","title":"Song A","artist":"Artist X","album":"Album","format":"flac","size":1024,"duration":180,"favorite":false}`)
	playedAt := time.Date(2026, 1, 5, 1, 0, 0, 0, time.UTC)
	first, err := store.RecordPlaySession(ctx, "session-1", track, 1000, playedAt)
	if err != nil {
		t.Fatal(err)
	}
	if first.TrackKey != "local:/music/a.flac" || first.Source != "local" || first.DurationMs != 180000 {
		t.Fatalf("first event = %+v", first)
	}
	updated, err := store.RecordPlaySession(ctx, "session-1", track, 4500, playedAt)
	if err != nil {
		t.Fatal(err)
	}
	if updated.ListenedMs != 4500 {
		t.Fatalf("updated listened = %d, want 4500", updated.ListenedMs)
	}
	events, err := store.PlayEvents(ctx)
	if err != nil {
		t.Fatal(err)
	}
	if len(events) != 1 || events[0].ListenedMs != 4500 || events[0].PlayedAt.IsZero() {
		t.Fatalf("events = %+v", events)
	}
	if _, err := store.RecordPlay(ctx, track, playedAt); err != nil {
		t.Fatal(err)
	}
	if _, err := store.ClearHistory(ctx); err != nil {
		t.Fatal(err)
	}
	events, err = store.PlayEvents(ctx)
	if err != nil {
		t.Fatal(err)
	}
	if len(events) != 0 {
		t.Fatalf("events after clear = %+v", events)
	}
}
