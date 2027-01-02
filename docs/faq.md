# Frequently Asked Questions

## Is QILV a cloud music service?

No. QILV is local-first: your library, playlists, favorites, lyrics sidecars, and backups stay on your device. Online search and optional online playback/download use third-party provider endpoints through `music-lib`; they are disabled until you explicitly accept the online usage notice.

## Where does QILV store my data?

- Desktop core: the Go core stores `qilv.db` and downloaded files in the platform config directory (`QILV` by default; override with `QILV_DATA_DIR`). The Windows portable release starts its bundled `qilv-core.exe` automatically with a per-install API token.
- Android/iOS: the embedded core stores data in app-private storage. Android library tracks keep their SAF `content://` URIs; playback stages a temporary copy in the app-private cache (capped at 512 MB).
- Secrets: the local API token (mobile and packaged Windows release), AI API key, AI history, online opt-in consent, and provider cookies live in platform secure storage (`flutter_secure_storage`) or the local SQLite settings table (online opt-in only).

## Why do some online sources show errors or no results?

Providers are unofficial endpoints that can rate-limit, require login, impose regional/copyright restrictions, or change APIs. QILV reports each source's real status and errors separately. For example, QQ Music free tracks can play anonymously, while VIP tracks and premium quality tiers need a valid QQ Music Cookie saved in the source settings with matching account entitlement.

## How do I enable online playback and downloads?

Open Discover, tap "查看说明" to read the online usage notice, and accept it. You can disable online features again from the same page or the source settings sheet. Only use online features for content you are authorized to access and follow provider terms and local law.

## Where are my downloaded files saved?

Completed downloads are published to the public music library: `~/Music/qilv/` on desktop (respecting `XDG_MUSIC_DIR`, with `QILV_DOWNLOAD_DIR`/`--download-dir` overrides) and `Music/qilv/` on Android via MediaStore. Optional conversion and metadata/cover embedding run during download finalization or on a new copy for local conversion; QILV does not rewrite original local files unless you explicitly choose an in-place tag-writing action. You can play completed downloads from the toolbox's download card.

## Does metadata editing change my audio files?

Calibrating metadata updates QILV's library display metadata only, so rescanning refreshes values from embedded tags unless you keep the edited display metadata (QILV preserves user-edited display metadata across rescans). Original files (including Android SAF `content://` documents) are untouched by calibration. Batch pages also offer `编辑信息` to update an optional title, artist, and/or album across selected local tracks, including `content://` tracks, with per-track failures; it likewise changes only library display metadata and never edits files, tags, or covers.

To write metadata into a file itself, use the track menu `写入音频标签` or the batch action `写入标签`. After confirmation, QILV writes title/artist/album (and optionally a cover already cached in the library) into local MP3, FLAC, M4A/MP4 files through a temporary copy. Android `content://` tracks are also supported: QILV copies the track to a fresh temporary file, writes tags there, and writes the bytes back through Android's ContentResolver; this requires write permission for the track or its SAF folder, and tracks without write access fail individually with a permission error. If an older Android folder grant only has read access, re-select that folder from Settings/Library to grant write access. The separate `转换格式并写入标签` action always creates a new file and never touches the original.

## How do I remove a library folder?

Open Settings → `曲库与扫描` → `已添加的音乐目录` and tap the remove button next to a folder, then confirm. QILV removes that library root and the indexed track records beneath it, including playlist entries referencing those records, and refreshes the library counts. Files on disk and Android SAF documents are never deleted; you can add the folder again later to re-index it.

## Are file-organize undo records included in backups?

Yes. JSON backups (version 4) include pending organize batches (including Android SAF relative paths), so importing a backup on a library with the same files keeps `撤销文件整理` available. Backups v1–v3 remain importable. Moves already undone and older batch history are not exported, and importing the same backup twice does not duplicate batches.

## Can QILV rename or organize my music files?

Yes, for local filesystem tracks (desktop and iOS app-managed imports) and Android SAF folder documents: open the batch page and choose `整理文件`, or use `整理文件` in a track menu. Templates support `{artist}`, `{title}`, `{album}`, and `{id}`; templates containing `/` create subfolders under the matching library root (or the current folder when no root matches; Android SAF tracks use the granted folder as root and stay inside it). QILV never overwrites an existing file and fails conflicting tracks individually. Successful renames update the library index, playlists, favorites, play history, listening statistics, cached local covers, same-name `.lrc` sidecars, and the live playback queue. On Android, SAF tracks are renamed/moved through the system document API and require write permission for the folder grant (re-select older read-only folders); MediaStore `content://media/...` tracks from automatic scanning are skipped. After organizing, use `撤销本次整理` in the result dialog or Toolbox → `撤销文件整理` to restore the latest batch in reverse order; SAF documents are restored natively first and providers may assign a new URI, which QILV records. QILV never overwrites files recreated at an original path, reports conflicts per track, and keeps partially failed batches retryable.

## What happens when I import an M3U file with the same name as an existing playlist?

QILV asks how to handle the conflict: `合并到现有歌单` keeps existing tracks and appends only newly matched tracks without duplicates; `创建新歌单` creates a uniquely numbered playlist such as `Mix (2)`; `覆盖现有歌单` replaces the playlist contents with tracks matched from the M3U file and refuses to clear the playlist when nothing matches the local library. Unmatched entries are always skipped and reported.

## Can I change playback speed?

Yes. In the full-screen player tap `倍速` (or open More → `播放速度`) and choose a preset from `0.5x` to `3.0x`; `恢复 1.0x` returns to normal speed. The change applies immediately without restarting the current track, is saved on this device, and is re-applied on startup and when crossfade switches tracks.

## Can I change how local songs are sorted?

Yes. Use the sort button next to `全部歌曲` or `我的收藏` (and in the desktop library action row) to choose default order, title, artist, album, duration (longest first), or file size (largest first). The choice is saved on this device and applies to local songs, search results, and favorites. `最近播放` stays chronological, and local playlists keep their manual order.

## How do I fill missing covers or lyrics?

Open Toolbox → `补全封面与歌词`. QILV lists local library tracks missing a cached cover or local lyrics and lets you select some or all of them. After confirmation it searches your enabled, non-preview online sources with strict title/artist/duration matching. Matched covers are stored in the local cover cache without changing metadata or audio files; matched lyrics are saved as a new same-name `.lrc` file beside the audio file and existing `.lrc` files are never overwritten. Android `content://` tracks support cover completion. SAF folder documents (folders you added with the system folder picker) also support lyrics detection and saving through Android's document APIs: QILV reads a same-name `.lrc` beside the audio document and can create a new one without overwriting existing files, as long as the folder grant includes write permission (re-select older folders to upgrade read-only grants). MediaStore `content://` tracks from automatic Music/Downloads scanning cannot access sibling files and remain cover-only for this tool. Progress is shown inline with a cancel action, and per-track failures are reported in a summary dialog.

## How does QILV inspect duplicate tracks?

Toolbox → `疑似重复曲目` groups files that share the same title, artist, and byte size. Each candidate shows its format, duration, derived bitrate, and size, and can be previewed in the playback queue. You can remove one index record or keep a chosen copy and remove the other records in that group after confirmation. To hide a candidate group without changing files or records, use `忽略此组重复候选`; hidden groups are listed under `已忽略` in the page header and can be restored at any time. QILV never deletes files from disk; removed files that still exist are indexed again on a later rescan.

## Does the AI assistant send my library to the provider?

Not by default. The "发送曲库元数据作为上下文" switch is off by default. When enabled, only track titles, artists, and albums are sent; file paths are never sent. Your API key is stored in device secure storage and is not logged.

The assistant can also use individually switchable tools. Local read-only tools (library search, statistics, playlist/duplicate inspection, local lyrics) are enabled by default; online search/lyrics are off until you enable them and accept the online notice. Tool results never include file paths. Write tools (favorite, playlist add/remove, metadata edit) are disabled by default and every action requires an in-app confirmation; confirmed/denied actions are recorded in a local audit log. See [`assistant.md`](assistant.md) for the full data flow and limits.

## Why does the assistant say a tool is disabled or online features are unavailable?

Each tool has its own privacy switch in assistant settings. Online tools additionally require the online usage notice to be accepted in Discover and a reachable provider. When a provider is offline or a tool is disabled, the assistant reports the limitation and can still answer without that tool. The assistant also works offline for local questions and local tools.

## How do backups work?

Export JSON from the toolbox, then import on the same or another install. Import merges roots, tracks, favorites, playlists, and non-sensitive settings without deleting existing local content. Online consent and credentials are intentionally excluded and must be granted again on the new install.

## How do I verify release artifacts?

Run `scripts/release.ps1`; it writes `SHA256SUMS.txt` next to the artifacts. Android artifacts are signed with the keystore provided via environment variables. See `docs/release-process.md` for the full checklist.

## Is iOS supported?

Source, configuration, and build scripts exist, but the iOS target was not compiled or verified on macOS/Xcode in this development environment. Android was verified on an x86_64 emulator and single-ABI `arm64-v8a`/`armeabi-v7a` debug APKs were built, but physical-device verification is still pending. See `docs/platform-support.md` and `docs/known-issues.md`.

## Where is the license?

QILV is licensed under AGPL-3.0-only. See `LICENSE` and `THIRD_PARTY_NOTICES.md`.
