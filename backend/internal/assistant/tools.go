package assistant

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"time"
	"unicode"

	"github.com/guohuiyuan/music-lib/model"
	"github.com/interset-wq/qilv/backend/internal/sources"
	"github.com/interset-wq/qilv/backend/internal/storage"
)

const (
	maxToolArgsBytes    = 4 << 10
	maxToolResultBytes  = 16 << 10
	maxToolRounds       = 4
	maxToolQueryChars   = 200
	defaultOnlineLimit  = 5
	maxOnlineLimit      = 8
	onlineSettingKey    = "online.enabled"
	auditLogFileName    = "assistant_audit.jsonl"
	toolAllowedDenied   = "This tool is disabled by the user's assistant privacy settings."
	writeToolsMasterOff = "Write tools are disabled by default. The user must enable them and confirm each action."
)

// ToolFunction and ToolCall mirror the OpenAI-compatible function-calling wire
// format so the assistant can use any compatible provider.
type ToolFunction struct {
	Name      string `json:"name"`
	Arguments string `json:"arguments"`
}

type ToolCall struct {
	ID       string       `json:"id"`
	Type     string       `json:"type"`
	Function ToolFunction `json:"function"`
}

type ToolDef struct {
	Type     string          `json:"type"`
	Function ToolFunctionDef `json:"function"`
}

type ToolFunctionDef struct {
	Name        string         `json:"name"`
	Description string         `json:"description"`
	Parameters  map[string]any `json:"parameters"`
}

type toolSpec struct {
	def     ToolDef
	write   bool
	online  bool
	allowed []string
	summary func(args map[string]any) string
	exec    func(ctx context.Context, args map[string]any) (string, error)
}

// Toolbox exposes read-only and confirmation-gated write tools backed by the
// shared storage and music source services. File paths never appear in tool
// results, arguments, or audit entries.
type Toolbox struct {
	store         *storage.Store
	sources       *sources.Service
	onlineEnabled func(context.Context) bool
	audit         *auditLogger
}

func NewToolbox(store *storage.Store, sourceService *sources.Service, onlineEnabled func(context.Context) bool) *Toolbox {
	toolbox := &Toolbox{store: store, sources: sourceService, onlineEnabled: onlineEnabled}
	if store != nil {
		toolbox.audit = &auditLogger{path: filepath.Join(store.DataDir(), auditLogFileName)}
		if onlineEnabled == nil {
			toolbox.onlineEnabled = func(ctx context.Context) bool {
				value, err := store.Setting(ctx, onlineSettingKey)
				return err == nil && value == "true"
			}
		}
	}
	return toolbox
}

func (t *Toolbox) SetSourceService(sourceService *sources.Service) {
	t.sources = sourceService
}

func (t *Toolbox) SetOnlineChecker(check func(context.Context) bool) {
	t.onlineEnabled = check
}

func (t *Toolbox) specs() []toolSpec {
	return []toolSpec{
		{
			def: toolDef("library_search",
				"Search the local QILV music library. Returns matching tracks without file paths.",
				map[string]any{
					"type": "object",
					"properties": map[string]any{
						"query": map[string]any{"type": "string", "description": "Title, artist, album, or keyword."},
						"limit": map[string]any{"type": "integer", "minimum": 1, "maximum": 20},
					},
					"required": []string{"query"}, "additionalProperties": false,
				}),
			allowed: []string{"query", "limit"},
			exec:    t.librarySearch,
		},
		{
			def: toolDef("library_stats",
				"Return local library statistics: track, favorite, root, playlist, and duplicate-group counts.",
				map[string]any{"type": "object", "properties": map[string]any{}, "additionalProperties": false}),
			allowed: []string{},
			exec:    t.libraryStats,
		},
		{
			def: toolDef("playlist_inspect",
				"List local playlists or inspect tracks in one playlist by name.",
				map[string]any{
					"type": "object",
					"properties": map[string]any{
						"playlist": map[string]any{"type": "string", "description": "Optional playlist name."},
					},
					"additionalProperties": false,
				}),
			allowed: []string{"playlist"},
			exec:    t.playlistInspect,
		},
		{
			def: toolDef("duplicate_inspect",
				"Inspect detected duplicate-track groups in the local library without deleting anything.",
				map[string]any{"type": "object", "properties": map[string]any{}, "additionalProperties": false}),
			allowed: []string{},
			exec:    t.duplicateInspect,
		},
		{
			def: toolDef("local_lyrics",
				"Read the local .lrc sidecar lyrics for a library track. File paths are never returned.",
				map[string]any{
					"type": "object",
					"properties": map[string]any{
						"query": map[string]any{"type": "string", "description": "Track title or title and artist."},
					},
					"required": []string{"query"}, "additionalProperties": false,
				}),
			allowed: []string{"query"},
			exec:    t.localLyrics,
		},
		{
			def: toolDef("online_search",
				"Search online music catalogs through music-lib. Requires explicit online consent and tool permission. Metadata only; no stream URLs.",
				map[string]any{
					"type": "object",
					"properties": map[string]any{
						"query":   map[string]any{"type": "string"},
						"sources": map[string]any{"type": "array", "items": map[string]any{"type": "string"}},
						"limit":   map[string]any{"type": "integer", "minimum": 1, "maximum": maxOnlineLimit},
					},
					"required": []string{"query"}, "additionalProperties": false,
				}),
			online:  true,
			allowed: []string{"query", "sources", "limit"},
			exec:    t.onlineSearch,
		},
		{
			def: toolDef("remote_lyrics",
				"Look up lyrics from an online source. Requires online consent and tool permission. Use online_search first to get source and id.",
				map[string]any{
					"type": "object",
					"properties": map[string]any{
						"source": map[string]any{"type": "string"},
						"id":     map[string]any{"type": "string"},
						"title":  map[string]any{"type": "string"},
						"artist": map[string]any{"type": "string"},
					},
					"required": []string{"source", "id"}, "additionalProperties": false,
				}),
			online:  true,
			allowed: []string{"source", "id", "title", "artist"},
			exec:    t.remoteLyrics,
		},
		{
			def: toolDef("favorite_set",
				"Set a local track's favorite state. Requires write tools enabled and explicit user confirmation.",
				map[string]any{
					"type": "object",
					"properties": map[string]any{
						"query":    map[string]any{"type": "string", "description": "Track title or title and artist."},
						"favorite": map[string]any{"type": "boolean"},
					},
					"required": []string{"query", "favorite"}, "additionalProperties": false,
				}),
			write:   true,
			allowed: []string{"query", "favorite"},
			summary: func(args map[string]any) string {
				return fmt.Sprintf("Set favorite=%v for track matching %q", args["favorite"], stringArg(args, "query"))
			},
			exec: t.favoriteSet,
		},
		{
			def: toolDef("playlist_add",
				"Add a local track to an existing playlist. Requires write tools enabled and explicit user confirmation.",
				map[string]any{
					"type": "object",
					"properties": map[string]any{
						"playlist": map[string]any{"type": "string"},
						"query":    map[string]any{"type": "string", "description": "Track title or title and artist."},
					},
					"required": []string{"playlist", "query"}, "additionalProperties": false,
				}),
			write:   true,
			allowed: []string{"playlist", "query"},
			summary: func(args map[string]any) string {
				return fmt.Sprintf("Add track matching %q to playlist %q", stringArg(args, "query"), stringArg(args, "playlist"))
			},
			exec: t.playlistAdd,
		},
		{
			def: toolDef("playlist_remove",
				"Remove a local track from an existing playlist. Requires write tools enabled and explicit user confirmation.",
				map[string]any{
					"type": "object",
					"properties": map[string]any{
						"playlist": map[string]any{"type": "string"},
						"query":    map[string]any{"type": "string", "description": "Track title or title and artist."},
					},
					"required": []string{"playlist", "query"}, "additionalProperties": false,
				}),
			write:   true,
			allowed: []string{"playlist", "query"},
			summary: func(args map[string]any) string {
				return fmt.Sprintf("Remove track matching %q from playlist %q", stringArg(args, "query"), stringArg(args, "playlist"))
			},
			exec: t.playlistRemove,
		},
		{
			def: toolDef("metadata_edit",
				"Edit library-side display metadata for a track without modifying the audio file. Requires write tools enabled and explicit user confirmation.",
				map[string]any{
					"type": "object",
					"properties": map[string]any{
						"query":  map[string]any{"type": "string", "description": "Track title or title and artist."},
						"title":  map[string]any{"type": "string"},
						"artist": map[string]any{"type": "string"},
						"album":  map[string]any{"type": "string"},
					},
					"required": []string{"query"}, "additionalProperties": false,
				}),
			write:   true,
			allowed: []string{"query", "title", "artist", "album"},
			summary: func(args map[string]any) string {
				return fmt.Sprintf("Update library metadata for track matching %q", stringArg(args, "query"))
			},
			exec: t.metadataEdit,
		},
	}
}

func toolDef(name, description string, parameters map[string]any) ToolDef {
	return ToolDef{Type: "function", Function: ToolFunctionDef{
		Name: name, Description: description, Parameters: parameters,
	}}
}

func (t *Toolbox) findSpec(name string) (toolSpec, bool) {
	for _, spec := range t.specs() {
		if spec.def.Function.Name == name {
			return spec, true
		}
	}
	return toolSpec{}, false
}

func parseToolArgs(raw string) (map[string]any, error) {
	raw = strings.TrimSpace(raw)
	if raw == "" {
		return map[string]any{}, nil
	}
	if len(raw) > maxToolArgsBytes {
		return nil, errors.New("tool arguments exceed the size limit")
	}
	var args map[string]any
	if err := json.Unmarshal([]byte(raw), &args); err != nil {
		return nil, errors.New("tool arguments must be a JSON object")
	}
	if args == nil {
		args = map[string]any{}
	}
	return args, nil
}

func validateToolArgs(spec toolSpec, args map[string]any) error {
	allowed := map[string]bool{}
	for _, key := range spec.allowed {
		allowed[key] = true
	}
	for key := range args {
		if !allowed[key] {
			return fmt.Errorf("unknown argument %q", key)
		}
	}
	return nil
}

func stringArg(args map[string]any, key string) string {
	value, _ := args[key].(string)
	return strings.TrimSpace(value)
}

func boolArg(args map[string]any, key string) (bool, bool) {
	value, ok := args[key].(bool)
	return value, ok
}

func intArg(args map[string]any, key string, fallback int) int {
	switch value := args[key].(type) {
	case float64:
		return int(value)
	case int:
		return value
	case json.Number:
		parsed, err := value.Int64()
		if err == nil {
			return int(parsed)
		}
	}
	return fallback
}

func (t *Toolbox) checkOnline(ctx context.Context) error {
	if t.sources == nil {
		return errors.New("online catalog is unavailable in this build")
	}
	if t.onlineEnabled == nil || !t.onlineEnabled(ctx) {
		return errors.New("online features are disabled or the usage notice has not been accepted")
	}
	return nil
}

func (t *Toolbox) searchTracks(ctx context.Context, query string, limit int) ([]storage.Track, error) {
	if t.store == nil {
		return nil, errors.New("local library is unavailable")
	}
	query = strings.TrimSpace(query)
	if query == "" {
		return nil, errors.New("a non-empty search query is required")
	}
	if len([]rune(query)) > maxToolQueryChars {
		return nil, errors.New("search query is too long")
	}
	if limit <= 0 {
		limit = 10
	}
	if limit > 20 {
		limit = 20
	}
	return t.store.Tracks(ctx, query, limit)
}

func trackSummary(track storage.Track) map[string]any {
	return map[string]any{
		"title": track.Title, "artist": track.Artist, "album": track.Album,
		"format": track.Format, "duration": track.Duration, "favorite": track.Favorite,
	}
}

func (t *Toolbox) resolveTrack(ctx context.Context, query string) (storage.Track, error) {
	tracks, err := t.searchTracks(ctx, query, 20)
	if err != nil {
		return storage.Track{}, err
	}
	if len(tracks) == 0 {
		return storage.Track{}, errors.New("no library track matched the query")
	}
	needle := strings.ToLower(strings.TrimSpace(query))
	var exact []storage.Track
	for _, track := range tracks {
		title := strings.ToLower(strings.TrimSpace(track.Title))
		combined := strings.ToLower(strings.TrimSpace(track.Artist + " - " + track.Title))
		if title == needle || combined == needle || strings.ToLower(track.Artist+" "+track.Title) == needle {
			exact = append(exact, track)
		}
	}
	if len(exact) == 1 {
		return exact[0], nil
	}
	if len(tracks) == 1 && len(exact) == 0 {
		return tracks[0], nil
	}
	candidates := make([]string, 0, 5)
	source := exact
	if len(source) == 0 {
		source = tracks
	}
	for index, track := range source {
		if index >= 5 {
			break
		}
		label := track.Title
		if track.Artist != "" {
			label = track.Artist + " - " + label
		}
		candidates = append(candidates, label)
	}
	return storage.Track{}, fmt.Errorf("track match is ambiguous; please use a more specific title or artist. Candidates: %s", strings.Join(candidates, "; "))
}

func (t *Toolbox) librarySearch(ctx context.Context, args map[string]any) (string, error) {
	tracks, err := t.searchTracks(ctx, stringArg(args, "query"), intArg(args, "limit", 10))
	if err != nil {
		return "", err
	}
	results := make([]map[string]any, 0, len(tracks))
	for _, track := range tracks {
		results = append(results, trackSummary(track))
	}
	return marshalToolResult(map[string]any{"query": stringArg(args, "query"), "tracks": results})
}

func (t *Toolbox) libraryStats(ctx context.Context, args map[string]any) (string, error) {
	if t.store == nil {
		return "", errors.New("local library is unavailable")
	}
	summary, err := t.store.Summary(ctx)
	if err != nil {
		return "", errors.New("could not read library statistics")
	}
	playlists, err := t.store.Playlists(ctx)
	if err != nil {
		return "", errors.New("could not read playlists")
	}
	duplicates, err := t.store.Duplicates(ctx)
	if err != nil {
		return "", errors.New("could not inspect duplicates")
	}
	names := make([]map[string]any, 0, len(playlists))
	for index, playlist := range playlists {
		if index >= 20 {
			break
		}
		names = append(names, map[string]any{"name": playlist.Name, "trackCount": playlist.TrackCount})
	}
	return marshalToolResult(map[string]any{
		"tracks": summary.TrackCount, "favorites": summary.FavoriteCount,
		"roots": summary.RootCount, "playlists": len(playlists),
		"playlistItems": names, "duplicateGroups": len(duplicates),
	})
}

func (t *Toolbox) findPlaylist(ctx context.Context, name string) (storage.Playlist, error) {
	if t.store == nil {
		return storage.Playlist{}, errors.New("local library is unavailable")
	}
	playlists, err := t.store.Playlists(ctx)
	if err != nil {
		return storage.Playlist{}, errors.New("could not read playlists")
	}
	name = strings.TrimSpace(name)
	if name == "" {
		return storage.Playlist{}, errors.New("playlist name is required")
	}
	for _, playlist := range playlists {
		if strings.EqualFold(playlist.Name, name) {
			return playlist, nil
		}
	}
	names := make([]string, 0, 5)
	for index, playlist := range playlists {
		if index >= 5 {
			break
		}
		names = append(names, playlist.Name)
	}
	if len(names) == 0 {
		return storage.Playlist{}, errors.New("no local playlists exist")
	}
	return storage.Playlist{}, fmt.Errorf("playlist %q was not found. Existing playlists: %s", name, strings.Join(names, "; "))
}

func (t *Toolbox) playlistInspect(ctx context.Context, args map[string]any) (string, error) {
	if t.store == nil {
		return "", errors.New("local library is unavailable")
	}
	name := stringArg(args, "playlist")
	if name == "" {
		playlists, err := t.store.Playlists(ctx)
		if err != nil {
			return "", errors.New("could not read playlists")
		}
		items := make([]map[string]any, 0, len(playlists))
		for index, playlist := range playlists {
			if index >= 30 {
				break
			}
			items = append(items, map[string]any{"name": playlist.Name, "trackCount": playlist.TrackCount})
		}
		return marshalToolResult(map[string]any{"playlists": items})
	}
	playlist, err := t.findPlaylist(ctx, name)
	if err != nil {
		return "", err
	}
	tracks, err := t.store.PlaylistTracks(ctx, playlist.ID)
	if err != nil {
		return "", errors.New("could not read playlist tracks")
	}
	items := make([]map[string]any, 0, len(tracks))
	for index, track := range tracks {
		if index >= 100 {
			break
		}
		items = append(items, trackSummary(track))
	}
	return marshalToolResult(map[string]any{"playlist": playlist.Name, "trackCount": len(tracks), "tracks": items})
}

func (t *Toolbox) duplicateInspect(ctx context.Context, args map[string]any) (string, error) {
	if t.store == nil {
		return "", errors.New("local library is unavailable")
	}
	groups, err := t.store.Duplicates(ctx)
	if err != nil {
		return "", errors.New("could not inspect duplicates")
	}
	items := make([]map[string]any, 0, len(groups))
	for index, group := range groups {
		if index >= 10 {
			break
		}
		tracks := make([]map[string]any, 0, len(group))
		for _, track := range group {
			tracks = append(tracks, trackSummary(track))
		}
		items = append(items, map[string]any{"tracks": tracks})
	}
	return marshalToolResult(map[string]any{"groupCount": len(groups), "groups": items})
}

func (t *Toolbox) localLyrics(ctx context.Context, args map[string]any) (string, error) {
	track, err := t.resolveTrack(ctx, stringArg(args, "query"))
	if err != nil {
		return "", err
	}
	result := map[string]any{"title": track.Title, "artist": track.Artist, "found": false, "lyrics": ""}
	path := track.Path
	if !strings.HasPrefix(path, "content://") && filepath.IsAbs(path) {
		sidecar := strings.TrimSuffix(path, filepath.Ext(path)) + ".lrc"
		if info, statErr := os.Stat(sidecar); statErr == nil && !info.IsDir() && info.Size() <= 512*1024 {
			if content, readErr := os.ReadFile(sidecar); readErr == nil {
				result["found"] = true
				result["lyrics"] = truncateText(string(content), maxToolResultBytes/2)
			}
		}
	}
	return marshalToolResult(result)
}

func (t *Toolbox) onlineSearch(ctx context.Context, args map[string]any) (string, error) {
	if err := t.checkOnline(ctx); err != nil {
		return "", err
	}
	query := stringArg(args, "query")
	if query == "" {
		return "", errors.New("online search query is required")
	}
	if len([]rune(query)) > maxToolQueryChars {
		return "", errors.New("online search query is too long")
	}
	selected := []string{}
	if raw, ok := args["sources"]; ok {
		list, ok := raw.([]any)
		if !ok {
			return "", errors.New("sources must be an array of source ids")
		}
		for _, item := range list {
			id, _ := item.(string)
			id = strings.ToLower(strings.TrimSpace(id))
			if id == "" || !t.sources.HasSource(id) {
				return "", fmt.Errorf("unknown source %q", id)
			}
			if len(selected) >= 5 {
				return "", errors.New("too many sources requested")
			}
			selected = append(selected, id)
		}
	}
	limit := intArg(args, "limit", defaultOnlineLimit)
	if limit < 1 {
		limit = 1
	}
	if limit > maxOnlineLimit {
		limit = maxOnlineLimit
	}
	result := t.sources.SearchWithCredentials(ctx, query, selected, nil)
	groups := make([]map[string]any, 0, len(result.Groups))
	total := 0
	for _, group := range result.Groups {
		if total >= limit {
			break
		}
		entry := map[string]any{"source": group.Source, "name": group.Name}
		if group.Error != "" {
			entry["error"] = group.Error
		}
		songs := make([]map[string]any, 0, 3)
		for _, song := range group.Songs {
			if total >= limit {
				break
			}
			songs = append(songs, map[string]any{
				"source": group.Source, "id": song.ID, "title": song.Name,
				"artist": song.Artist, "album": song.Album, "duration": song.Duration,
			})
			total++
		}
		entry["songs"] = songs
		groups = append(groups, entry)
	}
	previewInfo := map[string]bool{}
	for _, info := range t.sources.Catalog() {
		previewInfo[info.ID] = info.Capabilities.PreviewOnly
	}
	return marshalToolResult(map[string]any{
		"query": query, "groups": groups, "total": total, "previewOnlySources": previewInfo,
	})
}

func (t *Toolbox) remoteLyrics(ctx context.Context, args map[string]any) (string, error) {
	if err := t.checkOnline(ctx); err != nil {
		return "", err
	}
	source := strings.ToLower(stringArg(args, "source"))
	id := stringArg(args, "id")
	if source == "" || id == "" {
		return "", errors.New("source and id are required")
	}
	if !t.sources.HasSource(source) {
		return "", fmt.Errorf("unknown source %q", source)
	}
	song := model.Song{ID: id, Source: source, Name: stringArg(args, "title"), Artist: stringArg(args, "artist")}
	lyrics, err := t.sources.Lyrics(ctx, source, song, "")
	if err != nil {
		_, message := sources.ClassifyError(err)
		return "", errors.New(message)
	}
	return marshalToolResult(map[string]any{
		"source": source, "id": id, "lyrics": truncateText(lyrics, maxToolResultBytes/2),
	})
}

func (t *Toolbox) favoriteSet(ctx context.Context, args map[string]any) (string, error) {
	track, err := t.resolveTrack(ctx, stringArg(args, "query"))
	if err != nil {
		return "", err
	}
	desired, ok := boolArg(args, "favorite")
	if !ok {
		return "", errors.New("favorite must be a boolean")
	}
	if track.Favorite == desired {
		return marshalToolResult(map[string]any{"title": track.Title, "artist": track.Artist, "favorite": desired, "changed": false})
	}
	favorite, err := t.store.ToggleFavorite(ctx, track.Path)
	if err != nil {
		return "", errors.New("could not update favorite state")
	}
	return marshalToolResult(map[string]any{"title": track.Title, "artist": track.Artist, "favorite": favorite, "changed": true})
}

func (t *Toolbox) playlistAdd(ctx context.Context, args map[string]any) (string, error) {
	playlist, err := t.findPlaylist(ctx, stringArg(args, "playlist"))
	if err != nil {
		return "", err
	}
	track, err := t.resolveTrack(ctx, stringArg(args, "query"))
	if err != nil {
		return "", err
	}
	if err := t.store.AddPlaylistTracks(ctx, playlist.ID, []string{track.Path}); err != nil {
		return "", errors.New("could not update playlist")
	}
	return marshalToolResult(map[string]any{
		"playlist": playlist.Name, "track": track.Title, "artist": track.Artist, "added": true,
	})
}

func (t *Toolbox) playlistRemove(ctx context.Context, args map[string]any) (string, error) {
	playlist, err := t.findPlaylist(ctx, stringArg(args, "playlist"))
	if err != nil {
		return "", err
	}
	track, err := t.resolveTrack(ctx, stringArg(args, "query"))
	if err != nil {
		return "", err
	}
	removed, err := t.store.RemovePlaylistTracks(ctx, playlist.ID, []string{track.Path})
	if err != nil {
		return "", errors.New("could not update playlist")
	}
	return marshalToolResult(map[string]any{
		"playlist": playlist.Name, "track": track.Title, "artist": track.Artist, "removed": removed,
	})
}

func (t *Toolbox) metadataEdit(ctx context.Context, args map[string]any) (string, error) {
	track, err := t.resolveTrack(ctx, stringArg(args, "query"))
	if err != nil {
		return "", err
	}
	title := track.Title
	artist := track.Artist
	album := track.Album
	if value, ok := args["title"]; ok {
		title, _ = value.(string)
	}
	if value, ok := args["artist"]; ok {
		artist, _ = value.(string)
	}
	if value, ok := args["album"]; ok {
		album, _ = value.(string)
	}
	if strings.TrimSpace(title) == "" {
		return "", errors.New("title cannot be empty")
	}
	updated, err := t.store.UpdateTrackMetadata(ctx, track.Path, title, artist, album)
	if err != nil {
		return "", errors.New("could not update library metadata")
	}
	return marshalToolResult(trackSummary(updated))
}

func marshalToolResult(value any) (string, error) {
	encoded, err := json.Marshal(value)
	if err != nil {
		return "", errors.New("could not encode tool result")
	}
	if len(encoded) > maxToolResultBytes {
		return truncateText(string(encoded), maxToolResultBytes), nil
	}
	return string(encoded), nil
}

func truncateText(value string, limit int) string {
	if len(value) <= limit {
		return value
	}
	if limit <= 0 {
		return ""
	}
	runes := []rune(value)
	total := 0
	for index, r := range runes {
		size := len(string(r))
		if total+size > limit {
			return string(runes[:index])
		}
		total += size
	}
	return value
}

// sanitizeAuditValue strips control characters and bounds length so audit
// entries stay single-line and never grow into request dumps.
func sanitizeAuditValue(value string) string {
	var builder strings.Builder
	for _, r := range value {
		if unicode.IsControl(r) {
			builder.WriteByte(' ')
			continue
		}
		builder.WriteRune(r)
	}
	cleaned := strings.Join(strings.Fields(builder.String()), " ")
	if len([]rune(cleaned)) > 240 {
		cleaned = string([]rune(cleaned)[:240])
	}
	return cleaned
}

func sanitizeAuditArgs(args map[string]any) map[string]string {
	clean := map[string]string{}
	for key, value := range args {
		if len(clean) >= 8 {
			break
		}
		switch typed := value.(type) {
		case string:
			clean[key] = sanitizeAuditValue(typed)
		case bool:
			clean[key] = fmt.Sprintf("%v", typed)
		case float64:
			clean[key] = fmt.Sprintf("%.0f", typed)
		default:
			encoded, _ := json.Marshal(typed)
			clean[key] = sanitizeAuditValue(string(encoded))
		}
	}
	return clean
}

type auditLogger struct {
	path string
	mu   sync.Mutex
}

func newAuditEntry(tool, decision, result string, args map[string]any) map[string]any {
	return map[string]any{
		"time": time.Now().UTC().Format(time.RFC3339), "tool": tool,
		"decision": decision, "args": sanitizeAuditArgs(args),
		"result": sanitizeAuditValue(result),
	}
}

func (a *auditLogger) Append(entry map[string]any) {
	if a == nil || a.path == "" {
		return
	}
	a.mu.Lock()
	defer a.mu.Unlock()
	payload, err := json.Marshal(entry)
	if err != nil {
		return
	}
	if err := os.MkdirAll(filepath.Dir(a.path), 0o755); err != nil {
		return
	}
	file, err := os.OpenFile(a.path, os.O_CREATE|os.O_APPEND|os.O_WRONLY, 0o600)
	if err != nil {
		return
	}
	defer file.Close()
	_, _ = file.Write(append(payload, '\n'))
}

func (a *auditLogger) List(limit int) ([]map[string]any, error) {
	if a == nil || a.path == "" {
		return []map[string]any{}, nil
	}
	a.mu.Lock()
	defer a.mu.Unlock()
	data, err := os.ReadFile(a.path)
	if err != nil {
		if errors.Is(err, os.ErrNotExist) {
			return []map[string]any{}, nil
		}
		return nil, err
	}
	lines := strings.Split(strings.TrimSpace(string(data)), "\n")
	entries := make([]map[string]any, 0, len(lines))
	for _, line := range lines {
		line = strings.TrimSpace(line)
		if line == "" {
			continue
		}
		var entry map[string]any
		if err := json.Unmarshal([]byte(line), &entry); err != nil {
			continue
		}
		entries = append(entries, entry)
	}
	if limit > 0 && len(entries) > limit {
		entries = entries[len(entries)-limit:]
	}
	for i, j := 0, len(entries)-1; i < j; i, j = i+1, j-1 {
		entries[i], entries[j] = entries[j], entries[i]
	}
	return entries, nil
}

func (a *auditLogger) Clear() error {
	if a == nil || a.path == "" {
		return nil
	}
	a.mu.Lock()
	defer a.mu.Unlock()
	if err := os.MkdirAll(filepath.Dir(a.path), 0o755); err != nil {
		return err
	}
	return os.WriteFile(a.path, nil, 0o600)
}
