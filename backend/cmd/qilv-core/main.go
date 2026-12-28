package main

import (
	"context"
	"errors"
	"fmt"
	"log"
	"net"
	"net/http"
	"os"
	"os/signal"
	"path/filepath"
	"strconv"
	"strings"
	"syscall"
	"time"

	"github.com/interset-wq/qilv/backend/internal/httpapi"
	"github.com/interset-wq/qilv/backend/internal/storage"
)

func main() {
	dataDir, err := resolveDataDir()
	if err != nil {
		log.Fatal(err)
	}
	store, err := storage.Open(filepath.Join(dataDir, "qilv.db"))
	if err != nil {
		log.Fatal(err)
	}
	defer store.Close()

	port := strings.TrimSpace(os.Getenv("QILV_PORT"))
	if port == "" {
		port = "43821"
	}
	if _, err := strconv.Atoi(port); err != nil {
		log.Fatalf("invalid QILV_PORT: %s", port)
	}
	listener, err := net.Listen("tcp", net.JoinHostPort("127.0.0.1", port))
	if err != nil {
		log.Fatalf("listen on local API: %v", err)
	}
	token := os.Getenv("QILV_API_TOKEN")
	if token == "" {
		token = "qilv-local-dev"
	}
	server := &http.Server{
		Handler:           httpapi.NewServer(store, token).Handler(),
		ReadHeaderTimeout: 5 * time.Second,
		IdleTimeout:       60 * time.Second,
	}
	fmt.Fprintf(os.Stdout, "栖律核心已启动：http://%s（开发令牌通过 QILV_API_TOKEN 配置）\n", listener.Addr())

	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()
	go func() {
		<-ctx.Done()
		shutdown, cancel := context.WithTimeout(context.Background(), 5*time.Second)
		defer cancel()
		_ = server.Shutdown(shutdown)
	}()
	if err := server.Serve(listener); err != nil && !errors.Is(err, http.ErrServerClosed) {
		log.Fatal(err)
	}
}

func resolveDataDir() (string, error) {
	if override := strings.TrimSpace(os.Getenv("QILV_DATA_DIR")); override != "" {
		absolute, err := filepath.Abs(override)
		return absolute, err
	}
	base, err := os.UserConfigDir()
	if err != nil {
		return "", fmt.Errorf("resolve user config directory: %w", err)
	}
	return filepath.Join(base, "QILV"), nil
}
