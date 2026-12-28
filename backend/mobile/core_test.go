package qilvcore

import (
	"encoding/json"
	"fmt"
	"net/http"
	"testing"
	"time"
)

func TestStartReturnsLoopbackPortAndAuthenticates(t *testing.T) {
	if err := Stop(); err != nil {
		t.Fatal(err)
	}
	dir := t.TempDir()
	port, err := Start(dir, "mobile-secret")
	if err != nil {
		t.Fatal(err)
	}
	if port <= 0 {
		t.Fatalf("port = %d, want a bound loopback port", port)
	}
	again, err := Start(dir, "other-secret")
	if err != nil {
		t.Fatal(err)
	}
	if again != port {
		t.Fatalf("second start port = %d, want %d", again, port)
	}

	baseURL := fmt.Sprintf("http://127.0.0.1:%d/api/v1/health", port)
	client := &http.Client{Timeout: 2 * time.Second}
	request, err := http.NewRequest(http.MethodGet, baseURL, nil)
	if err != nil {
		t.Fatal(err)
	}
	request.Header.Set("X-Qilv-Token", "mobile-secret")
	response, err := client.Do(request)
	if err != nil {
		t.Fatal(err)
	}
	defer response.Body.Close()
	if response.StatusCode != http.StatusOK {
		t.Fatalf("health status = %d, want 200", response.StatusCode)
	}
	var body struct {
		Status  string `json:"status"`
		Version string `json:"version"`
	}
	if err := json.NewDecoder(response.Body).Decode(&body); err != nil {
		t.Fatal(err)
	}
	if body.Status != "ok" || body.Version == "" {
		t.Fatalf("health body = %+v, want ok status and version", body)
	}

	unauthorized, err := http.Get(baseURL)
	if err != nil {
		t.Fatal(err)
	}
	unauthorized.Body.Close()
	if unauthorized.StatusCode != http.StatusUnauthorized {
		t.Fatalf("unauthenticated health status = %d, want 401", unauthorized.StatusCode)
	}

	if err := Stop(); err != nil {
		t.Fatal(err)
	}
	port2, err := Start(dir, "mobile-secret")
	if err != nil {
		t.Fatal(err)
	}
	if err := Stop(); err != nil {
		t.Fatal(err)
	}
	if port2 <= 0 {
		t.Fatalf("restart port = %d, want a bound loopback port", port2)
	}
}

func TestStartRequiresDataDirAndToken(t *testing.T) {
	if err := Stop(); err != nil {
		t.Fatal(err)
	}
	if _, err := Start("", "token"); err == nil {
		t.Fatal("Start accepted an empty data directory")
	}
	if _, err := Start(t.TempDir(), ""); err == nil {
		t.Fatal("Start accepted an empty token")
	}
}
