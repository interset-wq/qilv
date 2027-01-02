# QILV Development Roadmap

Post-`v2.0.0` plan toward `v3.0.0`: [`docs/roadmap-v3.md`](roadmap-v3.md). Release asset names: [`docs/asset-naming.md`](asset-naming.md).

Status baseline: `v2.0.0` (Windows desktop and Android x86_64 Android 16 emulator verified; iOS source/scripts only; see `docs/platform-support.md` and `docs/known-issues.md`).

Release numbering follows Semantic Versioning. Each phase ends with a version tag, updated changelog and README files, passing required checks, and a short release note. Patch releases (`v1.x.y`) are reserved for fixes that do not change the phase scope.

## Phase 1 — `v1.1.0`: Cross-platform foundation

Goal: make the current Windows + Android MVP safe and repeatable to build, test, and install.

- [ ] Verify an `arm64-v8a` build on a physical Android device: install, cold start, SAF picker, scan, rescan after restart, persisted permission, and cached playback.
- [ ] Verify Android lifecycle transitions (background/return, rotation, task removal) and idempotent core start/stop behavior.
- [x] Replace the development API token with a per-install random token stored in platform secure storage; pass it to the embedded core without logging it.
- [x] Avoid fixed-port conflicts by choosing a free loopback port (or equivalent) and returning the active port to Flutter.
- [x] Expose the application/core version consistently in `pubspec.yaml`, the Go core, and `/api/v1/health`.
- [x] Add one local check command and CI workflow covering `gofmt`, `go vet`, Go tests, `dart format`, `flutter analyze`, Flutter tests, and a single-ABI Android build smoke check.
- [x] Document single-ABI build matrix, signing inputs, version bump/changelog process, and third-party license notices (AGPL-3.0-only, SQLite drivers, media_kit, music-lib).
- [ ] Keep `docs/ui-design.html` and `reference/` out of release commits.

Exit criteria: CI is green; Windows and a physical Android device pass the smoke checklist; no open P0/P1 issues.

## Phase 2 — `v1.2.0`: Local library and playback

Goal: make local scanning and playback reliable and pleasant on both Android phones/tablets and Windows.

- [x] Add Android background playback with a foreground service, media notification, lock-screen controls, audio focus, headset/Bluetooth controls, and interruption handling.
- [x] Add queue persistence/restore, shuffle/repeat, and a complete mini-player + expandable queue on phones, tablets, and desktop.
- [x] Handle playback failures and revoked/missing `content://` permissions with clear UI and recovery actions.
- [x] Make SAF scanning incremental and robust: progress reporting, cancel, removed-file cleanup, duplicate handling, revoked-permission handling, and batched background metadata reads.
- [ ] Stress-test large libraries (thousands of tracks) for scan time, memory, battery, and UI responsiveness.
- [x] Enforce and test the 512 MB cache cap; add cache usage display and a clear-cache action.
- [x] Complete responsive and accessibility passes for narrow phones, tablets, and desktop; add semantics labels and keyboard navigation where applicable.
- [x] Ensure favorites, playlists, search, and queue operations have the same semantics across platforms.

Exit criteria: Android phone/tablet background playback works; a large-library scan completes without ANR; Windows regression passes.

## Phase 3 — `v1.3.0`: iOS local-first client

Goal: bring the local-first experience to iPhone and iPad without forking core business logic.

- [ ] Add a macOS build script for a gomobile XCFramework and verify embedded core start/stop in the iOS simulator.
- [ ] Implement iOS file access with the document picker and security-scoped bookmarks or app-managed import; index tracks and cache playback files with the same Go use cases.
- [ ] Add iOS playback with `AVAudioSession`, background audio mode, Now Playing/lock-screen controls, and interruption/route-change handling.
- [ ] Validate media_kit behavior on iOS; fall back to a platform playback bridge only if the chosen stack cannot meet background requirements.
- [ ] Configure `Info.plist` and entitlements; keep signing credentials out of the repository.
- [ ] Add a macOS CI job for formatting, analysis, tests, and unsigned simulator build.
- [ ] Complete responsive iPhone/iPad UI review.

Exit criteria: iOS simulator and at least one signed internal device build scan and play local tracks; background playback checklist passes.

## Phase 4 — `v1.4.0`: Music toolbox

Goal: turn the toolbox into a complete, safe set of shared Go use cases exposed through API/CLI/Flutter.

- [x] Finish duplicate inspection: group candidates with explainable reasons, preview/compare, keep/ignore actions, and confirmation before any deletion (never auto-delete). (Group reasons, preview/compare metadata, confirmed keep-one/remove-other-index-record flow, and persisted ignore/restore actions implemented.)
- [x] Add a metadata editor with validation; implemented as non-destructive library display metadata (`POST /api/v1/tracks/metadata`) that never writes original audio files or Android SAF content.
- [x] Add local lyrics and cover reading/display, with cover caching and optional online lookup only after provider/authorization review. (Local `.lrc`/embedded lyrics and cover caching done; Toolbox → `补全封面与歌词` adds confirmed batch online lookup and non-overwriting `.lrc` sidecar saving.)
- [x] Add playlist/bookmark import and export (M3U/M3U8 and JSON backup) with platform save/open flows and conflict handling. (M3U export, JSON backup merge import, and same-name M3U merge/rename/replace conflict handling done.)
- [x] Add previewed batch rename/organize rules with sanitized paths and an undo path; require explicit confirmation for file changes. (Implemented later with template preview, local-only scope, persisted undo journal, and explicit confirmation.)
- [x] Build the toolbox UI with progress, cancellation, and actionable error states; keep all business logic in Go use cases reusable by API and CLI.

Exit criteria: filesystem-changing tools have dry-run/confirmation/rollback tests; API and Flutter reuse the same Go use cases.

## Phase 5 — `v1.5.0`: AI assistant

Goal: make the assistant useful with local library context while keeping user data and file changes under explicit control.

- [x] Finish OpenAI-compatible provider settings: endpoint/model/api-key stored in OS secure storage with a clear disabled state when unconfigured. (Connection test button still open.)
- [x] Add streaming chat UX with cancel/stop, local conversation history, and timeout/error states. (Retry button and Markdown rendering still open.)
- [ ] Expose read-only tools first (search library, inspect metadata/playlists/duplicates, library statistics); add write tools (playlist/favorite/metadata actions) only with explicit UI confirmation and an audit log. (Currently read-only library context only; no tool-calling protocol yet.)
- [x] Add privacy controls: explicit consent for library metadata (`includeLibrary`, default off), path redaction, and bounded history/request sizes. (Prompt-injection defenses not applicable until tool calls exist.)
- [x] Add mocked-provider tests for streaming and consent gating; Go tests and Flutter analyze/test pass.
- [x] Ensure the assistant degrades gracefully when offline or when the provider is unavailable (inline error with clear message).

Exit criteria: no unconfirmed writes from the assistant; keys never appear in logs; mocked and manual provider tests pass.

## Phase 6 — `v1.6.0`: Online sources and compliant playback

Goal: integrate `music-lib` through source adapters while respecting real provider capabilities and authorization.

- [x] Publish a provider capability matrix (search, metadata, stream, download, lyrics, login/cookies, region, rate limits, authorization notes) and expose it through the API (`docs/provider-capabilities.md`, `GET /api/v1/sources`).
- [x] Keep all provider differences behind source adapters; report capabilities truthfully and never silently drop provider data (full provider song JSON including `extra` is preserved).
- [x] Enable online playback/download only for providers and actions with verified capabilities and authorization; require explicit user opt-in and show clear terms/attribution (`POST /api/v1/sources/online`, default off).
- [x] Add a download manager with quality options actually offered by the provider, progress/pause/resume where supported (HTTP Range), app-data save locations, documented metadata/cover policy (no tag rewrite or cover embedding), and duplicate/checksum checks.
- [x] Add clear errors for region, login, copyright, and provider-unavailable cases; no DRM bypass or unauthorized scraping.
- [x] Add provider status and graceful degradation when a source is offline; test with mock providers and local mock HTTP servers.

Exit criteria: the capability/authorization matrix is published and referenced by the API; mock-provider search, permitted playback resolution, and download flows pass end-to-end tests. Live provider calls still depend on provider availability, region, and account entitlement; they are reported truthfully through errors and status instead of being fabricated.

## Phase 7 — `v2.0.0`: Public release

Goal: ship a supported cross-platform release with a repeatable release process.

- [x] Produce release artifacts through scripts: Windows portable zip (`scripts/release.ps1`), signed single-ABI Android APK (environment keystore; release tasks fail closed without signing inputs; AAB not produced because QILV is not distributed via app stores), and an iOS IPA script (`scripts/release-ios.sh`, unverified on Windows). Universal Android APK is intentionally omitted to keep Go/Flutter single-ABI alignment. Local validation used an ephemeral test keystore and an unsigned Windows build because production certificates were unavailable.
- [x] Automate version/build-number updates and changelog generation (`scripts/bump-version.ps1`, release-note extraction in `scripts/release.ps1`, `SHA256SUMS.txt`); release candidate `v2.0.0-rc.1` was tagged before stable `v2.0.0`.
- [x] Test database migrations from earlier versions and add JSON backup/restore for library state (schema `user_version` migrations v1→v2, backup v2 includes non-sensitive settings while excluding consent/secrets, v1 backups remain importable).
- [x] Complete security/privacy/license review: loopback token, logs, dependency licenses, AGPL obligations, and third-party notices (`docs/security-privacy.md`, `THIRD_PARTY_NOTICES.md`).
- [x] Meet startup, large-library, memory, and cache budgets in automated/local checks (`docs/performance-budgets.md`).
- [ ] Run an opt-in beta for crash/stability feedback. (Not conducted: no external beta channel/testers were available in this environment; verification was limited to automated tests plus Windows and Android emulator smoke testing.)
- [x] Publish user documentation (README zh/en, FAQ, platform support matrix, known issues) and a post-release patch process (`v2.0.x`).

Exit criteria: release scripts, checks, migrations/backups, documentation, and local release artifacts are complete. Open items are tracked in `docs/known-issues.md`: iOS was not compiled on macOS, physical Android devices were not tested, production signing certificates were unavailable, and no external beta was conducted.
