package main

import (
	"context"
	"fmt"
	"log"
	"os"
	"os/signal"
	"path/filepath"
	"strconv"
	"strings"
	"syscall"
	"time"

	"github.com/interset-wq/qilv/backend/internal/core"
)

func main() {
	dataDir, err := resolveDataDir()
	if err != nil {
		log.Fatal(err)
	}
	port := strings.TrimSpace(os.Getenv("QILV_PORT"))
	if port == "" {
		port = "43821"
	}
	if _, err := strconv.Atoi(port); err != nil {
		log.Fatalf("invalid QILV_PORT: %s", port)
	}
	token := os.Getenv("QILV_API_TOKEN")
	if token == "" {
		token = "qilv-local-dev"
	}
	runtime, err := core.Start(core.Config{
		DataDir: dataDir,
		Address: netAddress(port),
		Token:   token,
	})
	if err != nil {
		log.Fatal(err)
	}
	fmt.Fprintf(os.Stdout, "栖律核心已启动：http://%s（开发令牌通过 QILV_API_TOKEN 配置）\n", runtime.Address())

	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()
	select {
	case <-ctx.Done():
	case <-runtime.Done():
	}
	if err := runtime.Err(); err != nil {
		log.Printf("栖律核心服务异常退出：%v", err)
	}
	shutdown, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	if err := runtime.Close(shutdown); err != nil {
		log.Printf("关闭栖律核心：%v", err)
	}
}

func netAddress(port string) string {
	return "127.0.0.1:" + port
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
