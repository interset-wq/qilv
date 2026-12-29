package covers

import (
	"context"
	"errors"
	"net"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

func TestLocalCoverSaveReadAndTrackKey(t *testing.T) {
	dir := t.TempDir()
	service := New(dir)
	if service.HasLocal("/music/a.flac") {
		t.Fatal("unexpected cover before saving")
	}
	png := []byte("\x89PNG\r\n\x1a\n" + strings.Repeat("x", 32))
	if err := service.SaveLocal("/music/a.flac", png); err != nil {
		t.Fatal(err)
	}
	if !service.HasLocal("/music/a.flac") || service.HasLocal("/music/b.flac") {
		t.Fatal("HasLocal did not scope covers per track path")
	}
	result, err := service.ReadLocal("/music/a.flac")
	if err != nil || result.ContentType != "image/png" || len(result.Data) != len(png) {
		t.Fatalf("ReadLocal = %+v, %v", result, err)
	}
	if err := service.SaveLocal("/music/empty.flac", nil); err == nil {
		t.Fatal("empty cover accepted")
	}
}

func TestValidateURLRejectsLocalAndNonImageTargets(t *testing.T) {
	for _, raw := range []string{
		"file:///etc/passwd",
		"http://127.0.0.1/cover.jpg",
		"http://localhost/cover.jpg",
		"http://10.0.0.1/cover.jpg",
		"http://192.168.1.4/cover.jpg",
		"http://[::1]/cover.jpg",
		"http://169.254.169.254/latest/meta-data/",
		"http://100.64.0.1/cover.jpg",
		"http://user:pass@example.com/cover.jpg",
	} {
		if _, err := normalizeURL(raw); !errors.Is(err, ErrInvalidURL) {
			t.Fatalf("normalizeURL(%q) err = %v, want ErrInvalidURL", raw, err)
		}
	}
	parsed, err := normalizeURL("//example.com/cover.jpg")
	if err != nil || parsed.String() != "https://example.com/cover.jpg" {
		t.Fatalf("protocol-relative URL = %v, %v", parsed, err)
	}
}

func TestFetchCachesImagesAndRejectsNonImages(t *testing.T) {
	dir := t.TempDir()
	service := New(dir)
	calls := 0
	png := []byte("\x89PNG\r\n\x1a\n" + strings.Repeat("p", 64))
	service.client = &http.Client{Transport: roundTripFunc(func(req *http.Request) (*http.Response, error) {
		calls++
		if req.Header.Get("Referer") != "https://music.163.com/" {
			t.Fatalf("referer = %q", req.Header.Get("Referer"))
		}
		recorder := httptest.NewRecorder()
		recorder.Header().Set("Content-Type", "image/png")
		recorder.WriteHeader(http.StatusOK)
		_, _ = recorder.Write(png)
		return recorder.Result(), nil
	})}

	first, err := service.Fetch(context.Background(), "https://example.com/cover.png", "netease")
	if err != nil || first.ContentType != "image/png" || len(first.Data) != len(png) {
		t.Fatalf("first fetch = %+v, %v", first, err)
	}
	second, err := service.Fetch(context.Background(), "https://example.com/cover.png", "netease")
	if err != nil || len(second.Data) != len(png) {
		t.Fatalf("second fetch = %+v, %v", second, err)
	}
	if calls != 1 {
		t.Fatalf("upstream calls = %d, want 1 (cache reuse)", calls)
	}

	service.client = &http.Client{Transport: roundTripFunc(func(req *http.Request) (*http.Response, error) {
		recorder := httptest.NewRecorder()
		recorder.Header().Set("Content-Type", "text/html")
		recorder.WriteHeader(http.StatusOK)
		_, _ = recorder.WriteString("<html>blocked</html>")
		return recorder.Result(), nil
	})}
	if _, err := service.Fetch(context.Background(), "https://example.com/page.html", "netease"); !errors.Is(err, ErrNotImage) {
		t.Fatalf("non-image err = %v, want ErrNotImage", err)
	}
}

func TestSafeDialerBlocksPrivateAddresses(t *testing.T) {
	listener, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	defer listener.Close()
	go func() {
		conn, err := listener.Accept()
		if err == nil {
			_ = conn.Close()
		}
	}()
	client := newSafeClient()
	client.Timeout = 2 * time.Second
	_, err = client.Get("http://" + listener.Addr().String() + "/cover.png")
	if err == nil {
		t.Fatal("safe client reached loopback address")
	}
}

type roundTripFunc func(*http.Request) (*http.Response, error)

func (f roundTripFunc) RoundTrip(req *http.Request) (*http.Response, error) {
	return f(req)
}

func TestCachePruneKeepsSmallCache(t *testing.T) {
	dir := t.TempDir()
	old := filepath.Join(dir, "old")
	newer := filepath.Join(dir, "newer")
	if err := os.WriteFile(old, make([]byte, 30), 0o600); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(newer, make([]byte, 30), 0o600); err != nil {
		t.Fatal(err)
	}
	past := time.Now().Add(-time.Hour)
	if err := os.Chtimes(old, past, past); err != nil {
		t.Fatal(err)
	}
	_ = pruneCache(dir)
	entries, _ := os.ReadDir(dir)
	if len(entries) != 2 {
		t.Fatalf("small cache should not prune, entries=%d", len(entries))
	}
}
