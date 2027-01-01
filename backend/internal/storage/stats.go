package storage

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"strings"
	"time"
)

// PlayEvent is one listening session persisted for statistics. Multiple
// updates for the same session update the accumulated listened duration in
// place instead of creating duplicate play counts.
type PlayEvent struct {
	SessionID  string    `json:"-"`
	TrackKey   string    `json:"trackKey"`
	Title      string    `json:"title"`
	Artist     string    `json:"artist"`
	Album      string    `json:"album"`
	Source     string    `json:"source"`
	DurationMs int64     `json:"durationMs"`
	ListenedMs int64     `json:"listenedMs"`
	PlayedAt   time.Time `json:"playedAt"`
}

// RecordPlaySession stores or updates a listening session. The client may
// send the same session id with a growing listened duration so long sessions
// are not lost when the app closes.
func (s *Store) RecordPlaySession(
	ctx context.Context,
	sessionID string,
	trackJSON []byte,
	listenedMs int64,
	playedAt time.Time,
) (PlayEvent, error) {
	sessionID = strings.TrimSpace(sessionID)
	if sessionID == "" {
		return PlayEvent{}, errors.New("session id is required")
	}
	if listenedMs < 0 {
		return PlayEvent{}, errors.New("listenedMs must not be negative")
	}
	raw := strings.TrimSpace(string(trackJSON))
	if raw == "" || raw == "null" {
		return PlayEvent{}, errors.New("track is required")
	}
	var track struct {
		Path         string `json:"path"`
		Title        string `json:"title"`
		Artist       string `json:"artist"`
		Album        string `json:"album"`
		RemoteSource string `json:"remoteSource"`
		RemoteId     string `json:"remoteId"`
		Duration     int64  `json:"duration"`
	}
	if err := json.Unmarshal(trackJSON, &track); err != nil {
		return PlayEvent{}, fmt.Errorf("invalid track: %w", err)
	}
	key, err := (HistoryTrack{
		Path:         track.Path,
		Title:        track.Title,
		RemoteSource: track.RemoteSource,
		RemoteId:     track.RemoteId,
	}).HistoryKey()
	if err != nil {
		return PlayEvent{}, err
	}
	if playedAt.IsZero() {
		playedAt = time.Now()
	}
	playedAt = playedAt.UTC()
	source := strings.TrimSpace(track.RemoteSource)
	if source == "" {
		source = "local"
	}
	durationMs := track.Duration
	if durationMs < 0 {
		durationMs = 0
	}
	durationMs *= 1000
	at := playedAt.Format(time.RFC3339Nano)
	_, err = s.db.ExecContext(ctx, `
INSERT INTO play_events(session_id, track_key, title, artist, album, source, duration_ms, listened_ms, played_at)
VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?)
ON CONFLICT(session_id) DO UPDATE SET
  track_key = excluded.track_key,
  title = excluded.title,
  artist = excluded.artist,
  album = excluded.album,
  source = excluded.source,
  duration_ms = excluded.duration_ms,
  listened_ms = excluded.listened_ms,
  played_at = excluded.played_at`, sessionID, key, track.Title, track.Artist, track.Album, source, durationMs, listenedMs, at)
	if err != nil {
		return PlayEvent{}, fmt.Errorf("record play session: %w", err)
	}
	return PlayEvent{
		SessionID:  sessionID,
		TrackKey:   key,
		Title:      track.Title,
		Artist:     track.Artist,
		Album:      track.Album,
		Source:     source,
		DurationMs: durationMs,
		ListenedMs: listenedMs,
		PlayedAt:   playedAt,
	}, nil
}

// PlayEvents returns all recorded listening sessions ordered oldest first.
func (s *Store) PlayEvents(ctx context.Context) ([]PlayEvent, error) {
	rows, err := s.db.QueryContext(ctx, `
SELECT session_id, track_key, title, artist, album, source, duration_ms, listened_ms, played_at
FROM play_events
ORDER BY played_at ASC, id ASC`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	events := make([]PlayEvent, 0)
	for rows.Next() {
		var event PlayEvent
		var played string
		if err := rows.Scan(
			&event.SessionID, &event.TrackKey, &event.Title, &event.Artist,
			&event.Album, &event.Source, &event.DurationMs, &event.ListenedMs,
			&played,
		); err != nil {
			return nil, err
		}
		parsed, err := time.Parse(time.RFC3339Nano, played)
		if err != nil {
			parsed, _ = time.Parse(time.RFC3339, played)
		}
		event.PlayedAt = parsed
		events = append(events, event)
	}
	return events, rows.Err()
}

// ClearPlayEvents removes all recorded listening sessions.
func (s *Store) ClearPlayEvents(ctx context.Context) (int64, error) {
	result, err := s.db.ExecContext(ctx, `DELETE FROM play_events`)
	if err != nil {
		return 0, err
	}
	return result.RowsAffected()
}
