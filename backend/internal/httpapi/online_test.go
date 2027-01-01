package httpapi

import (
	"bytes"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"os"
	"strconv"
	"strings"
	"testing"
	"time"

	"github.com/guohuiyuan/music-lib/model"
	"github.com/interset-wq/qilv/backend/internal/assistant"
	"github.com/interset-wq/qilv/backend/internal/library"
	"github.com/interset-wq/qilv/backend/internal/sources"
	"github.com/interset-wq/qilv/backend/internal/storage"
)

type httpTestProvider struct {
	searchFunc    func(query, cookie string) ([]model.Song, error)
	qualitiesFunc func(cookie string) ([]model.AudioQualityOption, error)
	streamFunc    func(song *model.Song, quality, cookie string) (string, error)
	lyricsFunc    func(song *model.Song, cookie string) (string, error)
}

func (p *httpTestProvider) Search(query, cookie string) ([]model.Song, error) {
	if p.searchFunc != nil {
		return p.searchFunc(query, cookie)
	}
	return []model.Song{}, nil
}

func (p *httpTestProvider) Qualities(cookie string) ([]model.AudioQualityOption, error) {
	if p.qualitiesFunc != nil {
		return p.qualitiesFunc(cookie)
	}
	return []model.AudioQualityOption{{Value: model.AudioQualityHigh, Label: "High", Format: "mp3", Bitrate: 320}}, nil
}

func (p *httpTestProvider) ResolveStream(song *model.Song, quality, cookie string) (string, error) {
	if p.streamFunc != nil {
		return p.streamFunc(song, quality, cookie)
	}
	return "", errors.New("stream not configured")
}

func (p *httpTestProvider) Lyrics(song *model.Song, cookie string) (string, error) {
	if p.lyricsFunc != nil {
		return p.lyricsFunc(song, cookie)
	}
	return "[00:00]lyrics", nil
}

func newOnlineTestServer(t *testing.T, provider *httpTestProvider) http.Handler {
	t.Helper()
	store, err := storage.Open(t.TempDir() + "/qilv.db")
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = store.Close() })
	service := sources.NewWithSources([]sources.Source{
		{
			ID: "mock", Name: "Mock", SearchEnabled: true, Provider: provider,
			Capabilities: &sources.Capability{
				ID: "mock", Name: "Mock", Search: true, Metadata: true, Stream: true,
				Download: true, Lyrics: true, Login: "cookie-optional",
				Authorization: "test provider authorization note",
			},
		},
		{
			ID: "searchonly", Name: "Search Only",
			Capabilities: &sources.Capability{
				ID: "searchonly", Name: "Search Only", Search: true,
				Login: "none", Authorization: "test only",
			},
		},
	})
	server := NewServerWithServices(store, "secret", library.NewScanner(store), service, assistant.NewService(store))
	if server.downloads != nil {
		t.Cleanup(server.downloads.Close)
	}
	return server.Handler()
}

func onlineRequest(t *testing.T, handler http.Handler, method, path, body string) *httptest.ResponseRecorder {
	t.Helper()
	request := httptest.NewRequest(method, path, strings.NewReader(body))
	request.Header.Set("X-Qilv-Token", "secret")
	if body != "" {
		request.Header.Set("Content-Type", "application/json")
	}
	response := httptest.NewRecorder()
	handler.ServeHTTP(response, request)
	return response
}

func errorCode(t *testing.T, response *httptest.ResponseRecorder) string {
	t.Helper()
	var payload struct {
		Error struct {
			Code    string `json:"code"`
			Message string `json:"message"`
		} `json:"error"`
	}
	if err := json.NewDecoder(response.Body).Decode(&payload); err != nil {
		t.Fatalf("decode error payload: %v", err)
	}
	if payload.Error.Message == "" {
		t.Fatalf("error message was empty")
	}
	return payload.Error.Code
}

func enableOnline(t *testing.T, handler http.Handler) {
	t.Helper()
	response := onlineRequest(t, handler, http.MethodPost, "/api/v1/sources/online", `{"enabled":true,"accepted":true}`)
	if response.Code != http.StatusOK {
		t.Fatalf("enable online status = %d: %s", response.Code, response.Body)
	}
}

func TestOnlineOptInRequiredAndExposedCapabilities(t *testing.T) {
	handler := newOnlineTestServer(t, &httpTestProvider{})
	response := onlineRequest(t, handler, http.MethodGet, "/api/v1/sources", "")
	if response.Code != http.StatusOK {
		t.Fatalf("sources status = %d: %s", response.Code, response.Body)
	}
	var catalog struct {
		Sources []struct {
			ID           string `json:"id"`
			Search       bool   `json:"search"`
			Capabilities struct {
				Stream        bool   `json:"stream"`
				Download      bool   `json:"download"`
				Lyrics        bool   `json:"lyrics"`
				Authorization string `json:"authorization"`
			} `json:"capabilities"`
			Status struct {
				State string `json:"state"`
			} `json:"status"`
		} `json:"sources"`
		Online struct {
			Enabled    bool   `json:"enabled"`
			AcceptedAt string `json:"acceptedAt"`
			Notice     string `json:"notice"`
		} `json:"online"`
	}
	if err := json.NewDecoder(response.Body).Decode(&catalog); err != nil {
		t.Fatal(err)
	}
	if len(catalog.Sources) != 2 || !catalog.Sources[0].Capabilities.Stream || catalog.Sources[0].Capabilities.Authorization == "" {
		t.Fatalf("catalog sources = %#v", catalog.Sources)
	}
	if catalog.Sources[0].Status.State != "unknown" {
		t.Fatalf("initial status = %q", catalog.Sources[0].Status.State)
	}
	if catalog.Online.Enabled || catalog.Online.Notice == "" {
		t.Fatalf("initial online state = %#v", catalog.Online)
	}

	streamBody := `{"source":"mock","song":{"id":"s1","name":"Song","source":"mock"},"quality":"high"}`
	response = onlineRequest(t, handler, http.MethodPost, "/api/v1/sources/stream", streamBody)
	if response.Code != http.StatusForbidden || errorCode(t, response) != "online_not_enabled" {
		t.Fatalf("pre-opt-in stream = %d", response.Code)
	}
	downloadBody := `{"source":"mock","song":{"id":"s1","name":"Song","source":"mock"}}`
	response = onlineRequest(t, handler, http.MethodPost, "/api/v1/downloads", downloadBody)
	if response.Code != http.StatusForbidden || errorCode(t, response) != "online_not_enabled" {
		t.Fatalf("pre-opt-in download = %d", response.Code)
	}

	response = onlineRequest(t, handler, http.MethodPost, "/api/v1/sources/online", `{"enabled":true}`)
	if response.Code != http.StatusUnprocessableEntity || errorCode(t, response) != "terms_not_accepted" {
		t.Fatalf("enable without acceptance = %d", response.Code)
	}
	response = onlineRequest(t, handler, http.MethodPost, "/api/v1/sources/online", `{"enabled":true,"accepted":true}`)
	if response.Code != http.StatusOK {
		t.Fatalf("enable status = %d: %s", response.Code, response.Body)
	}
	var state struct {
		Enabled    bool   `json:"enabled"`
		AcceptedAt string `json:"acceptedAt"`
	}
	if err := json.NewDecoder(response.Body).Decode(&state); err != nil {
		t.Fatal(err)
	}
	if !state.Enabled || state.AcceptedAt == "" {
		t.Fatalf("enabled state = %#v", state)
	}
	response = onlineRequest(t, handler, http.MethodPost, "/api/v1/sources/online", `{"enabled":false}`)
	if response.Code != http.StatusOK {
		t.Fatalf("disable status = %d", response.Code)
	}
	var disabled struct {
		Enabled    bool   `json:"enabled"`
		AcceptedAt string `json:"acceptedAt"`
	}
	if err := json.NewDecoder(response.Body).Decode(&disabled); err != nil {
		t.Fatal(err)
	}
	if disabled.Enabled || disabled.AcceptedAt != "" {
		t.Fatalf("disabled state = %#v", disabled)
	}
	response = onlineRequest(t, handler, http.MethodPost, "/api/v1/sources/stream", streamBody)
	if response.Code != http.StatusForbidden {
		t.Fatalf("stream after disabling = %d", response.Code)
	}
}

func TestStreamLyricsQualitiesAndProviderErrorMapping(t *testing.T) {
	var seenQuality, seenCookie string
	provider := &httpTestProvider{
		searchFunc: func(query, cookie string) ([]model.Song, error) {
			seenCookie = cookie
			return []model.Song{{ID: "s1", Name: "Song", Source: "mock"}}, nil
		},
		qualitiesFunc: func(cookie string) ([]model.AudioQualityOption, error) {
			seenCookie = cookie
			return []model.AudioQualityOption{{Value: model.AudioQualityLossless, Label: "Lossless", Format: "flac", VIP: true}}, nil
		},
		streamFunc: func(song *model.Song, quality, cookie string) (string, error) {
			seenQuality = quality
			seenCookie = cookie
			song.Ext = "flac"
			return "https://provider.example/stream", nil
		},
		lyricsFunc: func(song *model.Song, cookie string) (string, error) {
			seenCookie = cookie
			return "[00:00]hello", nil
		},
	}
	handler := newOnlineTestServer(t, provider)
	enableOnline(t, handler)

	response := onlineRequest(t, handler, http.MethodPost, "/api/v1/search",
		`{"query":"song","sources":["mock"],"credentials":{"mock":"search-cookie"}}`)
	if response.Code != http.StatusOK || seenCookie != "search-cookie" {
		t.Fatalf("search status = %d, cookie = %q", response.Code, seenCookie)
	}

	response = onlineRequest(t, handler, http.MethodPost, "/api/v1/sources/qualities", `{"source":"mock","cookie":"q-cookie"}`)
	if response.Code != http.StatusOK || seenCookie != "q-cookie" {
		t.Fatalf("qualities status = %d, cookie = %q: %s", response.Code, seenCookie, response.Body)
	}
	var qualities struct {
		Options []model.AudioQualityOption `json:"options"`
	}
	if err := json.NewDecoder(response.Body).Decode(&qualities); err != nil {
		t.Fatal(err)
	}
	if len(qualities.Options) != 1 || qualities.Options[0].Value != model.AudioQualityLossless {
		t.Fatalf("qualities = %#v", qualities.Options)
	}

	streamBody := `{"source":"mock","song":{"id":"s1","name":"Song","artist":"Artist","source":"mock"},"quality":"high","cookie":"stream-cookie"}`
	response = onlineRequest(t, handler, http.MethodPost, "/api/v1/sources/stream", streamBody)
	if response.Code != http.StatusOK {
		t.Fatalf("stream status = %d: %s", response.Code, response.Body)
	}
	var stream sources.StreamResult
	if err := json.NewDecoder(response.Body).Decode(&stream); err != nil {
		t.Fatal(err)
	}
	if stream.URL != "https://provider.example/stream" || stream.Format != "flac" || stream.Quality != "high" || seenQuality != "high" || seenCookie != "stream-cookie" {
		t.Fatalf("stream = %#v, quality = %q, cookie = %q", stream, seenQuality, seenCookie)
	}

	response = onlineRequest(t, handler, http.MethodPost, "/api/v1/sources/lyrics",
		`{"source":"mock","song":{"id":"s1","name":"Song","source":"mock"},"cookie":"lyric-cookie"}`)
	if response.Code != http.StatusOK || seenCookie != "lyric-cookie" {
		t.Fatalf("lyrics status = %d, cookie = %q", response.Code, seenCookie)
	}
	var lyricsPayload struct {
		Lyrics string `json:"lyrics"`
	}
	if err := json.NewDecoder(response.Body).Decode(&lyricsPayload); err != nil || lyricsPayload.Lyrics != "[00:00]hello" {
		t.Fatalf("lyrics = %#v, err = %v", lyricsPayload, err)
	}

	response = onlineRequest(t, handler, http.MethodPost, "/api/v1/sources/stream",
		`{"source":"mock","song":{"id":"s1","source":"mock"},"quality":"bogus"}`)
	if response.Code != http.StatusUnprocessableEntity || errorCode(t, response) != "invalid_quality" {
		t.Fatalf("invalid quality status = %d", response.Code)
	}
	response = onlineRequest(t, handler, http.MethodPost, "/api/v1/sources/stream",
		`{"source":"searchonly","song":{"id":"s1","source":"searchonly"}}`)
	if response.Code != http.StatusUnprocessableEntity || errorCode(t, response) != "capability_unsupported" {
		t.Fatalf("unsupported source status = %d", response.Code)
	}
	response = onlineRequest(t, handler, http.MethodPost, "/api/v1/sources/stream",
		`{"source":"missing","song":{"id":"s1","source":"missing"}}`)
	if response.Code != http.StatusNotFound || errorCode(t, response) != "source_not_found" {
		t.Fatalf("unknown source status = %d", response.Code)
	}

	cases := []struct {
		err    error
		status int
		code   string
	}{
		{errors.New("copyright restricted track"), http.StatusUnavailableForLegalReasons, "copyright_restricted"},
		{errors.New("provider login required"), http.StatusForbidden, "login_required"},
		{errors.New("not available in your region"), http.StatusUnavailableForLegalReasons, "region_restricted"},
		{errors.New("vip required"), http.StatusForbidden, "vip_required"},
		{errors.New("dial tcp: connection refused"), http.StatusBadGateway, "provider_unavailable"},
	}
	for _, tc := range cases {
		provider.streamFunc = func(song *model.Song, quality, cookie string) (string, error) {
			return "", tc.err
		}
		response = onlineRequest(t, handler, http.MethodPost, "/api/v1/sources/stream", streamBody)
		if response.Code != tc.status || errorCode(t, response) != tc.code {
			t.Fatalf("provider error %v: status = %d, want code %q", tc.err, response.Code, tc.code)
		}
	}
	response = onlineRequest(t, handler, http.MethodGet, "/api/v1/sources", "")
	var catalog struct {
		Sources []struct {
			ID     string `json:"id"`
			Status struct {
				State     string `json:"state"`
				LastError string `json:"lastError"`
			} `json:"status"`
		} `json:"sources"`
	}
	if err := json.NewDecoder(response.Body).Decode(&catalog); err != nil {
		t.Fatal(err)
	}
	if catalog.Sources[0].Status.State != "offline" || catalog.Sources[0].Status.LastError == "" {
		t.Fatalf("offline status = %#v", catalog.Sources[0].Status)
	}
}

func TestDownloadEndpointEndToEnd(t *testing.T) {
	payload := bytes.Repeat([]byte("qilv-online-"), 1024)
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Length", strconv.Itoa(len(payload)))
		_, _ = w.Write(payload)
	}))
	defer server.Close()
	provider := &httpTestProvider{
		streamFunc: func(song *model.Song, quality, cookie string) (string, error) {
			song.Ext = "mp3"
			return server.URL + "/audio.mp3", nil
		},
	}
	handler := newOnlineTestServer(t, provider)
	enableOnline(t, handler)

	body := `{"source":"mock","song":{"id":"d1","name":"Track","artist":"Artist","album":"Album","source":"mock","ext":"mp3"},"quality":"high"}`
	response := onlineRequest(t, handler, http.MethodPost, "/api/v1/downloads", body)
	if response.Code != http.StatusAccepted {
		t.Fatalf("create download status = %d: %s", response.Code, response.Body)
	}
	var job struct {
		ID        string `json:"id"`
		Status    string `json:"status"`
		FilePath  string `json:"filePath"`
		Checksum  string `json:"checksum"`
		Bytes     int64  `json:"bytes"`
		Duplicate bool   `json:"duplicate"`
	}
	if err := json.NewDecoder(response.Body).Decode(&job); err != nil {
		t.Fatal(err)
	}
	if job.ID == "" {
		t.Fatal("download id was empty")
	}
	deadline := time.Now().Add(5 * time.Second)
	for {
		poll := onlineRequest(t, handler, http.MethodGet, "/api/v1/downloads/"+job.ID, "")
		if poll.Code != http.StatusOK {
			t.Fatalf("poll status = %d: %s", poll.Code, poll.Body)
		}
		if err := json.NewDecoder(poll.Body).Decode(&job); err != nil {
			t.Fatal(err)
		}
		if job.Status == "completed" || job.Status == "failed" {
			break
		}
		if time.Now().After(deadline) {
			t.Fatalf("download did not finish: %#v", job)
		}
		time.Sleep(20 * time.Millisecond)
	}
	sum := sha256.Sum256(payload)
	if job.Status != "completed" || job.Checksum != hex.EncodeToString(sum[:]) || job.Bytes != int64(len(payload)) {
		t.Fatalf("completed download = %#v", job)
	}
	content, err := os.ReadFile(job.FilePath)
	if err != nil || !bytes.Equal(content, payload) {
		t.Fatalf("downloaded content mismatch: %v", err)
	}

	response = onlineRequest(t, handler, http.MethodGet, "/api/v1/downloads/"+job.ID+"/file", "")
	if response.Code != http.StatusOK {
		t.Fatalf("download file status = %d: %s", response.Code, response.Body)
	}
	if !bytes.Equal(response.Body.Bytes(), payload) {
		t.Fatal("download file response mismatch")
	}
	if contentType := response.Header().Get("Content-Type"); !strings.HasPrefix(contentType, "audio/mpeg") {
		t.Fatalf("download file content type = %q", contentType)
	}
	if disposition := response.Header().Get("Content-Disposition"); !strings.Contains(disposition, "attachment") || !strings.Contains(disposition, "Artist - Track.mp3") {
		t.Fatalf("download file disposition = %q", disposition)
	}
	response = onlineRequest(t, handler, http.MethodGet, "/api/v1/downloads/missing/file", "")
	if response.Code != http.StatusNotFound || errorCode(t, response) != "download_not_found" {
		t.Fatalf("missing download file status = %d", response.Code)
	}

	response = onlineRequest(t, handler, http.MethodGet, "/api/v1/downloads", "")
	if response.Code != http.StatusOK {
		t.Fatalf("list downloads status = %d", response.Code)
	}
	var listing struct {
		Downloads []struct {
			ID string `json:"id"`
		} `json:"downloads"`
	}
	if err := json.NewDecoder(response.Body).Decode(&listing); err != nil || len(listing.Downloads) != 1 {
		t.Fatalf("download listing = %#v, err = %v", listing, err)
	}

	response = onlineRequest(t, handler, http.MethodPost, "/api/v1/downloads", body)
	if response.Code != http.StatusAccepted {
		t.Fatalf("duplicate download status = %d: %s", response.Code, response.Body)
	}
	if err := json.NewDecoder(response.Body).Decode(&job); err != nil {
		t.Fatal(err)
	}
	if !job.Duplicate || job.ID == "" {
		t.Fatalf("duplicate download = %#v", job)
	}

	response = onlineRequest(t, handler, http.MethodPost, "/api/v1/downloads/"+job.ID+"/pause", "")
	if response.Code != http.StatusConflict || errorCode(t, response) != "download_not_active" {
		t.Fatalf("pause completed status = %d", response.Code)
	}
	response = onlineRequest(t, handler, http.MethodDelete, "/api/v1/downloads/"+job.ID, "")
	if response.Code != http.StatusOK {
		t.Fatalf("delete status = %d: %s", response.Code, response.Body)
	}
	if _, err := os.Stat(job.FilePath); !os.IsNotExist(err) {
		t.Fatalf("deleted file still exists: %v", err)
	}
	response = onlineRequest(t, handler, http.MethodGet, "/api/v1/downloads/"+job.ID, "")
	if response.Code != http.StatusNotFound || errorCode(t, response) != "download_not_found" {
		t.Fatalf("deleted download status = %d", response.Code)
	}
	response = onlineRequest(t, handler, http.MethodGet, "/api/v1/downloads/"+job.ID+"/file", "")
	if response.Code != http.StatusNotFound || errorCode(t, response) != "download_not_found" {
		t.Fatalf("deleted download file status = %d", response.Code)
	}
}

func TestDownloadFileRejectsIncompleteJob(t *testing.T) {
	release := make(chan struct{})
	audioServer := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		select {
		case <-release:
		case <-r.Context().Done():
		}
	}))
	defer func() {
		close(release)
		audioServer.Close()
	}()
	provider := &httpTestProvider{
		streamFunc: func(song *model.Song, quality, cookie string) (string, error) {
			song.Ext = "mp3"
			return audioServer.URL + "/slow.mp3", nil
		},
	}
	handler := newOnlineTestServer(t, provider)
	enableOnline(t, handler)
	body := `{"source":"mock","song":{"id":"slow-1","name":"Slow","source":"mock","ext":"mp3"},"quality":"high"}`
	response := onlineRequest(t, handler, http.MethodPost, "/api/v1/downloads", body)
	if response.Code != http.StatusAccepted {
		t.Fatalf("create download status = %d: %s", response.Code, response.Body)
	}
	var job struct {
		ID string `json:"id"`
	}
	if err := json.NewDecoder(response.Body).Decode(&job); err != nil {
		t.Fatal(err)
	}
	response = onlineRequest(t, handler, http.MethodGet, "/api/v1/downloads/"+job.ID+"/file", "")
	if response.Code != http.StatusConflict || errorCode(t, response) != "download_not_completed" {
		t.Fatalf("incomplete download file status = %d body=%s", response.Code, response.Body)
	}
}

func TestProviderCooldownMapsTo429(t *testing.T) {
	calls := 0
	handler := newOnlineTestServer(t, &httpTestProvider{
		streamFunc: func(song *model.Song, quality, cookie string) (string, error) {
			calls++
			return "", errors.New("connection refused")
		},
	})
	enableOnline(t, handler)
	body := `{"source":"mock","song":{"id":"s1","name":"Song","source":"mock"},"quality":"high"}`
	for i := 0; i < 2; i++ {
		response := onlineRequest(t, handler, http.MethodPost, "/api/v1/sources/stream", body)
		if response.Code != http.StatusBadGateway {
			t.Fatalf("attempt %d status=%d body=%s", i+1, response.Code, response.Body.String())
		}
	}
	response := onlineRequest(t, handler, http.MethodPost, "/api/v1/sources/stream", body)
	if response.Code != http.StatusTooManyRequests || errorCode(t, response) != "provider_cooldown" {
		t.Fatalf("cooldown status=%d code=%s body=%s", response.Code, errorCode(t, response), response.Body.String())
	}
	if calls != 2 {
		t.Fatalf("provider calls=%d want 2", calls)
	}

	catalogResp := onlineRequest(t, handler, http.MethodGet, "/api/v1/sources", "")
	var catalog struct {
		Sources []struct {
			ID     string `json:"id"`
			Status struct {
				State         string `json:"state"`
				CooldownUntil string `json:"cooldownUntil"`
			} `json:"status"`
		} `json:"sources"`
	}
	if err := json.NewDecoder(catalogResp.Body).Decode(&catalog); err != nil {
		t.Fatal(err)
	}
	for _, source := range catalog.Sources {
		if source.ID == "mock" {
			if source.Status.State != "cooldown" || source.Status.CooldownUntil == "" {
				t.Fatalf("mock status=%#v", source.Status)
			}
			return
		}
	}
	t.Fatal("mock source not found")
}
