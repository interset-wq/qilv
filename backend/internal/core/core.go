package core

import (
	"context"
	"errors"
	"fmt"
	"net"
	"net/http"
	"path/filepath"
	"sync"
	"time"

	"github.com/interset-wq/qilv/backend/internal/httpapi"
	"github.com/interset-wq/qilv/backend/internal/storage"
)

type Config struct {
	DataDir     string
	DownloadDir string
	Address     string
	Token       string
}

type Core struct {
	store     *storage.Store
	server    *http.Server
	listener  net.Listener
	serveDone chan struct{}

	closeOnce sync.Once
	closeErr  error
	serveMu   sync.RWMutex
	serveErr  error
}

func Start(config Config) (*Core, error) {
	if config.DataDir == "" {
		return nil, errors.New("core data directory is required")
	}
	if config.Address == "" {
		config.Address = "127.0.0.1:43821"
	}
	store, err := storage.Open(filepath.Join(config.DataDir, "qilv.db"))
	if err != nil {
		return nil, err
	}
	listener, err := net.Listen("tcp", config.Address)
	if err != nil {
		_ = store.Close()
		return nil, fmt.Errorf("listen on local API: %w", err)
	}
	server := &http.Server{
		Handler:           httpapi.NewServerWithDownloadDir(store, config.Token, config.DownloadDir).Handler(),
		ReadHeaderTimeout: 5 * time.Second,
		IdleTimeout:       60 * time.Second,
	}
	core := &Core{
		store: store, server: server, listener: listener,
		serveDone: make(chan struct{}),
	}
	go func() {
		err := server.Serve(listener)
		if errors.Is(err, http.ErrServerClosed) {
			err = nil
		}
		core.serveMu.Lock()
		core.serveErr = err
		core.serveMu.Unlock()
		close(core.serveDone)
	}()
	return core, nil
}

func (c *Core) Address() string {
	return c.listener.Addr().String()
}

// Port returns the bound loopback port, which may be assigned by the OS when
// the core is started with 127.0.0.1:0.
func (c *Core) Port() int {
	if address, ok := c.listener.Addr().(*net.TCPAddr); ok {
		return address.Port
	}
	return 0
}

func (c *Core) Done() <-chan struct{} {
	return c.serveDone
}

func (c *Core) Err() error {
	c.serveMu.RLock()
	defer c.serveMu.RUnlock()
	return c.serveErr
}

func (c *Core) Close(ctx context.Context) error {
	c.closeOnce.Do(func() {
		shutdownErr := c.server.Shutdown(ctx)
		if shutdownErr != nil {
			shutdownErr = errors.Join(shutdownErr, c.server.Close())
		}
		<-c.serveDone
		storeErr := c.store.Close()
		c.closeErr = errors.Join(shutdownErr, c.Err(), storeErr)
	})
	return c.closeErr
}
