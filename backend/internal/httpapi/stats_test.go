package httpapi

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"path/filepath"
	"strconv"
	"strings"
	"testing"

	"github.com/interset-wq/qilv/backend/internal/storage"
)

func TestStatsEndpointsRecordAndAggregateSessions(t *testing.T) {
	store, err := storage.Open(filepath.Join(t.TempDir(), "qilv.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer store.Close()
	handler := NewServer(store, "").Handler()

	body := func(sessionID string, listenedMs int, source string) string {
		remote := ""
		if source != "local" {
			remote = `,"remoteSource":"` + source + `","remoteId":"1"`
		}
		return `{"sessionId":"` + sessionID + `","listenedMs":` + strconv.Itoa(listenedMs) + `,"playedAt":"2026-01-05T01:00:00Z","track":{"` + func() string {
			if source == "local" {
				return `path":"/music/a.flac`
			}
			return `path":"https://example.invalid/stream`
		}() + `","title":"Song A","artist":"Artist X","duration":180` + remote + `}}`
	}
	for _, payload := range []string{body("s1", 1000, "local"), body("s1", 5000, "local"), body("s2", 3000, "netease")} {
		request := httptest.NewRequest(http.MethodPost, "/api/v1/stats/plays", strings.NewReader(payload))
		response := httptest.NewRecorder()
		handler.ServeHTTP(response, request)
		if response.Code != http.StatusCreated {
			t.Fatalf("record session status = %d, body = %s", response.Code, response.Body)
		}
	}

	statsRequest := httptest.NewRequest(http.MethodGet, "/api/v1/stats?tzOffsetMinutes=480", nil)
	statsResponse := httptest.NewRecorder()
	handler.ServeHTTP(statsResponse, statsRequest)
	if statsResponse.Code != http.StatusOK {
		t.Fatalf("stats status = %d, body = %s", statsResponse.Code, statsResponse.Body)
	}
	var overview struct {
		TotalDurationMs int64 `json:"totalDurationMs"`
		TotalPlays      int   `json:"totalPlays"`
		TopTracks       []struct {
			TrackKey   string `json:"trackKey"`
			PlayCount  int    `json:"playCount"`
			ListenedMs int64  `json:"listenedMs"`
		} `json:"topTracks"`
		Platforms []struct {
			Source     string `json:"source"`
			ListenedMs int64  `json:"listenedMs"`
		} `json:"platforms"`
	}
	if err := json.NewDecoder(statsResponse.Body).Decode(&overview); err != nil {
		t.Fatal(err)
	}
	if overview.TotalDurationMs != 8000 || overview.TotalPlays != 2 {
		t.Fatalf("overview totals = %+v", overview)
	}
	if len(overview.TopTracks) != 2 || len(overview.Platforms) != 2 {
		t.Fatalf("overview breakdown = %+v", overview)
	}

	trackRequest := httptest.NewRequest(http.MethodGet, "/api/v1/stats/track?key=local%3A%2Fmusic%2Fa.flac&tzOffsetMinutes=480", nil)
	trackResponse := httptest.NewRecorder()
	handler.ServeHTTP(trackResponse, trackRequest)
	if trackResponse.Code != http.StatusOK {
		t.Fatalf("track stats status = %d, body = %s", trackResponse.Code, trackResponse.Body)
	}
	var detail struct {
		TrackKey        string `json:"trackKey"`
		PlayCount       int    `json:"playCount"`
		TotalDurationMs int64  `json:"totalDurationMs"`
	}
	if err := json.NewDecoder(trackResponse.Body).Decode(&detail); err != nil {
		t.Fatal(err)
	}
	if detail.TrackKey != "local:/music/a.flac" || detail.PlayCount != 1 || detail.TotalDurationMs != 5000 {
		t.Fatalf("track detail = %+v", detail)
	}

	missingRequest := httptest.NewRequest(http.MethodGet, "/api/v1/stats/track?key=local%3A%2Fmissing", nil)
	missingResponse := httptest.NewRecorder()
	handler.ServeHTTP(missingResponse, missingRequest)
	if missingResponse.Code != http.StatusNotFound {
		t.Fatalf("missing track status = %d, want 404", missingResponse.Code)
	}

	badTz := httptest.NewRequest(http.MethodGet, "/api/v1/stats?tzOffsetMinutes=9999", nil)
	badTzResponse := httptest.NewRecorder()
	handler.ServeHTTP(badTzResponse, badTz)
	if badTzResponse.Code != http.StatusBadRequest {
		t.Fatalf("bad timezone status = %d, want 400", badTzResponse.Code)
	}
}
