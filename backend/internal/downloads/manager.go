package downloads

import (
	"context"
	"crypto/rand"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"sort"
	"strconv"
	"strings"
	"sync"
	"time"
)

const (
	StatusQueued      = "queued"
	StatusDownloading = "downloading"
	StatusPaused      = "paused"
	StatusCompleted   = "completed"
	StatusFailed      = "failed"
)

var (
	ErrNotFound     = errors.New("download not found")
	ErrNotActive    = errors.New("download is not active")
	ErrNotPaused    = errors.New("download is not paused")
	ErrNotResumable = errors.New("download cannot be resumed")
	ErrNotCompleted = errors.New("download is not completed")
	ErrFileMissing  = errors.New("download file is missing")
)

// Job describes one online download. Provider cookies and stream URLs are
// deliberately not persisted or returned in job listings.
type Job struct {
	ID               string    `json:"id"`
	Source           string    `json:"source"`
	SongID           string    `json:"songId"`
	Name             string    `json:"name"`
	Artist           string    `json:"artist"`
	Album            string    `json:"album"`
	Quality          string    `json:"quality"`
	Format           string    `json:"format"`
	Status           string    `json:"status"`
	Bytes            int64     `json:"bytes"`
	Total            int64     `json:"total"`
	FilePath         string    `json:"filePath,omitempty"`
	PublicURI        string    `json:"publicUri,omitempty"`
	PublicPath       string    `json:"publicPath,omitempty"`
	Checksum         string    `json:"checksum,omitempty"`
	Duplicate        bool      `json:"duplicate,omitempty"`
	DuplicateOf      string    `json:"duplicateOf,omitempty"`
	Error            string    `json:"error,omitempty"`
	ErrorCode        string    `json:"errorCode,omitempty"`
	Resumable        bool      `json:"resumable"`
	CreatedAt        time.Time `json:"createdAt"`
	UpdatedAt        time.Time `json:"updatedAt"`
	TargetFormat     string    `json:"targetFormat,omitempty"`
	CoverURL         string    `json:"coverUrl,omitempty"`
	EmbedCover       bool      `json:"embedCover"`
	MetadataEmbedded bool      `json:"metadataEmbedded,omitempty"`

	downloadURL      string
	finalPath        string
	partPath         string
	filenameTemplate string
}

// Request is the validated input needed to enqueue a download.
type Request struct {
	Source           string
	SongID           string
	Name             string
	Artist           string
	Album            string
	Quality          string
	Format           string
	URL              string
	CoverURL         string
	FilenameTemplate string
	TargetFormat     string
	EmbedCover       *bool
}

// Manager owns download state, files, and pause/resume controls.
type Manager struct {
	mu          sync.Mutex
	wg          sync.WaitGroup
	closed      bool
	dir         string
	client      *http.Client
	jobs        map[string]*Job
	cancels     map[string]context.CancelFunc
	done        map[string]chan struct{}
	reserved    map[string]bool
	lastPersist map[string]time.Time
	onComplete  func(Job)
}

// SetOnComplete registers a callback invoked after a download finishes and
// its file is ready on disk.
func (m *Manager) SetOnComplete(callback func(Job)) {
	m.mu.Lock()
	m.onComplete = callback
	m.mu.Unlock()
}

func (m *Manager) notifyComplete(job Job) {
	m.mu.Lock()
	callback := m.onComplete
	m.mu.Unlock()
	if callback != nil {
		callback(job)
	}
}

// NewManager creates or loads a download directory. Interrupted jobs from a
// previous process are marked failed because stream URLs expire quickly.
func NewManager(dir string) (*Manager, error) {
	dir = filepath.Clean(dir)
	if err := os.MkdirAll(dir, 0o700); err != nil {
		return nil, fmt.Errorf("create downloads directory: %w", err)
	}
	m := &Manager{
		dir: dir, client: &http.Client{Timeout: 0},
		jobs: map[string]*Job{}, cancels: map[string]context.CancelFunc{},
		done: map[string]chan struct{}{}, reserved: map[string]bool{},
		lastPersist: map[string]time.Time{},
	}
	if err := m.load(); err != nil {
		return nil, err
	}
	m.cleanupStaleParts()
	return m, nil
}

func (m *Manager) cleanupStaleParts() {
	entries, err := os.ReadDir(m.dir)
	if err != nil {
		return
	}
	for _, entry := range entries {
		if !entry.IsDir() && strings.HasSuffix(entry.Name(), ".part") {
			_ = os.Remove(filepath.Join(m.dir, entry.Name()))
		}
	}
}

// Dir returns the directory that holds downloaded files and job metadata.
func (m *Manager) Dir() string { return m.dir }

func (m *Manager) load() error {
	data, err := os.ReadFile(filepath.Join(m.dir, "jobs.json"))
	if errors.Is(err, os.ErrNotExist) {
		return nil
	}
	if err != nil {
		return fmt.Errorf("read download jobs: %w", err)
	}
	var jobs []*Job
	if err := json.Unmarshal(data, &jobs); err != nil {
		return fmt.Errorf("decode download jobs: %w", err)
	}
	now := time.Now().UTC()
	for _, job := range jobs {
		if job == nil {
			continue
		}
		job.TargetFormat = normalizeTargetFormat(job.TargetFormat)
		if job.Status == StatusQueued || job.Status == StatusDownloading || job.Status == StatusPaused {
			job.Status = StatusFailed
			job.Error = "Interrupted by app restart; start a new download."
			job.ErrorCode = "download_interrupted"
			job.UpdatedAt = now
		}
		if job.FilePath != "" {
			m.reserved[filepath.Clean(job.FilePath)] = true
		}
		m.jobs[job.ID] = job
	}
	return nil
}

// List returns jobs newest first.
func (m *Manager) List() []Job {
	m.mu.Lock()
	defer m.mu.Unlock()
	jobs := make([]Job, 0, len(m.jobs))
	for _, job := range m.jobs {
		jobs = append(jobs, *job)
	}
	sort.Slice(jobs, func(i, j int) bool {
		if jobs[i].CreatedAt.Equal(jobs[j].CreatedAt) {
			return jobs[i].ID > jobs[j].ID
		}
		return jobs[i].CreatedAt.After(jobs[j].CreatedAt)
	})
	return jobs
}

// Get returns a copy of one job.
func (m *Manager) Get(id string) (Job, bool) {
	m.mu.Lock()
	defer m.mu.Unlock()
	job, ok := m.jobs[id]
	if !ok {
		return Job{}, false
	}
	return *job, true
}

// OpenFile opens a completed download's file for reading. Only files stored
// inside the download manager directory are ever served.
func (m *Manager) OpenFile(id string) (Job, *os.File, error) {
	m.mu.Lock()
	job, ok := m.jobs[id]
	var copied Job
	if ok {
		copied = *job
	}
	m.mu.Unlock()
	if !ok {
		return Job{}, nil, ErrNotFound
	}
	if copied.Status != StatusCompleted || copied.FilePath == "" {
		return copied, nil, ErrNotCompleted
	}
	if !m.insideDir(copied.FilePath) {
		return copied, nil, ErrFileMissing
	}
	file, err := os.Open(copied.FilePath)
	if err != nil {
		if errors.Is(err, os.ErrNotExist) {
			return copied, nil, ErrFileMissing
		}
		return copied, nil, err
	}
	return copied, file, nil
}

// Enqueue registers a job and starts downloading in the background.
func (m *Manager) Enqueue(req Request) (Job, error) {
	req.Source = strings.TrimSpace(req.Source)
	req.SongID = strings.TrimSpace(req.SongID)
	req.Name = strings.TrimSpace(req.Name)
	req.URL = strings.TrimSpace(req.URL)
	if req.Source == "" || req.SongID == "" || req.URL == "" {
		return Job{}, errors.New("source, song id, and stream URL are required")
	}
	if req.Name == "" {
		req.Name = req.SongID
	}
	if strings.TrimSpace(req.Quality) == "" {
		req.Quality = "auto"
	}
	req.Format = sanitizeFormat(req.Format)

	m.mu.Lock()
	for _, existing := range m.jobs {
		if existing.Status == StatusCompleted && !existing.Duplicate &&
			existing.Source == req.Source && existing.SongID == req.SongID &&
			existing.Quality == req.Quality &&
			(existing.PublicURI != "" || existing.FilePath != "") {
			if existing.PublicURI != "" || fileExists(existing.FilePath) {
				copied := *existing
				copied.Duplicate = true
				m.mu.Unlock()
				return copied, nil
			}
		}
	}
	id, err := randomID()
	if err != nil {
		m.mu.Unlock()
		return Job{}, err
	}
	now := time.Now().UTC()
	embedCover := true
	if req.EmbedCover != nil {
		embedCover = *req.EmbedCover
	}
	job := &Job{
		ID: id, Source: req.Source, SongID: req.SongID, Name: req.Name,
		Artist: strings.TrimSpace(req.Artist), Album: strings.TrimSpace(req.Album),
		Quality: req.Quality, Format: req.Format, Status: StatusQueued,
		CreatedAt: now, UpdatedAt: now, downloadURL: req.URL,
		CoverURL:         strings.TrimSpace(req.CoverURL),
		filenameTemplate: req.FilenameTemplate,
		TargetFormat:     normalizeTargetFormat(req.TargetFormat),
		EmbedCover:       embedCover,
	}
	m.jobs[id] = job
	m.persistLocked()
	copied := *job
	m.mu.Unlock()
	m.startJob(id)
	return copied, nil
}

// Pause stops an active download while keeping the partial file for resume.
func (m *Manager) Pause(id string) (Job, error) {
	m.mu.Lock()
	job, ok := m.jobs[id]
	if !ok {
		m.mu.Unlock()
		return Job{}, ErrNotFound
	}
	if job.Status != StatusDownloading && job.Status != StatusQueued {
		m.mu.Unlock()
		return Job{}, ErrNotActive
	}
	job.Status = StatusPaused
	job.UpdatedAt = time.Now().UTC()
	cancel := m.cancels[id]
	done := m.done[id]
	m.persistLocked()
	copied := *job
	m.mu.Unlock()
	if cancel != nil {
		cancel()
	}
	if done != nil {
		select {
		case <-done:
		case <-time.After(5 * time.Second):
		}
	}
	m.mu.Lock()
	if current, exists := m.jobs[id]; exists {
		copied = *current
	}
	m.mu.Unlock()
	return copied, nil
}

// Resume restarts a paused download, using HTTP Range when the provider
// supports it and restarting from zero otherwise.
func (m *Manager) Resume(id string) (Job, error) {
	m.mu.Lock()
	job, ok := m.jobs[id]
	if !ok {
		m.mu.Unlock()
		return Job{}, ErrNotFound
	}
	if job.Status != StatusPaused {
		m.mu.Unlock()
		return Job{}, ErrNotPaused
	}
	if job.downloadURL == "" {
		m.mu.Unlock()
		return Job{}, ErrNotResumable
	}
	if _, busy := m.done[id]; busy {
		m.mu.Unlock()
		return Job{}, ErrNotActive
	}
	job.Status = StatusQueued
	job.Error = ""
	job.ErrorCode = ""
	job.UpdatedAt = time.Now().UTC()
	m.persistLocked()
	copied := *job
	m.mu.Unlock()
	m.startJob(id)
	return copied, nil
}

// Remove cancels an active job and deletes its downloaded file or partial
// file. Only files inside the manager directory are ever removed.
func (m *Manager) Remove(id string) error {
	m.mu.Lock()
	job, ok := m.jobs[id]
	if !ok {
		m.mu.Unlock()
		return ErrNotFound
	}
	cancel := m.cancels[id]
	done := m.done[id]
	removePaths := []string{}
	if job.partPath != "" {
		removePaths = append(removePaths, job.partPath)
	}
	if job.finalPath != "" {
		delete(m.reserved, filepath.Clean(job.finalPath))
		if m.insideDir(job.finalPath) {
			removePaths = append(removePaths, job.finalPath)
		}
	}
	if job.FilePath != "" && m.insideDir(job.FilePath) {
		removePaths = append(removePaths, job.FilePath)
	}
	delete(m.jobs, id)
	m.persistLocked()
	m.mu.Unlock()
	if cancel != nil {
		cancel()
	}
	if done != nil {
		select {
		case <-done:
		case <-time.After(5 * time.Second):
		}
	}
	for _, path := range removePaths {
		if m.insideDir(path) {
			_ = os.Remove(path)
		}
	}
	return nil
}

// Close cancels active transfers and waits for all workers, including workers
// that were queued just before shutdown, to finish.
func (m *Manager) Close() {
	m.mu.Lock()
	m.closed = true
	cancels := make([]context.CancelFunc, 0, len(m.cancels))
	for _, cancel := range m.cancels {
		cancels = append(cancels, cancel)
	}
	m.mu.Unlock()
	for _, cancel := range cancels {
		if cancel != nil {
			cancel()
		}
	}
	m.wg.Wait()
}

func (m *Manager) startJob(id string) {
	m.mu.Lock()
	if m.closed {
		m.mu.Unlock()
		return
	}
	m.wg.Add(1)
	m.mu.Unlock()
	go func() {
		defer m.wg.Done()
		m.run(id)
	}()
}

func (m *Manager) insideDir(path string) bool {
	rel, err := filepath.Rel(m.dir, filepath.Clean(path))
	return err == nil && rel != ".." && !strings.HasPrefix(rel, ".."+string(filepath.Separator))
}

func (m *Manager) run(id string) {
	m.mu.Lock()
	job, ok := m.jobs[id]
	if !ok || job.Status == StatusPaused {
		m.mu.Unlock()
		return
	}
	done := make(chan struct{})
	m.done[id] = done
	ctx, cancel := context.WithCancel(context.Background())
	m.cancels[id] = cancel
	job.Status = StatusDownloading
	job.Error = ""
	job.ErrorCode = ""
	job.UpdatedAt = time.Now().UTC()
	if job.finalPath == "" {
		job.finalPath = m.uniqueFinalPathLocked(job)
		job.partPath = job.finalPath + ".part"
	}
	finalPath := job.finalPath
	partPath := job.partPath
	url := job.downloadURL
	m.persistLocked()
	m.mu.Unlock()

	defer func() {
		cancel()
		m.mu.Lock()
		if m.cancels[id] != nil {
			delete(m.cancels, id)
		}
		delete(m.done, id)
		delete(m.lastPersist, id)
		m.mu.Unlock()
		close(done)
	}()

	reqCtx, reqCancel := context.WithCancel(ctx)
	defer reqCancel()

	offset := int64(0)
	appendMode := false
	if info, err := os.Stat(partPath); err == nil && info.Size() > 0 {
		offset = info.Size()
		appendMode = true
	}
	request, err := http.NewRequestWithContext(reqCtx, http.MethodGet, url, nil)
	if err != nil {
		m.fail(id, partPath, "invalid stream URL: "+err.Error(), "download_failed")
		return
	}
	request.Header.Set("User-Agent", "QILV/1.6 (local music app)")
	if offset > 0 {
		request.Header.Set("Range", "bytes="+strconv.FormatInt(offset, 10)+"-")
	}
	response, err := m.client.Do(request)
	if err != nil {
		m.handleTransferError(id, partPath, err)
		return
	}
	defer response.Body.Close()

	var total int64
	switch {
	case response.StatusCode == http.StatusPartialContent:
		total = parseContentRangeTotal(response.Header.Get("Content-Range"))
		if total <= 0 && response.ContentLength > 0 {
			total = offset + response.ContentLength
		}
		m.updateJob(id, func(job *Job) {
			job.Bytes = offset
			job.Total = total
			job.Resumable = true
		})
	case response.StatusCode == http.StatusOK:
		offset = 0
		appendMode = false
		total = response.ContentLength
		resumable := strings.Contains(strings.ToLower(response.Header.Get("Accept-Ranges")), "bytes")
		m.updateJob(id, func(job *Job) {
			job.Bytes = 0
			job.Total = total
			job.Resumable = resumable
		})
	case response.StatusCode == http.StatusRequestedRangeNotSatisfiable && offset > 0:
		// Server rejected the range: restart from zero next time.
		_ = os.Remove(partPath)
		m.fail(id, "", "Range request rejected; start a new download.", "download_failed")
		return
	default:
		detail, _ := io.ReadAll(io.LimitReader(response.Body, 512))
		message := strings.TrimSpace(string(detail))
		if message == "" {
			message = response.Status
		}
		_ = os.Remove(partPath)
		m.fail(id, "", fmt.Sprintf("download failed: HTTP %d: %s", response.StatusCode, message), "download_failed")
		return
	}

	flags := os.O_CREATE | os.O_WRONLY
	if appendMode {
		flags |= os.O_APPEND
	} else {
		flags |= os.O_TRUNC
	}
	file, err := os.OpenFile(partPath, flags, 0o600)
	if err != nil {
		m.fail(id, "", "open partial file: "+err.Error(), "download_failed")
		return
	}
	hasher := sha256.New()
	if appendMode && offset > 0 {
		prefix, prefixErr := os.Open(partPath)
		if prefixErr != nil {
			_ = file.Close()
			m.fail(id, partPath, "read partial file: "+prefixErr.Error(), "download_failed")
			return
		}
		_, copyErr := io.Copy(hasher, prefix)
		_ = prefix.Close()
		if copyErr != nil {
			_ = file.Close()
			m.fail(id, partPath, "hash partial file: "+copyErr.Error(), "download_failed")
			return
		}
	}
	buffer := make([]byte, 32*1024)
	written := offset
	for {
		n, readErr := response.Body.Read(buffer)
		if n > 0 {
			if _, writeErr := file.Write(buffer[:n]); writeErr != nil {
				_ = file.Close()
				m.fail(id, partPath, "write download: "+writeErr.Error(), "download_failed")
				return
			}
			_, _ = hasher.Write(buffer[:n])
			written += int64(n)
			m.progress(id, written)
		}
		if readErr == io.EOF {
			break
		}
		if readErr != nil {
			_ = file.Close()
			m.handleTransferError(id, partPath, readErr)
			return
		}
	}
	if err := file.Sync(); err != nil {
		_ = file.Close()
		m.fail(id, partPath, "flush download: "+err.Error(), "download_failed")
		return
	}
	if err := file.Close(); err != nil {
		m.fail(id, partPath, "close download: "+err.Error(), "download_failed")
		return
	}
	checksum := hex.EncodeToString(hasher.Sum(nil))
	detectedFormat := detectAudioFormat(partPath)

	m.mu.Lock()
	current, exists := m.jobs[id]
	if !exists {
		m.mu.Unlock()
		_ = os.Remove(partPath)
		return
	}
	if detectedFormat != "" && detectedFormat != sanitizeFormat(current.Format) {
		delete(m.reserved, filepath.Clean(finalPath))
		current.Format = detectedFormat
		current.partPath = partPath
		finalPath = m.uniqueFinalPathLocked(current)
		current.finalPath = finalPath
	}
	duplicateOf := ""
	for _, other := range m.jobs {
		if other.ID == id || other.Status != StatusCompleted || other.Checksum != checksum {
			continue
		}
		if _, statErr := os.Stat(other.FilePath); statErr == nil {
			duplicateOf = other.ID
			break
		}
	}
	if duplicateOf != "" {
		other := m.jobs[duplicateOf]
		_ = os.Remove(partPath)
		delete(m.reserved, filepath.Clean(finalPath))
		current.Status = StatusCompleted
		current.Bytes = other.Bytes
		current.Total = other.Bytes
		current.FilePath = other.FilePath
		current.Format = other.Format
		current.Checksum = checksum
		current.Duplicate = true
		current.DuplicateOf = duplicateOf
		current.UpdatedAt = time.Now().UTC()
		m.persistLocked()
		completed := *current
		m.mu.Unlock()
		m.notifyComplete(completed)
		return
	}
	m.mu.Unlock()
	if err := os.Rename(partPath, finalPath); err != nil {
		m.fail(id, partPath, "finalize download: "+err.Error(), "download_failed")
		return
	}
	info, _ := os.Stat(finalPath)
	finalSize := written
	if info != nil {
		finalSize = info.Size()
	}
	m.mu.Lock()
	current, exists = m.jobs[id]
	if !exists {
		m.mu.Unlock()
		_ = os.Remove(finalPath)
		return
	}
	current.Status = StatusCompleted
	current.Bytes = finalSize
	current.Total = finalSize
	current.FilePath = finalPath
	current.Checksum = checksum
	current.Duplicate = false
	current.DuplicateOf = ""
	current.Error = ""
	current.ErrorCode = ""
	current.UpdatedAt = time.Now().UTC()
	m.persistLocked()
	completed := *current
	m.mu.Unlock()
	m.notifyComplete(completed)
}

func (m *Manager) progress(id string, written int64) {
	m.mu.Lock()
	defer m.mu.Unlock()
	job, ok := m.jobs[id]
	if !ok || job.Status != StatusDownloading {
		return
	}
	job.Bytes = written
	job.UpdatedAt = time.Now().UTC()
	now := time.Now()
	if last, ok := m.lastPersist[id]; !ok || now.Sub(last) >= 250*time.Millisecond {
		m.lastPersist[id] = now
		m.persistLocked()
	}
}

func (m *Manager) updateJob(id string, mutate func(*Job)) {
	m.mu.Lock()
	defer m.mu.Unlock()
	job, ok := m.jobs[id]
	if !ok || job.Status != StatusDownloading {
		return
	}
	mutate(job)
	job.UpdatedAt = time.Now().UTC()
	m.persistLocked()
}

func (m *Manager) handleTransferError(id, partPath string, err error) {
	m.mu.Lock()
	job, exists := m.jobs[id]
	if !exists {
		m.mu.Unlock()
		_ = os.Remove(partPath)
		return
	}
	if job.Status == StatusPaused {
		m.mu.Unlock()
		return
	}
	if errors.Is(err, context.Canceled) {
		m.mu.Unlock()
		return
	}
	m.mu.Unlock()
	if partPath != "" {
		_ = os.Remove(partPath)
	}
	m.fail(id, "", "download interrupted: "+err.Error(), "download_failed")
}

func (m *Manager) fail(id, partPath, message, code string) {
	if partPath != "" {
		m.mu.Lock()
		job, ok := m.jobs[id]
		if ok && job.Status == StatusPaused {
			m.mu.Unlock()
			return
		}
		m.mu.Unlock()
		_ = os.Remove(partPath)
	}
	m.mu.Lock()
	defer m.mu.Unlock()
	job, ok := m.jobs[id]
	if !ok {
		return
	}
	if job.Status == StatusPaused {
		return
	}
	job.Status = StatusFailed
	job.Error = message
	job.ErrorCode = code
	job.UpdatedAt = time.Now().UTC()
	if job.finalPath != "" {
		delete(m.reserved, filepath.Clean(job.finalPath))
	}
	m.persistLocked()
}

func normalizeTargetFormat(value string) string {
	format := strings.ToLower(strings.TrimSpace(value))
	format = strings.TrimPrefix(format, ".")
	switch format {
	case "mp3", "flac", "m4a":
		return format
	}
	return ""
}

func renderFilename(template string, job *Job) string {
	template = strings.TrimSpace(template)
	if template == "" {
		template = "{artist} - {title}"
	}
	values := map[string]string{
		"{title}":  job.Name,
		"{artist}": job.Artist,
		"{album}":  job.Album,
		"{id}":     job.SongID,
	}
	result := template
	for key, value := range values {
		result = strings.ReplaceAll(result, key, value)
	}
	result = strings.Join(strings.Fields(result), " ")
	result = strings.Trim(result, " -_.")
	return sanitizeName(result)
}

func (m *Manager) uniqueFinalPathLocked(job *Job) string {
	base := renderFilename(job.filenameTemplate, job)
	if strings.Trim(base, " -_") == "" {
		base = sanitizeName(job.SongID)
	}
	if base == "" {
		base = "track"
	}
	ext := sanitizeFormat(job.Format)
	for suffix := 1; ; suffix++ {
		name := base
		if suffix > 1 {
			name = fmt.Sprintf("%s (%d)", base, suffix)
		}
		candidate := filepath.Join(m.dir, name+"."+ext)
		if m.reserved[candidate] {
			continue
		}
		if _, err := os.Stat(candidate); err == nil {
			continue
		}
		m.reserved[candidate] = true
		return candidate
	}
}

// ReplaceFile swaps a completed job's file with a converted copy inside the
// download directory and updates its metadata.
func (m *Manager) ReplaceFile(id, newPath string) (Job, error) {
	newPath = filepath.Clean(strings.TrimSpace(newPath))
	if !m.insideDir(newPath) {
		return Job{}, errors.New("converted file must stay inside the download directory")
	}
	info, err := os.Stat(newPath)
	if err != nil || !info.Mode().IsRegular() {
		return Job{}, errors.New("converted file is missing")
	}
	m.mu.Lock()
	job, ok := m.jobs[id]
	if !ok {
		m.mu.Unlock()
		return Job{}, ErrNotFound
	}
	if job.Status != StatusCompleted {
		m.mu.Unlock()
		return Job{}, ErrNotActive
	}
	oldPath := job.FilePath
	oldClean := ""
	if oldPath != "" {
		oldClean = filepath.Clean(oldPath)
	}
	job.FilePath = newPath
	job.Format = sanitizeFormat(strings.TrimPrefix(filepath.Ext(newPath), "."))
	job.Bytes = info.Size()
	job.Total = info.Size()
	job.Checksum = ""
	job.MetadataEmbedded = true
	job.TargetFormat = ""
	job.UpdatedAt = time.Now().UTC()
	m.reserved[newPath] = true
	if oldClean != "" && oldClean != newPath {
		delete(m.reserved, oldClean)
	}
	m.persistLocked()
	copied := *job
	m.mu.Unlock()
	if oldClean != "" && oldClean != newPath && m.insideDir(oldClean) {
		_ = os.Remove(oldClean)
	}
	return copied, nil
}

// UpdateCompletedStats refreshes size/checksum and the metadata flag for a
// completed job after tags are embedded into its existing file.
func (m *Manager) UpdateCompletedStats(id string, size int64, checksum string, embedded bool) (Job, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	job, ok := m.jobs[id]
	if !ok {
		return Job{}, ErrNotFound
	}
	if size > 0 {
		job.Bytes = size
		job.Total = size
	}
	if checksum != "" {
		job.Checksum = checksum
	}
	if embedded {
		job.MetadataEmbedded = true
		job.TargetFormat = ""
	}
	job.UpdatedAt = time.Now().UTC()
	m.persistLocked()
	return *job, nil
}

func (m *Manager) persistLocked() {
	jobs := make([]*Job, 0, len(m.jobs))
	for _, job := range m.jobs {
		jobs = append(jobs, job)
	}
	sort.Slice(jobs, func(i, j int) bool { return jobs[i].CreatedAt.Before(jobs[j].CreatedAt) })
	data, err := json.MarshalIndent(jobs, "", "  ")
	if err != nil {
		return
	}
	target := filepath.Join(m.dir, "jobs.json")
	temp := target + ".tmp"
	if err := os.WriteFile(temp, data, 0o600); err != nil {
		return
	}
	if err := os.Rename(temp, target); err != nil {
		_ = os.Remove(temp)
	}
}

func parseContentRangeTotal(value string) int64 {
	value = strings.TrimSpace(value)
	if slash := strings.LastIndex(value, "/"); slash >= 0 {
		if total, err := strconv.ParseInt(value[slash+1:], 10, 64); err == nil {
			return total
		}
	}
	return 0
}

func sanitizeFormat(format string) string {
	format = strings.ToLower(strings.TrimSpace(strings.TrimPrefix(format, ".")))
	if format == "" {
		return "mp3"
	}
	for _, r := range format {
		if (r < 'a' || r > 'z') && (r < '0' || r > '9') {
			return "mp3"
		}
	}
	if len(format) > 5 {
		return "mp3"
	}
	return format
}

func sanitizeName(value string) string {
	var builder strings.Builder
	for _, r := range strings.TrimSpace(value) {
		switch {
		case r < 32 || strings.ContainsRune(`<>:"/\|?*`, r):
			builder.WriteRune('_')
		default:
			builder.WriteRune(r)
		}
	}
	result := strings.Trim(builder.String(), " .")
	runes := []rune(result)
	if len(runes) > 120 {
		result = string(runes[:120])
	}
	return strings.Trim(result, " .")
}

func randomID() (string, error) {
	bytes := make([]byte, 12)
	if _, err := rand.Read(bytes); err != nil {
		return "", err
	}
	return hex.EncodeToString(bytes), nil
}
