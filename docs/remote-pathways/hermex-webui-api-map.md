# Hermex → hermes-webui API Map

Evidence-backed inventory of every network call the Hermex iOS app (`HermesMobile`) makes to
its self-hosted `hermes-webui` backend. Sources: `HermesMobile/Networking/Endpoints.swift`
(123 enum cases with exact path strings), `APIClient.swift` + its extensions, `SSEClient.swift`,
`KanbanEventStreamClient.swift`, `ChatStreamCoordinator.swift`, `ChatPendingActionCoordinator.swift`,
`SessionListView(.Model).swift`, `KanbanFeatureState.swift`, and the pinned upstream copy at
`.codex-tmp/hermes-webui/api/routes.py` (paths cross-checked against the server dispatcher).

Generated 2026-08-15. READ-ONLY documentation; no Swift code was modified.

---

## Base URL, auth, and transport basics

- **Base URL**: user-configured server URL, normalized and persisted in the Keychain
  (`AuthManager.configure` → `keychain.save(serverURL.absoluteString, forKey: .serverURL)`).
  Multiple servers are supported via `ServerRegistry`; the active one becomes `APIClient.baseURL`.
- **Login flow** (`AuthManager` + `APIClient.swift`):
  1. `GET /health` — must return `{status: "ok"}` (connectivity probe).
  2. `GET /api/auth/status` — reports `auth_enabled` / `password_auth_enabled`. Passkey-only
     servers (`auth_enabled=true`, `password_auth_enabled=false`) are rejected with a friendly error.
  3. `POST /api/auth/login` with `{"password": "..."}` — on success the server sets a **session
     cookie**; there is no bearer token.
- **Cookie handling**: the main `URLSession` is built with `httpCookieStorage = .shared`,
  `httpCookieAcceptPolicy = .always`, `httpShouldSetCookies = true` — the login cookie rides
  along automatically on every subsequent REST call and on both SSE clients (same config).
  A second, **cookie-less ephemeral session** (`publicMediaSession`) exists for fetching
  external (off-origin) transcript media so cookies/secrets never leak off-origin.
- **Custom headers**: user-configurable reverse-proxy headers (e.g. `X-Api-Key`) from
  `CustomHeaderStore` are applied to every same-origin request (REST, SSE, multipart).
  A `CrossOriginHeaderStripper` URLSession delegate removes them if the server redirects a
  same-origin request to a cross-origin host (#277). `downloadData` only attaches them when
  `isSameOrigin(url, baseURL)`.
- **Errors**: HTTP 401 anywhere maps to `APIError.unauthorized` (drives re-login); other
  non-2xx map to `APIError.http` carrying the body.
- **Encoding**: JSON snake_case both ways (`convertToSnakeCase` / `convertFromSnakeCase`).
- **SSE transport**: `LDSwiftEventSource` with headers `Accept: text/event-stream`,
  `Cache-Control: no-cache, no-transform`, `Accept-Encoding: identity`; shared cookie store;
  connection errors shut down the stream (no library auto-retry — the app owns reconnects).
- No WebSockets anywhere — all streaming is SSE; all uploads are multipart POST.

---

## 1. Auth / health (4 endpoints)

| Method + Path | Feature | Request → Response | Transport |
|---|---|---|---|
| `GET /health` | Connect screen / server probe | none → `{status}` | REST |
| `GET /api/auth/status` | Onboarding, session-expiry checks | none → `{auth_enabled, password_auth_enabled, ...}` | REST |
| `POST /api/auth/login` | Login | `{password}` → `{ok, error?}` + Set-Cookie | REST |
| `POST /api/auth/logout` | Sign out (Settings) | empty body → `{ok}` | REST |

## 2. Sessions & projects (21 endpoints)

| Method + Path | Feature | Request → Response | Transport |
|---|---|---|---|
| `GET /api/sessions` | Session list (`?include_archived=1&archived_limit=N&all_profiles=1` opt-in) | query → `{sessions: [...]}` | REST |
| `GET /api/sessions/search` | Session search (`?q&content&depth`) | query → matching sessions/messages | REST |
| `GET /api/session` | Open a chat (`?session_id&messages&msg_limit&msg_before&expand_renderable`) | query → session + paged messages | REST |
| `GET /api/session/status` | Per-session status check (`?session_id`) | query → `{status,...}` | REST |
| `POST /api/session/new` | New chat | `{workspace?, profile?, ...}` → new session | REST |
| `POST /api/session/rename` | Rename | `{session_id, title}` → `{ok}` | REST |
| `POST /api/session/delete` | Delete | `{session_id}` → `{ok}` | REST |
| `POST /api/session/pin` | Pin/unpin | `{session_id, pinned}` → `{ok}` | REST |
| `POST /api/session/archive` | Archive/unarchive | `{session_id, archived}` → `{ok}` | REST |
| `POST /api/session/branch` | Branch from message | `{session_id, ...}` → new session | REST |
| `POST /api/session/compress` | Context compression | `{session_id}` → `{ok}` | REST |
| `POST /api/session/undo` | Undo last round | `{session_id}` → `{ok}` | REST |
| `POST /api/session/retry` | Retry last response | `{session_id}` → `{ok}` | REST |
| `POST /api/session/truncate` | Truncate transcript | `{session_id, ...}` → `{ok}` | REST |
| `POST /api/session/update` | Update session fields (model, workspace, …) | `{session_id, ...}` → `{ok}` | REST |
| `POST /api/session/move` | Move to another project | `{session_id, project}` → `{ok}` | REST |
| `GET`+`POST /api/session/yolo` | Read (`?session_id`) / set YOLO auto-approve mode | GET query / POST body → `{yolo,...}` | REST |
| `GET /api/projects` | Project (folder) list | none → `{projects}` | REST |
| `POST /api/projects/create` | Create project | `{name}` → `{ok}` | REST |
| `POST /api/projects/rename` | Rename project | `{old, new}` → `{ok}` | REST |
| `POST /api/projects/delete` | Delete project | `{name}` → `{ok}` | REST |

## 3. Chat streaming (9 endpoints)

| Method + Path | Feature | Request → Response | Transport |
|---|---|---|---|
| `POST /api/chat/start` | Send a message | `{session_id, message, workspace?, model?, model_provider?, profile?, explicit_model_pick?, attachments?}` → `{stream_id, ...}` | REST |
| `GET /api/chat/stream?stream_id=…` (+`&replay=1&after_seq=N` on resume) | Live token stream | SSE events (below) | **SSE stream** |
| `GET /api/chat/cancel?stream_id=…` | Stop button | query → `{ok}` | REST |
| `GET /api/chat/stream/status?stream_id=…` | Reconnect/recovery + session-list liveness probe | query → `{running, seq, ...}` | REST |
| `POST /api/chat/steer` | Mid-run steering message | `{session_id/stream_id, message}` → `{ok}` | REST |
| `POST /api/goal` | Submit long-running goal | `{session_id, goal...}` → `{ok}` | REST |
| `POST /api/btw` | "BTW" side-note injection | `{session_id, message}` → `{ok}` | REST |
| `POST /api/background` | Push a running chat to background mode | `{session_id}` → `{ok}` | REST |
| `GET /api/background/status?session_id=…` | Background-task status | query → `{running, ...}` | REST |

### SSE chat lifecycle (`ChatStreamCoordinator` + `SSEClient`)

1. **Start**: `POST /api/chat/start` returns a `stream_id`.
2. **Stream**: `SSEClient.start(url: chatStreamURL(streamID:))` opens
   `GET /api/chat/stream?stream_id=…`. Event vocabulary decoded in `SSEClient.swift`:
   `token` (with `phase`: provisional / commentary / final_answer), interim-assistant,
   `reasoning`, tool started/completed, todo-state, `title`, `metering`, `done`,
   `approval_pending`, `clarification_pending`, pending-steer-leftover, `stream_end`,
   `cancelled`, `error`, heartbeat (~5 s cadence).
3. **Suspend/resume**: on backgrounding, the client records `lastEventID` and stops the
   EventSource; on resume it reconnects with `?replay=1&after_seq=<lastSeq>` to replay
   missed events. Timing knobs (`ChatStreamCoordinatorTiming.standard`): checking 5 s,
   reconnect 18 s (25 s while a tool runs), status-poll cooldown 4 s, transport-fresh 12 s.
4. **Recovery**: when the transport goes quiet past the thresholds, the coordinator calls
   `GET /api/chat/stream/status` (rate-limited by the 4 s cooldown) to decide between
   reconnect-with-replay and finalize.
5. **Cancel**: `GET /api/chat/cancel?stream_id=…`; on `ok` the coordinator ends the Live
   Activity and finishes the stream locally.

## 4. Approvals & clarifications (6 endpoints)

Driven by `ChatPendingActionCoordinator`: each has a REST "pending" snapshot plus a
dedicated SSE stream per session; respond endpoints resolve the pending action.

| Method + Path | Feature | Request → Response | Transport |
|---|---|---|---|
| `GET /api/approval/pending?session_id=…` | Tool-approval snapshot on chat open/reconnect | query → pending approval payload | REST |
| `GET /api/approval/stream?session_id=…` | Live approval prompts | SSE `approval_pending` events | **SSE stream** |
| `POST /api/approval/respond` | Approve/deny a tool call | `{session_id, id, decision...}` → `{ok}` | REST |
| `GET /api/clarify/pending?session_id=…` | Clarify-question snapshot | query → pending clarification | REST |
| `GET /api/clarify/stream?session_id=…` | Live clarify questions | SSE `clarification_pending` events | **SSE stream** |
| `POST /api/clarify/respond` | Answer a clarify question | `{session_id, answer...}` → `{ok}` | REST |

## 5. Workspaces, files & git (26 endpoints)

| Method + Path | Feature | Request → Response | Transport |
|---|---|---|---|
| `GET /api/workspaces` | Workspace picker | none → `{workspaces}` | REST |
| `GET /api/workspaces/suggest?prefix=…` | Path autocomplete | query → suggestions | REST |
| `POST /api/workspaces/add` | Add workspace | `{path,...}` → `{ok}` | REST |
| `POST /api/workspaces/remove` | Remove workspace | `{path}` → `{ok}` | REST |
| `POST /api/workspaces/rename` | Rename workspace label | `{path, name}` → `{ok}` | REST |
| `POST /api/workspaces/reorder` | Reorder workspace list | `{order}` → `{ok}` | REST |
| `GET /api/list?session_id=…&path=…` | File browser directory listing | query → entries | REST |
| `GET /api/file?session_id=…&path=…` | File viewer (text, JSON envelope) | query → `{content,...}` | REST |
| `GET /api/file/raw?session_id=…&path=…` | Raw file bytes | query → raw bytes | **Binary download** |
| `GET /api/media?session_id=…&path=…` | Transcript/workspace images & media | query → media bytes | **Binary download** |
| `GET /api/git-info?session_id=…` | Repo summary in workspace header | query → `{branch, dirty,...}` | REST |
| `GET /api/git/status?session_id=…` | Git status panel | query → changed files | REST |
| `GET /api/git/branches?session_id=…` | Branch picker | query → branches | REST |
| `GET /api/git/diff?session_id=…&path=…&kind=…` | Per-file diff viewer | query → diff text | REST |
| `POST /api/git/fetch` | Fetch | `{session_id}` → result | REST |
| `POST /api/git/pull` | Pull | `{session_id}` → result | REST |
| `POST /api/git/push` | Push | `{session_id}` → result | REST |
| `POST /api/git/checkout` | Switch branch | `{session_id, branch}` → result | REST |
| `POST /api/git/stash-checkout` | Stash + switch | `{session_id, branch}` → result | REST |
| `POST /api/git/stage` | Stage paths | `{session_id, paths}` → `{ok}` | REST |
| `POST /api/git/unstage` | Unstage paths | `{session_id, paths}` → `{ok}` | REST |
| `POST /api/git/discard` | Discard changes | `{session_id, paths}` → `{ok}` | REST |
| `POST /api/git/commit` | Commit all staged | `{session_id, message}` → result | REST |
| `POST /api/git/commit-selected` | Commit selected paths | `{session_id, message, paths}` → result | REST |
| `POST /api/git/commit-message` | LLM commit message (all) | `{session_id}` → `{message}` (long timeout) | REST |
| `POST /api/git/commit-message-selected` | LLM commit message (selection) | `{session_id, paths}` → `{message}` | REST |

## 6. Models, profiles & settings — "server panels" (15 endpoints)

`APIClient+ServerPanels.swift`; several paths serve both GET (read) and POST (write).

| Method + Path | Feature | Request → Response | Transport |
|---|---|---|---|
| `GET /api/models` | Model picker (cached list) | none → `{models}` | REST |
| `GET /api/models/live` | Model picker (live provider fetch) | none → `{models}` | REST |
| `GET /api/commands` | Slash-command list | none → `{commands}` | REST |
| `POST /api/default-model` | Set default model | `{model}` → `{ok}` | REST |
| `GET`+`POST /api/reasoning` | Reasoning effort/display (`?model&provider` on GET) | `{effort}` or `{display}` → `{ok}` | REST |
| `GET /api/personalities` | Personality list | none → `{personalities}` | REST |
| `POST /api/personality/set` | Set session personality | `{session_id, name}` → `{ok}` | REST |
| `GET /api/profiles` | Profile list | none → `{profiles, active}` | REST |
| `POST /api/profile/switch` | Switch active profile | `{name}` → `{ok}` | REST |
| `POST /api/profile/create` | Create profile | `{name, clone_config, default_model?, model_provider?, base_url?, api_key?}` → `{ok}` | REST |
| `GET /api/providers` | Provider status | none → `{providers}` | REST |
| `GET`+`POST /api/settings` | Server settings (read; write show_cli_sessions / show_claude_code_sessions) | `{...}` → `{ok}` | REST |
| `GET`+`POST /api/updates/check` | Hermes update check (POST forces `{force:true}`) | → update info | REST |
| `POST /api/updates/apply` | Apply server update | `{target}` → `{ok}` | REST |
| `GET /api/insights?days=N` | Usage insights panel | query → stats | REST |

## 7. Cron (10 endpoints)

| Method + Path | Feature | Request → Response | Transport |
|---|---|---|---|
| `GET /api/crons` | Cron job list | none → `{jobs}` | REST |
| `POST /api/crons/create` | Create job | job spec → `{ok}` | REST |
| `POST /api/crons/update` | Edit job | job spec → `{ok}` | REST |
| `POST /api/crons/delete` | Delete job | `{job_id}` → `{ok}` | REST |
| `POST /api/crons/run` | Run now | `{job_id}` → `{ok}` | REST |
| `POST /api/crons/pause` | Pause | `{job_id}` → `{ok}` | REST |
| `POST /api/crons/resume` | Resume | `{job_id}` → `{ok}` | REST |
| `GET /api/crons/status?job_id=…` | Job status (job_id optional → all) | query → status | REST |
| `GET /api/crons/output?job_id=…&limit=N` | Last-run output viewer | query → output lines | REST |
| `GET /api/crons/delivery-options` | Delivery targets for job editor | none → options | REST |

## 8. Kanban (23 endpoints)

`APIClient+Kanban.swift`; card/board mutations use RESTful path segments
(`/api/kanban/tasks/<cardID>[/suffix]`, `/api/kanban/boards/<slug>[/switch]`) with
percent-encoded IDs.

| Method + Path | Feature | Request → Response | Transport |
|---|---|---|---|
| `GET /api/kanban/config` | Feature availability/config | none → config | REST |
| `GET /api/kanban/boards` | Board list | none → boards | REST |
| `POST /api/kanban/boards` | Create board | board spec → `{ok}` | REST |
| `PATCH /api/kanban/boards/<slug>` | Edit board | changes → `{ok}` | REST |
| `DELETE /api/kanban/boards/<slug>` | Archive board | none → `{ok}` | REST |
| `POST /api/kanban/boards/<slug>/switch` | Make board active | none → `{ok}` | REST |
| `POST /api/kanban/dispatch` | Dispatch worker run | query params → `{ok}` | REST |
| `GET /api/kanban/board` | Board contents (columns/cards) | query → board state | REST |
| `GET /api/kanban/stats?board=…` | Board stats | query → stats | REST |
| `GET /api/kanban/assignees?board=…` | Assignee list | query → assignees | REST |
| `GET /api/kanban/events` | Event backlog fetch (cursor-based) | query → `{events, cursor}` | REST |
| `GET /api/kanban/events/stream` | Live board updates | SSE `hello` + `events` frames | **SSE stream** |
| `GET /api/kanban/tasks/<cardID>` | Card detail sheet | query → card | REST |
| `GET /api/kanban/tasks/<cardID>/log` | Worker log viewer | query → log | REST |
| `POST /api/kanban/tasks/<cardID>/comments` | Add comment | `{text}` → `{ok}` | REST |
| `POST /api/kanban/tasks` | Create card | card spec → `{ok}` | REST |
| `POST /api/kanban/tasks/bulk` | Bulk card action | `{ids, action}` → `{ok}` | REST |
| `PATCH /api/kanban/tasks/<cardID>` | Edit card / set status (two callers, same route) | changes → `{ok}` | REST |
| `POST /api/kanban/tasks/<cardID>/block` | Block card | reason → `{ok}` | REST |
| `POST /api/kanban/tasks/<cardID>/unblock` | Unblock card | none → `{ok}` | REST |
| `POST /api/kanban/links` | Add dependency | `{from, to}` → `{ok}` | REST |
| `POST /api/kanban/links/delete` | Remove dependency | `{from, to}` → `{ok}` | REST |

Note: `kanbanEditCard` and `kanbanCardStatus` are distinct Swift cases but hit the same
`PATCH /api/kanban/tasks/<cardID>` route (counted as separate app calls, one server route).

## 9. Memory & skills (5 endpoints)

| Method + Path | Feature | Request → Response | Transport |
|---|---|---|---|
| `GET /api/memory` | Memory browser | none → memory entries | REST |
| `POST /api/memory/write` | Save/edit memory | `{content,...}` → `{ok}` | REST |
| `GET /api/skills` | Skills list | none → `{skills}` | REST |
| `GET /api/skills/content?name=…&file=…` | Skill file viewer | query → content | REST |
| `POST /api/skills/toggle` | Enable/disable skill | `{name, enabled}` → `{ok}` | REST |

## 10. Upload, transcribe & TTS (3 endpoints)

| Method + Path | Feature | Request → Response | Transport |
|---|---|---|---|
| `POST /api/upload` | Attach file/photo to chat | multipart `session_id` + `file` → `{ok, path,...}` | **Multipart upload** |
| `POST /api/transcribe` | Voice-note speech-to-text | multipart `file` only → `{ok, transcript, error}` (JSON body even on 4xx/503) | **Multipart upload** |
| `POST /api/tts` | Read-aloud neural TTS (edge engine) | `{text, voice}` → raw `audio/mpeg` bytes (fully buffered) | **Binary download** (JSON POST → audio) |

## 11. Session export (1 endpoint)

| Method + Path | Feature | Request → Response | Transport |
|---|---|---|---|
| `GET /api/session/export?session_id=…&format=html\|json` | Share-sheet transcript export | query → file bytes; filename from `Content-Disposition` (`Accept: */*`) | **Binary download** |

---

## Polling loops

| Loop | Endpoint(s) | Cadence | Where |
|---|---|---|---|
| Session-list active-stream monitor | `GET /api/chat/stream/status` per streaming row | 1 s while a row streams and app foregrounded; slow idle tick otherwise | `SessionListView.monitorActiveSessionRows()` → `SessionListViewModel.refreshActiveSessionStatesIfNeeded` |
| Chat stream recovery probe | `GET /api/chat/stream/status` | on transport silence, min 4 s cooldown (`statusPollCooldown`) | `ChatStreamCoordinator` |
| Background-task watcher | `GET /api/background/status?session_id=…` | fixed interval loop while a backgrounded run is tracked | `ChatViewModel` (~line 4262) |
| Kanban fallback polling | `GET /api/kanban/events` | every 30 s, only after 3 consecutive SSE failures or offline; stops when SSE reconnects | `KanbanFeatureState` (`pollingInterval: .seconds(30)`, `failuresBeforePolling: 3`) |
| Approval/clarify snapshots | `GET /api/approval/pending`, `GET /api/clarify/pending` | one-shot on open/reconnect (not a loop); live updates come from the SSE streams | `ChatPendingActionCoordinator` |

## Surface size summary

| Area | Endpoints |
|---|---|
| Auth / health | 4 |
| Sessions & projects | 21 |
| Chat streaming | 9 |
| Approvals / clarify | 6 |
| Workspaces / files / git | 26 |
| Models / profiles / settings (server panels) | 15 |
| Cron | 10 |
| Kanban | 23 |
| Memory & skills | 5 |
| Upload / transcribe / TTS | 3 |
| Session export | 1 |
| **Total distinct Endpoint cases** | **123** |

Transport breakdown: 5 SSE streams (`/api/chat/stream`, `/api/approval/stream`,
`/api/clarify/stream`, `/api/kanban/events/stream`, plus replayed chat reconnects),
2 multipart uploads (`/api/upload`, `/api/transcribe`), 4 binary downloads
(`/api/file/raw`, `/api/media`, `/api/tts`, `/api/session/export`), 0 WebSockets;
everything else is plain JSON REST.
