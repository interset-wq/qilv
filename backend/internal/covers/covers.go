// Package covers stores and serves artwork: embedded/sidecar local covers and
// cached remote provider covers fetched with source-aware request headers.
package covers

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/url"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"sync"
	"time"
)

const (
	maxCoverBytes  = 8 << 20
	maxCacheBytes  = 256 << 20
	fetchTimeout   = 12 * time.Second
	maxRedirects   = 4
	cacheTrimRatio = 7 // keep ~70% after pruning
)

var (
	ErrInvalidURL = errors.New("invalid cover url")
	ErrNotImage   = errors.New("cover response is not an image")
	ErrTooLarge   = errors.New("cover image is too large")
	ErrNotFound   = errors.New("cover not found")
)

// Result is an image payload with its detected content type.
type Result struct {
	Data        []byte
	ContentType string
}

// Service manages the on-disk cover cache and local cover store.
type Service struct {
	dataDir  string
	localDir string
	cacheDir string
	client   *http.Client

	mu         sync.Mutex
	inflight   map[string]*fetchCall
	cacheMu    sync.Mutex
	cacheBytes int64
	writeCount int
}

type fetchCall struct {
	done   chan struct{}
	result Result
	err    error
}

// New creates a cover service rooted at dataDir.
func New(dataDir string) *Service {
	s := &Service{
		dataDir:  dataDir,
		localDir: filepath.Join(dataDir, "covers", "local"),
		cacheDir: filepath.Join(dataDir, "covers", "remote"),
		client:   newSafeClient(),
		inflight: map[string]*fetchCall{},
	}
	s.cacheBytes = dirBytes(s.cacheDir)
	return s
}

// LocalDir returns the directory holding local track covers.
func (s *Service) LocalDir() string { return s.localDir }

// CacheDir returns the directory holding cached remote covers.
func (s *Service) CacheDir() string { return s.cacheDir }

func trackHash(trackPath string) string {
	sum := sha256.Sum256([]byte(trackPath))
	return hex.EncodeToString(sum[:])
}

// LocalFile returns the on-disk path for a local track cover.
func (s *Service) LocalFile(trackPath string) string {
	return filepath.Join(s.localDir, trackHash(trackPath))
}

// HasLocal reports whether an embedded/sidecar cover is stored for trackPath.
func (s *Service) HasLocal(trackPath string) bool {
	if strings.TrimSpace(trackPath) == "" {
		return false
	}
	info, err := os.Stat(s.LocalFile(trackPath))
	return err == nil && !info.IsDir() && info.Size() > 0
}

// SaveLocal writes a local cover atomically. Empty or oversized payloads are
// ignored so tag parsing can always fall back to sidecar detection.
func (s *Service) SaveLocal(trackPath string, data []byte) error {
	if strings.TrimSpace(trackPath) == "" {
		return errors.New("track path is required")
	}
	if len(data) == 0 || len(data) > maxCoverBytes {
		return ErrTooLarge
	}
	if err := os.MkdirAll(s.localDir, 0o700); err != nil {
		return err
	}
	target := s.LocalFile(trackPath)
	temp := fmt.Sprintf("%s.%d.tmp", target, time.Now().UnixNano())
	if err := os.WriteFile(temp, data, 0o600); err != nil {
		return err
	}
	if err := os.Rename(temp, target); err != nil {
		_ = os.Remove(temp)
		return err
	}
	return nil
}

// ReadLocal reads a stored local cover and detects its content type.
func (s *Service) ReadLocal(trackPath string) (Result, error) {
	if strings.TrimSpace(trackPath) == "" {
		return Result{}, ErrNotFound
	}
	data, err := os.ReadFile(s.LocalFile(trackPath))
	if err != nil || len(data) == 0 {
		return Result{}, ErrNotFound
	}
	return Result{Data: data, ContentType: imageContentType(data, "")}, nil
}

// MoveLocal re-keys a stored local cover after the track file was renamed or
// moved. Missing old covers are ignored so callers can treat this as
// best-effort metadata migration.
func (s *Service) MoveLocal(oldPath, newPath string) error {
	oldPath = strings.TrimSpace(oldPath)
	newPath = strings.TrimSpace(newPath)
	if oldPath == "" || newPath == "" || oldPath == newPath {
		return nil
	}
	if !s.HasLocal(oldPath) {
		return nil
	}
	data, err := os.ReadFile(s.LocalFile(oldPath))
	if err != nil || len(data) == 0 {
		return err
	}
	if err := s.SaveLocal(newPath, data); err != nil {
		return err
	}
	_ = os.Remove(s.LocalFile(oldPath))
	return nil
}

func dirBytes(dir string) int64 {
	var total int64
	_ = filepath.WalkDir(dir, func(_ string, entry os.DirEntry, err error) error {
		if err != nil || entry.IsDir() {
			return nil
		}
		if info, err := entry.Info(); err == nil {
			total += info.Size()
		}
		return nil
	})
	return total
}

func cacheKey(rawURL, source string) string {
	sum := sha256.Sum256([]byte(strings.ToLower(strings.TrimSpace(source)) + "\n" + rawURL))
	return hex.EncodeToString(sum[:])
}

// Fetch returns a cached or freshly downloaded remote cover. Only public
// HTTP(S) URLs are allowed; redirects and dialing are re-validated to avoid
// using the local core as an SSRF proxy.
func (s *Service) Fetch(ctx context.Context, rawURL, source string) (Result, error) {
	parsed, err := normalizeURL(rawURL)
	if err != nil {
		return Result{}, err
	}
	key := cacheKey(parsed.String(), source)
	if result, ok := s.readCache(key); ok {
		return result, nil
	}

	s.mu.Lock()
	if call, ok := s.inflight[key]; ok {
		s.mu.Unlock()
		select {
		case <-ctx.Done():
			return Result{}, ctx.Err()
		case <-call.done:
			return call.result, call.err
		}
	}
	call := &fetchCall{done: make(chan struct{})}
	s.inflight[key] = call
	s.mu.Unlock()

	result, err := s.download(ctx, parsed, source)
	if err == nil {
		s.writeCache(key, result)
	}
	call.result, call.err = result, err
	s.mu.Lock()
	delete(s.inflight, key)
	s.mu.Unlock()
	close(call.done)
	return result, err
}

func (s *Service) download(ctx context.Context, parsed *url.URL, source string) (Result, error) {
	request, err := http.NewRequestWithContext(ctx, http.MethodGet, parsed.String(), nil)
	if err != nil {
		return Result{}, err
	}
	for key, value := range sourceHeaders(source) {
		request.Header.Set(key, value)
	}
	response, err := s.client.Do(request)
	if err != nil {
		if errors.Is(err, ErrInvalidURL) {
			return Result{}, ErrInvalidURL
		}
		return Result{}, err
	}
	defer response.Body.Close()
	if response.StatusCode < 200 || response.StatusCode >= 300 {
		return Result{}, fmt.Errorf("cover request returned HTTP %d", response.StatusCode)
	}
	data, err := io.ReadAll(io.LimitReader(response.Body, maxCoverBytes+1))
	if err != nil {
		return Result{}, err
	}
	if len(data) == 0 {
		return Result{}, ErrNotImage
	}
	if len(data) > maxCoverBytes {
		return Result{}, ErrTooLarge
	}
	contentType := imageContentType(data, response.Header.Get("Content-Type"))
	if contentType == "" {
		return Result{}, ErrNotImage
	}
	return Result{Data: data, ContentType: contentType}, nil
}

func (s *Service) readCache(key string) (Result, bool) {
	path := filepath.Join(s.cacheDir, key)
	data, err := os.ReadFile(path)
	if err != nil || len(data) == 0 {
		return Result{}, false
	}
	contentType := imageContentType(data, "")
	if contentType == "" {
		_ = os.Remove(path)
		return Result{}, false
	}
	_ = os.Chtimes(path, time.Now(), time.Now())
	return Result{Data: data, ContentType: contentType}, true
}

func (s *Service) writeCache(key string, result Result) {
	if err := os.MkdirAll(s.cacheDir, 0o700); err != nil {
		return
	}
	path := filepath.Join(s.cacheDir, key)
	temp := fmt.Sprintf("%s.%d.tmp", path, time.Now().UnixNano())
	if err := os.WriteFile(temp, result.Data, 0o600); err != nil {
		return
	}
	if err := os.Rename(temp, path); err != nil {
		_ = os.Remove(temp)
		return
	}
	s.cacheMu.Lock()
	s.cacheBytes += int64(len(result.Data))
	s.writeCount++
	shouldPrune := s.cacheBytes > maxCacheBytes && s.writeCount%8 == 0
	if shouldPrune {
		s.cacheBytes = pruneCache(s.cacheDir)
	}
	s.cacheMu.Unlock()
}

func pruneCache(dir string) int64 {
	type entry struct {
		path    string
		size    int64
		modTime time.Time
	}
	var entries []entry
	var total int64
	_ = filepath.WalkDir(dir, func(path string, item os.DirEntry, err error) error {
		if err != nil || item.IsDir() {
			return nil
		}
		if strings.HasSuffix(path, ".tmp") {
			return nil
		}
		info, err := item.Info()
		if err != nil {
			return nil
		}
		entries = append(entries, entry{path: path, size: info.Size(), modTime: info.ModTime()})
		total += info.Size()
		return nil
	})
	target := int64(maxCacheBytes * cacheTrimRatio / 10)
	sort.Slice(entries, func(i, j int) bool { return entries[i].modTime.Before(entries[j].modTime) })
	for _, item := range entries {
		if total <= target {
			break
		}
		if os.Remove(item.path) == nil {
			total -= item.size
		}
	}
	return total
}

func normalizeURL(raw string) (*url.URL, error) {
	raw = strings.TrimSpace(raw)
	if raw == "" {
		return nil, ErrInvalidURL
	}
	if strings.HasPrefix(raw, "//") {
		raw = "https:" + raw
	}
	parsed, err := url.Parse(raw)
	if err != nil {
		return nil, ErrInvalidURL
	}
	if err := validateURL(parsed); err != nil {
		return nil, err
	}
	parsed.Fragment = ""
	return parsed, nil
}

func validateURL(parsed *url.URL) error {
	if parsed == nil || parsed.User != nil {
		return ErrInvalidURL
	}
	scheme := strings.ToLower(parsed.Scheme)
	if scheme != "http" && scheme != "https" {
		return ErrInvalidURL
	}
	host := strings.ToLower(strings.TrimSpace(parsed.Hostname()))
	if host == "" {
		return ErrInvalidURL
	}
	if host == "localhost" || strings.HasSuffix(host, ".localhost") ||
		strings.HasSuffix(host, ".local") || strings.HasSuffix(host, ".internal") {
		return ErrInvalidURL
	}
	if ip := net.ParseIP(host); ip != nil && !isPublicIP(ip) {
		return ErrInvalidURL
	}
	return nil
}

func isPublicIP(ip net.IP) bool {
	if ip == nil {
		return false
	}
	if !ip.IsGlobalUnicast() || ip.IsLoopback() || ip.IsPrivate() ||
		ip.IsLinkLocalUnicast() || ip.IsLinkLocalMulticast() ||
		ip.IsInterfaceLocalMulticast() || ip.IsMulticast() || ip.IsUnspecified() {
		return false
	}
	if v4 := ip.To4(); v4 != nil {
		// Carrier-grade NAT (100.64.0.0/10), benchmark and documentation nets.
		if v4[0] == 100 && v4[1] >= 64 && v4[1] <= 127 {
			return false
		}
		if v4[0] == 198 && (v4[1] == 18 || v4[1] == 19) {
			return false
		}
		if v4[0] == 192 && v4[1] == 0 && v4[2] == 0 {
			return false
		}
		if v4[0] >= 240 {
			return false
		}
	}
	return true
}

func newSafeClient() *http.Client {
	dialer := &net.Dialer{Timeout: 6 * time.Second, KeepAlive: 30 * time.Second}
	transport := &http.Transport{
		// Ignore environment proxies so every target address is validated by
		// the safe dialer below.
		Proxy:                 nil,
		ForceAttemptHTTP2:     true,
		MaxIdleConns:          16,
		IdleConnTimeout:       30 * time.Second,
		TLSHandshakeTimeout:   8 * time.Second,
		ResponseHeaderTimeout: 10 * time.Second,
		DialContext: func(ctx context.Context, network, addr string) (net.Conn, error) {
			host, port, err := net.SplitHostPort(addr)
			if err != nil {
				return nil, ErrInvalidURL
			}
			if ip := net.ParseIP(host); ip != nil {
				if !isPublicIP(ip) {
					return nil, ErrInvalidURL
				}
				return dialer.DialContext(ctx, network, net.JoinHostPort(ip.String(), port))
			}
			addresses, err := net.DefaultResolver.LookupIPAddr(ctx, host)
			if err != nil {
				return nil, err
			}
			for _, address := range addresses {
				if !isPublicIP(address.IP) {
					continue
				}
				conn, dialErr := dialer.DialContext(ctx, network, net.JoinHostPort(address.IP.String(), port))
				if dialErr == nil {
					return conn, nil
				}
				err = dialErr
			}
			if err == nil {
				err = ErrInvalidURL
			}
			return nil, err
		},
	}
	return &http.Client{
		Timeout:   fetchTimeout,
		Transport: transport,
		CheckRedirect: func(req *http.Request, via []*http.Request) error {
			if len(via) >= maxRedirects {
				return errors.New("too many cover redirects")
			}
			return validateURL(req.URL)
		},
	}
}

func sourceHeaders(source string) map[string]string {
	headers := map[string]string{
		"User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 " +
			"(KHTML, like Gecko) Chrome/124.0 Safari/537.36",
		"Accept": "image/avif,image/webp,image/apng,image/*,*/*;q=0.8",
	}
	referers := map[string]string{
		"netease":  "https://music.163.com/",
		"qq":       "https://y.qq.com/",
		"kugou":    "https://www.kugou.com/",
		"kuwo":     "https://www.kuwo.cn/",
		"migu":     "https://music.migu.cn/",
		"qianqian": "https://music.91q.com/",
		"fivesing": "https://www.5sing.kugou.com/",
		"bilibili": "https://www.bilibili.com/",
		"jamendo":  "https://www.jamendo.com/",
		"apple":    "https://music.apple.com/",
		"spotify":  "https://open.spotify.com/",
	}
	if referer, ok := referers[strings.ToLower(strings.TrimSpace(source))]; ok {
		headers["Referer"] = referer
	}
	return headers
}

func imageContentType(data []byte, header string) string {
	if len(data) >= 12 && string(data[:4]) == "RIFF" && string(data[8:12]) == "WEBP" {
		return "image/webp"
	}
	sniffed := http.DetectContentType(data)
	if strings.HasPrefix(sniffed, "image/") {
		if strings.Contains(sniffed, "svg") {
			return ""
		}
		return sniffed
	}
	ct := strings.ToLower(strings.TrimSpace(strings.Split(header, ";")[0]))
	if strings.HasPrefix(ct, "image/") && !strings.Contains(ct, "svg") {
		if strings.HasPrefix(strings.TrimSpace(string(data[:minInt(len(data), 32)])), "<") {
			return ""
		}
		return ct
	}
	return ""
}

func minInt(a, b int) int {
	if a < b {
		return a
	}
	return b
}
