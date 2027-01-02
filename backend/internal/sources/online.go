package sources

import (
	"context"
	"errors"
	"strings"

	"github.com/guohuiyuan/music-lib/bilibili"
	"github.com/guohuiyuan/music-lib/model"
)

var (
	ErrOnlineDisabled   = errors.New("online playback and downloads are disabled")
	ErrTermsNotAccepted = errors.New("online usage notice must be accepted")
	ErrUnsupported      = errors.New("capability is not supported for this source")
	ErrLoginRequired    = errors.New("provider login cookie is required")
	ErrInvalidQuality   = errors.New("unsupported audio quality")
	ErrEmptyStream      = errors.New("provider returned an empty stream URL")
	ErrPreviewOnly      = errors.New("provider only allows authorized preview playback")
)

// StreamResult is a resolved, provider-authorized stream URL.
type StreamResult struct {
	Source  string            `json:"source"`
	SongID  string            `json:"songId"`
	Quality string            `json:"quality"`
	Format  string            `json:"format"`
	URL     string            `json:"url"`
	Headers map[string]string `json:"headers,omitempty"`
}

// Qualities asks the provider which tiers the configured account can
// actually use. Options are reported exactly as the provider returns them.
func (s *Service) Qualities(ctx context.Context, sourceID, cookie string) ([]model.AudioQualityOption, error) {
	source, ok := s.findSource(sourceID)
	if !ok {
		return nil, osErrSourceNotFound(sourceID)
	}
	capability := s.capabilityFor(source)
	if source.Provider == nil || (!capability.Stream && !capability.Download) {
		return nil, ErrUnsupported
	}
	if cached, ok := s.cachedQualities(source.ID, cookie); ok {
		return cached, nil
	}
	rt, err := s.beginSourceCall(ctx, source.ID)
	if err != nil {
		return nil, err
	}
	options, err := runWithContext(ctx, func() ([]model.AudioQualityOption, error) {
		return source.Provider.Qualities(cookie)
	})
	rt.end()
	s.noteSourceOutcome(source.ID, err)
	s.recordStatus(source.ID, err)
	if err != nil {
		return nil, err
	}
	if options == nil {
		options = []model.AudioQualityOption{}
	}
	s.storeQualities(source.ID, cookie, options)
	return options, nil
}

// Stream resolves an audio URL for the requested quality. Explicit quality
// selectors are passed unchanged to the provider so it never silently
// downgrades a premium tier.
func (s *Service) Stream(ctx context.Context, sourceID string, song model.Song, quality, cookie string) (StreamResult, error) {
	source, ok := s.findSource(sourceID)
	if !ok {
		return StreamResult{}, osErrSourceNotFound(sourceID)
	}
	capability := s.capabilityFor(source)
	if source.Provider == nil || !capability.Stream {
		return StreamResult{}, ErrUnsupported
	}
	if song.Source == "" {
		song.Source = source.ID
	}
	if !strings.EqualFold(song.Source, source.ID) {
		return StreamResult{}, errors.New("song source does not match selected source")
	}
	if strings.TrimSpace(song.ID) == "" {
		return StreamResult{}, errors.New("song id is required")
	}
	if strings.TrimSpace(quality) == "" {
		quality = "auto"
	}
	if capability.PreviewOnly && quality != "auto" && quality != "preview" {
		return StreamResult{}, ErrPreviewOnly
	}
	normalized, ok := model.NormalizeAudioQuality(quality)
	if !ok {
		if capability.PreviewOnly && quality == "preview" {
			// allow preview literal for preview-only sources
		} else {
			return StreamResult{}, ErrInvalidQuality
		}
	}
	if ok {
		quality = string(normalized)
	}
	if capability.PreviewOnly {
		quality = "preview"
	}
	rt, err := s.beginSourceCall(ctx, source.ID)
	if err != nil {
		return StreamResult{}, err
	}
	url, err := runWithContext(ctx, func() (string, error) {
		return source.Provider.ResolveStream(&song, quality, cookie)
	})
	rt.end()
	s.noteSourceOutcome(source.ID, err)
	s.recordStatus(source.ID, err)
	if err != nil {
		return StreamResult{}, err
	}
	url = strings.TrimSpace(url)
	if url == "" {
		s.recordStatus(source.ID, ErrEmptyStream)
		return StreamResult{}, ErrEmptyStream
	}
	return StreamResult{
		Source:  source.ID,
		SongID:  song.ID,
		Quality: quality,
		Format:  strings.ToLower(strings.TrimPrefix(strings.TrimSpace(song.Ext), ".")),
		URL:     url,
		Headers: streamRequestHeaders(source.ID),
	}, nil
}

func streamRequestHeaders(sourceID string) map[string]string {
	switch strings.ToLower(strings.TrimSpace(sourceID)) {
	case "bilibili":
		// Bilibili's audio CDN rejects anonymous requests without a matching
		// Referer/User-Agent, even though the playurl API returned a URL.
		return map[string]string{
			"Referer":    bilibili.Referer,
			"User-Agent": bilibili.UserAgent,
		}
	default:
		return nil
	}
}

// Lyrics fetches provider lyrics for a track.
func (s *Service) Lyrics(ctx context.Context, sourceID string, song model.Song, cookie string) (string, error) {
	source, ok := s.findSource(sourceID)
	if !ok {
		return "", osErrSourceNotFound(sourceID)
	}
	capability := s.capabilityFor(source)
	if source.Provider == nil || !capability.Lyrics {
		return "", ErrUnsupported
	}
	if song.Source == "" {
		song.Source = source.ID
	}
	if !strings.EqualFold(song.Source, source.ID) {
		return "", errors.New("song source does not match selected source")
	}
	if strings.TrimSpace(song.ID) == "" {
		return "", errors.New("song id is required")
	}
	rt, err := s.beginSourceCall(ctx, source.ID)
	if err != nil {
		return "", err
	}
	lyrics, err := runWithContext(ctx, func() (string, error) {
		return source.Provider.Lyrics(&song, cookie)
	})
	rt.end()
	s.noteSourceOutcome(source.ID, err)
	s.recordStatus(source.ID, err)
	return lyrics, err
}

func osErrSourceNotFound(id string) error {
	return &SourceError{Code: "source_not_found", Message: "Unknown source: " + id}
}

// SourceError carries a stable API error code and user-facing message.
type SourceError struct {
	Code    string
	Message string
}

func (e *SourceError) Error() string { return e.Message }

// ClassifyError maps provider failures to stable codes and actionable text.
func ClassifyError(err error) (code, message string) {
	if err == nil {
		return "", ""
	}
	var sourceError *SourceError
	if errors.As(err, &sourceError) {
		return sourceError.Code, sourceError.Message
	}
	switch {
	case errors.Is(err, ErrOnlineDisabled):
		return "online_not_enabled", "Online playback and downloads are disabled. Enable them and accept the usage notice first."
	case errors.Is(err, ErrTermsNotAccepted):
		return "terms_not_accepted", "Accept the online usage notice before enabling online features."
	case errors.Is(err, ErrUnsupported):
		return "capability_unsupported", "This source does not support the requested capability."
	case errors.Is(err, ErrLoginRequired):
		return "login_required", "This source requires a login Cookie for this action."
	case errors.Is(err, ErrInvalidQuality):
		return "invalid_quality", "The requested audio quality is not supported by this source."
	case errors.Is(err, ErrEmptyStream):
		return "provider_unavailable", "The provider returned no stream URL."
	case errors.Is(err, ErrPreviewOnly):
		return "preview_only", "This provider is preview-only in QILV. Only authorized preview playback is allowed; full-quality stream/download and DRM bypass are not supported."
	case errors.Is(err, ErrSourceCooldown):
		return "provider_cooldown", "This source is cooling down after recent failures. Try again shortly."
	}
	lower := strings.ToLower(err.Error())
	switch {
	case strings.Contains(lower, "context canceled") || strings.Contains(lower, "deadline exceeded"):
		return "provider_unavailable", "The provider request timed out. Try again later."
	case strings.Contains(lower, "unsupported") && strings.Contains(lower, "audio quality"):
		return "invalid_quality", "The requested audio quality is not supported by this source."
	case strings.Contains(lower, "cookie") || strings.Contains(lower, "login") ||
		strings.Contains(lower, "not logged") || strings.Contains(lower, "unauthorized"):
		return "login_required", "This source requires a valid login Cookie for this action."
	case strings.Contains(lower, "copyright") && strings.Contains(lower, "vip"):
		return "provider_restricted", "The provider did not return a stream; it may require membership, login, or be copyright restricted."
	case strings.Contains(lower, "vip") || strings.Contains(lower, "paid") || strings.Contains(lower, "premium") || strings.Contains(lower, "membership"):
		return "vip_required", "This track or quality requires provider membership entitlement."
	case strings.Contains(lower, "copyright"):
		return "copyright_restricted", "The provider reports copyright restrictions for this track."
	case strings.Contains(lower, "region") || strings.Contains(lower, "area") || strings.Contains(lower, "geo") || strings.Contains(lower, "country"):
		return "region_restricted", "The provider reports regional restrictions for this track."
	case strings.Contains(lower, "download url not found"):
		return "provider_restricted", "The provider did not return a stream; it may require membership, login, or be restricted."
	case strings.Contains(lower, "cooling down") || strings.Contains(lower, "cooldown"):
		return "provider_cooldown", "This source is cooling down after recent failures. Try again shortly."
	case strings.Contains(lower, "too many requests") || strings.Contains(lower, "rate limit") || strings.Contains(lower, "429"):
		return "provider_unavailable", "The provider rate-limited the request. Try again later."
	case strings.Contains(lower, "quality") || strings.Contains(lower, "bitrate") || strings.Contains(lower, "instead of"):
		return "quality_unavailable", "The requested quality is not available for this track or account."
	case strings.Contains(lower, "timeout") || strings.Contains(lower, "connection") || strings.Contains(lower, "no such host") ||
		strings.Contains(lower, "network") || strings.Contains(lower, "temporarily") || strings.Contains(lower, "unavailable") ||
		strings.Contains(lower, "eof"):
		return "provider_unavailable", "The provider is unavailable or the request timed out. Try again later."
	}
	return "provider_error", err.Error()
}

func runWithContext[T any](ctx context.Context, call func() (T, error)) (T, error) {
	type result struct {
		value T
		err   error
	}
	ch := make(chan result, 1)
	go func() {
		value, err := call()
		ch <- result{value: value, err: err}
	}()
	select {
	case <-ctx.Done():
		var zero T
		return zero, ctx.Err()
	case res := <-ch:
		return res.value, res.err
	}
}
