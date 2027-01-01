package storage

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"strings"
	"time"
)

// maxPlayHistoryEntries bounds the persisted recently-played list so long-term
// use cannot grow the history table without limit.
const maxPlayHistoryEntries = 500

// PlayHistoryEntry is one recently played track with snapshot metadata.
type PlayHistoryEntry struct {
	TrackKey     string          `json:"trackKey"`
	Track        json.RawMessage `json:"track"`
	PlayCount    int             `json:"playCount"`
	LastPlayedAt time.Time       `json:"lastPlayedAt"`
}

// HistoryTrack captures the fields needed to identify a played track. The full
// client track payload is preserved as-is in the history snapshot.
type HistoryTrack struct {
	Path         string `json:"path"`
	Title        string `json:"title"`
	RemoteSource string `json:"remoteSource"`
	RemoteId     string `json:"remoteId"`
}

// HistoryKey derives a stable key for a local path or remote provider track.
func (t HistoryTrack) HistoryKey() (string, error) {
	source := strings.TrimSpace(t.RemoteSource)
	remoteID := strings.TrimSpace(t.RemoteId)
	if source != "" && remoteID != "" {
		return "remote:" + source + ":" + remoteID, nil
	}
	path := strings.TrimSpace(t.Path)
	if path != "" {
		return "local:" + path, nil
	}
	return "", errors.New("track path or remote source is required")
}

// RecordPlay stores or refreshes a recently played entry and increments its
// play count. The newest maxPlayHistoryEntries entries are retained.
func (s *Store) RecordPlay(ctx context.Context, trackJSON []byte, playedAt time.Time) (PlayHistoryEntry, error) {
	raw := strings.TrimSpace(string(trackJSON))
	if raw == "" || raw == "null" {
		return PlayHistoryEntry{}, errors.New("track is required")
	}
	var track HistoryTrack
	if err := json.Unmarshal(trackJSON, &track); err != nil {
		return PlayHistoryEntry{}, fmt.Errorf("invalid track: %w", err)
	}
	key, err := track.HistoryKey()
	if err != nil {
		return PlayHistoryEntry{}, err
	}
	if playedAt.IsZero() {
		playedAt = time.Now()
	}
	at := playedAt.UTC().Format(time.RFC3339Nano)
	_, err = s.db.ExecContext(ctx, `
INSERT INTO play_history(track_key, track_json, play_count, last_played_at)
VALUES(?, ?, 1, ?)
ON CONFLICT(track_key) DO UPDATE SET
  track_json = excluded.track_json,
  play_count = play_history.play_count + 1,
  last_played_at = excluded.last_played_at`, key, raw, at)
	if err != nil {
		return PlayHistoryEntry{}, fmt.Errorf("record play: %w", err)
	}
	if _, err := s.db.ExecContext(ctx, `
DELETE FROM play_history WHERE track_key NOT IN (
  SELECT track_key FROM play_history
  ORDER BY last_played_at DESC, track_key DESC
  LIMIT ?
)`, maxPlayHistoryEntries); err != nil {
		return PlayHistoryEntry{}, fmt.Errorf("prune play history: %w", err)
	}
	return s.historyEntry(ctx, key)
}

func (s *Store) historyEntry(ctx context.Context, key string) (PlayHistoryEntry, error) {
	var entry PlayHistoryEntry
	var raw string
	var played string
	err := s.db.QueryRowContext(ctx, `
SELECT track_key, track_json, play_count, last_played_at
FROM play_history WHERE track_key = ?`, key).Scan(
		&entry.TrackKey, &raw, &entry.PlayCount, &played)
	if err != nil {
		return PlayHistoryEntry{}, err
	}
	entry.Track = json.RawMessage(raw)
	entry.LastPlayedAt, _ = time.Parse(time.RFC3339Nano, played)
	return entry, nil
}

// History returns recently played entries ordered from newest to oldest.
func (s *Store) History(ctx context.Context, limit int) ([]PlayHistoryEntry, error) {
	if limit <= 0 {
		limit = 50
	}
	if limit > 200 {
		limit = 200
	}
	rows, err := s.db.QueryContext(ctx, `
SELECT track_key, track_json, play_count, last_played_at
FROM play_history
ORDER BY last_played_at DESC, track_key DESC
LIMIT ?`, limit)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	entries := make([]PlayHistoryEntry, 0)
	for rows.Next() {
		var entry PlayHistoryEntry
		var raw string
		var played string
		if err := rows.Scan(&entry.TrackKey, &raw, &entry.PlayCount, &played); err != nil {
			return nil, err
		}
		entry.Track = json.RawMessage(raw)
		entry.LastPlayedAt, _ = time.Parse(time.RFC3339Nano, played)
		entries = append(entries, entry)
	}
	return entries, rows.Err()
}

// ClearHistory removes all recently played entries and listening sessions.
func (s *Store) ClearHistory(ctx context.Context) (int64, error) {
	result, err := s.db.ExecContext(ctx, `DELETE FROM play_history`)
	if err != nil {
		return 0, err
	}
	if _, err := s.db.ExecContext(ctx, `DELETE FROM play_events`); err != nil {
		return 0, err
	}
	return result.RowsAffected()
}
