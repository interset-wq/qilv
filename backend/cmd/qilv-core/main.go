package main

import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"encoding/json"
	"flag"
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
	log.SetOutput(os.Stderr)
	var (
		addrFlag        = flag.String("addr", "", "listen address (defaults to QILV_PORT or 127.0.0.1:43821)")
		dataDirFlag     = flag.String("data-dir", "", "data directory (defaults to the user config directory)")
		downloadDirFlag = flag.String("download-dir", "", "download directory (defaults to Music/qilv)")
		tokenFlag       = flag.String("token", "", "API token")
		tokenFile       = flag.String("token-file", "", "read the API token from this file")
		asJSON          = flag.Bool("json", false, "print one JSON line with the bound port")
		parentPID       = flag.Int("parent-pid", 0, "exit when this desktop app process is gone")
	)
	flag.Parse()

	dataDir, err := resolveDataDir(*dataDirFlag)
	if err != nil {
		log.Fatal(err)
	}
	downloadDir, err := resolveDownloadDir(*downloadDirFlag)
	if err != nil {
		log.Fatal(err)
	}
	address, err := resolveAddress(*addrFlag)
	if err != nil {
		log.Fatal(err)
	}
	token, err := resolveToken(*tokenFlag, *tokenFile, *asJSON)
	if err != nil {
		log.Fatal(err)
	}
	runtime, err := core.Start(core.Config{
		DataDir:     dataDir,
		DownloadDir: downloadDir,
		Address:     address,
		Token:       token,
	})
	if err != nil {
		log.Fatal(err)
	}
	port := runtime.Port()
	if *asJSON {
		payload, _ := json.Marshal(map[string]any{
			"port":    port,
			"baseUrl": "http://" + runtime.Address(),
			"dataDir": dataDir,
		})
		fmt.Println(string(payload))
	} else {
		fmt.Fprintf(os.Stdout, "栖律核心已启动：http://%s（开发令牌通过 QILV_API_TOKEN 配置）\n", runtime.Address())
	}

	signals := make(chan os.Signal, 2)
	signal.Notify(signals, os.Interrupt, syscall.SIGTERM)
	if *parentPID > 0 {
		go watchParent(*parentPID, signals)
	}
	select {
	case <-signals:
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

func resolveAddress(flagValue string) (string, error) {
	value := strings.TrimSpace(flagValue)
	if value != "" {
		if !strings.Contains(value, ":") {
			return "", fmt.Errorf("invalid listen address: %s", value)
		}
		return value, nil
	}
	port := strings.TrimSpace(os.Getenv("QILV_PORT"))
	if port == "" {
		port = "43821"
	}
	if _, err := strconv.Atoi(port); err != nil {
		return "", fmt.Errorf("invalid QILV_PORT: %s", port)
	}
	return "127.0.0.1:" + port, nil
}

func resolveToken(flagToken, tokenFile string, asJSON bool) (string, error) {
	if strings.TrimSpace(tokenFile) != "" {
		raw, err := os.ReadFile(tokenFile)
		if err != nil {
			return "", fmt.Errorf("read token file: %w", err)
		}
		token := strings.TrimSpace(string(raw))
		if token == "" {
			return "", fmt.Errorf("token file %s is empty", tokenFile)
		}
		return token, nil
	}
	if token := strings.TrimSpace(flagToken); token != "" {
		return token, nil
	}
	if token := strings.TrimSpace(os.Getenv("QILV_API_TOKEN")); token != "" {
		return token, nil
	}
	if asJSON {
		return randomToken()
	}
	return "qilv-local-dev", nil
}

func randomToken() (string, error) {
	buf := make([]byte, 24)
	if _, err := rand.Read(buf); err != nil {
		return "", err
	}
	return hex.EncodeToString(buf), nil
}

func resolveDownloadDir(flagValue string) (string, error) {
	if override := strings.TrimSpace(flagValue); override != "" {
		return filepath.Abs(override)
	}
	if override := strings.TrimSpace(os.Getenv("QILV_DOWNLOAD_DIR")); override != "" {
		return filepath.Abs(override)
	}
	musicDir := strings.TrimSpace(os.Getenv("XDG_MUSIC_DIR"))
	if musicDir == "" {
		home, err := os.UserHomeDir()
		if err != nil {
			return "", fmt.Errorf("resolve user home directory: %w", err)
		}
		musicDir = filepath.Join(home, "Music")
	}
	return filepath.Join(musicDir, "qilv"), nil
}

func resolveDataDir(flagValue string) (string, error) {
	if override := strings.TrimSpace(flagValue); override != "" {
		absolute, err := filepath.Abs(override)
		return absolute, err
	}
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
