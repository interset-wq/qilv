package assistant

import (
	"bufio"
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"strings"
)

// StreamChat sends an OpenAI-compatible streaming chat request and invokes
// emit for each content delta. Providers that ignore stream=true and return a
// regular JSON completion are handled as a single delta.
func (s *Service) StreamChat(ctx context.Context, config Config, messages []Message, emit func(string) error) error {
	endpoint, err := chatEndpoint(config.BaseURL)
	if err != nil {
		return err
	}
	if strings.TrimSpace(config.Model) == "" || strings.TrimSpace(config.APIKey) == "" {
		return errors.New("model and API key are required")
	}
	cleanMessages, question, err := validateMessages(messages)
	if err != nil {
		return err
	}
	requestMessages := s.buildMessages(ctx, config, cleanMessages, question)
	body, err := json.Marshal(map[string]any{
		"model": config.Model, "messages": requestMessages,
		"temperature": 0.4, "stream": true,
	})
	if err != nil {
		return err
	}
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, endpoint, bytes.NewReader(body))
	if err != nil {
		return err
	}
	req.Header.Set("Authorization", "Bearer "+config.APIKey)
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("Accept", "text/event-stream")
	response, err := s.client.Do(req)
	if err != nil {
		return fmt.Errorf("AI provider request failed: %w", err)
	}
	defer response.Body.Close()
	if response.StatusCode < 200 || response.StatusCode >= 300 {
		detail, _ := io.ReadAll(io.LimitReader(response.Body, 2048))
		return fmt.Errorf("AI provider returned %s: %s", response.Status, strings.TrimSpace(string(detail)))
	}
	contentType := response.Header.Get("Content-Type")
	if strings.Contains(contentType, "application/json") {
		var result chatCompletion
		if err := json.NewDecoder(io.LimitReader(response.Body, 1<<20)).Decode(&result); err != nil {
			return fmt.Errorf("decode AI provider response: %w", err)
		}
		if len(result.Choices) == 0 || strings.TrimSpace(result.Choices[0].Message.Content) == "" {
			return errors.New("AI provider returned an empty response")
		}
		return emit(strings.TrimSpace(result.Choices[0].Message.Content))
	}

	scanner := bufio.NewScanner(response.Body)
	scanner.Buffer(make([]byte, 64*1024), 1<<20)
	emitted := false
	for scanner.Scan() {
		line := strings.TrimSpace(scanner.Text())
		if !strings.HasPrefix(line, "data:") {
			continue
		}
		data := strings.TrimSpace(strings.TrimPrefix(line, "data:"))
		if data == "" {
			continue
		}
		if data == "[DONE]" {
			break
		}
		var chunk struct {
			Choices []struct {
				Delta struct {
					Content string `json:"content"`
				} `json:"delta"`
				Message struct {
					Content string `json:"content"`
				} `json:"message"`
			} `json:"choices"`
		}
		if err := json.Unmarshal([]byte(data), &chunk); err != nil {
			continue
		}
		if len(chunk.Choices) == 0 {
			continue
		}
		content := chunk.Choices[0].Delta.Content
		if content == "" {
			content = chunk.Choices[0].Message.Content
		}
		if content != "" {
			emitted = true
			if err := emit(content); err != nil {
				return err
			}
		}
	}
	if err := scanner.Err(); err != nil {
		return fmt.Errorf("read AI provider stream: %w", err)
	}
	if !emitted {
		return errors.New("AI provider returned an empty response")
	}
	return nil
}

type chatCompletion struct {
	Choices []struct {
		Message struct {
			Content string `json:"content"`
		} `json:"message"`
	} `json:"choices"`
}
