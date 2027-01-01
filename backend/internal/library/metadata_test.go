package library

import (
	"context"
	"os"
	"path/filepath"
	"testing"

	"github.com/interset-wq/qilv/backend/internal/storage"
)

func TestNormalizeTrackMetadataCleansTagsAndPlaceholders(t *testing.T) {
	tests := []struct {
		name       string
		title      string
		artist     string
		album      string
		filename   string
		wantTitle  string
		wantArtist string
		wantAlbum  string
	}{
		{
			name:       "strips site suffix and placeholder album",
			title:      "我知道[music.migu.cn]",
			artist:     "By2[music.migu.cn]",
			album:      "localmusic",
			filename:   "我知道.mp3",
			wantTitle:  "我知道",
			wantArtist: "By2",
			wantAlbum:  "",
		},
		{
			name:       "parses artist and title from filename",
			title:      "Vexento - Masked Heroes",
			artist:     "<unknown>",
			album:      "声屿",
			filename:   "Vexento - Masked Heroes.mp3",
			wantTitle:  "Masked Heroes",
			wantArtist: "Vexento",
			wantAlbum:  "声屿",
		},
		{
			name:       "uses tag title with filename artist fallback",
			title:      "Masked Heroes",
			artist:     "",
			album:      "",
			filename:   "Vexento - Masked Heroes.mp3",
			wantTitle:  "Masked Heroes",
			wantArtist: "Vexento",
			wantAlbum:  "",
		},
		{
			name:       "keeps valid metadata and live bracket",
			title:      "发如雪 (Live)",
			artist:     "周杰伦",
			album:      "十一月的萧邦",
			filename:   "发如雪.mp3",
			wantTitle:  "发如雪 (Live)",
			wantArtist: "周杰伦",
			wantAlbum:  "十一月的萧邦",
		},
		{
			name:       "strips multiple trailing site tags",
			title:      "Need U [www.example.com] (music.migu.cn)",
			artist:     "Oceaan [www.example.com]",
			album:      "未知专辑",
			filename:   "Oceaan - Need U.flac",
			wantTitle:  "Need U",
			wantArtist: "Oceaan",
			wantAlbum:  "",
		},
		{
			name:       "falls back to cleaned filename inside directory",
			title:      "<unknown>",
			artist:     "unknown artist",
			album:      "(null)",
			filename:   "/music/By2 - 我知道[music.migu.cn].mp3",
			wantTitle:  "我知道",
			wantArtist: "By2",
			wantAlbum:  "",
		},
	}
	for _, test := range tests {
		t.Run(test.name, func(t *testing.T) {
			title, artist, album := NormalizeTrackMetadata(
				test.title, test.artist, test.album, test.filename,
			)
			if title != test.wantTitle || artist != test.wantArtist || album != test.wantAlbum {
				t.Fatalf(
					"NormalizeTrackMetadata = (%q, %q, %q), want (%q, %q, %q)",
					title, artist, album, test.wantTitle, test.wantArtist, test.wantAlbum,
				)
			}
		})
	}
}

func TestScanParsesArtistFromFilenameWhenTagsMissing(t *testing.T) {
	ctx := context.Background()
	root := t.TempDir()
	audio := filepath.Join(root, "Vexento - Masked Heroes.mp3")
	if err := os.WriteFile(audio, []byte("not-a-real-mp3"), 0o600); err != nil {
		t.Fatal(err)
	}
	store, err := storage.Open(filepath.Join(t.TempDir(), "qilv.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer store.Close()
	if _, err := NewScanner(store).Scan(ctx, root); err != nil {
		t.Fatal(err)
	}
	tracks, err := store.Tracks(ctx, "", 10)
	if err != nil {
		t.Fatal(err)
	}
	if len(tracks) != 1 {
		t.Fatalf("tracks = %#v", tracks)
	}
	if tracks[0].Title != "Masked Heroes" || tracks[0].Artist != "Vexento" {
		t.Fatalf("filename metadata = %#v", tracks[0])
	}
}

func TestRepairMetadataTextHandlesLegacyEncodings(t *testing.T) {
	gbkBytes := string([]byte{0xC7, 0xE7, 0xCC, 0xEC}) // 晴天 in GBK
	latin1Gbk := "\u00C7\u00E7\u00CC\u00EC"
	tests := []struct {
		name string
		raw  string
		want string
	}{
		{"raw GBK bytes", gbkBytes, "晴天"},
		{"GBK decoded as Latin-1", latin1Gbk, "晴天"},
		{"UTF-16 BOM mismatch title", "ཡᙙ", "意外"},
		{"UTF-16 BOM mismatch artist", "鮅䭎⚌", "薛之谦"},
		{"UTF-16 BOM mismatch title two", "ᅎ歑⩠", "丑八怪"},
		{"valid metadata unchanged", "发如雪 (Live)", "发如雪 (Live)"},
		{"ASCII metadata unchanged", "Masked Heroes", "Masked Heroes"},
	}
	for _, test := range tests {
		t.Run(test.name, func(t *testing.T) {
			if got := RepairMetadataText(test.raw); got != test.want {
				t.Fatalf("RepairMetadataText(%q) = %q, want %q", test.raw, got, test.want)
			}
		})
	}
}

func TestImportNormalizesGarbledLegacyTags(t *testing.T) {
	store, err := storage.Open(filepath.Join(t.TempDir(), "qilv.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer store.Close()
	scanner := NewScanner(store)
	_, err = scanner.Import(context.Background(),
		"content://media/external/audio/media",
		[]storage.Track{{
			Path:     "content://media/external/audio/media/117778",
			Title:    "ᅎ歑⩠",
			Artist:   "鮅䭎⚌",
			Album:    "ཡᙙ",
			Filename: "薛之谦 - 丑八怪 [mqms2].mp3",
			Format:   "mp3",
			Size:     1024,
		}})
	if err != nil {
		t.Fatal(err)
	}
	tracks, err := store.Tracks(context.Background(), "", 10)
	if err != nil {
		t.Fatal(err)
	}
	if len(tracks) != 1 {
		t.Fatalf("tracks = %#v", tracks)
	}
	if tracks[0].Title != "丑八怪" || tracks[0].Artist != "薛之谦" || tracks[0].Album != "意外" {
		t.Fatalf("repaired import metadata = %#v", tracks[0])
	}
}

func TestImportNormalizesAndroidMetadataWithFilenameHint(t *testing.T) {
	store, err := storage.Open(filepath.Join(t.TempDir(), "qilv.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer store.Close()
	scanner := NewScanner(store)
	_, err = scanner.Import(context.Background(),
		"content://media/external/audio/media",
		[]storage.Track{{
			Path:     "content://media/external/audio/media/42",
			Title:    "我知道[music.migu.cn]",
			Artist:   "<unknown>",
			Album:    "localmusic",
			Filename: "By2 - 我知道[music.migu.cn].mp3",
			Format:   "mp3",
			Size:     1024,
		}})
	if err != nil {
		t.Fatal(err)
	}
	tracks, err := store.Tracks(context.Background(), "", 10)
	if err != nil {
		t.Fatal(err)
	}
	if len(tracks) != 1 {
		t.Fatalf("tracks = %#v", tracks)
	}
	if tracks[0].Title != "我知道" || tracks[0].Artist != "By2" || tracks[0].Album != "" {
		t.Fatalf("imported metadata = %#v", tracks[0])
	}
	if tracks[0].Filename != "" {
		t.Fatalf("transient filename should not leak: %#v", tracks[0])
	}
}

func TestNormalizeTrackMetadataParsesNoSpaceArtistDash(t *testing.T) {
	tests := []struct {
		filename   string
		wantTitle  string
		wantArtist string
	}{
		{"Beyond-大地 (粤语).mp3", "大地 (粤语)", "Beyond"},
		{"The Cascades-Rhythm Of The Rain.mp3", "Rhythm Of The Rain", "The Cascades"},
		{"G.E.M.邓紫棋-多远都要在一起.mp3", "多远都要在一起", "G.E.M.邓紫棋"},
		{"Spider-Man.mp3", "Spider-Man", ""},
		{"2020-2021.mp3", "2020-2021", ""},
	}
	for _, test := range tests {
		title, artist, _ := NormalizeTrackMetadata("", "", "", test.filename)
		if title != test.wantTitle || artist != test.wantArtist {
			t.Fatalf("%q => (%q, %q), want (%q, %q)",
				test.filename, title, artist, test.wantTitle, test.wantArtist)
		}
	}
}
