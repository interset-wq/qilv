package httpapi

import (
	"bytes"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"os"
	"strconv"
	"testing"
	"time"

	"github.com/guohuiyuan/music-lib/model"
)

func TestPublishDownloadMovesTrackToPublicLocation(t *testing.T) {
	payload := bytes.Repeat([]byte("qilv-publish-"), 256)
	audioServer := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Length", strconv.Itoa(len(payload)))
		_, _ = w.Write(payload)
	}))
	defer audioServer.Close()
	provider := &httpTestProvider{
		streamFunc: func(song *model.Song, quality, cookie string) (string, error) {
			song.Ext = "mp3"
			return audioServer.URL + "/audio.mp3", nil
		},
	}
	handler := newOnlineTestServer(t, provider)
	enableOnline(t, handler)

	body := `{"source":"mock","song":{"id":"pub-1","name":"Public Track","artist":"Artist","album":"Album","source":"mock","ext":"mp3"},"quality":"high"}`
	response := onlineRequest(t, handler, http.MethodPost, "/api/v1/downloads", body)
	if response.Code != http.StatusAccepted {
		t.Fatalf("create download status = %d: %s", response.Code, response.Body)
	}
	var created struct {
		ID       string `json:"id"`
		Status   string `json:"status"`
		FilePath string `json:"filePath"`
	}
	if err := json.NewDecoder(response.Body).Decode(&created); err != nil {
		t.Fatal(err)
	}
	deadline := time.Now().Add(5 * time.Second)
	for created.Status != "completed" {
		poll := onlineRequest(t, handler, http.MethodGet, "/api/v1/downloads/"+created.ID, "")
		if poll.Code != http.StatusOK {
			t.Fatalf("poll status = %d: %s", poll.Code, poll.Body)
		}
		if err := json.NewDecoder(poll.Body).Decode(&created); err != nil {
			t.Fatal(err)
		}
		if time.Now().After(deadline) {
			t.Fatalf("download did not complete: %+v", created)
		}
		time.Sleep(20 * time.Millisecond)
	}

	uri := "content://media/external/audio/media/77"
	publicPath := "/storage/emulated/0/Music/qilv/Public Track.mp3"
	publish := onlineRequest(
		t,
		handler,
		http.MethodPost,
		"/api/v1/downloads/"+created.ID+"/publish",
		`{"uri":"`+uri+`","path":"`+publicPath+`"}`,
	)
	if publish.Code != http.StatusOK {
		t.Fatalf("publish status = %d: %s", publish.Code, publish.Body)
	}
	var published struct {
		FilePath   string `json:"filePath"`
		PublicURI  string `json:"publicUri"`
		PublicPath string `json:"publicPath"`
	}
	if err := json.NewDecoder(publish.Body).Decode(&published); err != nil {
		t.Fatal(err)
	}
	if published.PublicURI != uri || published.PublicPath != publicPath {
		t.Fatalf("published download = %+v", published)
	}
	if _, err := os.Stat(created.FilePath); !os.IsNotExist(err) {
		t.Fatalf("staged file still exists: %v", err)
	}

	tracks := onlineRequest(t, handler, http.MethodGet, "/api/v1/tracks?q=Public", "")
	if tracks.Code != http.StatusOK {
		t.Fatalf("tracks status = %d: %s", tracks.Code, tracks.Body)
	}
	var library struct {
		Tracks []struct {
			Path string `json:"path"`
		} `json:"tracks"`
	}
	if err := json.NewDecoder(tracks.Body).Decode(&library); err != nil {
		t.Fatal(err)
	}
	foundPublic := false
	foundPrivate := false
	for _, track := range library.Tracks {
		if track.Path == uri {
			foundPublic = true
		}
		if track.Path == created.FilePath {
			foundPrivate = true
		}
	}
	if !foundPublic || foundPrivate {
		t.Fatalf("library tracks = %+v, want only public URI %s", library.Tracks, uri)
	}
}
