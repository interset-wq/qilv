package httpapi

import (
	"encoding/json"
	"net/http"
	"testing"
	"time"

	"github.com/interset-wq/qilv/backend/internal/storage"
)

const (
	testSAFRoot = "content://com.android.providers.documents/tree/primary%3AMusic"
	testSAFOld  = "content://com.android.providers.documents/tree/primary%3AMusic/document/primary%3AMusic%2Fold.mp3"
	testSAFNew  = "content://com.android.providers.documents/tree/primary%3AMusic/document/primary%3AMusic%2FArtist%2FNew.mp3"
)

func TestContentOrganizePlanCommitAndUndo(t *testing.T) {
	server, handler, ctx := newOrganizeUndoServer(t)
	store := server.store
	if _, err := store.AddRoot(ctx, testSAFRoot); err != nil {
		t.Fatal(err)
	}
	if err := store.UpsertTrack(ctx, storage.Track{
		Path: testSAFOld, Title: "New", Artist: "Artist", Album: "Album",
		Format: "mp3", Size: 4096, Duration: 180,
	}); err != nil {
		t.Fatal(err)
	}
	if _, err := store.UpdateTrackMetadata(ctx, testSAFOld, "New", "Artist", "Album"); err != nil {
		t.Fatal(err)
	}
	if _, err := store.ToggleFavorite(ctx, testSAFOld); err != nil {
		t.Fatal(err)
	}
	playlist, err := store.CreatePlaylist(ctx, "Android Mix")
	if err != nil {
		t.Fatal(err)
	}
	if err := store.AddPlaylistTracks(ctx, playlist.ID, []string{testSAFOld}); err != nil {
		t.Fatal(err)
	}
	trackJSON, _ := json.Marshal(map[string]any{"path": testSAFOld, "title": "New"})
	if _, err := store.RecordPlay(ctx, trackJSON, time.Now()); err != nil {
		t.Fatal(err)
	}
	coverData := testPNGCover(t)
	if err := server.covers.SaveLocal(testSAFOld, coverData); err != nil {
		t.Fatal(err)
	}
	mediaPath := "content://media/external/audio/media/9"
	if err := store.UpsertTrack(ctx, storage.Track{
		Path: mediaPath, Title: "Media", Artist: "Artist", Format: "mp3", Size: 10,
	}); err != nil {
		t.Fatal(err)
	}

	planBody, _ := json.Marshal(map[string]any{
		"paths":    []string{testSAFOld, mediaPath, testSAFOld},
		"template": "{artist}/{title}",
	})
	planResponse := onlineRequest(t, handler, http.MethodPost,
		"/api/v1/library/tracks/organize/content/plan", string(planBody))
	if planResponse.Code != http.StatusOK {
		t.Fatalf("plan status = %d body=%s", planResponse.Code, planResponse.Body)
	}
	var plan struct {
		Items []struct {
			Path         string `json:"path"`
			Status       string `json:"status"`
			Code         string `json:"code"`
			Base         string `json:"base"`
			RelativePath string `json:"relativePath"`
		} `json:"items"`
	}
	if err := json.Unmarshal(planResponse.Body.Bytes(), &plan); err != nil {
		t.Fatal(err)
	}
	if len(plan.Items) != 2 ||
		plan.Items[0].Path != testSAFOld || plan.Items[0].Status != "ready" ||
		plan.Items[0].Base != "root" || plan.Items[0].RelativePath != "Artist/New.mp3" ||
		plan.Items[1].Path != mediaPath || plan.Items[1].Status != "skipped" ||
		plan.Items[1].Code != "unsupported_path" {
		t.Fatalf("plan = %#v", plan.Items)
	}
	parentBody, _ := json.Marshal(map[string]any{
		"paths": []string{testSAFOld}, "template": "{title}",
	})
	parentResponse := onlineRequest(t, handler, http.MethodPost,
		"/api/v1/library/tracks/organize/content/plan", string(parentBody))
	if parentResponse.Code != http.StatusOK {
		t.Fatalf("parent plan status = %d body=%s", parentResponse.Code, parentResponse.Body)
	}
	if err := json.Unmarshal(parentResponse.Body.Bytes(), &plan); err != nil {
		t.Fatal(err)
	}
	if len(plan.Items) != 1 || plan.Items[0].Base != "parent" ||
		plan.Items[0].RelativePath != "New.mp3" {
		t.Fatalf("parent plan = %#v", plan.Items)
	}

	commitBody, _ := json.Marshal(map[string]any{
		"paths":    []string{},
		"template": "{artist}/{title}",
		"contentMoves": []map[string]any{{
			"oldPath":         testSAFOld,
			"newPath":         testSAFNew,
			"oldRelativePath": "old.mp3",
			"newRelativePath": "Artist/New.mp3",
		}},
	})
	commitResponse := onlineRequest(t, handler, http.MethodPost,
		"/api/v1/library/tracks/organize", string(commitBody))
	if commitResponse.Code != http.StatusOK {
		t.Fatalf("commit status = %d body=%s", commitResponse.Code, commitResponse.Body)
	}
	var committed struct {
		Renamed int   `json:"renamed"`
		BatchID int64 `json:"batchId"`
		Results []struct {
			Path    string `json:"path"`
			NewPath string `json:"newPath"`
			Status  string `json:"status"`
		} `json:"results"`
	}
	if err := json.Unmarshal(commitResponse.Body.Bytes(), &committed); err != nil {
		t.Fatal(err)
	}
	if committed.Renamed != 1 || committed.BatchID <= 0 || len(committed.Results) != 1 ||
		committed.Results[0].Path != testSAFOld || committed.Results[0].NewPath != testSAFNew ||
		committed.Results[0].Status != "renamed" {
		t.Fatalf("commit = %#v body=%s", committed, commitResponse.Body)
	}
	if _, err := store.TrackByPath(ctx, testSAFOld); err == nil {
		t.Fatal("old content URI is still indexed")
	}
	track, err := store.TrackByPath(ctx, testSAFNew)
	if err != nil || !track.Favorite || track.Title != "New" {
		t.Fatalf("moved track = %#v err=%v", track, err)
	}
	if server.covers.HasLocal(testSAFOld) || !server.covers.HasLocal(testSAFNew) {
		t.Fatal("content URI cover cache was not re-keyed")
	}
	playlistTracks, err := store.PlaylistTracks(ctx, playlist.ID)
	if err != nil || len(playlistTracks) != 1 || playlistTracks[0].Path != testSAFNew {
		t.Fatalf("playlist tracks = %#v err=%v", playlistTracks, err)
	}
	history, err := store.History(ctx, 10)
	if err != nil || len(history) != 1 || history[0].TrackKey != "local:"+testSAFNew {
		t.Fatalf("history = %#v err=%v", history, err)
	}

	undoPlanBody, _ := json.Marshal(map[string]any{"batchId": committed.BatchID})
	undoPlanResponse := onlineRequest(t, handler, http.MethodPost,
		"/api/v1/library/tracks/organize/undo/plan", string(undoPlanBody))
	if undoPlanResponse.Code != http.StatusOK {
		t.Fatalf("undo plan status = %d body=%s", undoPlanResponse.Code, undoPlanResponse.Body)
	}
	var undoPlan struct {
		BatchID int64 `json:"batchId"`
		Moves   []struct {
			Kind            string `json:"kind"`
			OldPath         string `json:"oldPath"`
			NewPath         string `json:"newPath"`
			OldRelativePath string `json:"oldRelativePath"`
			NewRelativePath string `json:"newRelativePath"`
		} `json:"moves"`
	}
	if err := json.Unmarshal(undoPlanResponse.Body.Bytes(), &undoPlan); err != nil {
		t.Fatal(err)
	}
	if undoPlan.BatchID != committed.BatchID || len(undoPlan.Moves) != 1 ||
		undoPlan.Moves[0].Kind != "content" || undoPlan.Moves[0].OldPath != testSAFOld ||
		undoPlan.Moves[0].NewPath != testSAFNew ||
		undoPlan.Moves[0].OldRelativePath != "old.mp3" ||
		undoPlan.Moves[0].NewRelativePath != "Artist/New.mp3" {
		t.Fatalf("undo plan = %#v", undoPlan)
	}

	requireNativeBody, _ := json.Marshal(map[string]any{"batchId": committed.BatchID})
	requireNative := onlineRequest(t, handler, http.MethodPost,
		"/api/v1/library/tracks/organize/undo", string(requireNativeBody))
	if requireNative.Code != http.StatusOK {
		t.Fatalf("missing native undo status = %d body=%s", requireNative.Code, requireNative.Body)
	}
	_, missing := postOrganizeUndo(t, handler, committed.BatchID)
	if missing.Failed != 1 || missing.Results[0].Code != "content_restore_required" {
		t.Fatalf("missing native undo = %#v", missing)
	}

	failureBody, _ := json.Marshal(map[string]any{
		"batchId": committed.BatchID,
		"contentFailures": []map[string]any{{
			"path": testSAFNew, "code": "target_exists",
			"message": "Original path is already occupied",
		}},
	})
	failureResponse := onlineRequest(t, handler, http.MethodPost,
		"/api/v1/library/tracks/organize/undo", string(failureBody))
	if failureResponse.Code != http.StatusOK {
		t.Fatalf("native failure undo status = %d body=%s", failureResponse.Code, failureResponse.Body)
	}
	var failedUndo organizeUndoResponse
	if err := json.Unmarshal(failureResponse.Body.Bytes(), &failedUndo); err != nil {
		t.Fatal(err)
	}
	if failedUndo.Restored != 0 || failedUndo.Failed != 1 ||
		failedUndo.Results[0].Code != "target_exists" {
		t.Fatalf("native failure undo = %#v", failedUndo)
	}

	restoreBody, _ := json.Marshal(map[string]any{
		"batchId": committed.BatchID,
		"contentRestores": []map[string]any{{
			"path": testSAFNew, "restoredPath": testSAFOld,
		}},
	})
	restoreResponse := onlineRequest(t, handler, http.MethodPost,
		"/api/v1/library/tracks/organize/undo", string(restoreBody))
	if restoreResponse.Code != http.StatusOK {
		t.Fatalf("restore status = %d body=%s", restoreResponse.Code, restoreResponse.Body)
	}
	var restored organizeUndoResponse
	if err := json.Unmarshal(restoreResponse.Body.Bytes(), &restored); err != nil {
		t.Fatal(err)
	}
	if restored.Restored != 1 || restored.Failed != 0 ||
		restored.Results[0].Status != "restored" ||
		restored.Results[0].RestoredPath != testSAFOld {
		t.Fatalf("restore = %#v", restored)
	}
	if _, err := store.TrackByPath(ctx, testSAFNew); err == nil {
		t.Fatal("new content URI still indexed after undo")
	}
	track, err = store.TrackByPath(ctx, testSAFOld)
	if err != nil || !track.Favorite || track.Title != "New" {
		t.Fatalf("restored track = %#v err=%v", track, err)
	}
	if server.covers.HasLocal(testSAFNew) || !server.covers.HasLocal(testSAFOld) {
		t.Fatal("content URI cover cache was not restored")
	}
	history, err = store.History(ctx, 10)
	if err != nil || len(history) != 1 || history[0].TrackKey != "local:"+testSAFOld {
		t.Fatalf("restored history = %#v err=%v", history, err)
	}
	again, _ := postOrganizeUndo(t, handler, 0)
	if again.Code != http.StatusNotFound || errorCode(t, again) != "no_organize_history" {
		t.Fatalf("second undo = %d: %s", again.Code, again.Body)
	}
}

func TestContentOrganizeAllowsProviderAssignedRestoredURI(t *testing.T) {
	server, handler, ctx := newOrganizeUndoServer(t)
	store := server.store
	oldPath := testSAFOld
	newPath := testSAFNew
	restoredPath := "content://com.android.providers.documents/tree/primary%3AMusic/document/opaque-restored-id"
	if err := store.UpsertTrack(ctx, storage.Track{
		Path: oldPath, Title: "New", Artist: "Artist", Format: "mp3", Size: 1,
	}); err != nil {
		t.Fatal(err)
	}
	commitBody, _ := json.Marshal(map[string]any{
		"paths":    []string{},
		"template": "{artist}/{title}",
		"contentMoves": []map[string]any{{
			"oldPath": oldPath, "newPath": newPath,
			"oldRelativePath": "old.mp3", "newRelativePath": "Artist/New.mp3",
		}},
	})
	commitResponse := onlineRequest(t, handler, http.MethodPost,
		"/api/v1/library/tracks/organize", string(commitBody))
	if commitResponse.Code != http.StatusOK {
		t.Fatalf("commit status = %d body=%s", commitResponse.Code, commitResponse.Body)
	}
	var committed struct {
		BatchID int64 `json:"batchId"`
	}
	if err := json.Unmarshal(commitResponse.Body.Bytes(), &committed); err != nil {
		t.Fatal(err)
	}
	restoreBody, _ := json.Marshal(map[string]any{
		"batchId": committed.BatchID,
		"contentRestores": []map[string]any{{
			"path": newPath, "restoredPath": restoredPath,
		}},
	})
	response := onlineRequest(t, handler, http.MethodPost,
		"/api/v1/library/tracks/organize/undo", string(restoreBody))
	if response.Code != http.StatusOK {
		t.Fatalf("restore status = %d body=%s", response.Code, response.Body)
	}
	if _, err := store.TrackByPath(ctx, restoredPath); err != nil {
		t.Fatalf("provider restored URI is not indexed: %v", err)
	}
	if _, err := store.TrackByPath(ctx, newPath); err == nil {
		t.Fatal("moved URI still indexed")
	}
}

func TestContentOrganizeCommitRejectsConflicts(t *testing.T) {
	server, handler, ctx := newOrganizeUndoServer(t)
	store := server.store
	if err := store.UpsertTrack(ctx, storage.Track{
		Path: testSAFNew, Title: "Existing", Format: "mp3", Size: 1,
	}); err != nil {
		t.Fatal(err)
	}
	if err := store.UpsertTrack(ctx, storage.Track{
		Path: testSAFOld, Title: "New", Artist: "Artist", Format: "mp3", Size: 1,
	}); err != nil {
		t.Fatal(err)
	}
	body, _ := json.Marshal(map[string]any{
		"paths":    []string{},
		"template": "{artist}/{title}",
		"contentMoves": []map[string]any{{
			"oldPath": testSAFOld, "newPath": testSAFNew,
			"oldRelativePath": "old.mp3", "newRelativePath": "Artist/New.mp3",
		}},
	})
	response := onlineRequest(t, handler, http.MethodPost,
		"/api/v1/library/tracks/organize", string(body))
	if response.Code != http.StatusOK {
		t.Fatalf("commit status = %d body=%s", response.Code, response.Body)
	}
	var summary struct {
		Failed  int   `json:"failed"`
		BatchID int64 `json:"batchId"`
		Results []struct {
			Code string `json:"code"`
		} `json:"results"`
	}
	if err := json.Unmarshal(response.Body.Bytes(), &summary); err != nil {
		t.Fatal(err)
	}
	if summary.Failed != 1 || summary.BatchID != 0 || len(summary.Results) != 1 ||
		summary.Results[0].Code != "target_exists" {
		t.Fatalf("conflict commit = %#v", summary)
	}
	if _, err := store.TrackByPath(ctx, testSAFNew); err != nil {
		t.Fatal("existing target track was removed")
	}
	if _, err := store.TrackByPath(ctx, testSAFOld); err != nil {
		t.Fatal("source track was re-keyed despite conflict")
	}
}
