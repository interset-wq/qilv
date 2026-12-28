package sources

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"strings"
	"sync"
	"time"

	"github.com/guohuiyuan/music-lib/model"
)

const (
	defaultSourceConcurrency = 2
	defaultQualityCacheTTL   = 5 * time.Minute
	defaultCooldown          = 20 * time.Second
	maxCooldown              = 2 * time.Minute
	cooldownFailureThreshold = 2
)

var ErrSourceCooldown = errors.New("source is cooling down after recent failures")

type qualityCacheEntry struct {
	options   []model.AudioQualityOption
	expiresAt time.Time
}

type sourceRuntime struct {
	sem           chan struct{}
	mu            sync.Mutex
	failures      int
	cooldownUntil time.Time
	lastCooldown  time.Duration
	qualityCache  map[string]qualityCacheEntry
}

func newSourceRuntime() *sourceRuntime {
	return &sourceRuntime{
		sem:          make(chan struct{}, defaultSourceConcurrency),
		qualityCache: map[string]qualityCacheEntry{},
	}
}

func (s *Service) runtimeFor(sourceID string) *sourceRuntime {
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.runtimes == nil {
		s.runtimes = map[string]*sourceRuntime{}
	}
	rt := s.runtimes[sourceID]
	if rt == nil {
		rt = newSourceRuntime()
		s.runtimes[sourceID] = rt
	}
	return rt
}

func cookieFingerprint(cookie string) string {
	cookie = strings.TrimSpace(cookie)
	if cookie == "" {
		return "anon"
	}
	sum := sha256.Sum256([]byte(cookie))
	return hex.EncodeToString(sum[:8])
}

func (s *Service) beginSourceCall(ctx context.Context, sourceID string) (*sourceRuntime, error) {
	rt := s.runtimeFor(sourceID)
	rt.mu.Lock()
	until := rt.cooldownUntil
	rt.mu.Unlock()
	if !until.IsZero() && time.Now().Before(until) {
		return nil, ErrSourceCooldown
	}
	select {
	case rt.sem <- struct{}{}:
		return rt, nil
	case <-ctx.Done():
		return nil, ctx.Err()
	}
}

func (rt *sourceRuntime) end() {
	<-rt.sem
}

func (s *Service) noteSourceOutcome(sourceID string, err error) {
	rt := s.runtimeFor(sourceID)
	rt.mu.Lock()
	defer rt.mu.Unlock()
	if err == nil || errors.Is(err, ErrUnsupported) || errors.Is(err, ErrInvalidQuality) || errors.Is(err, ErrLoginRequired) {
		rt.failures = 0
		rt.cooldownUntil = time.Time{}
		rt.lastCooldown = 0
		return
	}
	if !isCooldownError(err) {
		return
	}
	rt.failures++
	if rt.failures < cooldownFailureThreshold {
		return
	}
	cooldown := defaultCooldown
	if rt.lastCooldown > 0 {
		cooldown = rt.lastCooldown * 2
	}
	if cooldown > maxCooldown {
		cooldown = maxCooldown
	}
	rt.lastCooldown = cooldown
	rt.cooldownUntil = time.Now().Add(cooldown)
}

func (s *Service) cooldownUntil(sourceID string) string {
	rt := s.runtimeFor(sourceID)
	rt.mu.Lock()
	defer rt.mu.Unlock()
	if rt.cooldownUntil.IsZero() || time.Now().After(rt.cooldownUntil) {
		return ""
	}
	return rt.cooldownUntil.UTC().Format(time.RFC3339)
}

func isCooldownError(err error) bool {
	if err == nil {
		return false
	}
	if errors.Is(err, context.DeadlineExceeded) || errors.Is(err, context.Canceled) {
		return true
	}
	lower := strings.ToLower(err.Error())
	for _, marker := range []string{
		"timeout", "connection", "no such host", "network", "temporarily",
		"unavailable", "eof", "429", "too many requests", "rate limit",
		"service unavailable", "bad gateway", "gateway timeout",
	} {
		if strings.Contains(lower, marker) {
			return true
		}
	}
	return false
}

func (s *Service) cachedQualities(sourceID, cookie string) ([]model.AudioQualityOption, bool) {
	rt := s.runtimeFor(sourceID)
	key := cookieFingerprint(cookie)
	rt.mu.Lock()
	defer rt.mu.Unlock()
	entry, ok := rt.qualityCache[key]
	if !ok || time.Now().After(entry.expiresAt) {
		if ok {
			delete(rt.qualityCache, key)
		}
		return nil, false
	}
	out := make([]model.AudioQualityOption, len(entry.options))
	copy(out, entry.options)
	return out, true
}

func (s *Service) storeQualities(sourceID, cookie string, options []model.AudioQualityOption) {
	rt := s.runtimeFor(sourceID)
	key := cookieFingerprint(cookie)
	copied := make([]model.AudioQualityOption, len(options))
	copy(copied, options)
	rt.mu.Lock()
	rt.qualityCache[key] = qualityCacheEntry{options: copied, expiresAt: time.Now().Add(defaultQualityCacheTTL)}
	rt.mu.Unlock()
}

func (s *Service) invalidateQualityCache(sourceID string) {
	rt := s.runtimeFor(sourceID)
	rt.mu.Lock()
	rt.qualityCache = map[string]qualityCacheEntry{}
	rt.mu.Unlock()
}
