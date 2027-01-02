package httpapi

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"time"

	"github.com/interset-wq/qilv/backend/internal/mediafile"
	"github.com/interset-wq/qilv/backend/internal/storage"
)

func (s *Server) coverBytesForEmbed(ctx context.Context, rawURL, source string) []byte {
	if s.covers == nil || strings.TrimSpace(rawURL) == "" {
		return nil
	}
	result, err := s.covers.Fetch(ctx, rawURL, source)
	if err != nil {
		return nil
	}
	return result.Data
}

func (s *Server) localCoverBytes(trackPath string) []byte {
	if s.covers == nil || strings.TrimSpace(trackPath) == "" {
		return nil
	}
	if !s.covers.HasLocal(trackPath) {
		return nil
	}
	result, err := s.covers.ReadLocal(trackPath)
	if err != nil {
		return nil
	}
	return result.Data
}

// embedFileMetadata writes title/artist/album and an optional compressed cover
// into path. Cover failures are best-effort so text metadata is still saved.
func (s *Server) embedFileMetadata(
	ctx context.Context,
	path string,
	meta mediafile.Metadata,
	embedCover bool,
	localTrackPath, coverURL, coverSource string,
) (int64, bool, error) {
	var cover *mediafile.Cover
	if embedCover {
		rawCover := s.localCoverBytes(localTrackPath)
		if len(rawCover) == 0 {
			rawCover = s.coverBytesForEmbed(ctx, coverURL, coverSource)
		}
		if len(rawCover) > 0 {
			if compressed, err := mediafile.CompressCover(rawCover); err == nil {
				cover = &compressed
			}
		}
	}
	if err := mediafile.Embed(path, meta, cover); err != nil {
		return 0, false, err
	}
	info, err := os.Stat(path)
	if err != nil {
		return 0, cover != nil, err
	}
	return info.Size(), cover != nil, nil
}

func fileSHA256(path string) (string, error) {
	file, err := os.Open(path)
	if err != nil {
		return "", err
	}
	defer file.Close()
	hasher := sha256.New()
	if _, err := io.Copy(hasher, file); err != nil {
		return "", err
	}
	return hex.EncodeToString(hasher.Sum(nil)), nil
}

func (s *Server) finalizeDownload(w http.ResponseWriter, r *http.Request) {
	if !s.downloadsAvailable(w) {
		return
	}
	id := r.PathValue("id")
	job, ok := s.downloads.Get(id)
	if !ok {
		writeError(w, http.StatusNotFound, "download_not_found", "Download does not exist")
		return
	}
	if job.Status != "completed" || job.FilePath == "" {
		writeError(w, http.StatusConflict, "download_not_completed", "Download is not completed")
		return
	}
	if mediafile.SupportedFormat(job.Format) {
		ctx, cancel := context.WithTimeout(r.Context(), 60*time.Second)
		defer cancel()
		title := strings.TrimSpace(job.Name)
		if title == "" {
			base := filepath.Base(job.FilePath)
			title = strings.TrimSuffix(base, filepath.Ext(base))
		}
		size, _, err := s.embedFileMetadata(
			ctx, job.FilePath,
			mediafile.Metadata{Title: title, Artist: job.Artist, Album: job.Album},
			job.EmbedCover, "", job.CoverURL, job.Source,
		)
		if err != nil {
			writeError(w, http.StatusBadRequest, "tag_write_failed", err.Error())
			return
		}
		checksum, _ := fileSHA256(job.FilePath)
		updated, err := s.downloads.UpdateCompletedStats(id, size, checksum, true)
		if err != nil {
			writeError(w, http.StatusBadRequest, "tag_write_failed", err.Error())
			return
		}
		if s.store != nil {
			_ = s.store.UpsertTrack(ctx, storage.Track{
				Path: updated.FilePath, Title: title, Artist: updated.Artist,
				Album: updated.Album, Format: updated.Format, Size: updated.Bytes,
			})
		}
		writeJSON(w, http.StatusOK, updated)
		return
	}
	updated, err := s.downloads.UpdateCompletedStats(id, 0, "", true)
	if err != nil {
		writeError(w, http.StatusBadRequest, "tag_write_failed", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, updated)
}

func (s *Server) replaceConvertedDownload(w http.ResponseWriter, r *http.Request) {
	if !s.downloadsAvailable(w) {
		return
	}
	var request struct {
		Path string `json:"path"`
	}
	if err := decodeJSON(r, &request); err != nil {
		writeError(w, http.StatusBadRequest, "invalid_json", err.Error())
		return
	}
	id := r.PathValue("id")
	job, ok := s.downloads.Get(id)
	if !ok {
		writeError(w, http.StatusNotFound, "download_not_found", "Download does not exist")
		return
	}
	if job.Status != "completed" {
		writeError(w, http.StatusConflict, "download_not_completed", "Download is not completed")
		return
	}
	path := strings.TrimSpace(request.Path)
	if path == "" {
		writeError(w, http.StatusBadRequest, "invalid_path", "Converted file path is required")
		return
	}
	if mediafile.SupportedFormat(filepath.Ext(path)) {
		ctx, cancel := context.WithTimeout(r.Context(), 60*time.Second)
		defer cancel()
		title := strings.TrimSpace(job.Name)
		if title == "" {
			title = job.SongID
		}
		if _, _, err := s.embedFileMetadata(
			ctx, path,
			mediafile.Metadata{Title: title, Artist: job.Artist, Album: job.Album},
			job.EmbedCover, "", job.CoverURL, job.Source,
		); err != nil {
			writeError(w, http.StatusBadRequest, "tag_write_failed", err.Error())
			return
		}
	}
	checksum, _ := fileSHA256(path)
	oldPath := job.FilePath
	updated, err := s.downloads.ReplaceFile(id, path)
	if err != nil {
		writeError(w, http.StatusBadRequest, "download_replace_failed", err.Error())
		return
	}
	updated, err = s.downloads.UpdateCompletedStats(id, updated.Bytes, checksum, true)
	if err != nil {
		writeError(w, http.StatusBadRequest, "download_replace_failed", err.Error())
		return
	}
	if s.store != nil {
		ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
		defer cancel()
		if oldPath != "" && filepath.Clean(oldPath) != filepath.Clean(updated.FilePath) {
			_, _ = s.store.DeleteTracks(ctx, []string{oldPath})
		}
		_ = s.store.UpsertTrack(ctx, storage.Track{
			Path: updated.FilePath, Title: updated.Name, Artist: updated.Artist,
			Album: updated.Album, Format: updated.Format, Size: updated.Bytes,
		})
	}
	writeJSON(w, http.StatusOK, updated)
}

func (s *Server) embedLocalFileMetadata(w http.ResponseWriter, r *http.Request) {
	var request struct {
		Path        string `json:"path"`
		Title       string `json:"title"`
		Artist      string `json:"artist"`
		Album       string `json:"album"`
		EmbedCover  bool   `json:"embedCover"`
		TrackPath   string `json:"trackPath"`
		CoverURL    string `json:"coverUrl"`
		CoverSource string `json:"coverSource"`
	}
	if err := decodeJSON(r, &request); err != nil {
		writeError(w, http.StatusBadRequest, "invalid_json", err.Error())
		return
	}
	path := strings.TrimSpace(request.Path)
	if path == "" {
		writeError(w, http.StatusBadRequest, "invalid_path", "A file path is required")
		return
	}
	if !mediafile.SupportedFormat(filepath.Ext(path)) {
		writeError(w, http.StatusBadRequest, "unsupported_format", "Only MP3, FLAC, and M4A tag writing are supported")
		return
	}
	info, err := os.Stat(path)
	if err != nil || info.IsDir() {
		writeError(w, http.StatusBadRequest, "invalid_path", "Target file does not exist")
		return
	}
	title := strings.TrimSpace(request.Title)
	if title == "" {
		writeError(w, http.StatusBadRequest, "metadata_invalid", "Track title is required")
		return
	}
	ctx, cancel := context.WithTimeout(r.Context(), 60*time.Second)
	defer cancel()
	size, coverEmbedded, err := s.embedFileMetadata(
		ctx, path,
		mediafile.Metadata{
			Title: title, Artist: strings.TrimSpace(request.Artist),
			Album: strings.TrimSpace(request.Album),
		},
		request.EmbedCover, request.TrackPath, request.CoverURL, request.CoverSource,
	)
	if err != nil {
		if errors.Is(err, os.ErrNotExist) {
			writeError(w, http.StatusNotFound, "file_not_found", err.Error())
			return
		}
		writeError(w, http.StatusBadRequest, "tag_write_failed", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"size": size, "coverEmbedded": coverEmbedded,
	})
}
