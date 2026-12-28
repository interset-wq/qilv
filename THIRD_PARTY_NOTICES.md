# Third-party notices

QILV is licensed under GNU AGPL-3.0-only (see `LICENSE`). This file summarizes
the main third-party components used by the project; the authoritative license
texts ship with each dependency and must be included in binary distributions.

## Go backend

- `modernc.org/sqlite` (desktop/server SQLite driver) — BSD-3-Clause.
- `github.com/mattn/go-sqlite3` (Android SQLite driver) — MIT; bundles SQLite,
  which is in the public domain.
- `github.com/dhowden/tag` — BSD-2-Clause.
- `github.com/guohuiyuan/music-lib` — AGPL-3.0; source adapters follow its
  providers' capabilities and authorization requirements.
- `golang.org/x/mobile`, `golang.org/x/sys`, `golang.org/x/text` — BSD-3-Clause.

## Flutter client and native libraries

- Flutter and Dart — BSD-3-Clause.
- `media_kit` / `media_kit_libs_audio` — MIT; the bundled libmpv and platform
  audio libraries retain their own licenses (LGPL-2.1-or-later / GPL where
  applicable) and notices from the upstream projects.
- `audio_service`, `audio_session` — MIT/BSD-style licenses as listed in
  `app/pubspec.lock`; used for background media sessions and audio focus.
- `provider`, `http`, `path_provider`, `file_picker`, `flutter_secure_storage`,
  `flutter_svg`, `shared_preferences`, `material_ui`, `cupertino_icons` — their
  respective MIT/BSD licenses as listed in `app/pubspec.lock`.

QILV's download manager uses only the Go standard library and does not add a
third-party download dependency. `music-lib` is AGPL-3.0; because QILV is also
AGPL-3.0-only, binary distributions must accompany the corresponding source and
license texts and preserve the AGPL/GPL/LGPL relinking and notice obligations.
See `docs/security-privacy.md` for the license and privacy review.

Before publishing a release artifact, verify the exact dependency versions in
`backend/go.mod` and `app/pubspec.lock` and include the corresponding license
files and source/relink notices required by AGPL/LGPL.
