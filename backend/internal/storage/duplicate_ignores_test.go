package storage

import (
	"context"
	"path/filepath"
	"testing"
)

func TestDuplicateIgnorePersistsUntilRestored(t *testing.T) {
	ctx := context.Background()
	store, err := Open(filepath.Join(t.TempDir(), "qilv.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer store.Close()
	for _, path := range []string{`C:\A\song.mp3`, `D:\B\copy.mp3`} {
		if err := store.UpsertTrack(ctx, Track{
			Path: path, Title: "Same Song", Artist: "Same Artist", Format: "mp3", Size: 42,
		}); err != nil {
			t.Fatal(err)
		}
	}
	groups, err := store.Duplicates(ctx)
	if err != nil || len(groups) != 1 {
		t.Fatalf("initial duplicates = %#v, err = %v", groups, err)
	}
	if err := store.IgnoreDuplicateGroup(ctx, "Same Song", "Same Artist", 42); err != nil {
		t.Fatal(err)
	}
	groups, err = store.Duplicates(ctx)
	if err != nil || len(groups) != 0 {
		t.Fatalf("duplicates after ignore = %#v, err = %v", groups, err)
	}
	ignored, err := store.IgnoredDuplicateGroups(ctx)
	if err != nil || len(ignored) != 1 || ignored[0].Title != "Same Song" || ignored[0].Size != 42 {
		t.Fatalf("ignored groups = %#v, err = %v", ignored, err)
	}
	removed, err := store.UnignoreDuplicateGroup(ctx, "Same Song", "Same Artist", 42)
	if err != nil || !removed {
		t.Fatalf("unignore = %v, %v", removed, err)
	}
	groups, err = store.Duplicates(ctx)
	if err != nil || len(groups) != 1 {
		t.Fatalf("duplicates after restore = %#v, err = %v", groups, err)
	}
	if removed, err := store.UnignoreDuplicateGroup(ctx, "Same Song", "Same Artist", 42); err != nil || removed {
		t.Fatalf("second unignore = %v, %v, want false", removed, err)
	}
}

func TestBackupPreservesPendingOrganizeBatches(t *testing.T) {
	ctx := context.Background()
	source, err := Open(filepath.Join(t.TempDir(), "source.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer source.Close()
	batchID, err := source.CreateOrganizeBatch(ctx, "{artist}/{title}", []OrganizeMove{
		{Position: 1, OldPath: `C:\Music\old-a.mp3`, NewPath: `C:\Music\Artist\a.mp3`},
		{Position: 2, OldPath: `content://provider/tree/root/document/a.mp3`,
			NewPath:         `content://provider/tree/root/document/b.mp3`,
			OldRelativePath: `a.mp3`, NewRelativePath: `Artist/b.mp3`},
	})
	if err != nil {
		t.Fatal(err)
	}
	if err := source.MarkOrganizeMoveUndone(ctx, batchID, 1); err != nil {
		t.Fatal(err)
	}
	backup, err := source.ExportBackup(ctx)
	if err != nil {
		t.Fatal(err)
	}
	if backup.Version != 4 || len(backup.OrganizeBatches) != 1 {
		t.Fatalf("backup = %#v", backup)
	}
	if len(backup.OrganizeBatches[0].Moves) != 1 ||
		backup.OrganizeBatches[0].Moves[0].OldPath != `content://provider/tree/root/document/a.mp3` ||
		backup.OrganizeBatches[0].Moves[0].NewPath != `content://provider/tree/root/document/b.mp3` ||
		backup.OrganizeBatches[0].Moves[0].OldRelativePath != `a.mp3` ||
		backup.OrganizeBatches[0].Moves[0].NewRelativePath != `Artist/b.mp3` {
		t.Fatalf("exported pending moves = %#v", backup.OrganizeBatches[0].Moves)
	}

	target, err := Open(filepath.Join(t.TempDir(), "target.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer target.Close()
	summary, err := target.ImportBackup(ctx, backup)
	if err != nil {
		t.Fatal(err)
	}
	if summary.OrganizeBatches != 1 {
		t.Fatalf("summary = %#v", summary)
	}
	latest, err := target.LatestUndoableOrganizeBatch(ctx)
	if err != nil {
		t.Fatal(err)
	}
	moves, err := target.OrganizeBatchMoves(ctx, latest.ID)
	if err != nil || len(moves) != 1 ||
		moves[0].OldPath != `content://provider/tree/root/document/a.mp3` ||
		moves[0].OldRelativePath != `a.mp3` || moves[0].NewRelativePath != `Artist/b.mp3` {
		t.Fatalf("restored moves = %#v, err = %v", moves, err)
	}
	again, err := target.ImportBackup(ctx, backup)
	if err != nil {
		t.Fatal(err)
	}
	if again.OrganizeBatches != 0 {
		t.Fatalf("repeated import summary = %#v, want no duplicate batches", again)
	}
}
