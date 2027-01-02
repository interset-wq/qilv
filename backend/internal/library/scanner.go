package library

import (
	"context"
	"errors"
	"net/url"
	"os"
	"path/filepath"
	"strings"
	"time"

	"github.com/dhowden/tag"
	"github.com/interset-wq/qilv/backend/internal/covers"
	"github.com/interset-wq/qilv/backend/internal/storage"
)

var audioFormats = map[string]bool{
	".aac": true, ".aiff": true, ".flac": true, ".m4a": true,
	".mp3": true, ".ogg": true, ".opus": true, ".wav": true, ".wma": true,
}

type Scanner struct {
	store  *storage.Store
	covers *covers.Service
}

func NewScanner(store *storage.Store) *Scanner {
	return &Scanner{store: store, covers: covers.New(store.DataDir())}
}

func (s *Scanner) AddRoot(ctx context.Context, path string) (storage.Root, error) {
	path = strings.TrimSpace(path)
	if path == "" {
		return storage.Root{}, errors.New("directory path is required")
	}
	absolute, err := filepath.Abs(path)
	if err != nil {
		return storage.Root{}, err
	}
	info, err := os.Stat(absolute)
	if err != nil {
		return storage.Root{}, err
	}
	if !info.IsDir() {
		return storage.Root{}, errors.New("library root must be a directory")
	}
	return s.store.AddRoot(ctx, filepath.Clean(absolute))
}

func (s *Scanner) Scan(ctx context.Context, path string) (int, error) {
	root, err := s.AddRoot(ctx, path)
	if err != nil {
		return 0, err
	}
	count := 0
	keep := make([]string, 0)
	incomplete := false
	walkErr := filepath.WalkDir(root.Path, func(path string, entry os.DirEntry, walkErr error) error {
		if ctx.Err() != nil {
			return ctx.Err()
		}
		if walkErr != nil {
			incomplete = true
			return nil
		}
		if entry.IsDir() {
			if path != root.Path && strings.HasPrefix(entry.Name(), ".") {
				return filepath.SkipDir
			}
			return nil
		}
		if !audioFormats[strings.ToLower(filepath.Ext(path))] {
			return nil
		}
		info, err := entry.Info()
		if err != nil || !info.Mode().IsRegular() {
			return nil
		}
		track := s.readTrack(path, info)
		if err := s.store.UpsertTrack(ctx, track); err != nil {
			return err
		}
		keep = append(keep, path)
		count++
		return nil
	})
	if walkErr != nil {
		return count, walkErr
	}
	// Remove indexed files that disappeared from this root. Skip pruning when
	// parts of the tree could not be read so temporary permission or I/O
	// problems do not silently drop tracks.
	if !incomplete && ctx.Err() == nil {
		if _, err := s.store.PruneTracks(ctx, root.Path, keep); err != nil {
			return count, err
		}
	}
	return count, nil
}

func (s *Scanner) Import(ctx context.Context, rootURI string, tracks []storage.Track) (int, error) {
	rootURI = strings.TrimSpace(rootURI)
	root, err := url.Parse(rootURI)
	if err != nil || root.Scheme != "content" || root.Host == "" {
		return 0, errors.New("a valid Android content directory is required")
	}
	if len(tracks) > 100 {
		return 0, errors.New("an import batch cannot exceed 100 tracks")
	}
	for index := range tracks {
		track := &tracks[index]
		trackURI, parseErr := url.Parse(strings.TrimSpace(track.Path))
		if parseErr != nil || trackURI.Scheme != "content" || trackURI.Host != root.Host {
			return 0, errors.New("track URI must belong to the selected content provider")
		}
		track.Format = strings.TrimPrefix(strings.ToLower(strings.TrimSpace(track.Format)), ".")
		if !audioFormats["."+track.Format] {
			return 0, errors.New("unsupported audio format")
		}
		filename := strings.TrimSpace(track.Filename)
		if filename == "" {
			filename = filenameFromPath(track.Path)
		}
		track.Title, track.Artist, track.Album = NormalizeTrackMetadata(
			track.Title, track.Artist, track.Album, filename,
		)
		track.Filename = ""
		if track.Size < 0 {
			return 0, errors.New("track size cannot be negative")
		}
		if track.Title == "" {
			return 0, errors.New("track title is required")
		}
	}
	if _, err := s.store.AddRoot(ctx, rootURI); err != nil {
		return 0, err
	}
	for _, track := range tracks {
		if err := s.store.UpsertTrack(ctx, track); err != nil {
			return 0, err
		}
	}
	return len(tracks), nil
}

func (s *Scanner) ScanRoots(ctx context.Context) (int, error) {
	roots, err := s.store.Roots(ctx)
	if err != nil {
		return 0, err
	}
	total := 0
	for _, root := range roots {
		count, err := s.Scan(ctx, root.Path)
		if err != nil {
			return total, err
		}
		total += count
	}
	return total, nil
}

func (s *Scanner) readTrack(path string, info os.FileInfo) storage.Track {
	filename := filepath.Base(path)
	track := storage.Track{
		Path:   path,
		Format: strings.TrimPrefix(strings.ToLower(filepath.Ext(path)), "."),
		Size:   info.Size(), UpdatedAt: info.ModTime().UTC().Truncate(time.Second),
	}
	file, err := os.Open(path)
	if err != nil {
		track.Title, track.Artist, track.Album = NormalizeTrackMetadata("", "", "", filename)
		s.saveSidecarCover(path)
		return track
	}
	metadata, readErr := tag.ReadFrom(file)
	_ = file.Close()
	if readErr != nil {
		track.Title, track.Artist, track.Album = NormalizeTrackMetadata("", "", "", filename)
		s.saveSidecarCover(path)
		return track
	}
	track.Title, track.Artist, track.Album = NormalizeTrackMetadata(
		metadata.Title(), metadata.Artist(), metadata.Album(), filename,
	)
	saved := false
	if picture := metadata.Picture(); picture != nil && len(picture.Data) > 0 {
		saved = s.covers.SaveLocal(path, picture.Data) == nil
	}
	if !saved {
		s.saveSidecarCover(path)
	}
	return track
}

func (s *Scanner) saveSidecarCover(trackPath string) {
	dir := filepath.Dir(trackPath)
	entries, err := os.ReadDir(dir)
	if err != nil {
		return
	}
	byLower := make(map[string]string, len(entries))
	for _, entry := range entries {
		if !entry.IsDir() {
			byLower[strings.ToLower(entry.Name())] = entry.Name()
		}
	}
	base := strings.ToLower(strings.TrimSuffix(filepath.Base(trackPath), filepath.Ext(trackPath)))
	candidates := []string{
		base + ".jpg", base + ".jpeg", base + ".png", base + ".webp",
		"cover.jpg", "cover.jpeg", "cover.png", "cover.webp",
		"folder.jpg", "folder.jpeg", "folder.png", "folder.webp",
		"front.jpg", "front.png", "album.jpg", "album.png",
	}
	for _, candidate := range candidates {
		name, ok := byLower[candidate]
		if !ok {
			continue
		}
		path := filepath.Join(dir, name)
		info, err := os.Stat(path)
		if err != nil || info.IsDir() || info.Size() <= 0 || info.Size() > 8<<20 {
			continue
		}
		data, err := os.ReadFile(path)
		if err == nil && len(data) > 0 && s.covers.SaveLocal(trackPath, data) == nil {
			return
		}
	}
}
