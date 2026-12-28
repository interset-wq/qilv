package assistant

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"strings"
	"time"

	"github.com/interset-wq/qilv/backend/internal/storage"
)

type Message struct {
	Role    string `json:"role"`
	Content string `json:"content"`
}

type Config struct {
	BaseURL        string `json:"baseUrl"`
	Model          string `json:"model"`
	APIKey         string `json:"apiKey"`
	IncludeLibrary bool   `json:"includeLibrary"`
}

type Track struct {
	Title  string `json:"title"`
	Artist string `json:"artist"`
	Album  string `json:"album"`
}

type TrackFinder interface {
	Tracks(context.Context, string, int) ([]storage.Track, error)
}

type Service struct {
	tracks TrackFinder
	client *http.Client
}

func NewService(tracks TrackFinder) *Service {
	return &Service{
		tracks: tracks,
		client: &http.Client{Timeout: 60 * time.Second},
	}
}

func (s *Service) TestConnection(ctx context.Context, config Config) (string, error) {
	return s.Chat(ctx, config, []Message{{Role: "user", Content: "Reply with OK only."}})
}

func (s *Service) Chat(ctx context.Context, config Config, messages []Message) (string, error) {
	endpoint, err := chatEndpoint(config.BaseURL)
	if err != nil {
		return "", err
	}
	if strings.TrimSpace(config.Model) == "" || strings.TrimSpace(config.APIKey) == "" {
		return "", errors.New("model and API key are required")
	}
	cleanMessages, question, err := validateMessages(messages)
	if err != nil {
		return "", err
	}
	requestMessages := s.buildMessages(ctx, config, cleanMessages, question)
	body, err := json.Marshal(map[string]any{
		"model": config.Model, "messages": requestMessages, "temperature": 0.4,
	})
	if err != nil {
		return "", err
	}
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, endpoint, bytes.NewReader(body))
	if err != nil {
		return "", err
	}
	req.Header.Set("Authorization", "Bearer "+config.APIKey)
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("Accept", "application/json")
	response, err := s.client.Do(req)
	if err != nil {
		return "", fmt.Errorf("AI provider request failed: %w", err)
	}
	defer response.Body.Close()
	if response.StatusCode < 200 || response.StatusCode >= 300 {
		detail, _ := io.ReadAll(io.LimitReader(response.Body, 2048))
		return "", fmt.Errorf("AI provider returned %s: %s", response.Status, strings.TrimSpace(string(detail)))
	}
	var result struct {
		Choices []struct {
			Message struct {
				Content string `json:"content"`
			} `json:"message"`
		} `json:"choices"`
	}
	if err := json.NewDecoder(io.LimitReader(response.Body, 1<<20)).Decode(&result); err != nil {
		return "", fmt.Errorf("decode AI provider response: %w", err)
	}
	if len(result.Choices) == 0 || strings.TrimSpace(result.Choices[0].Message.Content) == "" {
		return "", errors.New("AI provider returned an empty response")
	}
	return strings.TrimSpace(result.Choices[0].Message.Content), nil
}

func (s *Service) buildMessages(ctx context.Context, config Config, clean []Message, question string) []Message {
	requestMessages := make([]Message, 0, len(clean)+2)
	requestMessages = append(requestMessages,
		Message{Role: "system", Content: "你是栖律的本地音乐助手。请使用用户提供的曲库信息回答；不要声称已执行播放、修改或删除操作；回答简洁、具体。"})
	requestMessages = append(requestMessages, clean...)
	if config.IncludeLibrary {
		if contextMessage := s.libraryContext(ctx, question); contextMessage != "" {
			requestMessages = append(requestMessages, Message{Role: "system", Content: contextMessage})
		}
	}
	return requestMessages
}

func (s *Service) libraryContext(ctx context.Context, question string) string {
	if s.tracks == nil || question == "" {
		return ""
	}
	tracks, err := s.tracks.Tracks(ctx, question, 6)
	if err != nil || len(tracks) == 0 {
		return ""
	}
	var builder strings.Builder
	builder.WriteString("与问题相关的本地曲目（仅供参考，不要编造未列出的内容）：\n")
	for _, track := range tracks {
		builder.WriteString("- ")
		builder.WriteString(track.Title)
		if track.Artist != "" {
			builder.WriteString(" — ")
			builder.WriteString(track.Artist)
		}
		if track.Album != "" {
			builder.WriteString(" / ")
			builder.WriteString(track.Album)
		}
		builder.WriteByte('\n')
	}
	return builder.String()
}

func validateMessages(messages []Message) ([]Message, string, error) {
	if len(messages) == 0 || len(messages) > 20 {
		return nil, "", errors.New("send between 1 and 20 conversation messages")
	}
	clean := make([]Message, 0, len(messages))
	question := ""
	for _, message := range messages {
		message.Role = strings.TrimSpace(message.Role)
		message.Content = strings.TrimSpace(message.Content)
		if message.Role != "user" && message.Role != "assistant" {
			return nil, "", errors.New("message role must be user or assistant")
		}
		if message.Content == "" || len(message.Content) > 8000 {
			return nil, "", errors.New("message must contain 1 to 8000 characters")
		}
		if message.Role == "user" {
			question = message.Content
		}
		clean = append(clean, message)
	}
	if clean[len(clean)-1].Role != "user" {
		return nil, "", errors.New("the latest conversation message must be from the user")
	}
	return clean, question, nil
}

func chatEndpoint(raw string) (string, error) {
	raw = strings.TrimSpace(raw)
	parsed, err := url.Parse(raw)
	if err != nil || parsed.Host == "" {
		return "", errors.New("enter a valid OpenAI-compatible API URL")
	}
	if parsed.Scheme != "https" && !(parsed.Scheme == "http" && isLocalHost(parsed.Hostname())) {
		return "", errors.New("AI API URL must use HTTPS (HTTP is allowed for localhost)")
	}
	if parsed.User != nil || parsed.RawQuery != "" || parsed.Fragment != "" {
		return "", errors.New("API URL must not include credentials, query parameters, or a fragment")
	}
	if !strings.HasSuffix(strings.TrimRight(parsed.Path, "/"), "/chat/completions") {
		parsed.Path = strings.TrimRight(parsed.Path, "/") + "/chat/completions"
	}
	return parsed.String(), nil
}

func isLocalHost(host string) bool {
	host = strings.ToLower(host)
	return host == "localhost" || host == "127.0.0.1" || host == "::1"
}
