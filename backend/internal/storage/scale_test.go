package storage

import (
	"context"
	"fmt"
	"path/filepath"
	"testing"
	"time"
)

func TestLargeLibraryQueryDuplicatesAndBackupBudget(t *testing.T) {
	ctx := context.Background()
	store, err := Open(filepath.Join(t.TempDir(), "large.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer store.Close()

	const total = 10000
	tracks := make([]Track, 0, total)
	for i := 0; i < total; i++ {
		title := fmt.Sprintf("Song %04d", i)
		artist := fmt.Sprintf("Artist %02d", i%40)
		size := int64(1000 + i)
		if i < 100 {
			// Fifty duplicate pairs detected by size, title, and artist.
			title = fmt.Sprintf("Duplicate %02d", i/2)
			artist = "Duplicate Artist"
			size = 4096
		}
		tracks = append(tracks, Track{
			Path:  fmt.Sprintf(`C:\Music\folder-%02d\track-%04d.flac`, i%50, i),
			Title: title, Artist: artist, Album: fmt.Sprintf("Album %02d", i%100),
			Format: "flac", Size: size, Duration: 180 + i%120, Favorite: i%10 == 0,
		})
	}
	seed := time.Now()
	backup := Backup{
		Version: 2,
		Roots:   []Root{{Path: `C:\Music`}},
		Tracks:  tracks,
		Playlists: []BackupPlaylist{{
			Name: "Large Mix", Tracks: []string{tracks[0].Path, tracks[9000].Path},
		}},
		Settings: map[string]string{"ui.theme": "dark"},
	}
	importStart := time.Now()
	summary, err := store.ImportBackup(ctx, backup)
	if err != nil {
		t.Fatal(err)
	}
	importDuration := time.Since(importStart)
	if summary.Tracks != total || summary.Playlists != 1 || summary.Settings != 1 {
		t.Fatalf("import summary = %#v", summary)
	}
	if elapsed := time.Since(seed); elapsed > 20*time.Second {
		t.Fatalf("seeding large library took too long: %s", elapsed)
	}

	queryStart := time.Now()
	results, err := store.Tracks(ctx, "Song 99", 100)
	if err != nil || len(results) == 0 || len(results) > 100 {
		t.Fatalf("large library query = %d rows, err = %v", len(results), err)
	}
	queryDuration := time.Since(queryStart)

	favoriteStart := time.Now()
	favorites, err := store.Favorites(ctx)
	if err != nil || len(favorites) != total/10 {
		t.Fatalf("large library favorites = %d, err = %v, want %d", len(favorites), err, total/10)
	}
	favoriteDuration := time.Since(favoriteStart)

	duplicateStart := time.Now()
	groups, err := store.Duplicates(ctx)
	if err != nil || len(groups) != 50 {
		t.Fatalf("duplicate groups = %d, err = %v, want 50", len(groups), err)
	}
	duplicateDuration := time.Since(duplicateStart)

	exportStart := time.Now()
	exported, err := store.ExportBackup(ctx)
	if err != nil || len(exported.Tracks) != total || len(exported.Playlists) != 1 {
		t.Fatalf("exported tracks = %d, err = %v", len(exported.Tracks), err)
	}
	exportDuration := time.Since(exportStart)

	target, err := Open(filepath.Join(t.TempDir(), "restore.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer target.Close()
	restoreStart := time.Now()
	restored, err := target.ImportBackup(ctx, exported)
	if err != nil || restored.Tracks != total {
		t.Fatalf("restored = %#v, err = %v", restored, err)
	}
	restoreDuration := time.Since(restoreStart)

	t.Logf("large library (%d tracks): import=%s query=%s favorites=%s duplicates=%s export=%s restore=%s",
		total, importDuration, queryDuration, favoriteDuration, duplicateDuration, exportDuration, restoreDuration)
	const budget = 20 * time.Second
	for name, elapsed := range map[string]time.Duration{
		"import": importDuration, "query": queryDuration, "favorites": favoriteDuration,
		"duplicates": duplicateDuration, "export": exportDuration, "restore": restoreDuration,
	} {
		if elapsed > budget {
			t.Errorf("%s exceeded %s budget: %s", name, budget, elapsed)
		}
	}
}
