package library

import (
	"net/url"
	"path"
	"path/filepath"
	"regexp"
	"strings"
)

// trailingSiteTag matches provider/site suffixes accidentally embedded in
// tags, such as "Song[music.migu.cn]" or "Artist (www.example.com)".
var trailingSiteTag = regexp.MustCompile(
	`(?i)\s*[\[\(（【]\s*(?:www\.)?[a-z0-9-]+(?:\.[a-z0-9-]+)+(?:/[^\s\]\)）】]*)?\s*[\]\)）】]\s*$`,
)

var (
	fileArtistSeparator = regexp.MustCompile(`\s+[-–—－]\s+`)
	cjkText             = regexp.MustCompile(`[\p{Han}\p{Hiragana}\p{Katakana}\p{Hangul}]`)
)

var placeholderMetadata = map[string]bool{
	"":               true,
	"<unknown>":      true,
	"[unknown]":      true,
	"unknown":        true,
	"unknown artist": true,
	"unknown album":  true,
	"unknown title":  true,
	"未知":             true,
	"未知歌手":           true,
	"未知艺术家":          true,
	"未知专辑":           true,
	"localmusic":     true,
	"null":           true,
	"(null)":         true,
	"none":           true,
}

// CleanMetadataValue trims a tag value, repairs legacy encodings, strips
// trailing site suffixes, and filters common placeholder values so the library
// does not show them.
func CleanMetadataValue(value string) string {
	cleaned := strings.TrimSpace(RepairMetadataText(value))
	for {
		next := strings.TrimSpace(trailingSiteTag.ReplaceAllString(cleaned, ""))
		if next == cleaned {
			break
		}
		cleaned = next
	}
	cleaned = strings.Join(strings.Fields(cleaned), " ")
	if placeholderMetadata[strings.ToLower(cleaned)] {
		return ""
	}
	return cleaned
}

// NormalizeTrackMetadata cleans tag values and falls back to parsing a
// filename like "Artist - Title" when tags are missing or unusable.
func NormalizeTrackMetadata(title, artist, album, filename string) (string, string, string) {
	cleanTitle := CleanMetadataValue(title)
	cleanArtist := CleanMetadataValue(artist)
	cleanAlbum := CleanMetadataValue(album)

	rawBase := RepairMetadataText(filenameBase(filename))
	base := CleanMetadataValue(rawBase)
	fileArtist, fileTitle := splitFilenameArtistTitle(base)

	if strings.ContainsRune(cleanTitle, '\uFFFD') {
		cleanTitle = ""
	}
	if strings.ContainsRune(cleanArtist, '\uFFFD') {
		cleanArtist = ""
	}
	if strings.ContainsRune(cleanAlbum, '\uFFFD') {
		cleanAlbum = ""
	}
	titleFromFilename := cleanTitle == "" ||
		strings.EqualFold(cleanTitle, rawBase) ||
		strings.EqualFold(cleanTitle, base)
	if titleFromFilename {
		if fileTitle != "" {
			cleanTitle = fileTitle
		} else {
			cleanTitle = base
		}
		if cleanArtist == "" {
			cleanArtist = fileArtist
		}
	} else if cleanArtist == "" && fileArtist != "" &&
		strings.EqualFold(cleanTitle, fileTitle) {
		cleanArtist = fileArtist
	}
	if cleanTitle == "" {
		cleanTitle = base
	}
	return cleanTitle, cleanArtist, cleanAlbum
}

func filenameFromPath(trackPath string) string {
	trackPath = strings.TrimSpace(trackPath)
	if trackPath == "" {
		return ""
	}
	parsed, err := url.Parse(trackPath)
	if err == nil && parsed.Scheme == "content" {
		decoded, decodeErr := url.PathUnescape(parsed.Path)
		if decodeErr != nil {
			decoded = parsed.Path
		}
		base := path.Base(decoded)
		if strings.Contains(base, ".") {
			return base
		}
		return ""
	}
	return filepath.Base(trackPath)
}

func filenameBase(filename string) string {
	base := strings.TrimSpace(filename)
	base = strings.ReplaceAll(base, `\`, "/")
	if index := strings.LastIndex(base, "/"); index >= 0 {
		base = base[index+1:]
	}
	if index := strings.LastIndex(base, "."); index > 0 {
		base = base[:index]
	}
	return strings.TrimSpace(base)
}

func splitFilenameArtistTitle(base string) (string, string) {
	if location := fileArtistSeparator.FindStringIndex(base); location != nil {
		return cleanArtistTitleParts(base[:location[0]], base[location[1]:])
	}
	// Many downloaded files use "Artist-Title" without spaces. Parse that
	// form only when the filename is CJK or otherwise contains whitespace,
	// which avoids splitting ordinary hyphenated titles like "Spider-Man".
	if !cjkText.MatchString(base) && !strings.ContainsAny(base, " \t") {
		return "", ""
	}
	for index, r := range base {
		if r == '-' || r == '–' || r == '—' || r == '－' {
			return cleanArtistTitleParts(base[:index], base[index+len(string(r)):])
		}
	}
	return "", ""
}

func cleanArtistTitleParts(rawArtist, rawTitle string) (string, string) {
	artist := CleanMetadataValue(rawArtist)
	title := CleanMetadataValue(rawTitle)
	if artist == "" || title == "" {
		return "", ""
	}
	return artist, title
}
