# Agent Guidance

## Product

- 栖律 (QILV) is a local-first, cross-platform music app built with a Go core and Flutter clients, using `music-lib` for music-source integrations.
- The music toolbox and built-in AI assistant are first-class features on every platform.
- Project license: `AGPL-3.0-only`.

## Architecture and maintainability

- Keep business logic in focused Go packages. Flutter owns presentation and platform UI; API, CLI, MCP, and AI tools should reuse the same application use cases.
- Keep `music-lib` behind source adapters. Report provider capabilities truthfully and do not silently discard provider data.
- Handwritten `.go` and `.dart` files, including tests, must stay at or below **1,000 lines**. Split cohesive responsibilities before exceeding the limit. Generated and third-party files are excluded.

## UI

- Prefer Flutter's built-in Material widgets and components (`Scaffold`, `ListTile`, `Button`, `Dialog`, `BottomSheet`, `Chip`, etc.). Custom UI should wrap, compose, or extend built-in widgets rather than reimplementing controls or interactions from scratch.
- Only create fully custom UI components when built-in widgets cannot meet a concrete product or platform requirement; keep them minimal, theme-aware, and accessible.

## Language and formatting

- Write code comments and documentation in English. Keep `README.md` in Chinese and provide `README.en.md` in English.
- Before committing, run `gofmt` on changed Go files and `dart format` on changed Dart files, plus relevant tests and checks.

## Git workflow

- Work directly on `main`. Use short English semantic commit messages, such as `feat: add library scanner`.
- Stage only files changed for the current task. Review the staged file list and diff before committing; never include unrelated worktree changes.
- Push to `main` after the relevant checks pass. Keep `reference/` clones and other local-only research artifacts out of commits.
