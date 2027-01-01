package httpapi

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"net/url"
	"os"
	"path/filepath"
	"testing"
)

func TestTrackLyricsReadsEmbeddedID3Lyrics(t *testing.T) {
	dir := t.TempDir()
	audioPath := filepath.Join(dir, "embedded.mp3")
	payload := append([]byte{0x00}, []byte("eng")...)
	payload = append(payload, 0x00)
	payload = append(payload, []byte("Embedded lyric line")...)
	frame := append([]byte("USLT"), []byte{0, 0, 0, byte(len(payload))}...)
	frame = append(frame, 0, 0)
	frame = append(frame, payload...)
	tagBytes := append([]byte{'I', 'D', '3', 3, 0, 0, 0, 0, 0, byte(len(frame))}, frame...)
	if err := os.WriteFile(audioPath, tagBytes, 0o600); err != nil {
		t.Fatal(err)
	}

	request := httptest.NewRequest(
		http.MethodGet,
		"/api/v1/tracks/lyrics?path="+url.QueryEscape(audioPath),
		nil,
	)
	recorder := httptest.NewRecorder()
	(&Server{}).trackLyrics(recorder, request)
	if recorder.Code != http.StatusOK {
		t.Fatalf("status = %d", recorder.Code)
	}
	var response struct {
		Lyrics string `json:"lyrics"`
		Found  bool   `json:"found"`
		Source string `json:"source"`
	}
	if err := json.NewDecoder(recorder.Body).Decode(&response); err != nil {
		t.Fatal(err)
	}
	if !response.Found || response.Lyrics != "Embedded lyric line" || response.Source != "embedded" {
		t.Fatalf("response = %+v", response)
	}
}
