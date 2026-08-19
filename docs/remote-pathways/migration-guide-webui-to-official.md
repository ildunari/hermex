# Migration Guide: Hermex (hermes-webui API) → Official Hermes Remote Pathways

Companion to [`hermex-webui-api-map.md`](./hermex-webui-api-map.md) (what the app calls
today) and [`official-dashboard-protocol-map.md`](./official-dashboard-protocol-map.md)
(what the official Hermes dashboard/serve backend + Desktop actually speak).
Purpose: judge how hard it would be to build a new iOS app (or retarget Hermex) against
the **official** surface — the same one Hermes Desktop uses from the MacBook to the
Studio at `https://<studio-host>:9119`.

Generated 2026-08-15.

---

## 1. The fundamental architectural difference

| | Hermex today (hermes-webui) | Official Hermes (dashboard/serve) |
|---|---|---|
| Real-time transport | SSE per concern (chat, approvals, clarify, kanban) | **One WebSocket** `/api/ws`, NDJSON JSON-RPC 2.0, all events multiplexed |
| Chat send | `POST /api/chat/start` → `stream_id` → SSE | RPC `prompt.submit` (fire-and-forget ack, up to 30 min timeout) |
| Streaming events | SSE `token`/`reasoning`/`tool`/`done` per stream | WS events `message.start/delta/complete`, `thinking.delta`, `reasoning.delta`, `tool.start/progress/complete` (coalesced ~30 fps) |
| Approvals/clarify | REST snapshot + dedicated SSE stream + REST respond | WS events `approval.request`/`clarify.request` + RPC `approval.respond`/`clarify.respond` (plus `sudo.*`, `secret.*` the WebUI has no equivalent for) |
| Auth (remote) | Password login → session cookie | OAuth (Nous Portal / OIDC / password provider) → HttpOnly cookies → **single-use WS ticket** (`POST /api/auth/ws-ticket`, TTL 30 s) per dial. Loopback: `X-Hermes-Session-Token` / `?token=` |
| Sessions list/history | REST `/api/sessions`, `/api/session?messages=1` | Hybrid: RPC `session.list`/`session.active_list` for live state, REST `GET /api/sessions`, `GET /api/sessions/{id}/messages` (paginated) for stored history |
| Profiles | `/api/profiles` + `profile` field on chat start | `?profile=` on nearly every REST route; per-RPC `profile` params; Desktop keeps one WS per profile with live work |
| Reconnect/replay | SSE `?replay=1&after_seq=N` — server-side replay buffer | Reconnect = new WS dial + re-sync via `session.info` / `session.history` / REST; no seq-replay of deltas |

The mental model shift: **hermes-webui is a stateless REST façade you poll and stream
from; the official gateway is a stateful RPC session you hold open.** The official
protocol is the same one the TUI speaks over stdio — Desktop is "a TUI over a socket."

## 2. Feature-by-feature crosswalk

Legend: ✅ direct equivalent · 🔀 equivalent but different shape · ⚠️ partial/needs work · ❌ no equivalent

| Hermex area (endpoints) | Official pathway | Fit |
|---|---|---|
| Auth/health (4) | `GET /api/status` (public, advertises `auth_required`), OAuth or token flow, `/api/auth/me` | 🔀 complete rework of AuthManager |
| Sessions & projects (21) | RPC `session.create/resume/delete/branch/compress/undo/title/workspace.move/…` + REST sessions router (search, PATCH/DELETE, stats) + `projects.tree` RPC | 🔀 nearly 1:1 semantically, split across two transports |
| Chat streaming (9) | RPC `prompt.submit`, `session.steer`, `session.interrupt`, `prompt.background` + WS event stream | 🔀 core rewrite of ChatStreamCoordinator |
| Approvals/clarify (6) | WS `approval.request`/`clarify.request` events + `approval.respond`/`clarify.respond` RPCs | ✅ simpler than today (no separate SSE streams) — but must ALSO handle `sudo.request`/`secret.request` or those turns hang |
| Workspaces/files/git (26) | REST `/api/fs/*`, `/api/files*`, git router (20 routes), `/api/media` | ✅ mostly REST→REST re-pointing |
| Models/profiles/settings (15) | `GET /api/model/info|options`, `POST /api/model/set`, profiles router (20 routes), `/api/config` | 🔀 richer server; different shapes |
| Cron (10) | cron router (13 REST routes) + RPC `cron.manage` + `cron.changed` events | ✅ close to 1:1 |
| Kanban (23) | **Plugin** — only exists if the kanban plugin is enabled; routes live under `/api/plugins/…` namespacing on the official server | ⚠️ biggest portability risk |
| Memory & skills (5) | skills router (12 routes), RPC `skills.manage/reload`, memory via config/routers | ✅ |
| Upload/transcribe/TTS (3) | `POST /api/chat/image-upload?profile=`, `POST /api/audio/transcribe`, `POST /api/audio/speak` + WS `/api/audio/speak-stream` | ✅ TTS is actually better (streaming) |
| Session export (1) | No direct `/api/session/export` — closest is REST messages fetch + client-side render, or `session.save` RPC | ⚠️ |

Net: roughly **70% of the surface has a clean official equivalent**, ~25% is the same
capability in a different shape (the whole real-time core), and a few things (kanban as
a first-class feature, seq-based SSE replay, HTML export) don't map directly.

## 3. What a new app must implement (the real work)

1. **JSON-RPC gateway client** — the equivalent of `apps/shared/src/json-rpc-gateway.ts`
   in Swift: NDJSON framing over `URLSessionWebSocketTask`, promise-per-id request map,
   event fan-out keyed by session, connect/request timeouts (15 s connect, 120 s default,
   30 min for `prompt.submit`). This is the heart of the port; everything real-time rides it.
2. **Auth ladder** — loopback token mode is trivial (one header). Remote OAuth mode means:
   cookie jar for `hermes_session_at`/`hermes_session_rt` (auto-rotating refresh),
   an ASWebAuthenticationSession (or password-provider POST) login flow, and minting a
   fresh `/api/auth/ws-ticket` before **every** WS dial — tickets are single-use, never cached.
   Desktop's rule applies verbatim: only a confirmed 401/403 means re-auth; timeouts are
   connectivity errors.
3. **Event-driven chat state** — replace the SSE token/phase state machine with the
   `message.start → deltas → message.complete` event model, pinning events to the session
   that got `message.start`. Handle all four prompt types (approval, clarify, sudo, secret).
4. **Reconnect semantics** — there is no `after_seq` replay on the WS. On resume from
   background: re-dial (fresh ticket), then re-derive state from `session.info` +
   REST message history. iOS backgrounding kills sockets constantly, so this path is
   exercised on every unlock — it must be cheap and idempotent.
5. **Profile routing** — copy Desktop's resolver: global-remote mode tags every REST call
   `?profile=<name>` and keeps per-profile WS connections. For a single-user iOS app you
   can simplify to "active profile + `?profile=` everywhere."

## 4. What gets EASIER on the official pathway

- One socket replaces four SSE streams + three polling loops (stream-status 1 s poll,
  background watcher, kanban fallback) — better battery, fewer race conditions.
- Push-shaped everything: `sessions.changed`, `cron.changed`, `notification.show` events
  replace refresh-on-foreground polling.
- Massively bigger capability surface for free: terminal (`shell.exec`, `/api/pty`),
  subagent steering (`subagent.steer/interrupt`), spawn trees, image generation, voice/wake,
  MCP management, gateway control, insights — none of which hermes-webui exposes.
- First-party alignment: this is the protocol Nous maintains for Desktop/TUI; hermes-webui
  is a third-party project that can drift.

## 5. Difficulty assessment (honest sizing)

| Slice | Effort | Notes |
|---|---|---|
| JSON-RPC WS client + event bus (Swift) | ~1 week | Well-specified; mirror `json-rpc-gateway.ts`. NDJSON over `URLSessionWebSocketTask` is straightforward. |
| Loopback/token auth + Tailscale remote | ~1–2 days | Header + `?token=`. Works TODAY against the Studio's 9119 over Tailscale Serve if bound appropriately. |
| Full OAuth gated auth (cookies + tickets) | ~1 week | The fiddly part: cookie rotation, ticket-per-dial, ASWebAuthenticationSession. Skippable initially if you stay on Tailscale + token. |
| Chat pipeline rewrite (send/stream/prompts/steer) | ~2–3 weeks | The big one. ChatStreamCoordinator, SSEClient, ChatPendingActionCoordinator all replaced. Transcript rendering largely survives. |
| Session list/history hybrid (RPC + REST) | ~1 week | Semantics close to today; shapes differ. |
| REST re-pointing (files/git/cron/models/settings) | ~1–2 weeks | Mechanical: new paths + new Codable shapes + `?profile=`. |
| iOS lifecycle hardening (reconnect on unlock, Live Activities) | ~1 week | The WS model is less forgiving than SSE replay; needs real device soak testing. |
| Kanban | ~1 week or drop | Depends on plugin availability under `/api/plugins/`. |

**Total: roughly 6–9 focused weeks for full Hermex parity; a usable chat-first MVP
(token auth over Tailscale, chat + sessions + approvals + models) is ~2–3 weeks.**

### Recommended path

1. **Spike (1–2 days)**: Swift playground/app that dials
   `wss://<studio-host>:9119/api/ws?token=…`, waits for `gateway.ready`,
   calls `session.list`, then `prompt.submit` and prints the delta events. This
   de-risks the entire project — everything else is shaping and UI.
2. **MVP** on token auth: chat, session list, approvals/clarify, model picker.
3. **Then** REST re-pointing for files/git/cron, then OAuth if you ever want it exposed
   beyond Tailscale.
4. Keep it as a **new networking layer behind the existing Hermex UI** rather than a
   greenfield app — the SwiftUI views, transcript rendering, and view models are mostly
   transport-agnostic; it's the Networking/ + coordinator layer that gets replaced.

### Risks

- The 151-method RPC surface is **not a versioned public API** — it tracks Desktop/TUI
  releases. Tolerant decoding (optionals everywhere) is mandatory, same as today's rule.
- `prompt.submit`'s 30-minute ack does not fit iOS background execution; the app must
  treat the ack as optional and rely on events + reconnect re-sync instead.
- Event vocabulary is an open union (~240 dotted strings observed); unknown events must
  be ignored silently, never fatal.
