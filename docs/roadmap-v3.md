# QILV Development Roadmap: v2.x.x → v3.0.0

Baseline: `v2.0.0` (local-first library, playback, toolbox, AI assistant, capability-gated online search/playback/lyrics/download for four providers). The goal of `v3.0.0` is a genuinely usable daily-driver music app that makes full, efficient, and compliant use of `music-lib` while keeping QILV local-first.

Guiding principles:

- All `music-lib` calls stay behind adapters in `backend/internal/sources`; provider differences and limits are reported truthfully through the capability matrix.
- No DRM bypass, audio decryption, unauthorized scraping, or hidden auto-downloads; online actions require explicit opt-in and clear attribution.
- Each phase ends with `scripts/check.ps1`, updated `CHANGELOG.md`, docs, version bump via `scripts/bump-version.ps1`, a `v<version>` tag, and release artifacts built by `.github/workflows/release.yml` using the convention in [`docs/asset-naming.md`](asset-naming.md).
- Every phase must preserve existing local library, playback, toolbox, assistant, migration, and backup behavior.

## Phase 1 — `v2.1.0`: music-lib adapter foundation and efficiency

Goal: make provider integration a solid, reusable platform before adding many features.

- [x] Define capability interface contracts for `Search`, `ParseLink`, `Album`, `Playlist`, `Ranking`, `Category`, `UserPlaylist`, `Lyrics`, `Qualities`, `Login/QR`, and account status; keep provider-specific details behind adapters.
- [x] Extend the capability matrix (`docs/provider-capabilities.md`, `GET /api/v1/sources`, Flutter models/UI) with the new capability flags, login requirements, and `previewOnly` state.
- [x] Cache provider client instances keyed by `source + cookie fingerprint` so quality probes, tokens, and provider caches are reused; invalidate on cookie change/logout and test cache reuse.
- [x] Add quality-probe caching with TTL, separately expose nominal versus currently available tiers, and avoid re-probing on every track action.
- [x] Add per-provider concurrency limits, request timeouts, backoff, and a short cooldown/circuit-breaker in provider status so one slow source cannot stall Discover or downloads.
- [x] Expand structured error classification for all provider error strings (`cookie/paid/copyright/region/quality/provider unavailable/empty stream`).
- [x] Add contract tests with mock providers and recorded/local HTTP fixtures covering every advertised capability; keep provider payload metadata (`extra`, `is_vip`, `cover`, `link`, `size`, `bitrate`) intact.
- [x] Document the capability matrix, adapter interfaces, and test strategy; pass all checks and release with Actions.

Exit criteria: adapters are capability-typed, cached, rate-limited, mock-tested, and documented; existing four providers pass end-to-end search/stream/lyrics/download tests with no regression.

## Phase 2 — `v2.2.0`: Provider expansion wave 1

Goal: broaden catalog coverage with providers that share the core `music-lib` interfaces.

- [x] Add adapters for `migu`, `qianqian`, `jamendo`, `fivesing`, and `bilibili` with optional Cookie handling and truthful capability entries.
- [x] Add provider-specific compliance notes, region/rate-limit text, and known unstable features (for example Qianqian/Jamendo playlist search).
- [x] Verify each new provider across search, link parse, quality probe, stream/download resolution, lyrics, albums, playlists, rankings, categories, and user playlists where implemented; report unsupported capabilities explicitly.
- [x] Add mock/recorded provider tests and live smoke commands that never run automatically without opt-in; keep no-network tests green.
- [x] Ensure Flutter source chips, settings, capability display, and cookie fields work without hardcoded per-provider UI branches.
- [x] Document provider coverage and authorization notes in `docs/provider-capabilities.md`.

Exit criteria: eight providers are selectable and truthfully advertise their capabilities; mock end-to-end tests cover each new adapter; live failures never hide other providers.

## Phase 3 — `v2.3.0`: Discover hub and link import

Goal: make online discovery useful without requiring a search keyword.

- [x] Add Go use cases and API endpoints for provider rankings/top lists, top-list songs, hot songs, albums, playlists, recommended playlists, playlist categories/category playlists, and link parsing.
- [x] Implement source detection and validation for shared song/playlist/album links, preserving provider metadata and returning clear unsupported/invalid-link errors.
- [x] Add short-lived caching for Discover data and clear loading/empty/offline/error states per section.
- [x] Redesign Discover in Flutter with charts/hot songs, playlists/categories, album/playlist detail views, search history/filters, and a "paste link" import entry.
- [x] Support playing/downloading a remote collection with explicit user action, queueing behavior, and duplicate/quality handling.
- [x] Allow importing a remote playlist into a local QILV playlist with duplicate-safe merging and confirmation.
- [x] Add tests for endpoints, link parsing, caching, and Flutter models/widgets; update docs.

Exit criteria: users can browse charts/playlists/albums, open shared links, and play/download/import with clear attribution and no hidden network calls.

## Phase 4 — `v2.4.0`: Account, QR login, and personal playlists

Goal: remove manual Cookie friction and unlock account-aware capabilities.

- [x] Add QR login session endpoints for `netease`, `qq` (QQ and WeChat), `kugou`, and `bilibili` where supported, with expiry, polling backoff, cancel, and error states.
- [x] Add a Flutter QR login flow in source settings that stores the returned Cookie only in platform secure storage and supports logout/clear.
- [x] Add account status (`IsVipAccount`) and credential validation/connection test in the source settings UI.
- [x] Add user playlist browsing and import from providers that support `GetUserPlaylists` with a valid account.
- [x] Ensure cookies never appear in logs, API responses, backups, or release artifacts; add tests for secure storage handoff and logout invalidation.
- [x] Update capability docs and provider settings UI with login state and limitations.

Exit criteria: at least `netease`, `qq`, and `kugou` can log in via QR code in the app, show account/VIP status, and browse/import user playlists; no secret leakage in tests or logs.

## Phase 5 — `v2.5.0`: Playback, lyrics, and download-to-library polish

Goal: make online and local listening feel cohesive and resilient.

- [x] Parse timed lyrics (enhanced LRC/YRC/QRC/KRC output from `music-lib` including translation/romanization) and show synchronized highlighted lyrics during playback; unify local `.lrc` and remote lyrics views.
- [x] Make remote tracks first-class queue items with stream URL expiry handling, explicit retry, and re-resolution; never silently downgrade quality.
- [x] Integrate completed downloads into the library/download views: playable entries, checksum/dedupe status, resumable jobs, and a safe removal flow; keep app-data storage policy documented.
- [x] Add cover art fetching/caching policy for remote tracks and albums (with explicit provider/authorization notes and cache limits) without modifying audio files.
- [x] Improve playback UX: queue reordering, search within queue, clear error banners, reconnect/retry actions, and responsive phone/tablet/desktop layouts.
- [x] Add tests for timed-lyrics parsing, remote queue re-resolution, download recovery, and cache limits; verify on Windows and Android emulator.

Exit criteria: remote playback handles expiry/failures gracefully, lyrics follow playback, downloads are usable from the library/download UI, and Windows/Android smoke tests pass.

## Phase 6 — `v2.6.0`: Preview-only providers and compliance

Goal: add broadly useful international catalogs without overstepping authorization.

- [x] Add `apple` and `spotify` adapters marked `previewOnly`; expose catalog search/albums/playlists/rankings/lyrics but only `preview` quality streams (and clearly label preview playback/download behavior).
- [x] Reject full-quality requests with explicit capability/DRM-policy errors; never integrate external DRM removal tools.
- [x] Add Spotify config parsing for `client_id`/`client_secret`/`access_token`/`refresh_token`/`market` and Apple storefront/media-user-token inputs in source settings with validation.
- [x] Review `soda` preview-only feasibility and document whether it is deferred; if added, enforce preview fallback and explicitly document signer limitations.
- [x] Update capability matrix, FAQ, known issues, and privacy/license docs; add mock tests for preview-only gating.
- [x] Record live smoke results without making network tests mandatory.

Exit criteria: Apple/Spotify are usable for metadata, rankings, and labeled previews only; compliance documentation and tests prove full streams cannot be requested or misrepresented.

## Phase 7 — `v2.7.0`: AI assistant v2 and safe automation

Goal: make the assistant genuinely useful with music-lib and library context under explicit control.

- [x] Add a connection test, retry, safe Markdown rendering, and clear streaming/tool-call status states in assistant settings/UI.
- [x] Implement read-only assistant tools backed by shared Go use cases: library search, library statistics, metadata/playlist/duplicate inspection, local/remote lyrics lookup, and opt-in online catalog search.
- [x] Add per-tool privacy controls, path redaction, request/size limits, prompt-injection defenses, and offline/provider-unavailable degradation.
- [x] Add optional write tools (favorite, playlist add/remove, library metadata edit) only with explicit button confirmation and an audit log; default off.
- [x] Add mocked-provider tests for streaming, tool calls, permission prompts, errors, delays, and confirmation flows; verify secrets never appear in logs.
- [x] Document assistant capabilities, limits, and data flow.

Exit criteria: assistant tools are read-only by default, any write requires explicit confirmation and audit logging, mocked tests cover tool and error flows, and assistant remains usable offline with clear errors.

## Phase 8 — `v3.0.0`: Daily-driver polish and cross-platform GA

Goal: deliver a coherent, reliable, well-documented release across supported platforms.

- [x] Complete UI/UX refinement for library, Discover, player, toolbox, assistant, and settings: empty/loading/error states, accessibility labels, keyboard navigation, and responsive layouts.
- [ ] Verify physical Android devices (`arm64-v8a` and `armeabi-v7a`) and complete at least one Windows release smoke test; document results. *(Windows portable release smoke test completed 2026-12-29: bundled `qilv-core.exe` auto-start, token-protected health check, clean shutdown. Android physical arm64 verification on 2027-01-02 covered public `Music/qilv/` download publishing and tag embedding with a debug-signed temporary package id; broad device matrix and release-signed physical runs remain unverified and are documented in `docs/platform-support.md` / `docs/known-issues.md`.)*
- [x] Build and verify iOS/macOS targets on macOS/Xcode if available; otherwise keep source/scripts ready and list as known limitation without claiming verification. *(No macOS/Xcode available: iOS source, `Info.plist` configuration, `scripts/build-ios.sh`, and `scripts/release-ios.sh` remain ready and are listed as unverified limitations.)*
- [x] Run large-library/performance/cache/startup budgets at 10,000 tracks and document results; ensure backup/migration round-trips from `v1.x`/`v2.x` databases.
- [x] Complete release signing setup (Android production keystore via repository secrets, Windows installer/signing where available), test `scripts/release.ps1` locally and `.github/workflows/release.yml` on tags. *(Android repository signing secrets are configured; the release workflow built, signed, and `apksigner`-verified single-ABI APKs on `v2.7.0` and `v3.0.0-rc.1`; local `scripts/release.ps1` Windows packaging and the Android release fail-closed guard were verified. `v3.0.0-rc.1` assets and `SHA256SUMS.txt` were verified after fixing the workflow checksum step. Windows Authenticode signing and an Inno Setup installer are not available in this environment.)*
- [x] Finalize README (zh/en), FAQ, platform support matrix, known issues, provider capability matrix, privacy/security/license review, and changelog.
- [x] Tag `v3.0.0-rc.1`, run stability/bugfix pass, then tag `v3.0.0`; publish assets using the naming convention in [`docs/asset-naming.md`](asset-naming.md). *(`v3.0.0-rc.1` was tagged, its CI/Release workflows passed, and the stability pass fixed the release checksum step and verified rc.1 assets; final `v3.0.0` follows the same workflow.)*

Exit criteria: all previous phase checklists are complete; CI and release workflow are green; signed/verified artifacts and checksums follow `docs/asset-naming.md`; the app is usable as a daily local-first music client with multiple verified `music-lib` sources, discovery, accounts, synced lyrics, downloads, and assistant tools.

## Release and asset conventions

- Version numbers: minor releases for each phase (`v2.1.0` … `v2.7.0`), release candidate before `v3.0.0`, patch releases `v2.x.y` for fixes only.
- Every release uses `scripts/bump-version.ps1`, updates `CHANGELOG.md`, passes `scripts/check.ps1`, and triggers `.github/workflows/release.yml` on tag push or manual dispatch.
- Asset filenames are defined in [`docs/asset-naming.md`](asset-naming.md): `qilv-<version>-<platform>-<arch>[-<variant>].<ext>`, plus `RELEASE_NOTES.md` and `SHA256SUMS.txt`; Git tags keep the `v` prefix while filenames omit it.
