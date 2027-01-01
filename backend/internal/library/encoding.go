package library

import (
	"strings"
	"unicode"
	"unicode/utf16"
	"unicode/utf8"

	"golang.org/x/text/encoding/simplifiedchinese"
	"golang.org/x/text/encoding/traditionalchinese"
)

// RepairMetadataText fixes common legacy encoding problems in local music
// metadata and filenames: GBK/Big5 bytes stored in strings, GBK bytes that were
// decoded as Latin-1, and UTF-16 text with a mismatched byte-order mark.
func RepairMetadataText(value string) string {
	repaired, _ := repairMetadataText(value)
	return repaired
}

func repairMetadataText(value string) (string, bool) {
	if value == "" {
		return value, false
	}
	if !utf8.ValidString(value) {
		if candidate, ok := decodeLegacyBytes([]byte(value)); ok {
			return candidate, true
		}
		return strings.ToValidUTF8(value, "\uFFFD"), true
	}
	if raw, ok := latin1Bytes(value); ok {
		if candidate, ok := decodeLegacyBytes(raw); ok &&
			containsCJK(candidate) &&
			textQuality(candidate) > textQuality(value) {
			return candidate, true
		}
	}
	if !isLatinText(value) && !containsASCIIAlphaNumeric(value) {
		if candidate, ok := swapUTF16Endian(value); ok &&
			textQuality(candidate) > textQuality(value)+1 {
			return candidate, true
		}
	}
	return value, false
}

func containsASCIIAlphaNumeric(value string) bool {
	for _, r := range value {
		if (r >= 'a' && r <= 'z') || (r >= 'A' && r <= 'Z') ||
			(r >= '0' && r <= '9') {
			return true
		}
	}
	return false
}

func isLatinText(value string) bool {
	for _, r := range value {
		if r > 0x7F && !(r >= 0x00A0 && r <= 0x024F) &&
			!(r >= 0x1E00 && r <= 0x1EFF) {
			return false
		}
	}
	return true
}

func decodeLegacyBytes(raw []byte) (string, bool) {
	if len(raw) == 0 {
		return "", false
	}
	candidates := make([]string, 0, 2)
	for _, decoder := range []interface {
		Bytes([]byte) ([]byte, error)
	}{
		simplifiedchinese.GB18030.NewDecoder(),
		traditionalchinese.Big5.NewDecoder(),
	} {
		decoded, err := decoder.Bytes(raw)
		if err != nil || !utf8.Valid(decoded) {
			continue
		}
		text := string(decoded)
		if strings.ContainsRune(text, utf8.RuneError) || !containsCJK(text) {
			continue
		}
		candidates = append(candidates, text)
	}
	if len(candidates) == 0 {
		return "", false
	}
	best := candidates[0]
	for _, candidate := range candidates[1:] {
		if textQuality(candidate) > textQuality(best) {
			best = candidate
		}
	}
	return best, true
}

func latin1Bytes(value string) ([]byte, bool) {
	var raw []byte
	var nonASCII bool
	for _, r := range value {
		if r > 0xFF {
			return nil, false
		}
		if r > 0x7F {
			nonASCII = true
		}
		raw = append(raw, byte(r))
	}
	if !nonASCII {
		return nil, false
	}
	return raw, true
}

func swapUTF16Endian(value string) (string, bool) {
	units := utf16.Encode([]rune(value))
	if len(units) == 0 {
		return "", false
	}
	for i, unit := range units {
		units[i] = unit<<8 | unit>>8
	}
	swapped := string(utf16.Decode(units))
	if swapped == value {
		return "", false
	}
	return swapped, true
}

func containsCJK(value string) bool {
	for _, r := range value {
		if (r >= 0x4E00 && r <= 0x9FFF) ||
			(r >= 0x3400 && r <= 0x4DBF) ||
			(r >= 0x3040 && r <= 0x30FF) ||
			(r >= 0xAC00 && r <= 0xD7AF) {
			return true
		}
	}
	return false
}

// textQuality estimates whether a string looks like readable lyrics metadata.
// Common CJK, kana, Hangul and ASCII score positively; rare extension glyphs
// and unrelated scripts score negatively.
func textQuality(value string) int {
	score := 0
	for _, r := range value {
		switch {
		case r == utf8.RuneError:
			score -= 10
		case r >= 0x4E00 && r <= 0x9FFF:
			score += 2
		case r >= 0x3040 && r <= 0x30FF:
			score += 2
		case r >= 0xAC00 && r <= 0xD7AF:
			score += 2
		case r >= 0x20 && r <= 0x7E:
			score++
		case unicode.IsSpace(r):
		case unicode.IsLetter(r) || unicode.IsDigit(r) || unicode.IsPunct(r):
			score--
		default:
			score -= 2
		}
	}
	return score
}
