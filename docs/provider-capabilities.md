# Provider Capability Matrix

QILV wraps `music-lib` behind source adapters in `backend/internal/sources`. The same matrix is exposed at runtime through `GET /api/v1/sources` (each entry has `capabilities` and `status`). Only the four providers wired in this release are listed; unused `music-lib` packages are not advertised.

## Capabilities

| Provider | Search | Metadata | Stream | Download | Lyrics | Login / cookies | Region | Rate limits | Authorization notes |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `netease` (网易云音乐) | Yes | Yes | Yes | Yes | Yes | Cookie optional. Anonymous search/metadata works; some tracks and quality tiers need login or membership entitlement. | Provider account/region rules apply. | Interactive use only; provider may throttle or change endpoints. | Unofficial `music-lib` endpoint; use only for content you are authorized to access. No DRM bypass or unauthorized scraping. |
| `qq` (QQ 音乐) | Yes | Yes | Yes (requires Cookie) | Yes (requires Cookie) | Yes | Cookie required for stream/download. `music-lib` reports no playable stream tier for anonymous requests; search/metadata still work anonymously. | Provider account/region rules apply. | Interactive use only; provider may throttle or change endpoints. | Unofficial `music-lib` endpoint; use only for content you are authorized to access. No DRM bypass or unauthorized scraping. |
| `kugou` (酷狗音乐) | Yes | Yes | Yes | Yes | Yes | Cookie optional. Higher/VIP tiers depend on track privilege and account Cookie. | Provider account/region rules apply. | Interactive use only; provider may throttle or change endpoints. | Unofficial `music-lib` endpoint; use only for content you are authorized to access. No DRM bypass or unauthorized scraping. |
| `kuwo` (酷我音乐) | Yes | Yes | Yes | Yes | Yes | Cookie optional. Lossless/VIP tiers depend on account entitlement. | Provider account/region rules apply. | Interactive use only; provider may throttle or change endpoints. | Unofficial `music-lib` endpoint; use only for content you are authorized to access. No DRM bypass or unauthorized scraping. |

Provider data is preserved end to end: `model.Song` fields (including provider-specific `extra` metadata, `album_id`, `cover`, `link`, and `is_vip`) are returned by search, kept in the Flutter `RemoteTrack.raw` map, and sent back unchanged when resolving a stream, download, or lyrics request.

## Consent and gating

- Online playback, lyrics lookup, quality probing, and downloads are disabled by default.
- `POST /api/v1/sources/online` requires `{"enabled": true, "accepted": true}`. Without acceptance the core returns `terms_not_accepted`; requests while disabled return `online_not_enabled`.
- Search remains available without enabling playback/download, because it only queries provider metadata.
- Provider cookies are supplied per request from `flutter_secure_storage`; the Go core never writes cookies to SQLite or logs them.
- Quality selection never silently downgrades an explicit tier: the provider's exact tier is requested and failures are reported as `quality_unavailable` or `provider_restricted`.

## Download policy

- Save location: `<core data dir>/downloads/` on every platform (app-private storage on Android/iOS, QILV data directory on desktop). Paths are sanitized and restricted to that directory.
- Metadata/cover policy: downloaded bytes are stored as returned by the provider. QILV records metadata in the download job record and does not rewrite audio tags or embed cover art or lyrics into the file.
- Streaming writes go to a `.part` file and are renamed only after completion. Interrupted jobs are marked `download_interrupted` after an app restart because provider stream URLs are short-lived.
- Pause/resume uses HTTP `Range` when the provider supports it (`206 Partial Content` / `Accept-Ranges: bytes`), and restarts from zero when it does not.
- Duplicate/checksum checks: completed jobs record SHA-256. Re-requesting the same source/song/quality returns the existing file; a different job whose downloaded bytes hash to an existing file is marked `duplicate` with `duplicateOf` and does not store a second copy.

## Error codes

The API maps provider failures to stable codes with actionable messages:

- `online_not_enabled`, `terms_not_accepted`, `capability_unsupported`, `source_not_found`
- `login_required`, `vip_required`, `quality_unavailable`, `invalid_quality`
- `region_restricted`, `copyright_restricted`, `provider_restricted`
- `provider_unavailable`, `provider_error`, `download_failed`, `download_interrupted`
- `download_not_found`, `download_not_active`, `download_not_paused`, `download_not_resumable`

## Verification

- Go tests cover capability reporting, credential forwarding, partial search failure, status transitions, error classification, opt-in gating, stream/lyrics/quality endpoints, pause/resume with HTTP Range, checksum deduplication, and endpoint download flows using mock providers and local `httptest` servers.
- Live provider availability depends on the provider's current endpoints, account entitlement, and network region; QILV reports provider errors instead of fabricating results.
