# music-lib Capability Inventory and Integration Opportunities

Exploration date: 2026-12-28. Inspected dependency `github.com/guohuiyuan/music-lib v1.1.2` (local reference clone `cd52402`, 2026-12-23). QILV depends on this exact module version.

> This document records the original exploration. The current wired-provider matrix and runtime behavior are documented in [`provider-capabilities.md`](provider-capabilities.md). Thirteen provider packages from `music-lib` v1.1.2 are wired behind QILV adapters (including `joox` and preview-first `soda`), with typed album/playlist search and shared-link parsing.

## What QILV uses today

QILV wires thirteen providers (`netease`, `qq`, `kugou`, `kuwo`,
`migu`, `qianqian`, `jamendo`, `fivesing`, `bilibili`, `joox`, `soda`,
`apple`, `spotify`) behind `backend/internal/sources/adapters.go` and uses:

- `Search`, `SearchAlbum`, `SearchPlaylist` for typed online search
- `AvailableQualityOptions()` and `GetDownloadURLWithQuality` for exact-quality
  stream resolution
- `GetLyrics(song)` for enhanced lyrics; the Flutter parser groups same-timestamp
  original/romanization/translation lines returned by `ConvertVerbatimLRC`
- Native capability helpers for top lists, hot songs, playlist/album details,
  categories, recommendations, user playlists, shared-link parsing, QR login,
  account status, and provider-specific quality/token configuration
- Per-source client reuse keyed by cookie fingerprint, with credentials kept in
  platform secure storage

Provider JSON (songs, playlists, top lists, categories, including `Extra`,
`IsVIP`, `Cover`, `Link`, `AlbumID`, `Size`, `Bitrate`, counts, and update
frequency) is preserved end to end. The historical sections below record the
original exploration; current runtime behavior lives in
[`provider-capabilities.md`](provider-capabilities.md).

## Provider capability matrix (v1.1.2)

| Provider | Search / Parse link | Stream / Download | Quality tiers | Lyrics | Album | Playlist | Recommended | Top lists / hot songs | Categories | User playlists | QR login | Account status | Notes / compliance fit |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `netease` | Yes / Yes | Yes | 9 tiers (Master→128k; VIP tiers) | Yes (LRC/YRC + translation/romanization) | Yes | Yes | Yes | Yes | Yes | Yes | Yes | `IsVipAccount` | Full capability; unofficial endpoints |
| `qq` | Yes / Yes | Yes (needs Cookie for streams) | 7 tiers (Master→128k; VIP tiers) | Yes (QRC + translation/romanization) | Yes | Yes | Yes | Yes | Yes | Yes | Yes (QQ and WeChat) | `IsVipAccount` | Full capability; anonymous quality probe returns no stream tier |
| `kugou` | Yes / Yes | Yes | 6 tiers (Hi-Res→64k) | Yes (KRC + translation via KRC language) | Yes | Yes | Yes | Yes | Yes | Yes | Yes | `IsVipAccount` | Full capability; premium tiers depend on cookie/privilege |
| `kuwo` | Yes / Yes | Yes | 4 tiers (Hi-Res→128k) | Yes | Yes | Yes | Yes | Yes | Yes | Yes | No | No | Full capability except login/account status |
| `migu` | Yes / Yes | Yes | 7 tiers (Master→64k) | Yes | Yes | Yes | No | Yes | Yes | Yes | No | No | Mainstream addition; cookie optional |
| `qianqian` | Yes / Yes | Yes | 4 tiers (Lossless→64k) | Yes | Yes | Yes | No | Yes | Yes | Yes | No | No | Playlist search is flagged unstable in README |
| `soda` | Yes / Yes | Yes (preview without signer) | 6 tiers incl. preview; VIP/Atmos | Yes | Yes | Yes | Yes | Yes | Yes | Yes | Yes | `IsVipAccount` | Full streams need official client signer or remote signer; otherwise preview only; review compliance before enabling |
| `bilibili` | Yes / Yes | Yes | Hi-Res/Atmos/192k/132k/64k | Yes | No | Yes | No | Yes | Yes | Yes | Yes | `IsVipAccount` | Cookie optional; music from video pages; FLAC/Hi-Res support |
| `fivesing` | Yes / Yes | Yes | 320k/192k/128k MP3 | Yes | No | Yes | No | Yes | Yes | Yes | No | No | Original/indie music community; cookie optional |
| `jamendo` | Yes / Yes | Yes | FLAC/320k/192k/OGG/96k | Yes | Yes | Yes | No | Yes | Yes | Yes | No | No | CC/independent music catalog; good compliance fit; playlist search unstable |
| `joox` | Yes / Yes | Yes | Lossless→64k | Yes | Yes | Yes | No | Yes | Yes | Yes | No | No | `New("")` uses a built-in fallback cookie; verify terms before enabling |
| `apple` | Yes / Yes | Preview only | Preview (m4a) | Yes | Yes | Yes | No | Yes | Yes | No | No | No | Catalog/lyrics/rankings usable; full stream explicitly requires DRM support outside library; preview only |
| `spotify` | Yes / Yes | Preview only | Preview (m4a) | Yes | Yes | Yes | Yes | Yes | Yes | Yes | No | No | Config via JSON/query (`client_id`, `client_secret`, `access_token`, `refresh_token`, `market`); full stream DRM-protected; preview only |

The four wired providers expose all shared capability interfaces: search/parse, exact-quality download URL, albums, playlists, recommended playlists, rankings/top lists/hot songs, playlists categories, user playlists, and lyrics. `netease`, `qq`, and `kugou` additionally expose QR login and VIP account checks.

## High-value capabilities not yet exposed by QILV

1. **Direct link parsing** — every provider implements `Parse(link)`, most implement `ParsePlaylist(link)` and `ParseAlbum(link)`. This enables "paste a share link" import for single tracks, albums, and playlists without search. The parser validates provider links and returns the same `model.Song`/`model.Playlist` structures.
2. **Charts and hot songs** — all wired providers implement `GetTopLists()`, `GetTopListSongs(id)`, and `GetHotSongs(limit)`. `model.TopList` carries cover, description, update frequency, track count, play count, link, and source; ranked songs keep `Extra["rank"]`. This can power a useful Discover home without a search query.
3. **Albums and playlists browsing** — `SearchAlbum`/`GetAlbumSongs`, `SearchPlaylist`/`GetPlaylistSongs`, `GetRecommendedPlaylists`, `GetPlaylistCategories`, and `GetCategoryPlaylists` are available on the wired providers. This enables provider charts/playlist browsing and one-click "play/download all" or import into local playlists.
4. **QR login for cookies** — `netease`, `qq`, and `kugou` expose `CreateQRLogin`/`CheckQRLogin`; QQ also has `CreateWXQRLogin` or `CreateQRLoginByType("qq"|"wx")`. The result returns a Cookie (and sometimes `Cookies` map) that can be placed into the existing secure-storage cookie store, unlocking VIP QQ tracks and premium quality tiers without manual cookie copying. `model.QRLoginSession` carries `URL`, optional `ImageURL`, expiry, and extra fields.
5. **VIP account status** — `netease`, `qq`, and `kugou` expose `IsVipAccount()`, useful in source settings to explain why premium quality tiers are unavailable.
6. **User playlists** — `GetUserPlaylists(page, limit)` is available for the wired providers and most other providers when a valid cookie/account is configured; good for importing a user's existing playlists.
7. **Richer timed lyrics** — `GetLyrics` returns enhanced LRC built from YRC/QRC/KRC/LRC with `orig`, `roma`, and `ts` (translation) lines merged in order. The inline `[mm:ss.xx]` tags include word-level timing where providers support it. QILV currently shows lyrics as plain selectable text; a timed parser + synced highlight is possible using the existing output (or the exported `lyrics.ParseLRC`/`ParseKRC` helpers) without extra provider calls.
8. **Provider instance reuse and caching** — music-lib clients cache quality probes (`availableQualityCache`), OAuth tokens (Spotify/Apple), and probe results in instance fields. QILV currently calls `New(cookie)` for every operation, recreating clients and discarding these caches. Reusing instances keyed by source + cookie fingerprint (and clearing on cookie change) would reduce latency and provider request volume.
9. **Additional provider coverage** — `migu`, `qianqian`, `jamendo`, `fivesing`, `bilibili`, `joox`, `apple`, and `spotify` implement the same core interfaces. Recommended staged order:
   - First wave (least friction, broad utility): `migu`, `qianqian`, `jamendo`, `fivesing`, `bilibili`.
   - Second wave (preview-only, clearly labeled): `apple` and `spotify` limited to `preview` quality, with UI labeling and no claims of full streaming/download.
   - Deferred pending compliance review: `soda` full-track signing (preview-only could be added safely if desired).

## Compliance and reliability guardrails

- Do not expose audio decryption helpers (`netease.DecryptNCM`, `qq.DecryptQQ`/`Decrypt`, etc.) in QILV; they enable DRM/file-format circumvention and are outside the product's authorization model.
- For `apple`/`spotify`, advertise only `preview` quality; music-lib explicitly returns errors for full-quality requests. Do not use external DRM removal tools (`gamdl`, etc.).
- For `soda`, keep full-stream signing out of scope unless reviewed; if added, advertise preview fallback exactly as returned by `DownloadInfo.Preview`.
- Extend the capability matrix in `docs/provider-capabilities.md` and `GET /api/v1/sources` with any new capability flags (`parse`, `album`, `playlist`, `ranking`, `login`, `previewOnly`, etc.) before exposing UI actions.
- Provider functions mostly do not accept `context.Context`; QILV's `runWithContext` timeout returns to the caller but the underlying request goroutine may finish in the background. Reusing clients and limiting concurrency reduces pressure on provider endpoints.
- Provider errors use varied wording (`cookie required for kugou vip download`, `download url not found (might be paid song)`, `migu returned no accessible download quality`, etc.); expand `ClassifyError` tests for new providers.

## Suggested next implementation slices

1. Add capability flags `parse`, `ranking`, `album`, `playlist`, `login` to `sources.Capability`, implement `ParseLink`/`Rankings`/`Playlists`/`Albums` methods on the source service, and expose endpoints.
2. Add QR login session endpoints for `netease`/`qq`/`kugou` and a source settings QR dialog that stores the resulting cookie securely.
3. Cache provider instances per source+cookie hash; add tests asserting quality probes are reused.
4. Add timed lyrics parsing/highlighting and link-import UI on Discover.
5. Add `migu`, `qianqian`, `jamendo`, `fivesing`, and `bilibili` adapters with capability-specific tests and mock provider coverage; then evaluate preview-only `apple`/`spotify`.
