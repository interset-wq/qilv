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
		Status  string `json:"status"`
		Version string `json:"version"`
	}
	if err := json.NewDecoder(response.Body).Decode(&body); err != nil {
		t.Fatal(err)
	}
	if body.Status != "ok" || body.Version == "" {
		t.Fatalf("health body = %+v, want ok status and version", body)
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

func TestStartupAndHealthWithinBudget(t *testing.T) {
	started := time.Now()
	runtime, err := Start(Config{
		DataDir: t.TempDir(),
		Address: "127.0.0.1:0",
		Token:   "budget-token",
	})
	if err != nil {
		t.Fatal(err)
	}
	defer func() {
		ctx, cancel := context.WithTimeout(context.Background(), time.Second)
		defer cancel()
		_ = runtime.Close(ctx)
	}()
	client := &http.Client{Timeout: time.Second}
	request, err := http.NewRequest(http.MethodGet, "http://"+runtime.Address()+"/api/v1/health", nil)
	if err != nil {
		t.Fatal(err)
	}
	request.Header.Set("X-Qilv-Token", "budget-token")
	response, err := client.Do(request)
	if err != nil {
		t.Fatal(err)
	}
	_ = response.Body.Close()
	elapsed := time.Since(started)
	t.Logf("core startup + health round trip: %s", elapsed)
	if response.StatusCode != http.StatusOK {
		t.Fatalf("health status = %d", response.StatusCode)
	}
	if elapsed > 2*time.Second {
		t.Fatalf("startup budget exceeded: %s > 2s", elapsed)
	}
}

func TestStartRequiresDataDirectory(t *testing.T) {
	_, err := Start(Config{})
	if err == nil || !strings.Contains(err.Error(), "data directory") {
		t.Fatalf("Start error = %v, want required data directory", err)
	}
}
