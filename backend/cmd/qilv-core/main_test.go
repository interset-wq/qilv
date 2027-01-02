package main

import (
	"path/filepath"
	"testing"
)

func TestResolveDownloadDirUsesFlagEnvAndMusicDefault(t *testing.T) {
	home := t.TempDir()
	t.Setenv("HOME", home)
	t.Setenv("XDG_MUSIC_DIR", "")
	t.Setenv("QILV_DOWNLOAD_DIR", "")

	dir, err := resolveDownloadDir("")
	if err != nil {
		t.Fatal(err)
	}
	if want := filepath.Join(home, "Music", "qilv"); dir != want {
		t.Fatalf("default download dir = %q, want %q", dir, want)
	}

	music := filepath.Join(home, "音乐")
	t.Setenv("XDG_MUSIC_DIR", music)
	dir, err = resolveDownloadDir("")
	if err != nil {
		t.Fatal(err)
	}
	if want := filepath.Join(music, "qilv"); dir != want {
		t.Fatalf("XDG download dir = %q, want %q", dir, want)
	}

	override := filepath.Join(home, "custom")
	t.Setenv("QILV_DOWNLOAD_DIR", override)
	dir, err = resolveDownloadDir("")
	if err != nil {
		t.Fatal(err)
	}
	if dir != override {
		t.Fatalf("env download dir = %q, want %q", dir, override)
	}

	flagDir := filepath.Join(home, "from-flag")
	dir, err = resolveDownloadDir(flagDir)
	if err != nil {
		t.Fatal(err)
	}
	if dir != flagDir {
		t.Fatalf("flag download dir = %q, want %q", dir, flagDir)
	}
}
