# Playlist-Core Refactor Plan

Goal: make `Playlist` the core collection data structure of QILV. Local playlists,
the playback queue, favorites, recent tracks, provider playlists, albums, charts,
artist pages, and search result lists should all share one playlist-shaped domain
model, while keeping existing local-library, playback, online-provider, download,
assistant, migration, and backup behavior intact.

## Core concepts

- **Playlist**: the unified collection aggregate. It carries identity, kind,
  display metadata, source resolver information, ordered items, and capability
  flags describing what the UI and core may do with it.
- **PlaylistItem**: an ordered entry inside a playlist. Local playlists keep
  references to library tracks; remote/derived playlists can hold track
  snapshots.
- **Track**: the media item. The current `LocalTrack`/`RemoteTrack` split remains
  as a compatibility layer during the refactor.
- **PlaylistSourceRef**: describes how a non-persistent playlist is resolved
  (provider collection id, chart id, search query, artist/album query, etc.).

Not playlists: sources/capabilities/status, library roots, scan progress,
download jobs, app settings, playback state, assistant messages and audit logs.

## Batches

### Batch 1 — Unified playlist models and adapters (Flutter core)

- [x] Add `MusicPlaylist`, `PlaylistItem`, `PlaylistKind`, `PlaylistSourceRef`,
  and `PlaylistCapabilities` in `app/lib/core/music_playlist.dart`.
- [x] Add factories/adapters from existing `PlaylistInfo`, `RemotePlaylist`,
  `RemoteTopList`, local tracks, favorites, recent tracks, queue, artist/album
  pages, and search results.
- [x] Add unit tests for mapping, capabilities, locators, items, and copy
  helpers. No UI behavior changes in this batch.

### Batch 2 — Player queue as a playlist

- [x] Represent the playback queue through `MusicPlaylist` in
  `PlayerController`, with `playPlaylist` / `enqueuePlaylist` entry points and
  a compatibility wrapper for `playTrack`.
- [x] Update local library, local playlist, remote collection, album, chart, and
  artist/album pages to play through the unified playlist entry point.
- [x] Keep queue persistence and restore behavior backward compatible
  (snapshots store optional playlist summary metadata and restore old snapshots
  as queue playlists).

### Batch 3 — Unified playlist detail views

- [ ] Make remote collection pages consume `MusicPlaylist` metadata/locators
  instead of separate `playlist` / `topList` / `album` branches.
- [ ] Make local playlist and artist/album pages build their view state from
  `MusicPlaylist` while preserving their current visuals and actions.
- [ ] Add shared header/action capability checks driven by
  `PlaylistCapabilities`.

### Batch 4 — Go core playlist domain and API alignment

- [ ] Add a Go playlist domain package with playlist, item, kind, source-ref,
  and capability types plus resolver/repository use cases.
- [ ] Keep the existing local playlist SQLite schema compatible; add fields
  only through versioned migrations when needed.
- [ ] Expose unified playlist DTOs from the core while preserving existing
  endpoints and backup v1/v2 compatibility.

### Batch 5 — Cleanup and documentation

- [ ] Remove duplicated page-specific playlist shapes and private enums where
  adapters are no longer needed.
- [ ] Document the playlist core model, migration steps, and test coverage in
  `docs/` and `CHANGELOG.md`.
- [ ] Run full Go/Flutter checks and verify Android/desktop builds.

## Guardrails

- Never persist provider cookies or secrets in playlist data.
- Keep remote playlist metadata (`extra`, creator, play count, update
  frequency, link, cover) intact when adapting.
- Do not break schema migrations, backup round-trips, or existing API contracts
  during the incremental refactor.
- Keep handwritten files at or below 1,000 lines.
