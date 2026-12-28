package qilvcore

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"sync"
	"time"

	"github.com/interset-wq/qilv/backend/internal/core"
	"github.com/interset-wq/qilv/backend/internal/version"
)

// The mobile core binds to an ephemeral loopback port so it cannot collide
// with another local service. Flutter receives the active port from Start.
const apiAddress = "127.0.0.1:0"

var (
	mu      sync.Mutex
	runtime *core.Core
)

// Start boots the embedded core and returns the loopback port it is listening
// on. Repeated calls while the core is running return the existing port.
func Start(dataDir, token string) (int, error) {
	mu.Lock()
	defer mu.Unlock()
	if runtime != nil {
		return runtime.Port(), nil
	}
	if dataDir == "" {
		return 0, errors.New("core data directory is required")
	}
	if token == "" {
		return 0, errors.New("core API token is required")
	}
	if err := os.MkdirAll(filepath.Clean(dataDir), 0o700); err != nil {
		return 0, err
	}
	started, err := core.Start(core.Config{
		DataDir: dataDir,
		Address: apiAddress,
		Token:   token,
	})
	if err != nil {
		return 0, err
	}
	if started.Port() == 0 {
		ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
		_ = started.Close(ctx)
		cancel()
		return 0, errors.New("core did not bind a loopback port")
	}
	runtime = started
	return started.Port(), nil
}

// Stop shuts down the embedded core. It is safe to call when already stopped.
func Stop() error {
	mu.Lock()
	started := runtime
	runtime = nil
	mu.Unlock()
	if started == nil {
		return nil
	}
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	return started.Close(ctx)
}

// Version returns the core version reported by the local health endpoint.
func Version() string {
	return version.Version
}
