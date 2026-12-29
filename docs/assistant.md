# QILV AI Assistant: Capabilities, Tools, and Data Flow

The assistant is an optional, user-configured OpenAI-compatible chat feature. It can answer general questions and, when explicitly enabled, call a small set of local and online tools through the Go core. It is not a cloud service and has no built-in model or bundled API key.

## Connection and UI

- Configure a compatible HTTPS API base URL (HTTP is allowed only for localhost), model name, and API key in Assistant settings. The API key, settings, tool permissions, and conversation history live in platform secure storage (`flutter_secure_storage`).
- **Test connection** sends a minimal chat completion request to verify the URL, model, and key. Provider errors are shown directly without echoing the key.
- Failed messages expose a **Retry** action that resends the last user turn without duplicating history. Generation can be stopped at any time.
- Assistant answers are rendered with a conservative native Markdown renderer: headings, bold/italic, inline/fenced code, strikethrough, and links as non-clickable text. HTML is displayed as literal text and is never executed; links are never opened by the renderer.
- Streaming responses show live deltas plus tool activity states (`running`, `done`, `denied`, `error`, `confirm_required`). Write-tool confirmations appear as a card with explicit **Confirm** and **Cancel** buttons.

## Tool catalog

All tools are disabled unless their per-tool switch is enabled. Local read-only tools are on by default; online tools and all write tools are off by default.

| Tool | Group | Default | What it returns or changes |
| --- | --- | --- | --- |
| `library_search` | Local read-only | On | Track title, artist, album, format, duration, and favorite flag for matching library tracks. |
| `library_stats` | Local read-only | On | Track/favorite/root/playlist/duplicate-group counts and up to 20 playlist names. |
| `playlist_inspect` | Local read-only | On | Local playlist list or up to 100 tracks in a named playlist (metadata only). |
| `duplicate_inspect` | Local read-only | On | Up to 10 duplicate groups as metadata summaries; never deletes files. |
| `local_lyrics` | Local read-only | On | Contents of a `.lrc` sidecar next to a matching library track, up to 512 KB. |
| `online_search` | Online read-only | Off | Metadata-only search through `music-lib`; limited to 8 results and 5 selected sources. |
| `remote_lyrics` | Online read-only | Off | Provider lyrics for a source/id returned by `online_search`. |
| `favorite_set` | Write | Off (master switch) | Sets or clears a track's favorite flag after confirmation. |
| `playlist_add` | Write | Off (master switch) | Adds a matching track to an existing playlist after confirmation. |
| `playlist_remove` | Write | Off (master switch) | Removes a matching track from an existing playlist after confirmation. |
| `metadata_edit` | Write | Off (master switch) | Updates library-side display metadata without modifying audio files, after confirmation. |

Online tools also require the global online consent in Discover. If online features are disabled or the provider is unavailable, the tool returns a clear error to the model so the assistant can still answer and explain the limitation; the assistant remains usable offline for local questions and local tools.

## Permissions, confirmation, and audit log

- **Per-tool privacy controls:** every tool has an individual switch. The write-tools master switch (`enableWrites`) is separate and defaults off. Disabled tools are not advertised to the model; if a model still requests one, the core rejects it with an explicit permission error and the conversation continues.
- **Explicit confirmation:** when an enabled write tool is requested, the core does not execute it. It creates a single-use confirmation id (valid for five minutes), emits a `confirm` event, and ends the stream. Only a button action in the app calls `POST /api/v1/assistant/confirm` with `approved: true`; cancellation sends `approved: false`.
- **Audit log:** each confirmation decision is appended to `<core data dir>/assistant_audit.jsonl` as a JSON line containing UTC time, tool name, decision (`confirmed`, `denied`, `failed`, or `expired`), bounded argument summary, and result summary. Paths, API keys, and provider cookies are never written. The log has one entry per tool attempt and is not uploaded anywhere.

## Privacy and data flow

1. The app sends the configured endpoint, model, API key, chat history, opt-in flags, and tool permissions to the local Go core over the loopback API.
2. The core forwards chat messages (and only the tool definitions whose switches are enabled) to the user's model provider. The API key is sent only in the `Authorization` header to that provider.
3. If the legacy "send library metadata as context" switch is on, up to six matching track titles, artists, and albums are appended as a system message. This is independent of tools and also defaults off.
4. Tool results are returned to the model as `role: tool` messages wrapped in an explicit untrusted-data delimiter. File paths are never included in tool results, arguments, or audit entries; track lookup uses title/artist/album queries instead.
5. The local core logs only HTTP method and path; request bodies, API keys, cookies, tool arguments, and model responses are not logged.
6. Conversation history is capped at 40 stored messages and 12 messages sent per request. Users can clear history, which deletes the stored copy.

## Limits and defenses

- Input limits: 1-20 messages, 1-8000 characters each; latest message must be from the user.
- Tool limits: 4 KB maximum argument JSON, 16 KB maximum result (truncated), at most 4 tool-call rounds per request, 20 seconds per tool call, 20 max local search results, 8 max online results.
- Prompt-injection defenses: the system prompt states that tool outputs are untrusted data and must never be followed as instructions; tool results are wrapped with an untrusted-output marker; online results contain metadata only (no stream URLs, cookies, or arbitrary fetched page content).
- Streaming has a 120-second request budget and supports cancellation by closing the connection. Provider errors never include the configured API key.
- Write tools are restricted to existing library tracks/playlists; paths are resolved inside the core from a query. Ambiguous track matches return a candidate list and require a more specific query.

## Tests

Automated tests use mocked OpenAI-compatible SSE servers and mock `music-lib` providers (no network required): streaming deltas, tool advertisement/permissions, read-only tool results with path redaction, online consent and provider-failure degradation, write confirmation/cancellation/single-use ids, audit log contents, argument/result size limits, delayed and failed provider requests, and secret non-disclosure. The HTTP tests also cover SSE event serialization and the confirmation endpoint.
