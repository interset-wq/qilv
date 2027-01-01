package stats

import (
	"testing"
	"time"

	"github.com/interset-wq/qilv/backend/internal/storage"
)

func localTime(t *testing.T, month time.Month, day, hour int) time.Time {
	t.Helper()
	loc := time.FixedZone("local", 8*60*60)
	return time.Date(2026, month, day, hour, 0, 0, 0, loc).UTC()
}

func sampleEvents(t *testing.T) []storage.PlayEvent {
	t.Helper()
	return []storage.PlayEvent{
		{TrackKey: "local:/music/a.flac", Title: "Song A", Artist: "Artist X", Source: "local", ListenedMs: 120000, PlayedAt: localTime(t, 1, 5, 9)},
		{TrackKey: "remote:netease:1", Title: "Song B", Artist: "Artist Y", Source: "netease", ListenedMs: 180000, PlayedAt: localTime(t, 1, 6, 21)},
		{TrackKey: "local:/music/a.flac", Title: "Song A", Artist: "Artist X", Source: "local", ListenedMs: 60000, PlayedAt: localTime(t, 1, 7, 9)},
		{TrackKey: "local:/music/a.flac", Title: "Song A", Artist: "Artist X", Source: "local", ListenedMs: 90000, PlayedAt: localTime(t, 1, 8, 8)},
	}
}

func TestComputeOverviewAggregatesListeningStats(t *testing.T) {
	now := localTime(t, 1, 8, 10)
	overview := ComputeOverview(sampleEvents(t), now, 480)
	if overview.TotalDurationMs != 450000 || overview.TotalPlays != 4 {
		t.Fatalf("totals = %d ms / %d plays", overview.TotalDurationMs, overview.TotalPlays)
	}
	if overview.TrackCount != 2 || overview.ArtistCount != 2 || overview.ActiveDays != 4 {
		t.Fatalf("counts = tracks %d artists %d activeDays %d", overview.TrackCount, overview.ArtistCount, overview.ActiveDays)
	}
	if overview.CurrentStreak != 4 || overview.LongestStreak != 4 || overview.TodayDurationMs != 90000 {
		t.Fatalf("streak = %d/%d today=%d", overview.CurrentStreak, overview.LongestStreak, overview.TodayDurationMs)
	}
	if len(overview.TopTracks) != 2 || overview.TopTracks[0].Title != "Song A" || overview.TopTracks[0].PlayCount != 3 || overview.TopTracks[0].ListenedMs != 270000 {
		t.Fatalf("top tracks = %+v", overview.TopTracks)
	}
	if len(overview.TopArtists) != 2 || overview.TopArtists[0].Artist != "Artist X" || overview.TopArtists[0].TrackCount != 1 {
		t.Fatalf("top artists = %+v", overview.TopArtists)
	}
	if len(overview.Hours) != 24 || overview.Hours[9].ListenedMs != 180000 || overview.Hours[21].PlayCount != 1 {
		t.Fatalf("hours = %+v", overview.Hours)
	}
	if len(overview.Platforms) != 2 || overview.Platforms[0].Source != "local" || overview.Platforms[0].ListenedMs != 270000 || overview.Platforms[1].Source != "netease" {
		t.Fatalf("platforms = %+v", overview.Platforms)
	}
	weekly := overview.Weekly
	if weekly.StartDate != "2026-01-05" || weekly.EndDate != "2026-01-11" || weekly.TotalDurationMs != 450000 || weekly.PlayCount != 4 || weekly.ActiveDays != 4 {
		t.Fatalf("weekly = %+v", weekly)
	}
	if weekly.TopTrack == nil || weekly.TopTrack.Title != "Song A" || weekly.TopArtist == nil || weekly.TopArtist.Artist != "Artist X" {
		t.Fatalf("weekly top = %+v / %+v", weekly.TopTrack, weekly.TopArtist)
	}
	if len(weekly.Days) != 7 || weekly.Days[0].ListenedMs != 120000 || weekly.Days[3].ListenedMs != 90000 || weekly.Days[4].ListenedMs != 0 {
		t.Fatalf("weekly days = %+v", weekly.Days)
	}
	if len(overview.Daily) != 30 || overview.Daily[29].Date != "2026-01-08" || overview.Daily[29].ListenedMs != 90000 {
		t.Fatalf("daily tail = %+v", overview.Daily)
	}
}

func TestCurrentStreakKeepsYesterdayWhenTodayIsEmpty(t *testing.T) {
	events := []storage.PlayEvent{
		{TrackKey: "local:/a", Title: "A", Artist: "X", Source: "local", ListenedMs: 1000, PlayedAt: localTime(t, 1, 7, 12)},
		{TrackKey: "local:/a", Title: "A", Artist: "X", Source: "local", ListenedMs: 1000, PlayedAt: localTime(t, 1, 6, 12)},
	}
	overview := ComputeOverview(events, localTime(t, 1, 8, 10), 480)
	if overview.CurrentStreak != 2 {
		t.Fatalf("current streak = %d, want 2", overview.CurrentStreak)
	}
	empty := ComputeOverview(nil, localTime(t, 1, 8, 10), 480)
	if empty.CurrentStreak != 0 || empty.TotalPlays != 0 || len(empty.Hours) != 24 || len(empty.Daily) != 30 {
		t.Fatalf("empty overview = %+v", empty)
	}
}

func TestComputeTrackReturnsFrequencyDetail(t *testing.T) {
	now := localTime(t, 1, 8, 10)
	detail := ComputeTrack(sampleEvents(t), "local:/music/a.flac", now, 480)
	if detail.TotalDurationMs != 270000 || detail.PlayCount != 3 || detail.Title != "Song A" || detail.Artist != "Artist X" {
		t.Fatalf("detail = %+v", detail)
	}
	if detail.FirstPlayedAt != localTime(t, 1, 5, 9) || detail.LastPlayedAt != localTime(t, 1, 8, 8) {
		t.Fatalf("detail range = %s .. %s", detail.FirstPlayedAt, detail.LastPlayedAt)
	}
	if detail.Hours[9].PlayCount != 2 || detail.Hours[8].ListenedMs != 90000 {
		t.Fatalf("detail hours = %+v", detail.Hours)
	}
	if detail.Daily[29].PlayCount != 1 || detail.Daily[28].PlayCount != 1 {
		t.Fatalf("detail daily tail = %+v", detail.Daily[27:])
	}
	missing := ComputeTrack(sampleEvents(t), "local:/missing", now, 480)
	if missing.PlayCount != 0 || len(missing.Daily) != 30 || len(missing.Hours) != 24 {
		t.Fatalf("missing detail = %+v", missing)
	}
}
