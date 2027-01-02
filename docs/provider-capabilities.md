# Provider Capability Matrix

QILV wraps `music-lib` behind source adapters in `backend/internal/sources`. The same matrix is exposed at runtime through `GET /api/v1/sources` (each entry has `capabilities` and `status`). Only providers wired by QILV adapters are listed; unused `music-lib` packages are not advertised.

## Capabilities

| Provider | Search | Metadata | Stream | Download | Lyrics | Login / cookies | Region | Rate limits | Authorization notes |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `netease` (网易云音乐) | Yes | Yes | Yes | Yes | Yes | Cookie optional. Anonymous search/metadata works; some tracks and quality tiers need login or membership entitlement. | Provider account/region rules apply. | Interactive use only; provider may throttle or change endpoints. | Unofficial `music-lib` endpoint; use only for content you are authorized to access. No DRM bypass or unauthorized scraping. |
| `qq` (QQ 音乐) | Yes | Yes | Yes (requires Cookie) | Yes (requires Cookie) | Yes | Cookie required for stream/download. `music-lib` reports no playable stream tier for anonymous requests; search/metadata still work anonymously. | Provider account/region rules apply. | Interactive use only; provider may throttle or change endpoints. | Unofficial `music-lib` endpoint; use only for content you are authorized to access. No DRM bypass or unauthorized scraping. |
| `kugou` (酷狗音乐) | Yes | Yes | Yes | Yes | Yes | Cookie optional. Higher/VIP tiers depend on track privilege and account Cookie. | Provider account/region rules apply. | Interactive use only; provider may throttle or change endpoints. | Unofficial `music-lib` endpoint; use only for content you are authorized to access. No DRM bypass or unauthorized scraping. |
| `kuwo` (酷我音乐) | Yes | Yes | Yes | Yes | Yes | Cookie optional. Lossless/VIP tiers depend on account entitlement. | Provider account/region rules apply. | Interactive use only; provider may throttle or change endpoints. | Unofficial `music-lib` endpoint; use only for content you are authorized to access. No DRM bypass or unauthorized scraping. |
| `migu` (咪咕音乐) | Yes | Yes | Yes | Yes | Yes | Cookie optional. | Provider account/region rules apply. | Interactive use only; provider may throttle or change endpoints. | Unofficial `music-lib` endpoint; use only for content you are authorized to access. No DRM bypass or unauthorized scraping. |
| `qianqian` (千千音乐) | Yes | Yes | Yes | Yes | Yes | Cookie optional. | Provider account/region rules apply. | Interactive use only; provider may throttle or change endpoints. | Unofficial `music-lib` endpoint; some upstream endpoints can be unstable. Use only for authorized content. |
| `jamendo` (Jamendo) | Yes | Yes | Yes | Yes | Yes | No login required. | Depends on Jamendo catalog/network access. | Interactive use only; provider may throttle or change endpoints. | Public Jamendo catalog via `music-lib`; respect each track's license before downloading or reuse. |
| `fivesing` (5sing) | Yes | Yes | Yes | Yes | Yes | Cookie optional. | Provider account/region rules apply. | Interactive use only; provider may throttle or change endpoints. | Unofficial `music-lib` endpoint; use only for content you are authorized to access. No DRM bypass or unauthorized scraping. |
| `bilibili` (Bilibili) | Yes | Yes | Yes | Yes | Yes | Cookie optional; some content may require login/membership. | Provider account/region rules apply. | Interactive use only; provider may throttle or change endpoints. | Unofficial `music-lib` endpoint; audio comes from Bilibili content and may be restricted. Use only for authorized content. |
| `joox` (JOOX) | Yes | Yes | Yes | Yes | Yes | Cookie optional. | Provider account/region rules apply. | Interactive use only; provider may throttle or change endpoints. | Unofficial `music-lib` endpoint; use only for content you are authorized to access. No DRM bypass or unauthorized scraping. |
| `soda` (汽水音乐) | Yes | Yes | Preview only by default | No | Yes | Cookie optional. Unstable QR login is not exposed by QILV. | Provider account/region rules apply. | Interactive use only; provider may throttle or change endpoints. | Preview-first in QILV: metadata/search/rankings/playlists/albums/categories/user playlists/lyrics and authorized preview playback via `music-lib`. Full tracks may require provider signer support configured in `music-lib`; QILV does not bypass provider protections. |
| `apple` (Apple Music) | Yes | Yes | Preview only | No | Yes | Cookie optional (media-user-token/storefront may be supplied as configured cookie/token). | Storefront/region rules apply. | Interactive use only; provider may throttle or change endpoints. | Preview-only in QILV: metadata/search/rankings/playlists/albums/lyrics and authorized preview playback only. No full-quality stream/download, no DRM bypass. |
| `spotify` (Spotify) | Yes | Yes | Preview only | No | Yes | Cookie/token optional (client credentials/access/refresh token/market may be required by music-lib config). | Market/account region rules apply. | Interactive use only; provider may throttle or change endpoints. | Preview-only in QILV: metadata/search/rankings/playlists/albums/lyrics and authorized preview playback only. No full-quality stream/download, no DRM bypass. |

## Feature matrix (music-lib v1.1.2)

QILV derives `Capability` flags from the wired `music-lib` providers instead of
advertising every method that exists on a provider type. `music-lib` ships
stub methods that return unsupported errors for some sources, so the runtime
matrix is verified by tests in `backend/internal/sources/online_test.go`.

| Provider | Parse link | Search album | Search playlist | Album detail | Playlist detail | Charts / hot songs | Categories | Recommended | User playlists | QR / account | Preview only |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `netease` | Yes | Yes | Yes | Yes | Yes | Yes / Yes | Yes | Yes | Yes | Yes / Yes | No |
| `qq` | Yes | Yes | Yes | Yes | Yes | Yes / Yes | Yes | Yes | Yes | Yes / Yes | No |
| `kugou` | Yes | Yes | Yes | Yes | Yes | Yes / Yes | Yes | Yes | Yes | Yes / Yes | No |
| `kuwo` | Yes | Yes | Yes | Yes | Yes | Yes / Yes | Yes | Yes | No | No / No | No |
| `migu` | Yes | Yes | Yes | Yes | Yes | Yes / Yes | Yes | No | No | No / No | No |
| `qianqian` | Yes | Yes | Yes | Yes | Yes | No / No | Yes | No | No | No / No | No |
| `jamendo` | Yes | Yes | Yes | Yes | Yes | No / No | No | No | No | No / No | No |
| `fivesing` | Yes | No | Yes | No | Yes | No / No | No | No | No | No / No | No |
| `bilibili` | Yes | No | Yes | No | Yes | No / No | No | No | No | Yes / Yes | No |
| `joox` | Yes | Yes | Yes | Yes | Yes | No / No | Yes | No | No | No / No | No |
| `soda` | Yes | Yes | Yes | Yes | Yes | Yes / Yes | Yes | No | Yes | No / No | Yes |
| `apple` | Yes | Yes | Yes | Yes | Yes | Yes / Yes | Yes | No | No | No / No | Yes |
| `spotify` | Yes | Yes | Yes | Yes | Yes | Yes / Yes | Yes | Yes | Yes | No / No | Yes |

Provider data is preserved end to end: `model.Song` fields (including provider-specific `extra` metadata, `album_id`, `cover`, `link`, and `is_vip`) are returned by search, kept in the Flutter `RemoteTrack.raw` map, and sent back unchanged when resolving a stream, download, or lyrics request.

The runtime capability matrix exposes the implemented feature flags `parseLink`, `searchAlbum`, `searchPlaylist`, `album`, `playlist`, `ranking`, `hotSongs`, `category`, `recommended`, `userPlaylist`, `qrLogin`, `accountStatus`, and `previewOnly`. QILV only sets flags backed by an adapter and UI flow:

- `netease`, `qq`, `kugou`, `bilibili`: QR login and account/VIP status; `netease`, `qq`, `kugou`, `spotify`, and `soda` support user playlist browsing when a valid Cookie/token is supplied (where supported by music-lib).
- `kuwo`, `migu`, `qianqian`, `jamendo`, `fivesing`, `joox`: browser Cookie entry only (no QR login or VIP probe); `kuwo`/`migu`/`qianqian`/`joox` have no user playlist support in `music-lib`.
- `fivesing` has no album search/detail; `bilibili` has no album or chart support in `music-lib`; `joox` has no ranking/hot-song/recommendation/user-playlist support in `music-lib`.
- `soda` is exposed as `previewOnly=true` with `download=false`; its unstable QR login is not exposed. Full-track playback may require provider signer support configured in `music-lib`.
- `apple` and `spotify` are `previewOnly=true` with `download=false`.

### Typed discovery endpoints

- `POST /api/v1/search` searches songs across selected sources.
- `POST /api/v1/search/albums` and `POST /api/v1/search/playlists` accept the same
  `{query, sources, credentials}` shape and return grouped provider rows in
  provider order. Explicitly selected sources that lack the capability return a
  `skipped` group with `skipReason` instead of calling the provider; when
  `sources` is omitted, unsupported sources are not queried at all.
- `POST /api/v1/sources/hot-songs` accepts an optional `limit` (default 20) and
  calls the provider's native `GetHotSongs` endpoint. It never substitutes a
  chart list for sources that do not support hot songs.
- `POST /api/v1/sources/parse-link` parses song, playlist, and album links for
  every provider advertising `parseLink`; `POST /api/v1/sources/detect-link`
  recognizes those provider domains (including Apple Music, Spotify, and
  Qianqian). The response includes `kind` (`song`, `playlist`, or `album`) and
  the provider's `playlist` metadata when the source returned one, preserving
  `track_count`, `play_count`, `creator`, `description`, `link`, and `extra`.

### QR login and credentials

- `POST /api/v1/sources/qr-login/create` creates a short-lived QR session (`source`, optional `loginType=wx` for QQ WeChat login).
- `POST /api/v1/sources/qr-login/check` polls `{source, key}`. The response carries only `status`/`message`; the confirmed Cookie is returned once as a secure-storage handoff and never logged or persisted by the Go core.
- `POST /api/v1/sources/account-status` checks Cookie presence and VIP status with `IsVipAccount`.
- The Flutter source settings sheet stores returned Cookies only in `flutter_secure_storage`, supports clearing/logout, connection tests, and importing provider user playlists into local QILV playlists.

## Consent and gating

- Online playback, lyrics lookup, quality probing, and downloads are disabled by default.
- `POST /api/v1/sources/online` requires `{"enabled": true, "accepted": true}`. Without acceptance the core returns `terms_not_accepted`; requests while disabled return `online_not_enabled`.
- Search remains available without enabling playback/download, because it only queries provider metadata.
- Provider cookies are supplied per request from `flutter_secure_storage`; the Go core never writes cookies to SQLite or logs them.
- Quality selection never silently downgrades an explicit tier: the provider's exact tier is requested and failures are reported as `quality_unavailable` or `provider_restricted`.
- Quality probes are cached briefly per provider and cookie fingerprint to avoid repeated probing on every track action. A cookie change naturally uses a separate cache key.

## Download policy

- Save location: `<core data dir>/downloads/` on every platform (app-private storage on Android/iOS, QILV data directory on desktop). Paths are sanitized and restricted to that directory.
- Metadata/cover policy: downloaded bytes are stored as returned by the provider, unless the user enables format conversion or metadata embedding. QILV can write title/artist/album and compressed cover art into MP3/FLAC/M4A tags (cover embedding is switchable) and can recode downloads/local copies; local conversion writes a new file and never alters the original audio. On completion, the downloaded file is indexed into the local library (and linked into any local playlist import that queued it).
- Remote cover art is fetched on demand by Flutter `Image.network` for display only; it is not embedded into audio files. Cache is bounded by Flutter's image cache and can be evicted by the OS/runtime.
- Streaming writes go to a `.part` file and are renamed only after completion. Interrupted jobs are marked `download_interrupted` after an app restart because provider stream URLs are short-lived.
- Pause/resume uses HTTP `Range` when the provider supports it (`206 Partial Content` / `Accept-Ranges: bytes`), and restarts from zero when it does not.
- Duplicate/checksum checks: completed jobs record SHA-256. Re-requesting the same source/song/quality returns the existing file; a different job whose downloaded bytes hash to an existing file is marked `duplicate` with `duplicateOf` and does not store a second copy.

## Error codes

The API maps provider failures to stable codes with actionable messages:

- `online_not_enabled`, `terms_not_accepted`, `capability_unsupported`, `source_not_found`
- `login_required`, `vip_required`, `quality_unavailable`, `invalid_quality`
- `region_restricted`, `copyright_restricted`, `provider_restricted`
- `provider_cooldown`, `provider_unavailable`, `provider_error`, `download_failed`, `download_interrupted`
- `download_not_found`, `download_not_active`, `download_not_paused`, `download_not_resumable`

## Runtime controls

- Each provider has a small concurrency limit so one slow source cannot consume all request slots.
- Repeated transient provider failures put a source into a short cooldown; the API returns `provider_cooldown` and source status exposes `cooldownUntil`.
- Provider clients are reused per source/cookie fingerprint; quality probe results are cached per source/cookie fingerprint with a short TTL and are invalidated naturally when credentials change.

## Adapter interfaces and test strategy

- `backend/internal/sources/adapters.go` keeps each `music-lib` provider behind the `Provider` interface (`Search/Qualities/ResolveStream/Lyrics`).
- `backend/internal/sources/contracts.go` defines forward-compatible capability interfaces for Phase 2+ features (`ParseLink`, album/playlist/ranking/category/user playlists, QR login, account status). `collection_search.go`, `links.go`, and the native capability helpers in `discover.go` route provider methods behind adapters and report unsupported capabilities truthfully. Tests assert the advertised matrix matches the pinned `music-lib` behavior.
- Contract tests use mock providers (no network) to verify capability reporting, credential forwarding, partial failures, status/cooldown transitions, quality-cache reuse/invalidation, and error classification. Live provider smoke checks are opt-in only and never required for CI.

## Preview-only compliance (Phase 6)

- `soda`, `apple`, and `spotify` are marked `previewOnly=true` and `download=false`.
- QILV rejects non-preview full-quality stream requests with explicit `preview_only` errors. No DRM bypass, no external DRM removal tools, and no full-stream misrepresentation.
- Soda full-track playback may require provider signer support configured in `music-lib` (cookie and/or signer). QILV exposes Soda as preview-first and does not expose Soda's unstable QR login flow.
- Spotify may require credentials/tokens (`client_id`/`client_secret`/`access_token`/`refresh_token`/`market`) depending on music-lib behavior; provide them only through source settings/secure storage.
- Apple may require storefront/media-user-token context for some catalog operations; unavailable/unauthorized data is reported as provider errors.

## FAQ / known issues

- **Why does a source show preview only?** Licensing/DRM restrictions. QILV only exposes authorized preview playback for those sources.
- **Why did a download/stream fail?** Common causes: online mode disabled, terms not accepted, missing Cookie/login, region/copyright restriction, provider cooldown/rate limit, or preview-only policy.
- **Are cookies uploaded?** No. Cookies are sent per request to the selected provider and stored only in OS secure storage on device.
- **Live smoke tests:** optional/manual only (network/provider dependent). Automated CI uses mock providers/local httptest servers.

## Verification

- Go tests cover capability reporting, credential forwarding, partial search failure, status transitions, error classification, opt-in gating, stream/lyrics/quality endpoints, pause/resume with HTTP Range, checksum deduplication, quality-probe caching, cooldown behavior, preview-only gating, and endpoint download flows using mock providers and local `httptest` servers.
- Live provider availability depends on the provider's current endpoints, account entitlement, and network region; QILV reports provider errors instead of fabricating results.
