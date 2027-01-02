package library

import (
	"os"
	"path/filepath"
	"testing"
)

func TestRenderOrganizeRelativePathSanitizesAndDropsEmptySegments(t *testing.T) {
	path, err := RenderOrganizeRelativePath(
		"{artist}/{album}/{title}", "Night / Song?", "AC/DC", "", "id", "mp3",
	)
	if err != nil {
		t.Fatal(err)
	}
	if path != "AC_DC/Night _ Song.mp3" {
		t.Fatalf("unexpected path = %q", path)
	}
	flat, err := RenderOrganizeRelativePath(
		"{artist} - {title}", "Title", "", "", "", ".flac",
	)
	if err != nil {
		t.Fatal(err)
	}
	if flat != "Title.flac" {
		t.Fatalf("empty artist should collapse to title, got %q", flat)
	}
	windowsReserved, err := RenderOrganizeRelativePath(
		"{title}", "CON", "", "", "", "mp3",
	)
	if err != nil {
		t.Fatal(err)
	}
	if windowsReserved != "_CON.mp3" {
		t.Fatalf("reserved windows name = %q", windowsReserved)
	}
}

func TestRenderOrganizeRelativePathRejectsInvalidTemplates(t *testing.T) {
	for _, template := range []string{
		"", "../{title}", "{title}/..", "literal-only",
	} {
		if _, err := RenderOrganizeRelativePath(template, "Title", "Artist", "Album", "id", "mp3"); err == nil {
			t.Fatalf("template %q should be rejected", template)
		}
	}
}

func TestMatchLibraryRootPrefersLongestPrefix(t *testing.T) {
	root := t.TempDir()
	nested := filepath.Join(root, "rock")
	if err := os.MkdirAll(nested, 0o755); err != nil {
		t.Fatal(err)
	}
	track := filepath.Join(nested, "song.mp3")
	if got := MatchLibraryRoot([]string{root, nested}, track); got != nested {
		t.Fatalf("matched root = %q, want %q", got, nested)
	}
	if got := MatchLibraryRoot([]string{filepath.Join(root, "other")}, track); got != "" {
		t.Fatalf("unexpected root match = %q", got)
	}
}
