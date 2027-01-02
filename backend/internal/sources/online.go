package sources

import (
	"context"
	"errors"
	"net/url"
	"path"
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
		return StreamResult{}, errors.New("曲目所属音源与所选音源不一致。")
	}
	if strings.TrimSpace(song.ID) == "" {
		return StreamResult{}, errors.New("缺少曲目标识，请重新选择曲目。")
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
		Format:  resolveStreamFormat(song.Ext, url),
		URL:     url,
		Headers: streamRequestHeaders(source.ID),
	}, nil
}

// resolveStreamFormat prefers the real filename suffix returned by the
// provider over the catalog hint, which is often empty or generic (for
// example QQ Music reports no ext while its stream URL ends in .ogg).
func resolveStreamFormat(songExt, streamURL string) string {
	if parsed, err := url.Parse(streamURL); err == nil {
		if ext := normalizedAudioFormat(path.Ext(parsed.Path)); ext != "" {
			return ext
		}
		for _, key := range []string{"filename", "file", "name", "ext"} {
			if ext := normalizedAudioFormat(path.Ext(parsed.Query().Get(key))); ext != "" {
				return ext
			}
		}
	}
	return normalizedAudioFormat(songExt)
}

func normalizedAudioFormat(value string) string {
	ext := strings.ToLower(strings.TrimPrefix(strings.TrimSpace(value), "."))
	switch ext {
	case "mp3", "flac", "m4a", "mp4", "m4b", "ogg", "oga", "opus", "aac",
		"wav", "ape", "wma", "mgg", "mflac", "tkm":
		return ext
	}
	return ""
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
		return "", errors.New("曲目所属音源与所选音源不一致。")
	}
	if strings.TrimSpace(song.ID) == "" {
		return "", errors.New("缺少曲目标识，请重新选择曲目。")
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
	return &SourceError{Code: "source_not_found", Message: "未找到对应音源，请刷新音源列表后重试。"}
}

// publicErrorMessage returns the user-facing message for a provider error.
func publicErrorMessage(err error) string {
	_, message := ClassifyError(err)
	if strings.TrimSpace(message) == "" {
		return "音源暂时不可用，请稍后重试。"
	}
	return message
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
		return "online_not_enabled", "在线播放与下载未开启，请先开启并同意使用说明。"
	case errors.Is(err, ErrTermsNotAccepted):
		return "terms_not_accepted", "请先同意在线使用说明，再开启在线功能。"
	case errors.Is(err, ErrUnsupported):
		return "capability_unsupported", "该音源不支持此操作。"
	case errors.Is(err, ErrLoginUnsupported):
		return "capability_unsupported", "该音源不支持扫码登录。"
	case errors.Is(err, ErrLoginRequired):
		return "login_required", "该音源需要有效的登录 Cookie 才能继续，请在「设置 → 音源与账号」中配置。"
	case errors.Is(err, ErrInvalidQuality):
		return "invalid_quality", "该音源不支持所选音质。"
	case errors.Is(err, ErrEmptyStream):
		return "provider_unavailable", "音源未返回可用的播放地址，请稍后重试。"
	case errors.Is(err, ErrPreviewOnly):
		return "preview_only", "该音源仅支持授权试听播放，不提供完整音质播放、下载或 DRM 绕过。"
	case errors.Is(err, ErrSourceCooldown):
		return "provider_cooldown", "该音源刚连续失败，正在短暂冷却，请稍后重试。"
	}
	lower := strings.ToLower(err.Error())
	switch {
	case strings.Contains(lower, "context canceled") || strings.Contains(lower, "deadline exceeded") || strings.Contains(lower, "timed out"):
		return "provider_unavailable", "音源请求超时，请稍后重试。"
	case strings.Contains(lower, "unsupported") && strings.Contains(lower, "audio quality"):
		return "invalid_quality", "该音源不支持所选音质。"
	case strings.Contains(lower, "cookie") || strings.Contains(lower, "login") ||
		strings.Contains(lower, "not logged") || strings.Contains(lower, "unauthorized"):
		return "login_required", "该音源需要有效的登录 Cookie 才能继续，请在「设置 → 音源与账号」中配置。"
	case strings.Contains(lower, "copyright") && strings.Contains(lower, "vip"):
		return "provider_restricted", "音源未返回可用播放地址，可能需要登录、会员或受版权限制。"
	case strings.Contains(lower, "vip") || strings.Contains(lower, "paid") || strings.Contains(lower, "premium") || strings.Contains(lower, "membership"):
		return "vip_required", "该曲目或音质需要音源会员权益，当前账号不可用。"
	case strings.Contains(lower, "copyright"):
		return "copyright_restricted", "该曲目受版权限制，无法播放或下载。"
	case strings.Contains(lower, "region") || strings.Contains(lower, "area") || strings.Contains(lower, "geo") || strings.Contains(lower, "country"):
		return "region_restricted", "该曲目在当前地区不可用。"
	case strings.Contains(lower, "download url not found"):
		return "provider_restricted", "音源未返回可用播放地址，可能需要登录、会员或受版权限制。"
	case strings.Contains(lower, "cooling down") || strings.Contains(lower, "cooldown"):
		return "provider_cooldown", "该音源刚连续失败，正在短暂冷却，请稍后重试。"
	case strings.Contains(lower, "too many requests") || strings.Contains(lower, "rate limit") || strings.Contains(lower, "429"):
		return "provider_unavailable", "音源请求过于频繁，请稍后重试。"
	case strings.Contains(lower, "quality") || strings.Contains(lower, "bitrate") || strings.Contains(lower, "instead of"):
		return "quality_unavailable", "当前账号或该曲目不提供所选音质。"
	case strings.Contains(lower, "timeout") || strings.Contains(lower, "connection") || strings.Contains(lower, "no such host") ||
		strings.Contains(lower, "network") || strings.Contains(lower, "temporarily") || strings.Contains(lower, "unavailable") ||
		strings.Contains(lower, "eof"):
		return "provider_unavailable", "音源暂时不可用或请求超时，请稍后重试。"
	}
	return "provider_error", "音源返回异常，请稍后重试。"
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
