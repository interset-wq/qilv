package library

import (
	"errors"
	"path/filepath"
	"strings"
)

const maxOrganizeTemplateLength = 200

// ValidateOrganizeTemplate checks that a rename/organize template is non-empty
// and includes at least one metadata token.
func ValidateOrganizeTemplate(template string) error {
	trimmed := strings.TrimSpace(template)
	if trimmed == "" {
		return errors.New("organize template is required")
	}
	if len(trimmed) > maxOrganizeTemplateLength {
		return errors.New("organize template is too long")
	}
	lower := strings.ToLower(trimmed)
	for _, token := range []string{"{title}", "{artist}", "{album}", "{id}"} {
		if strings.Contains(lower, token) {
			return nil
		}
	}
	return errors.New("organize template must contain {title}, {artist}, {album}, or {id}")
}

// RenderOrganizeRelativePath renders a template using library metadata and
// returns a clean forward-slash relative path ending with ext. Path separators
// in metadata values are sanitized so only separators in the template create
// folders. Empty segments (for example an empty album) are dropped.
func RenderOrganizeRelativePath(
	template, title, artist, album, id, ext string,
) (string, error) {
	if err := ValidateOrganizeTemplate(template); err != nil {
		return "", err
	}
	normalized := strings.ReplaceAll(strings.TrimSpace(template), "\\", "/")
	replacer := strings.NewReplacer(
		"{title}", sanitizeOrganizeValue(title),
		"{artist}", sanitizeOrganizeValue(artist),
		"{album}", sanitizeOrganizeValue(album),
		"{id}", sanitizeOrganizeValue(id),
		"{TITLE}", sanitizeOrganizeValue(title),
		"{ARTIST}", sanitizeOrganizeValue(artist),
		"{ALBUM}", sanitizeOrganizeValue(album),
		"{ID}", sanitizeOrganizeValue(id),
	)
	parts := strings.Split(normalized, "/")
	segments := make([]string, 0, len(parts))
	for _, raw := range parts {
		trimmed := strings.TrimSpace(raw)
		if trimmed == "." || trimmed == ".." {
			return "", errors.New("organize template cannot contain . or .. segments")
		}
		rendered := replacer.Replace(raw)
		segment := sanitizeOrganizeSegment(rendered)
		if segment == "" {
			continue
		}
		if isWindowsReservedName(segment) {
			segment = "_" + segment
		}
		segments = append(segments, truncateOrganizeSegment(segment, 120))
	}
	if len(segments) == 0 {
		return "", errors.New("organize template produced an empty path")
	}
	extension := strings.TrimPrefix(strings.ToLower(strings.TrimSpace(ext)), ".")
	if extension != "" {
		segments[len(segments)-1] += "." + extension
	}
	return strings.Join(segments, "/"), nil
}

func sanitizeOrganizeValue(value string) string {
	value = strings.Join(strings.Fields(value), " ")
	var builder strings.Builder
	for _, r := range value {
		if r < 0x20 || r == 0x7f || strings.ContainsRune(`/\:*?"<>|`, r) {
			builder.WriteRune('_')
			continue
		}
		builder.WriteRune(r)
	}
	return builder.String()
}

func sanitizeOrganizeSegment(value string) string {
	value = strings.Join(strings.Fields(value), " ")
	var builder strings.Builder
	for _, r := range value {
		if r < 0x20 || r == 0x7f || strings.ContainsRune(`/\:*?"<>|`, r) {
			builder.WriteRune('_')
			continue
		}
		builder.WriteRune(r)
	}
	cleaned := builder.String()
	return strings.Trim(cleaned, " ._-")
}

func isWindowsReservedName(name string) bool {
	base := strings.ToUpper(strings.TrimSpace(name))
	if index := strings.IndexByte(base, '.'); index >= 0 {
		base = base[:index]
	}
	switch base {
	case "CON", "PRN", "AUX", "NUL":
		return true
	}
	if len(base) == 4 && (strings.HasPrefix(base, "COM") || strings.HasPrefix(base, "LPT")) {
		return base[3] >= '1' && base[3] <= '9'
	}
	return false
}

func truncateOrganizeSegment(segment string, maxRunes int) string {
	runes := []rune(segment)
	if len(runes) <= maxRunes {
		return segment
	}
	return strings.TrimRight(string(runes[:maxRunes]), " ._-")
}

// MatchLibraryRoot returns the longest library root containing trackPath, or
// an empty string when the track is outside every configured root.
func MatchLibraryRoot(roots []string, trackPath string) string {
	trackPath = strings.TrimSpace(trackPath)
	if trackPath == "" {
		return ""
	}
	separator := string(filepath.Separator)
	best := ""
	for _, rawRoot := range roots {
		root := strings.TrimSpace(rawRoot)
		if root == "" || strings.HasPrefix(strings.ToLower(root), "content://") {
			continue
		}
		cleaned := filepath.Clean(root)
		rel, err := filepath.Rel(cleaned, trackPath)
		if err != nil || rel == "." || rel == ".." ||
			strings.HasPrefix(rel, ".."+separator) || filepath.IsAbs(rel) {
			continue
		}
		if len(cleaned) > len(best) {
			best = cleaned
		}
	}
	return best
}
