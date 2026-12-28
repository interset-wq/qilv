package core

import (
	"context"
	"encoding/json"
	"net/http"
	"strings"
	"testing"
	"time"
)

func TestStartServesHealthAndStops(t *testing.T) {
	runtime, err := Start(Config{
		DataDir: t.TempDir(),
		Address: "127.0.0.1:0",
		Token:   "test-token",
	})
	if err != nil {
		t.Fatal(err)
	}

	client := &http.Client{Timeout: time.Second}
	request, err := http.NewRequest(http.MethodGet, "http://"+runtime.Address()+"/api/v1/health", nil)
	if err != nil {
		t.Fatal(err)
	}
	request.Header.Set("X-Qilv-Token", "test-token")
	response, err := client.Do(request)
	if err != nil {
		t.Fatal(err)
	}
	defer response.Body.Close()
	if response.StatusCode != http.StatusOK {
		t.Fatalf("health status = %d, want %d", response.StatusCode, http.StatusOK)
	}
	var body struct {
		Status string `json:"status"`
	}
	if err := json.NewDecoder(response.Body).Decode(&body); err != nil {
		t.Fatal(err)
	}
	if body.Status != "ok" {
		t.Fatalf("health status = %q, want ok", body.Status)
	}

	ctx, cancel := context.WithTimeout(context.Background(), time.Second)
	defer cancel()
	if err := runtime.Close(ctx); err != nil {
		t.Fatal(err)
	}
	if err := runtime.Close(ctx); err != nil {
		t.Fatalf("second close: %v", err)
	}
}

func TestStartRequiresDataDirectory(t *testing.T) {
	_, err := Start(Config{})
	if err == nil || !strings.Contains(err.Error(), "data directory") {
		t.Fatalf("Start error = %v, want required data directory", err)
	}
}
