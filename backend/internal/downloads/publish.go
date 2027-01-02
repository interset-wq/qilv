package downloads

import (
	"errors"
	"os"
	"path/filepath"
	"strings"
	"time"
)

// Publish records the public library location of a completed download, marks
// duplicate jobs referencing the same staged file as published as well, and
// removes the private staged copy after the caller has copied it out.
func (m *Manager) Publish(id, uri, publicPath string) (Job, error) {
	uri = strings.TrimSpace(uri)
	if uri == "" {
		return Job{}, errors.New("public media URI is required")
	}
	m.mu.Lock()
	job, ok := m.jobs[id]
	if !ok {
		m.mu.Unlock()
		return Job{}, ErrNotFound
	}
	if job.Status != StatusCompleted {
		m.mu.Unlock()
		return *job, ErrNotCompleted
	}
	local := strings.TrimSpace(job.FilePath)
	if job.PublicURI == "" {
		now := time.Now().UTC()
		publicPath = strings.TrimSpace(publicPath)
		for _, other := range m.jobs {
			if other.Status != StatusCompleted || other.PublicURI != "" {
				continue
			}
			if other.ID != job.ID &&
				(local == "" || filepath.Clean(other.FilePath) != filepath.Clean(local)) {
				continue
			}
			other.PublicURI = uri
			other.PublicPath = publicPath
			other.UpdatedAt = now
		}
		if job.finalPath != "" {
			delete(m.reserved, filepath.Clean(job.finalPath))
		}
		job.finalPath = ""
		job.partPath = ""
		m.persistLocked()
	}
	copied := *job
	m.mu.Unlock()
	if local != "" && m.insideDir(local) {
		_ = os.Remove(local)
	}
	return copied, nil
}

func fileExists(path string) bool {
	if strings.TrimSpace(path) == "" {
		return false
	}
	_, err := os.Stat(path)
	return err == nil
}
