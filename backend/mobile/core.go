package qilvcore

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"sync"
	"time"

	"github.com/interset-wq/qilv/backend/internal/core"
)

const apiAddress = "127.0.0.1:43821"

var (
	mu      sync.Mutex
	runtime *core.Core
)

func Start(dataDir, token string) error {
	mu.Lock()
	defer mu.Unlock()
	if runtime != nil {
		return nil
	}
	if dataDir == "" {
		return errors.New("core data directory is required")
	}
	if err := os.MkdirAll(filepath.Clean(dataDir), 0o700); err != nil {
		return err
	}
	started, err := core.Start(core.Config{
		DataDir: dataDir,
		Address: apiAddress,
		Token:   token,
	})
	if err != nil {
		return err
	}
	runtime = started
	return nil
}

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
