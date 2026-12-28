package httpapi

import (
	"net/http"
	"testing"
)

func TestSourceDetectLink(t *testing.T) {
	handler := newOnlineTestServer(t, &httpTestProvider{})
	resp := onlineRequest(t, handler, http.MethodPost, "/api/v1/sources/detect-link", `{"link":"https://music.163.com/#/song?id=1"}`)
	if resp.Code != http.StatusOK {
		t.Fatalf("status=%d body=%s", resp.Code, resp.Body.String())
	}
}

func TestSourceParseLinkRequiresOnline(t *testing.T) {
	handler := newOnlineTestServer(t, &httpTestProvider{})
	resp := onlineRequest(t, handler, http.MethodPost, "/api/v1/sources/parse-link", `{"source":"mock","link":"https://music.163.com/#/song?id=1"}`)
	if resp.Code != http.StatusForbidden {
		t.Fatalf("status=%d body=%s", resp.Code, resp.Body.String())
	}
}

func TestSourceHotSongsRequiresOnline(t *testing.T) {
	handler := newOnlineTestServer(t, &httpTestProvider{})
	resp := onlineRequest(t, handler, http.MethodPost, "/api/v1/sources/hot-songs", `{"source":"mock"}`)
	if resp.Code != http.StatusForbidden {
		t.Fatalf("status=%d body=%s", resp.Code, resp.Body.String())
	}
}
