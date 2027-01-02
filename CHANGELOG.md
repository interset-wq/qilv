# Changelog

All notable changes to QILV are documented here. Versions follow Semantic Versioning.

## v3.1.0 - Media conversion, preview fallback and playback polish

- Simplified Settings into a short first-level page with secondary pages for playback/navigation, library scanning, online/download preferences, assistant configuration, storage, and about.
- Made the AI assistant tab opt-in: configure and enable 栖律助手 in Settings with an API key before the tab appears in mobile bottom navigation or the desktop sidebar.
- Added in-place audio tag writing for local library files: a track menu `写入音频标签` action and a batch page `写入标签` action write library title/artist/album (and optionally cached local covers) into MP3/FLAC/M4A files after confirmation, update indexed file sizes, and report per-track failures; Android SAF `content://` tracks are skipped.
- Added batch file renaming/organizing (`整理文件`) for local filesystem tracks with `{artist}`, `{title}`, `{album}`, and `{id}` templates and `/` subfolder templates: files are never overwritten, sidecar `.lrc` and cached covers follow renamed tracks, index/playlists/favorites/history/listening statistics are re-keyed atomically, live playback queues are updated, and Android SAF `content://` tracks are skipped. Organize batches are journaled in SQLite (schema migration v6) so the result dialog or Toolbox → `撤销文件整理` can restore files, lyrics, covers, index, playlists, history, statistics, and live queue paths in reverse order; conflicting original paths are skipped without overwriting and partial failures remain retryable.
- Added a persisted local-library sort menu for songs, search results, and favorites: default API order, title, artist, album, duration (longest first), or file size (largest first); recent history stays chronological and local playlists keep their manual order.
- Added Android `content://` support for `写入音频标签` / `写入标签`: content tracks are copied to a fresh temporary file, tagged through the core, written back through Android `ContentResolver`, have their indexed size refreshed, and report write-permission failures per track; folder picker now requests persistent write permission alongside read access.
- Added library folder management in Settings → 曲库与扫描: added folders are listed with local/SAF source labels and can be removed after confirmation. Removing a folder deletes only its library root and indexed tracks beneath it (playlist entries referencing those tracks are removed with them); files on disk and Android documents are never deleted, and library counts refresh immediately.
- Added batch metadata editing (`编辑信息`) to local batch pages: select local library tracks (including Android `content://` tracks), opt into any combination of title/artist/album fields, and apply them with per-track failure reporting. Updates library display metadata only, never rewrites audio files, tags, or covers, refreshes the live queue metadata, and preserves user-edited metadata across rescans.
- Extended batch file organizing (`整理文件`) to Android SAF folder documents (`content://.../tree/.../document/...`): tracks are renamed or moved through `DocumentsContract` without overwriting existing files, newly created subfolders stay inside the granted folder tree, same-name `.lrc` sidecars follow the audio document, and indexed paths, playlists, favorites, history, listening statistics, cached covers, and the live queue are re-keyed. MediaStore `content://media/...` tracks remain unsupported. Undo restores SAF documents natively first (supporting providers that assign a new document URI) before the core commits the restore, and conflicts stay retryable. Organize batches now persist SAF relative paths (schema migration v8), and JSON backups (format version 4) preserve them.
- Added playback speed control (0.5x–3.0x presets): open the speed sheet from the now-playing `倍速` action or the More menu, applied live without restarting the current track, persisted across sessions, and re-applied to snapshot restores and crossfade players.
- Added Android SAF `content://` lyrics support: same-name `.lrc` sidecars next to SAF folder documents are read for local lyrics, and Toolbox → 补全封面与歌词 now checks SAF tracks through the native bridge and writes matched lyrics as new sibling `.lrc` documents without overwriting existing files (write permission required; MediaStore tracks remain cover-only).
- Added Toolbox → 补全封面与歌词: lists local tracks missing cached covers or local lyrics with per-track `缺封面`/`缺歌词` badges, supports select-all and per-track selection, confirms before batch work, searches enabled online sources with strict title/artist/duration matching, saves matched covers through the SSRF-safe cover cache without changing metadata, and saves matched lyrics as same-name `.lrc` sidecars without overwriting existing files. Progress, cancellation, per-track failures, and partial summaries are reported.
- Added persisted duplicate-candidate ignore: each candidate group in Toolbox → 疑似重复曲目 can be hidden with `忽略此组重复候选`, and hidden groups can be restored from the `已忽略` list in the page header without deleting files or index records.
- JSON backups (format version 4) include pending file-organize batches (including Android SAF relative paths) so `撤销文件整理` remains available after exporting and importing a backup on the same library; backups v1–v3 remain importable and repeated imports of the same backup do not duplicate batches.
- Improved duplicate-candidate inspection: groups explain their shared title/artist/file-size criteria, each candidate shows format, duration, computed bitrate, and size, can be previewed in the playback queue, and a chosen copy can be kept while other duplicate index records are removed after confirmation (disk files are never deleted; rescans re-index remaining files).
- Added M3U import conflict handling: when the selected file name matches an existing local playlist, QILV offers merge (append newly matched tracks without duplicating existing entries), create a uniquely named copy (`Name (2)`, …), or replace the existing playlist only when the M3U matches at least one local track; response fields report the chosen mode plus matched, added, duplicate, and unmatched counts.
- Published online downloads to the public music library (`~/Music/qilv/` on desktop, `Music/qilv/` via MediaStore on Android), with staged Android transfer, optional conversion and tag/cover embedding, and public-path deletion/export support.
- Added retry for failed or restart-interrupted downloads from Toolbox → 在线下载, re-resolving streams and falling back to another enabled source with a confident title/artist match.
- Added optional library auto-refresh when returning to the app (5-minute cooldown, scans known roots); desktop rescans now prune files removed from disk, and user-edited library metadata is preserved across rescans via schema migration v5.
- Fixed Kuwo search covers to use album artwork (`web_albumpic_short`) instead of MV thumbnails (`hts_MVPIC`); the same fix was submitted upstream to `music-lib`.
- Added download filename templates (`{artist}`, `{title}`, `{album}`, `{id}` and presets), download-time format conversion (Android M4A/AAC via MediaCodec; desktop M4A/MP3/FLAC via libmpv), and metadata/cover writing for MP3, FLAC, and M4A/MP4 with compressed covers (long edge 800px / JPEG 85; transparent PNG preserved).
- Added a cover-in-metadata toggle and a local track “转换格式并写入标签” action that writes tags to a new file after two confirmations and never modifies the original audio.
- Added Settings → 播放 → 试听自动换源 (enabled by default): preview-only playback automatically tries up to four other full sources and falls back to the original preview when none succeed. Source matching now requires normalized title and artist agreement and rejects unrelated durations.
- Playback recovery now retries up to four alternate providers, excluding failed sources, before skipping an unplayable queue item.
- Added animated QILV Lottie logo splash/sidebar branding with parallel audio initialization and a native launch paint; kept notification and media control icons in release builds.
- Default library scanning now covers Music and Downloads on Android (MediaStore) and XDG desktop directories, with a persistent “扫描所有库目录” setting; local metadata repair handles legacy non-UTF-8 tags.
- Added crossfade between tracks, local listening statistics, refined now-playing/queue/download UI, IME-safe shell controls, and Android physical-device verification for local conversion, tag embedding, and playback.
- Improved source-switch verification: playlist locate/highlighting follows provider-id changes, and automatic/manual source switches avoid mismatched artists.
- Expanded Settings → About with app version/build metadata, clickable GitHub repository and issue links, GitHub Releases update checking with version comparison and download dialog, in-app AGPL-3.0 license viewer, bundled third-party notices, and a shortcut to the complete Flutter/Dart dependency license list.
- Fixed tool box duplicate-candidate layout overflowing on narrow phones: long paths, size labels, candidate counts, and the safety note now wrap or stack cleanly.
- Enhanced Android media notification integration: replaced the generic status icon with the QILV logo vector, added notification accent color, album metadata, downscaled artwork, and authenticated cover loading with the QILV app logo as the fallback notification artwork.
- Removed the redundant 同步歌词 entry card from the bottom of the Discover recommendation feed on mobile and desktop; lyrics remain part of the now-playing experience.
- Added navigation visibility settings: users can hide the 工具箱 and 栖律助手 tabs from mobile bottom navigation and desktop sidebar in Settings; visibility choices persist locally, hidden toolbox also hides its settings shortcut, and keyboard tab shortcuts follow the remaining tabs.
- Fixed the playlist locate button and current-row highlight after automatic or manual source switching: remote track matching now prefers the exact provider id and falls back to recording title/artist/duration metadata when playback has moved to another source.
- Fixed playlist sequence numbers wrapping for three-digit indexes (for example 222) by introducing a shared fixed-width, single-line index label with shrink-to-fit behavior across library, local playlist, chart, and hot-song lists.
- Simplified local and remote playlist detail track surfaces by removing the redundant “歌曲 / 数量” header row and moving the track count into the primary button label (`播放全部（N）`).
- Fixed the full-screen player rendering outside the shell (including playlist detail fallback routes) by wrapping `NowPlayingView` in a `Material` surface, resolving the missing-Material errors and restoring the player page.
- Redesigned the source manager around a shared compact source card for desktop and mobile: removed redundant explanatory text, added per-source enable switches, up/down priority controls, and a concise online-status bar; enabled sources and priority order are persisted locally and applied to discovery feeds, search, rankings, collections, lyrics matching, metadata matching, source switching, and assistant/player source lists.
- Moved online source management into Settings: removed the Discover header source shortcut, source settings sheet, global top-bar/sidebar source links, and mobile online-context source tab; source and account management now opens from Settings as a secondary page with back navigation, and guidance text points to Settings → 音源与账号.
- Added local playlist reordering: drag handles on local playlist rows persist order through `POST /api/v1/playlists/{id}/tracks/reorder`, with optimistic UI updates and rollback on failure; search filtering temporarily disables reordering.
- Unified local and remote playlist detail chrome around shared blurred backdrop, glass top bar, header tag, and search field components; both local playlists and remote collections now support in-list search filtering with a clear action and matched-count display.
- Unified playlist batch actions around a shared checkbox batch page: remote collections, local playlists, and local library lists (all songs, favorites, recent, search results) now use the same first-select-then-act flow with tri-state select-all, checked-only action enablement, an adaptive action layout, and reusable playlist header controls. Local batches can enqueue, add to another playlist, favorite/unfavorite, and remove from a playlist; added `POST /api/v1/favorites/batch` for atomic batch favorite updates and reusable cover/row/header components across local and remote pages.
- Added assistant write-audit visibility: backend endpoints and assistant settings can view/clear the local append-only audit log.
- Continued the playlist-core refactor (batches 3–5): unified remote playlist/album/chart detail pages and local/artist/album pages around `MusicPlaylist` and `PlaylistCapabilities`, removed legacy collection wrappers, added the Go `internal/playlist` domain/service with unified descriptors and `GET /api/v1/playlists/core` while preserving legacy playlist APIs and storage compatibility, and marked the plan complete in `docs/playlist-core-plan.md`.
- Enhanced the full-screen now-playing page: remote tracks now expose a direct Download action and an overflow More button beside the sleep-timer moon with download, song info, artist/album pages, and source/quality actions; the song title, artist, and album all show clickable affordances, and artist/album pages continue to resolve cross-source song lists through the search API.
- Moved Settings into the fifth mobile bottom navigation tab (with matching desktop sidebar and Ctrl/Cmd+5 shortcut support): the embedded settings page hides its redundant back button, top-bar Settings shortcuts now switch to the Settings tab, and compact top-bar Settings buttons were removed so navigation stays consistent.
- Upgraded the mobile mini player: the compact player card now responds to horizontal swipe gestures (left for next track, right for previous track) with drag feedback and haptic confirmation, the next-track button now sits directly to the right of the play/pause button, the queue button no longer displays a queue item count, and the card adapts its colors to the active light/dark theme instead of always using a dark surface.
- Expanded cross-source music-lib discovery: the artist/album related-tracks page now searches all enabled non-preview online sources in one capability-aware request, filters results by source with per-source partial-error reporting, and plays the filtered queue; online lyrics lookup now searches multiple lyric-capable sources at once, selects the best title/artist/duration match, and lets users switch between local lyrics, the current source, and any other online source's matched lyrics.
- Added download export: completed online downloads can be saved to a user-chosen location through the platform file picker using original provider bytes without rewriting tags, backed by a token-protected `GET /api/v1/downloads/{id}/file` endpoint that only serves completed files inside the download directory.
- Added download file actions in the toolbox: completed downloads can copy the file path, and desktop builds can open the containing folder.
- Added safe duplicate cleanup in the toolbox: duplicate candidates can be removed from the QILV library index (and related playlist entries) with confirmation, without deleting files on disk.
- Wired `joox` and preview-first `soda` music-lib providers (capabilities, link detection/parsing, catalog/docs/tests) so QILV exposes more of music-lib's source coverage while keeping unstable Soda QR login hidden and preview-only policy enforced.
- Added M3U/M3U8 playlist import in the toolbox: importing a playlist file creates a local playlist and matches entries to tracks already in the local library by exact path (or relative to the selected M3U file's folder when available), reporting imported and unmatched entries.
- Polished playback UI: the full-screen now-playing page now uses a blurred ambient backdrop derived from the current track cover behind the dark gradient, the mobile mini player shows both artist and album when available, and the desktop player bar track info is interactive (cover/title open the full player, artist and album open their related-tracks pages).
- Made now-playing metadata interactive and complete: the song title, artist, and album are now separate tappable lines; tapping the title opens a song-information sheet (artist, album, source, format, duration, size, ID/filename), tapping the artist or album opens a full-screen related-tracks page that gathers matching local library tracks plus same-source remote tracks with play-all/shuffle, loading/empty/partial-error states, and remote track sheets.
- Unified local playlist details with the remote collection experience: tapping a local playlist from mobile cards, the desktop sidebar, or the library playlist menu now opens a full-screen `Stack` page with a blurred cover backdrop, floating top bar, rename/delete menu, play-all/shuffle actions, pull-to-refresh, and track rows supporting `从歌单移除` instead of rendering playlist details inline inside the library page.
- Completed local playlist management across desktop and mobile: playlists can be renamed in place and deleted with confirmation without touching local tracks, favorites, or other playlists; tracks can now be removed from a playlist via the track menu. Added `PATCH /api/v1/playlists/{id}`, `DELETE /api/v1/playlists/{id}`, and `POST /api/v1/playlists/{id}/tracks/remove` with backend coverage.
- Added a full-screen Settings page accessible from the mobile top bar, desktop top bar, and desktop sidebar. It persists appearance (follow system/light/dark theme, applied immediately across the app) and playback behavior (restore last queue on launch), shows persisted library stats with manual rescan/cancel/progress, links to online source/account management and toolbox/backup, exposes Android playback cache size/clear actions, and includes app/local-first information.
- Persisted the default Music auto-scan completion flag so the app no longer rescans the entire library on every launch: existing libraries from earlier versions skip automatic scanning once and keep their persisted roots/tracks, while fresh installs scan once (and users can still trigger a manual rescan or add folders at any time).
- Redesigned the mobile rankings navigation into a vertical chart directory: each source-backed chart is a full-width card with cover, update schedule, track count, and a live top-three song preview, plus a compact title/refresh header, so the page fills the screen and scrolls naturally instead of leaving a large empty area under two horizontal cards.
- Unified chart details with the playlist detail experience: rankings are now a chart catalog where tapping a chart opens the same full-screen `Stack` detail page, loading its songs with ranked numbering, update frequency, description, play count, and the standard play/queue/import/download actions instead of expanding songs inline in the rankings page.
- Replaced remote playlist/album bottom-sheet previews with a full-screen `Stack` detail page used by Discover recommendations, search results, category playlists, and user playlists. The page layers a blurred cover backdrop, floating back bar, immersive cover/title/meta header, play/queue/import/download actions, and a rounded track surface with loading, retry, empty, and pull-to-refresh states; empty sheets were removed.
- Improved local metadata quality and repair: scanning/importing now strips trailing provider/site suffixes such as `[music.migu.cn]`, filters placeholders like `<unknown>`, `localmusic` and `未知专辑`, and parses `Artist - Title` / common CJK `歌手-歌名` filenames when tags are missing. The track metadata editor can now search enabled providers for a matching song, fill title/artist/album in one tap, and cache the selected provider cover into the local library through the SSRF-safe cover pipeline.
- Fixed the Discover/推荐 feed dropping most provider content: recommended playlists and hot songs are now requested concurrently from every selected source that advertises the capability (Netease, QQ, Kugou, Kuwo, Migu, and other enabled providers) instead of picking only the first source. Items are round-robin interleaved so every platform appears, each section has per-source filter chips, hot rows show the provider name, and partial failures are reported per source instead of being silently discarded.
- Reorganized online content flow: recommended playlists now lead the Discover/推荐 feed (with pull-to-refresh, source label, retry, and a direct route to category browsing), duplicate chart and shortcut promos were removed from that feed, and the 歌单 tab now focuses exclusively on per-source category browsing instead of duplicating recommended playlists. Playlist cards show provider display names instead of raw ids.
- Upgraded the now-playing header with a tappable source and bitrate pill (e.g. `网易云音乐 · 320 kbps` or `本地 · FLAC 210 kbps`); tapping it opens a source & quality sheet that shows the current actual format, bitrate, file size and duration, offers in-place source switching by matching the same song on another provider, and re-resolves the playback stream at a chosen quality while preserving queue order, position and paused/playing state.
- Added artwork across local and online music: the core extracts embedded tags and sidecar covers (`folder.*`, `cover.*`, `front.*` or same-name images) for local tracks and serves them through `/api/v1/tracks/cover` (Android uses `MediaMetadataRetriever.embeddedPicture` for MediaStore/SAF tracks). Remote `music-lib` song, playlist, album, chart and user-playlist covers are fetched through a token-protected, SSRF-safe `/api/v1/covers` proxy with source-aware Referer/User-Agent headers and a bounded disk cache, then rendered consistently across search results, charts, collections, link imports, user playlists, track details, the mini player, now-playing view, lyrics header, queue and recently played rows.
- Added a persisted recently played list: playback records local and remote tracks through the core (`/api/v1/history`), library navigation now includes a Recent section, and the history can be cleared without touching tracks, playlists, or favorites.
- Added mainstream player conveniences: a sleep timer (countdown presets or stop after the current track), "Play next" and "Add to queue" track actions, and an upgraded now-playing view with favorite, add-to-playlist, in-place synced lyrics, and queue actions.
- The app now automatically scans the default Music folder on launch: `~/Music` (or `XDG_MUSIC_DIR`) on desktop, and the device `Music` folder on Android through MediaStore after the audio permission is granted; manual folder selection and rescanning remain available.
- Restyled the Library and Discover top navigation around a Taobao-like elastic underline tab bar (sliding, stretching indicator) and a rounded search box with an embedded brand search button, integrated clear action, and unified search-kind tabs. The Library top navigation now switches between dedicated Songs, Playlists, and Favorites sections, including playlist grid and playlist detail views.
- Hardened embedded core startup and lifecycle after the Soundisle pattern: desktop builds now launch `qilv-core` on an ephemeral loopback port with a token file, JSON port handshake, process-exit detection, and a `--parent-pid` watchdog; Android keeps the Go core alive across Activity recreation and passes an explicit data directory; boot shows a loading splash and retryable error screen instead of failing permanently.
- Added the full Soundisle provider logo set and wired it into Discover result badges, source filter pills, rankings/collections source pickers, and source manager cards instead of letter initials.
- Cross-source search now caps each provider at 5 seconds (6 seconds total) and returns partial results with per-source timeout errors instead of waiting up to 18 seconds for one stalled provider; preview-only sources are opt-in by default so they no longer slow every search.
- Tapping the Library or Discover search box now opens a dedicated search page with autofocus, back navigation, recent queries, search-kind tabs, source filters, and shared inline results/link parsing instead of editing inline on the feed or library list.
- Merged share-link import into the Discover search box: pasting a song, playlist, or album link anywhere in the query detects it, parses it inline with full provider metadata, and renders the result in the normal results area; the separate Link Import screen and navigation shortcut were removed.
- Reworked the phone UI around native music-app patterns instead of shrinking the desktop web layout: custom mobile shell with capsule context tabs, bottom navigation, floating dark mini player, a full-screen now-playing view rendered directly in the shell Stack instead of a bottom sheet, borderless cards, pill filters, segmented controls, and larger artwork/type.
- Added mobile-first Library, Discover, Rankings, Collections, collection detail, link import, lyrics, and source manager views: quick-access tiles, a hero/chart feed, horizontal chart cards, two-column playlist grids, compact collection actions, source bottom sheets for capabilities/credentials, and an immersive auto-scrolling lyrics screen.
- Fixed online discovery contract mismatches with `music-lib` v1.1.2: recommended playlists use the native no-argument `GetRecommendedPlaylists()` method, category playlists use the three-argument `GetCategoryPlaylists(categoryID, page, limit)` method, and discovered clients are now checked against every advertised discovery capability in tests.
- Fixed the Discover overview picking capable sources before the discovery store finished loading; hot songs and recommended playlists now resolve from the loaded source capabilities.
- Added full online collection, rankings, link-import, lyrics, and source-management screens matching `docs/ui-design.html`: desktop sidebar with online music routes, topbar crumb/global local search, mobile online context tabs, chart feature/hot songs/quick entries/recommended playlists on Discover, per-source chart catalog with playable ranked lists, recommended/category playlist browsing with inline collection detail, link parsing preview with preserved playlist/album metadata, synchronized lyrics panel with original/translation/romanization modes, and source capability/account cards.
- Shared-link parsing now returns the provider's playlist/album metadata (`kind` + `playlist`) alongside songs, so imported collections keep name, cover, creator, description, counts, link, and provider `extra` fields.
- Completed Flutter models for `RemoteTopList` (frequency, counts, link, extra) and `PlaylistCategory` (count, extra); added shared online playback/queue/import/download actions and full queue insertion support for remote tracks.
- Fixed remote collection import: downloads that complete after the import are automatically linked into the created local playlist, and completed downloads are indexed into the local library via a backend completion callback.
- Enhanced lyrics parsing groups `music-lib` original/romanization/translation lines that share timestamps and renders them in synced lyrics views instead of duplicating lines.
- Corrected the provider capability matrix to match `music-lib v1.1.2` (parse link, album/playlist/album search, ranking/hot songs, categories, recommendations, user playlists, QR/account) and added explicit `searchAlbum`/`searchPlaylist`/`hotSongs`/`recommended` flags to the API and Flutter models.
- Fixed shared-link parsing for all wired providers (including Apple Music, Spotify, Qianqian, Jamendo, 5sing, and Migu) with song/playlist/album link heuristics and domain detection.
- Added typed album and playlist search endpoints (`POST /api/v1/search/albums`, `POST /api/v1/search/playlists`) with per-source credentials, capability skipping, and provider-order preservation; Discover now has 单曲/歌单/专辑 search modes and renders album/playlist result groups with detail import/download actions.
- Hot songs now call each provider's native hot-song endpoint with a limit instead of substituting the first chart; unsupported sources report capability errors honestly.
- Passed provider cookies through shared-link parsing, hot-song discovery, category browsing, and batch downloads; imported collections preserve full provider playlist/album metadata.
- Aligned the Flutter UI with `docs/ui-design.html`: refreshed light/dark design tokens (canvas, bordered cards, jade accents, buttons, inputs, navigation), sidebar playlist shortcuts with the local-first note, library welcome + vinyl feature strip + stat tiles + track table with gradient covers and direct favorite toggle, redesigned player bar and queue sheet, Discover search panel/source pills/result cards/playlist grid, toolbox safety cards, and a side-by-side assistant chat/settings layout with message faces and a compact composer.
- Added shared design-system widgets (`GrooveArt`, `QilvCoverTile`, `QilvPageHeader`, `QilvSectionHeading`, `QilvNoteCard`, `QilvSourcePill`) and widget/theme tests; converted the library page to a sliver layout so large libraries scroll smoothly.

## v3.0.0 - Daily-driver polish and cross-platform GA

- Stable release of the daily-driver polish line: refined loading/empty/error states, accessibility labels, desktop keyboard shortcuts (Space, Ctrl+1~4, Ctrl+Left/Right, media keys), and responsive layouts across Library, Discover, Player/Queue, Toolbox, and Assistant.
- Windows portable release now bundles `qilv-core.exe` and starts it automatically with a per-install token stored in Windows secure storage; exiting the app stops the core. The portable zip was smoke-tested from extraction through core startup, health authentication, and clean shutdown.
- Expanded performance budgets to 10,000 tracks (`import`, `query`, `favorites`, `duplicates`, `export`, `restore` all well under the 20-second budget) and added v1 legacy-schema migration plus v1/v2 backup round-trip and v2 reopen tests.
- Verified single-ABI `arm64-v8a` and `armeabi-v7a` debug APK builds locally (only target-ABI native libraries packaged) and the Android release fail-closed signing guard; Android emulator smoke confirmed core startup and the refined Library, Discover, and Assistant UI states. Physical Android hardware and macOS/Xcode remain unverified limitations.
- Fixed the GitHub Actions release checksum step so `SHA256SUMS.txt` excludes itself and matches local `scripts/release.ps1` output; release assets and checksums were verified from the published release candidate.
- Finalized README (zh/en), FAQ, platform support matrix, known issues, provider capability matrix, privacy/security/license review, release process, performance budgets, and roadmap.

## v3.0.0-rc.1 - Daily-driver polish and cross-platform GA candidate

- Refined UI states across Library, Discover, Toolbox, and Assistant: shared loading/empty/error views with screen-reader announcements, retry actions, clearer Chinese labels, search/favorites/playlist empty states, and responsive cache/queue layout adjustments.
- Added desktop keyboard shortcuts (Space/play-pause, Ctrl+1~4 tabs, Ctrl+Left/Right seek, media keys) that never steal typing, plus accessibility semantics for navigation, track rows, player bar, queue sheet, and chat messages.
- Added bundled `qilv-core.exe` launch support for the Windows portable release with a per-install token stored in Windows secure storage and a persistent loopback port; closing the app stops the bundled core. Development runs without a bundled core still connect to a separately started core.
- Expanded scale verification to 10,000 tracks (import, query, favorites, duplicates, export, restore) and added migration/backup round-trip tests for legacy `v1.x` databases, `v1`/`v2` backups, and schema `v2` reopen behavior.
- Verified Windows portable release smoke test locally (zip extraction, core auto-start, token-protected health check, clean shutdown), single-ABI `arm64-v8a` and `armeabi-v7a` debug APK builds, and Android release fail-closed signing guard; physical Android hardware and macOS/Xcode remain unverified and are documented as limitations.
- Updated README (zh/en), FAQ, platform support, known issues, privacy/security review, performance budgets, release process, and roadmap.

## v2.7.0 - AI assistant v2 and safe automation

- Added assistant connection test, retry for failed turns, safe native Markdown rendering (HTML rendered as literal text, links never executed), and streaming/tool activity status.
- Added OpenAI-compatible tool calling backed by shared Go core use cases: local read-only tools (`library_search`, `library_stats`, `playlist_inspect`, `duplicate_inspect`, `local_lyrics`) enabled by default; opt-in online tools (`online_search`, `remote_lyrics`) requiring online consent; opt-in write tools (`favorite_set`, `playlist_add`, `playlist_remove`, `metadata_edit`) disabled by default.
- Added per-tool privacy switches, path redaction in tool results/audit entries, argument/result/round/time limits, prompt-injection wrapping, and offline/provider-unavailable degradation.
- Added single-use five-minute write confirmations via `POST /api/v1/assistant/confirm` with explicit in-app buttons and a local JSONL audit log without paths, API keys, or cookies.
- Added mocked assistant/tool/confirmation/HTTP tests and documented assistant capabilities, permissions, limits, and data flow in `docs/assistant.md`; updated FAQ/security/known-issues docs.

## v2.6.0 - Preview-only providers and compliance

- Added `apple` and `spotify` preview-only adapters/capabilities (metadata/search/rankings/playlists/albums/lyrics, preview playback only).
- Enforced explicit `preview_only` errors for non-preview/full-quality requests; no DRM bypass or full-stream/download claims.
- Added source-settings guidance for Apple/Spotify credential/token inputs (secure storage) and documented soda as deferred.
- Updated provider matrix/FAQ/known-issues/compliance notes and added preview-only mock tests.

## v2.5.0 - Playback, lyrics, and download-to-library polish

- Added timed-lyrics parsing (LRC/enhanced LRC/QRC/KRC-style tags) and synced lyrics view for local and remote playback.
- Made remote tracks first-class queue items with metadata for stream re-resolution, automatic retry on expired/failed playback, and explicit retry UX.
- Improved playback UX with queue search and drag reordering, clearer playback error actions, and remote cover art display in discover results.
- Documented remote cover/download cache policy and kept download files metadata-safe (no audio tag rewriting).
- Verified with `scripts/check.ps1` and Android debug build/install smoke earlier in this session.

## v2.4.0 - Account, QR login, and personal playlists

- Added QR login create/check endpoints for netease, qq (QQ/WeChat), kugou, and bilibili with expiry/polling/cancel/error handling and no cookie logging.
- Added provider account status endpoint and connection test in source settings.
- Added secure-storage cookie handoff, logout/clear flow, and user playlist browsing/import (create local playlist and queue downloads) in Flutter.
- Added backend mock-provider tests covering QR handoff sanitization, user playlist cookie requirements, account status, and no cookie leakage in responses.
- Updated provider capability matrix and docs for login-related flags and credential policy.

## v2.3.0 - Discover hub and link import

- Added discover backend endpoints for top lists, hot songs, playlist categories/category playlists, recommended playlists, album/playlist songs, link detection, and link parsing with short-lived caching.
- Added source-aware shared-link detection/validation and clearer unsupported/invalid-link errors.
- Updated Flutter discover with link import, search history, hot-song loading, category/playlist browsing, playlist detail sheet, and explicit download/save actions for remote collections.
- Added backend discover smoke tests and kept full checks green.

## v2.2.0 - Provider expansion wave 1

- Added migu, qianqian, jamendo, ivesing, and ilibili source adapters behind the shared provider contract with truthful capability entries.
- Documented provider-specific notes (region/rate limits/authorization) in docs/provider-capabilities.md and exposed them via runtime source capabilities.
- Kept source selection/capability UI data-driven through the shared capability matrix (no per-provider hardcoded branches required for these sources).
- Verified with existing Go contract/online tests and full scripts/check.ps1 pass.

## v2.1.0 - music-lib adapter foundation and efficiency

- Kept all music-lib access behind typed source adapters and forward-compatible capability contracts (Search/ParseLink/Album/Playlist/Ranking/Category/UserPlaylist/Lyrics/Qualities/QRLogin/AccountStatus).
- Exposed the provider capability matrix (including runtime status/cooldown fields) through source capabilities and docs/provider-capabilities.md.
- Reused provider clients per source+cookie fingerprint and cached quality probes per source+cookie fingerprint with a short TTL.
- Added per-provider concurrency limits, request timeouts, cooldown/circuit-breaker status, and structured provider error classification.
- Verified with Go source/contract tests covering cache reuse, cooldown behavior, partial failures, and error mapping.

## v2.0.0 — Public release

- Consolidated the local-first Windows, Android, and iOS-source music client: local library scanning (folder picker on desktop, SAF on Android, app-managed document import on iOS), playback queue/shuffle/repeat, background media session, favorites, playlists, search, and the music toolbox.
- Included the streaming OpenAI-compatible AI assistant with explicit opt-in library metadata context and path redaction.
- Included capability-gated online search/playback/lyrics/downloads with provider capability matrix, explicit consent, secure-storage provider cookies, structured provider errors, and a resumable/checksum-deduplicated download manager.
- Added SQLite schema versioning with sequential migrations from legacy databases and JSON backup v2 (non-sensitive settings included; consent and secret-like keys excluded; v1 backups remain importable).
- Added release automation (`scripts/bump-version.ps1`, `scripts/release.ps1`), fail-closed Android release signing, portable Windows packaging, release notes extraction, and SHA-256 artifact checksums.
- Added FAQ, platform support matrix, known issues, performance budgets, security/privacy/license review, and release process documentation.
- Verified with `scripts/check.ps1` (formatting, vet, Go/Flutter tests, line limits), Windows release build, and Android x86_64 emulator smoke tests. See `docs/known-issues.md` for unverified items (iOS compilation, physical Android devices, production signing certificates, external beta).

## v2.0.0-rc.1 — Release candidate

- Release candidate for the v2.0.0 public release.
- Added schema versioning and sequential SQLite migrations (v1 legacy databases are upgraded in place with existing library data preserved).
- Extended JSON backups to version 2 with non-sensitive settings while excluding online consent and secret-like keys; legacy version 1 backups remain importable.
- Added release automation: `scripts/bump-version.ps1`, fail-closed Android release signing, `scripts/release.ps1` artifact packaging with `SHA256SUMS.txt`, and iOS release script.
- Added security/privacy review, release process, platform support, FAQ, known issues, and performance budget documentation.
- Added large-library scale tests and a core startup budget test.

## v1.6.0 — Online sources and compliant playback/download

- Published a truthful provider capability matrix (search, metadata, stream, download, lyrics, login/cookie requirements, region, rate limits, authorization notes) in `docs/provider-capabilities.md` and through `GET /api/v1/sources` with per-source reachability status.
- Moved all `music-lib` provider differences behind source adapters; provider song metadata (including provider-specific `extra` fields) is preserved end to end.
- Added explicit online opt-in (`POST /api/v1/sources/online`) requiring acceptance of the online usage notice; stream, quality probing, lyrics, and downloads are rejected with `online_not_enabled` until enabled.
- Added per-source cookie handling stored only in platform secure storage and forwarded per request; QQ stream/download reports `login_required` without a Cookie.
- Added stream resolution (`POST /api/v1/sources/stream`), quality probing (`POST /api/v1/sources/qualities`), and provider lyrics (`POST /api/v1/sources/lyrics`) with structured error codes for login, membership, region, copyright, quality, and provider availability failures.
- Added a download manager (`/api/v1/downloads`) with provider-offered quality selection, progress, HTTP Range pause/resume where supported, `.part` atomic finalization, SHA-256 checksum deduplication, and app-data save locations; original bytes are kept without rewriting tags or embedding covers.
- Added Flutter online consent/notice flows, source capability/cookie settings, remote-track play/download/lyrics actions, and a toolbox download list with progress and controls.
- Added Go tests with mock providers and local HTTP servers covering capability reporting, credential forwarding, partial failures, opt-in gating, error mapping, pause/resume, deduplication, and download endpoints.

## v1.5.0 — AI assistant

- Added streaming assistant responses over SSE (`POST /api/v1/assistant/chat/stream`) with a JSON fallback, incremental answer rendering, and a stop-generation control.
- Added local conversation history stored in platform secure storage, a clear-conversation action, and a 40-message history cap with a 12-message request window.
- Made library context explicit opt-in (`includeLibrary`, default off); only track title, artist, and album are sent and local file paths are never included.
- Added OpenAI-compatible provider settings (endpoint, model, API key) persisted in platform secure storage; keys never appear in logs or responses.
- Added mocked-provider tests for streaming deltas and library-consent gating.

## v1.4.0 — Music toolbox (phase 1)

- Added library-side metadata editing for title, artist, and album without touching original audio files (`POST /api/v1/tracks/metadata`).
- Added local lyrics sidecar reading (`.lrc` next to local files) with a track-row lyrics sheet (`GET /api/v1/tracks/lyrics`).
- Added JSON backup export and additive merge import for roots, tracks, favorites, and playlists (`GET/POST /api/v1/backup`), exposed in the toolbox with native file save/open dialogs.
- Added M3U playlist export (`GET /api/v1/playlists/{id}/export?format=m3u`) and toolbox export actions.
- Added clearer duplicate-candidate explanations in the toolbox; duplicate handling remains inspection-only.

## v1.3.0 — iOS local-first client

- Added `scripts/build-ios.sh` to build the Go core as `QilvCore.xcframework` with gomobile on macOS.
- Added an iOS `qilv/ios` method channel in `AppDelegate.swift` that starts/stops the token-protected Go core and returns the ephemeral loopback port.
- Added `AppleLibraryBridge`: the iOS document picker imports audio files into an app-managed `Documents/qilv-import` folder that the shared Go scanner indexes; rescan reuses the stored root.
- Linked `QilvCore.xcframework` in the Xcode project, configured `UIBackgroundModes: audio`, local networking, and file sharing keys for iOS.
- Note: the iOS target requires macOS and Xcode; it could not be compiled or device-tested on the Windows development host.

## v1.2.0 — Local library and playback

- Android background playback through `audio_service` with a media notification, lock-screen controls, audio focus, and persisted foreground service while the app is backgrounded.
- Persisted playback queue and position with shuffle, repeat modes (off/all/one), an expandable queue sheet, and an inline playback error banner with retry.
- SAF rescanning reports progress, supports cancellation, handles revoked permissions, and prunes tracks removed from a folder after a completed scan (`POST /api/v1/library/prune`).
- Playback cache usage and clear-cache controls in the toolbox, with the 512 MB cache cap enforced in the Android bridge.
- Responsive player bar/queue layout for narrow phones, tablets, and desktop.

## v1.1.0 — Cross-platform foundation

- Android embeds the Go core on an ephemeral loopback port and returns the active port to Flutter.
- Each mobile install generates a random local API token stored in platform secure storage; development builds no longer use a shared hard-coded token on Android.
- Go core health reports the shared application version.
- Single-ABI Android build script, local check script, CI workflow, and source line-limit check.
- Android 16 x86_64 emulator verification: embedded core startup, SAF scanning, persisted directory access, cached playback, and responsive library layout.
