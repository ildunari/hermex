# Official Hermes Dashboard / Serve Protocol Map

Reverse-engineered map of the official Hermes remote-control surface: the FastAPI
"dashboard" backend (`python -m hermes_cli.main -p default dashboard --port 9119`)
and how Hermes Desktop (Electron, `apps/desktop`) drives it remotely.

Source tree inspected: `~/.hermes/hermes-agent` (read-only).
All line numbers are as of 2026-08-15 working tree.

---

## 1. Server implementation

### Entry / subcommands

- `hermes_cli/subcommands/dashboard.py:1-9` — module docstring is definitive:
  *"``dashboard`` is the browser web UI; ``serve`` is the same gateway, headless —
  what the desktop app and remote backends run."* Both share one handler
  (`cmd_dashboard` → `start_server`). `serve` sets `headless_backend=True` and
  skips the SPA build.
- Defaults: `--port 9119`, `--host 127.0.0.1` (`subcommands/dashboard.py:26-31`).
  `--isolated` runs a per-profile server; default is ONE machine-level server with
  profile preselection (`subcommands/dashboard.py:52-61`).
- The desktop app spawns `serve`, never `dashboard`
  (`subcommands/dashboard.py:99-105`; desktop side: `apps/desktop/electron/main.ts:8339`
  → `['--profile', profile, 'serve', '--host', '127.0.0.1', '--port', '0']`).

### The server itself

- **`hermes_cli/web_server.py` (18,419 lines)** — a single FastAPI app:
  `app = FastAPI(title="Hermes Agent", ...)` at `web_server.py:330`. Serves the
  Vite/React SPA + REST API + WebSockets.
- Route modules mounted via `include_router`:
  - `hermes_cli/web_routers/sessions.py` (14 routes) — `web_server.py:5056,5073,11460`
  - `hermes_cli/web_routers/profiles.py` (20 routes) — `web_server.py:5064,14053`
  - `hermes_cli/web_routers/git.py` (20) — `web_server.py:2874`
  - `hermes_cli/web_routers/cron.py` (13) — `web_server.py:12107`
  - `hermes_cli/web_routers/mcp.py` (12) — `web_server.py:12606`
  - `hermes_cli/web_routers/skills.py` (12) — `web_server.py:13757,14204`
  - `hermes_cli/web_routers/tools.py` (12) — `web_server.py:14237`
  - `hermes_cli/memory_oauth.py` (2) — `web_server.py:335`
  - `hermes_cli/dashboard_auth/routes.py` (11 auth routes) — `web_server.py:17901`
  - Plugin REST namespaces: `app.include_router(router, prefix=f"/api/plugins/{name}")`
    (`web_server.py:17887`)
- Process hygiene helpers: `hermes_cli/dashboard_procs.py` (stale-PID scan/kill,
  used by `hermes update`; re-exported at `main.py:7548`).

### HTTP route inventory (highlights)

`web_server.py` directly declares **130 HTTP routes + 6 WebSocket endpoints**.
Key groups (decorator lines in `web_server.py` unless noted):

| Area | Examples |
|---|---|
| Health/status | `GET /health` (3140), `GET /api/health` (3149), `GET /api/status` (3159, public), `GET /api/system/stats` (3578) |
| Config/env | `GET/PUT /api/config` (6353/7154), `GET/PUT/DELETE /api/env` (7286/7355/7836), `GET/PUT /api/config/raw` (14515/14534) |
| Model | `GET /api/model/info|options|auxiliary|moa` (6402–6680), `POST /api/model/set` (6770) |
| Files/FS | `GET/POST/DELETE /api/files*` (2470–2694), `GET /api/fs/*` (2719–2841) |
| Chat support | `POST /api/chat/image-upload` (2421, takes `?profile=`), `GET /api/media` (2144) |
| Audio | `POST /api/audio/transcribe` (4533), `POST /api/audio/speak` (4740), WS `/api/audio/speak-stream` (4844) |
| Gateway ctl | `POST /api/gateway/start|stop|restart|drain` (13048/13060/4224/4241) |
| Ops | `POST /api/ops/doctor|backup|import|security-audit` (13329–13437), hooks/checkpoints (13515–13703) |
| Messaging | `/api/messaging/platforms*`, WhatsApp/Telegram onboarding (9063–9726) |
| Providers/OAuth | `/api/providers/oauth*` (10219–11315), custom endpoints (7649–7774) |
| Sessions (router) | `GET /api/sessions` (sessions.py:53), `GET /api/sessions/search` (169), `GET /api/sessions/{id}` (565), `GET /api/sessions/{id}/messages` (611), `DELETE/PATCH /api/sessions/{id}` (665/693), bulk-delete/import/stats/prune (405–794) |
| Profiles (router) | `GET/POST /api/profiles` (profiles.py:613/625), `GET/POST /api/profiles/active` (738/759), `GET /api/profiles/sessions` (82), `GET /api/profiles/sessions/sidebar` (232), per-profile soul/model/export/import (871–1020) |
| Cron/Git/MCP/Skills/Tools | see router files listed above |
| Dashboard meta | `/api/dashboard/themes|font|plugins|agent-plugins*` (17019–17691) |
| Analytics/logs | `GET /api/analytics/usage|models` (14738/14926), `GET /api/logs` (11793) |
| Pairing/webhooks | `/api/pairing*` (12820–12879), `/api/webhooks*` (12914–13018) |

### WebSocket endpoints (all in `web_server.py`)

| Path | Line | Purpose |
|---|---|---|
| `/api/ws` | 16392 | **The JSON-RPC gateway** — hands off to `tui_gateway.ws.handle_ws`. Main desktop/chat transport. |
| `/api/pty` | 16202 | Embedded-TUI PTY bridge (spawns `hermes --tui` child; `?resume=`, `?profile=`, `?fresh=` query params, web_server.py:16255-16260) |
| `/api/console` | 15852 | Python console/engine access (`?profile=` at 15681) |
| `/api/pub` | 16423 | PTY-side event publisher → broadcast fan-in (`?channel=`) |
| `/api/events` | 16451 | Event fan-out to browser subscribers on the same channel |
| `/api/audio/speak-stream` | 4844 | Streaming TTS (`?profile=` at 4876) |

WS close codes: 4401 bad credential, 4403 host/origin mismatch, 4408 peer not
allowed, 4404 embedded chat disabled (comment at web_server.py:16213-16216).

---

## 2. Auth model

Two modes, decided by bind address (`hermes_cli/dashboard_auth/__init__.py:3-6`:
the gate engages only on a non-loopback bind; `--insecure` is now a no-op —
`subcommands/dashboard.py:33-41`).

### Loopback mode (default, token auth)

- An ephemeral `_SESSION_TOKEN` is minted per process (`web_server.py:348-351`,
  `secrets.token_urlsafe(32)`), or inherited via `HERMES_DASHBOARD_SESSION_TOKEN`
  (desktop passes it so it can auth the spawned backend, `web_server.py:340`).
- REST: header `X-Hermes-Session-Token` (`_SESSION_HEADER_NAME`, `web_server.py:352`)
  or legacy `Bearer` (`web_server.py:435`). Some download routes accept `?token=`
  (`web_server.py:439-449`).
- WS upgrades: `?token=<_SESSION_TOKEN>` query param (`web_server.py:15297-15300`,
  comment at 14944-14945 — browsers can't set Authorization on upgrades).

### Gated mode (remote/public bind — providers, cookies, tickets)

- Provider framework: `hermes_cli/dashboard_auth/` — `DashboardAuthProvider` ABC
  (`base.py`), registry (`registry.py`), gate middleware
  (`middleware.py:323 gated_auth_middleware`, no-op on loopback).
- Providers under `plugins/dashboard_auth/`: `nous` (Nous Portal OAuth, the
  default — `nous/__init__.py:153`), `self_hosted` (OIDC, `self_hosted/__init__.py:174`),
  `basic` (password form, `supports_password = True`, `basic/__init__.py:201-206`),
  `drain` (bearer service token, `supports_token = True`, `drain/__init__.py:140-145`).
- Auth routes (`dashboard_auth/routes.py`): `GET /login` (132),
  `GET /api/auth/providers` (152), `GET /auth/login` (182),
  `GET /auth/native/authorize` (289), `GET /auth/callback` (426),
  `POST /auth/password-login` (697), `POST /auth/logout` (875),
  `GET /api/auth/me` (911), **`POST /api/auth/ws-ticket` (932)**,
  `POST /auth/native/token` (974), `POST /auth/native/refresh` (1027).
- Session cookies (`dashboard_auth/cookies.py`, mirrored in desktop
  `connection-config.ts:22-38`): `hermes_session_at` (access token, ~15 min) and
  `hermes_session_rt` (refresh, 24 h rotating, reuse-detected), with
  `__Host-`/`__Secure-` prefix variants. Middleware transparently rotates a new
  AT from the RT.
- **WS tickets** (`dashboard_auth/ws_tickets.py`): cookies can't auth a WS upgrade
  either, so the client POSTs `/api/auth/ws-ticket` (cookie-authed) and dials
  `/api/ws?ticket=<single-use, TTL 30 s>` (`ws_tickets.py:8-12`, `TTL_SECONDS = 30`
  at :44). A separate process-lifetime `?internal=` credential authenticates
  server-spawned WS children (PTY → `/api/ws`, `/api/pub`; `ws_tickets.py:13-27`,
  checked at `web_server.py:15267`). The legacy `?token=` path is unconditionally
  rejected in gated mode (`web_server.py:15246-15248`).
- Non-interactive bearer seam: `dashboard_auth/token_auth.py` — opt-in per exact
  route (`register_token_route`), outermost middleware, fails closed
  (`token_auth.py:15-38`).
- Self-hosted OAuth registration: `hermes_cli/dashboard_register.py` (`hermes
  dashboard register`) creates an `agent:{id}` client at the Nous Portal and
  writes `HERMES_DASHBOARD_OAUTH_CLIENT_ID` to `~/.hermes/.env`
  (`dashboard_register.py:1-23`).
- Gateway advertises its mode via public `GET /api/status` field
  `auth_required: true|false` (desktop reads it: `electron/main.ts:7832-7858`).

---

## 3. How Desktop connects remotely

Connection layer lives in Electron main + a shared renderer client:

- **`apps/desktop/electron/connection-config.ts`** — pure helpers. Two auth
  models documented at :12-18: `'token'` (REST `X-Hermes-Session-Token`, WS
  `?token=`) and `'oauth'` (REST HttpOnly cookies, WS single-use `?ticket=` from
  `POST /api/auth/ws-ticket`). URL builders:
  `buildGatewayWsUrl(baseUrl, token)` → `ws(s)://host/api/ws?token=…` (:89-95) and
  `buildGatewayWsUrlWithTicket(baseUrl, ticket)` → `…/api/ws?ticket=…` (:97-103).
- **`apps/desktop/electron/main.ts`**:
  - `resolveRemoteBackend(profile)` (:7673) — precedence: per-profile SSH
    override → per-profile remote URL override → env
    (`HERMES_DESKTOP_REMOTE_URL` + `HERMES_DESKTOP_REMOTE_TOKEN`) → app-global
    remote → local spawn.
  - OAuth ticket minting: `fetchJson(${baseUrl}/api/auth/ws-ticket)` (:6448,
    :6463 via the OAuth cookie partition `persist:hermes-remote-oauth`).
  - `freshGatewayWsUrl(profile)` (:6483) — renderer re-mints a fresh ticket
    before **every** `gateway.connect()`; a ticket is never reused
    (AGENTS.md corollary: "One-time credentials are never reused").
  - IPC: `ipcMain.handle('hermes:gateway:ws-url', …)` (:10177) exposes it to the
    renderer.
  - Connection probe: `electron/gateway-ws-probe.ts` — dials the real WS because
    an HTTP status probe alone is a false positive (:16, :140).
- **Renderer client**: `apps/shared/src/json-rpc-gateway.ts` —
  `JsonRpcGatewayClient` (:72): promise-per-id request map, event fan-out,
  connect/request timeouts (120 s default request, 15 s connect). Desktop
  subclass `HermesGateway` in `apps/desktop/src/hermes.ts:234`.
  Multi-socket store: `apps/desktop/src/store/gateway.ts` (primary socket +
  one secondary socket per background profile with live work, :9-19;
  `openSecondary` connects via `desktop.getConnection(profile)` +
  `resolveGatewayWsUrl` at :170-181).

### Wire protocol on `/api/ws`

Newline-delimited JSON-RPC 2.0-style frames, identical to the TUI's stdio
transport (`tui_gateway/ws.py:8-12`: *"Identical to stdio: newline-delimited
JSON-RPC in both directions"*). Frame shape
(`apps/shared/src/json-rpc-gateway.ts:36-42`):

```jsonc
// request:  {"id": 1, "method": "prompt.submit", "params": {...}}
// response: {"id": 1, "result": {...}}  or  {"id": 1, "error": {"message": "..."}}
// event:    {"method": "<event.type>", "params": {"type": "...", "session_id": "...", "payload": {...}}}
```

The server emits `gateway.ready` immediately after accept (`ws.py:11`). The
dispatcher (`tui_gateway/server.py:2085 dispatch`) routes long-running methods
to a worker pool; unknown methods return JSON-RPC `-32601` (`server.py:2056`).
Streaming frames `message.delta` / `reasoning.delta` / `thinking.delta` are
coalesced ~30 fps (`ws.py:53-61`).

### RPC method inventory (151 registered via `@method(...)`)

Registered in `tui_gateway/server.py` (`method()` decorator, :2021-2023) and the
`methods_*.py` modules (mounted at `server.py:14914-14930`). Full list obtained
with `rg -o '@method\("([a-z_.]+)"\)'` — 151 methods. Groups:

- **Session** (`methods_session.py`): `session.create/resume/activate/close/list/
  active_list/most_recent/history/status/info(session.usage)/steer/interrupt/
  branch/compress/context_breakdown/delete/redirect/save/title/undo/cwd.set/
  workspace.move`, `spawn_tree.list/load/save`, `subagent.interrupt/steer`,
  `delegation.pause/status`, `handoff.request/state/fail`, `billing.*`,
  `subscription.*`, `usage.bars`, `terminal.resize`, `message.react`,
  `llm.oneshot`, `verification.status`, `project.facts`, `pet.*` (TUI pet).
- **Prompt/turn** (`methods_prompt.py`): `prompt.submit`, `prompt.background`,
  `approval.respond`, `clarify.respond`, `sudo.respond`, `secret.respond`,
  `mcp.setup.respond`, `terminal.read.respond`, `window.read.respond`,
  `preview.read.respond`, `preview.restart`, `image.attach/attach_bytes/detach`,
  `file.attach`, `pdf.attach`, `clipboard.paste`, `input.detect_drop`.
- **Config/projects** (`methods_config.py`, `server.py`): `config.get/set/show`,
  `setup.status/runtime_check`, `projects.tree/discover_repos/record_repos/
  project_sessions` (+ more `projects.*` handled elsewhere).
- **Tools/system** (`methods_tools.py`): `shell.exec`, `cli.exec`,
  `command.dispatch/resolve`, `commands.catalog`, `slash.exec`,
  `skills.manage/reload`, `plugins.list/manage`, `mcp.catalog`,
  `mcp.servers.add/list/remove/test/set_api_key/oauth.start/oauth.poll`,
  `process.list/stop/kill`, `rollback.list/diff/restore`, `reload.env/mcp`,
  `learning.*`, `insights.get`, `cron.manage`, `browser.manage`, `agents.list`,
  `tools.list/show/configure`, `toolsets.list`, `system.battery`, `config.show`.
- **Profiles** (`methods_profiles.py`): `profiles.list/create/configure/
  describe/get_asset/set_asset`.
- **Media/voice** (`methods_images.py`, `server.py`): `image.generate`,
  `voice.record/toggle/tts`, `wake.start/stop/pause/resume/status/feed`.
- **Completion** (`methods_complete.py`): `complete.path`, `complete.slash`,
  `model.options/save_key/disconnect`, `paste.collapse`.

### Server→client event types

Typed in `apps/shared/src/json-rpc-gateway.ts:1-23`: `gateway.ready`,
`session.info`, `message.start/delta/interim/complete`, `thinking.delta`,
`reasoning.delta/available`, `status.update`, `tool.start/progress/complete/
generating`, `clarify.request`, `approval.request`, `sudo.request`,
`secret.request`, `background.complete`, `error`, `skin.changed` (open string
union — additional events observed in `tui_gateway/*`: `subagent.*`,
`moa.*`, `notification.show/clear`, `sessions.changed`, `cron.changed`,
`pairing.changed`, `platforms.changed`, `session.seeded/reclaimed`,
`display.*`, `browser.progress`, `control.ack/error`, `interrupt.ack`, etc. —
~240 distinct dotted strings across the gateway modules).

---

## 4. Session / chat lifecycle over the protocol

1. **Connect**: renderer asks Electron for a WS URL
   (`hermes:gateway:ws-url` IPC → `freshGatewayWsUrl`), dials
   `wss://host:9119/api/ws?ticket=…` (OAuth) or `?token=…` (token/local).
   Server accepts and emits `gateway.ready`.
2. **Boot burst**: client fires `setup.status`, `session.list`, etc.
   (`tui_gateway/ws.py:314` comment) — REST covers heavier lists
   (`GET /api/profiles/sessions/sidebar`).
3. **Create/resume**: `session.create` / `session.resume` / `session.activate`
   (renderer serializes new-chat vs create races — `src/store/profile.ts:307`).
   `session.info` events re-derive per-session state
   (`src/store/updates.ts:121`).
4. **Send a message**: `prompt.submit` (params incl. session_id, text,
   `interrupted` flag — `src/lib/voice-playback.ts:498`). Effectively
   fire-and-forget: the RPC ack can take minutes, so Desktop gives it an
   1,800,000 ms timeout matching the backend's `agent.gateway_timeout`
   (`src/hermes.ts:93-102`).
5. **Streaming**: turn output arrives as events — `message.start` →
   `message.delta`/`thinking.delta`/`reasoning.delta` (coalesced batches) →
   `tool.start/progress/complete` interleaved → `message.complete` (or `error`)
   ends the stream (`src/lib/gateway-events.ts:20-42` pins these to the
   session that got `message.start`).
6. **Approvals & prompts**: server raises `approval.request` (session-keyed,
   one in-flight per session); client answers with RPC
   `approval.respond {choice, session_id}` (`src/store/prompts.ts:69-77`,
   `src/store/native-notifications.ts:236`). The Python tool call blocks in
   `_await_gateway_decision()` until it lands
   (`src/app/session/hooks/use-message-stream/gateway-event.ts:1017-1023`).
   `clarify.request`/`clarify.respond`, `sudo.*`, `secret.*` follow the same
   pattern (sudo/secret carry a request_id; approval does not).
7. **Steer/interrupt**: `session.steer`, `session.interrupt`,
   `subagent.steer/interrupt`. Steering authority is bound to the exact
   transport + live session record (`tui_gateway/server.py:2060-2082`).
8. **Session lists**: live sessions via RPC `session.list`/`session.active_list`;
   stored history via REST `GET /api/sessions`, `GET /api/sessions/{id}/messages`
   (paginated), `PATCH`/`DELETE /api/sessions/{id}`.

---

## 5. Profile handling and multi-profile routing

**Server side** — one machine-level server serves every profile:

- REST: "Every read/write below accepts an optional ``profile`` query param"
  (`web_server.py:14098`); `?profile=` resolves to `(profile_name, HERMES_HOME)`
  (`web_server.py:11998`) so the right profile `state.db`/config is opened.
  Session routers take `profile: Optional[str]` on nearly every endpoint
  (`web_routers/sessions.py:68,173,565,…`; `GET /api/profiles/sessions?profile=all`
  merges across profiles, `profiles.py:82`).
- WS: `/api/pty?profile=`, `/api/console?profile=`,
  `/api/audio/speak-stream?profile=` (`web_server.py:16257,15681,4876`).
  `/api/ws` itself takes no profile query param — instead individual RPC params
  carry `profile` (`methods_session.py:42,317,1006`, `methods_tools.py:1769`,
  `server.py:1484`), and sessions remember their `profile_home`
  (`methods_session.py:2381`).
- `--isolated` opts a profile out into its own dedicated server
  (`subcommands/dashboard.py:52-61`).

**Desktop side** — one resolver owns routing
(`electron/connection-config.ts:395-428`, `resolveProfileBackendRoute`):

1. Primary profile → the window's own backend (no scoping).
2. Profile with its own remote override → pooled descriptor for that host
   (already scoped; no `?profile=`).
3. Profile inheriting the app-global remote → **shared primary backend, every
   REST path tagged `?profile=<name>`** (`pathWithGlobalRemoteProfile`, :434-463).
4. Other local profiles → pooled local backend spawned with `--profile <name>`
   (its own `HERMES_HOME` scopes it; `electron/main.ts:8339`).

Session requests for remote profiles are intercepted and re-routed to the
owning backend (`electron/main.ts:10845-10990`,
`interceptSessionRequestForRemote`): reads carry `?profile=`, mutations carry
`request.profile`; in global-remote mode the profile param is KEPT so the single
backend opens the right `state.db` (:10985). The renderer pushes the active
profile via `setApiRequestProfile` (`src/hermes.ts:246-260`) and keeps one WS
per profile with live work (`src/store/gateway.ts:9-19`); `freshGatewayWsUrl`
mints per-profile WS URLs (`electron/main.ts:6483-6499`). Reserved names that
can never be profiles: `hermes,test,tmp,root,sudo` (`connection-config.ts:51`).

The known deployment matches route 3: Studio runs the backend on
`127.0.0.1:9119` (exposed via Tailscale Serve at
`https://<studio-host>:9119`), MacBook Desktop connects as
app-global remote, hence the observed `?profile=gpt` / `?profile=coding`
query params.

---

## 6. Protocol surface summary

| Surface | Transport | Count | Where |
|---|---|---|---|
| Core HTTP routes | HTTP (FastAPI) | 130 | `hermes_cli/web_server.py` decorators |
| Router HTTP routes (sessions/profiles/git/cron/mcp/skills/tools/memory-oauth) | HTTP | 105 | `hermes_cli/web_routers/*.py`, `memory_oauth.py` |
| Auth routes | HTTP | 11 | `hermes_cli/dashboard_auth/routes.py` |
| Plugin routes | HTTP | dynamic | `/api/plugins/{name}/…` (`web_server.py:17887`) |
| **HTTP total (static)** | | **≈246** | |
| WebSocket endpoints | WS | 6 | `/api/ws`, `/api/pty`, `/api/console`, `/api/pub`, `/api/events`, `/api/audio/speak-stream` |
| JSON-RPC methods on `/api/ws` | WS (NDJSON JSON-RPC) | 151 | `tui_gateway/server.py` + `methods_*.py` (`@method`) |
| Server→client event types | WS events | ~240 dotted strings (22 typed core) | `tui_gateway/*`, `apps/shared/src/json-rpc-gateway.ts:1-23` |
| Auth modes | — | 2 | loopback token (`X-Hermes-Session-Token` / `?token=`) vs gated OAuth/password (cookies + single-use `?ticket=` from `POST /api/auth/ws-ticket`, TTL 30 s) |
