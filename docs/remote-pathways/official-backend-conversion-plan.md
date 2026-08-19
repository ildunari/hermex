# Implementation Plan: Hermex-Gateway — iOS App on the Official Hermes Remote Protocol

Generic, agent-executable plan. No timeboxes. Progression is gated by evidence, not
calendar. Source-of-truth references (read before any code is written):

- `docs/remote-pathways/hermex-webui-api-map.md` — what the current app calls
- `docs/remote-pathways/official-dashboard-protocol-map.md` — the official surface (246 REST routes, `/api/ws` NDJSON JSON-RPC, 151 RPC methods)
- `docs/remote-pathways/migration-guide-webui-to-official.md` — crosswalk + risks
- Live protocol ground truth: `~/.hermes/hermes-agent` (server) and `~/.hermes/hermes-agent/apps/shared/src/json-rpc-gateway.ts` + `apps/desktop/src` (reference client)

## Overview

Build a new iOS app that keeps the Craft-Hermex SwiftUI UI layer but replaces the
entire `Networking/` + coordinator layer with a client for the **official Hermes
dashboard/serve backend**: one WebSocket (`/api/ws`, newline-delimited JSON-RPC 2.0)
for all real-time work plus the official REST routers for files/git/cron/models/
history. Target backend: the Studio gateway at
`https://<studio-host>:9119` (Tailscale), token auth first, OAuth later.

## Repo & Workspace Materialization (Phase 0)

- New standalone repo, NOT a worktree of hermex: clone `~/LocalDev/hermex` (fork
  `ildunari/hermex`, branch `master`) to `~/LocalDev/hermex-gateway`, strip remotes,
  create a new **private** GitHub repo `ildunari/hermex-gateway` via `gh repo create`,
  push. This preserves full UI history while decoupling from upstream PR flow.
- Copy the three `docs/remote-pathways/*.md` reference docs and this plan into the new
  repo. Create `CURRENT.md` (gitignored) as the resumable state file per hermex
  conventions; every checkpoint updates it.
- Working branches inside the new repo: `lane/<area>` branches merged to `master` at
  verified checkpoints only. Default branch `master`. All landing rules from the
  `hermex-ios-development` skill apply (verify by patch content, no phantom merges).
- App identity: keep `com.ildunari.crafthermex` bundle/team plumbing intact for signed
  sim builds (copy `Config/Local.xcconfig`); a distinct display name/bundle id is a
  later, optional step — do not block on it.

## Architecture

### New modules (the deliverable)

- **`GatewayKit/`** (Swift package or group): `NDJSONWebSocket` (framing over
  `URLSessionWebSocketTask`), `JSONRPCClient` (id→continuation map, connect timeout,
  per-method timeouts incl. long-ack `prompt.submit`), `GatewayEventBus` (typed fan-out
  keyed by session id, unknown events ignored silently), `GatewayModels` (tolerant
  Codable — every field optional unless proven required).
- **`GatewayAuth/`**: token mode (`X-Hermes-Session-Token` header + `?token=` on WS
  dial) first; later OAuth cookie jar + single-use `/api/auth/ws-ticket` minting
  (ticket fetched fresh before EVERY dial, never cached).
- **`GatewayREST/`**: thin typed client for the official REST routers, always applying
  `?profile=<active>`; replaces `Endpoints.swift` incrementally.
- **`ChatEngine/`**: event-driven replacement for `ChatStreamCoordinator` +
  `SSEClient` + `ChatPendingActionCoordinator`: `message.start/delta/complete`,
  `thinking.delta`, `tool.*`, and ALL four prompt types (`approval`, `clarify`,
  `sudo`, `secret` — missing any one hangs a turn).

### Contracts (verify against reference client, never invent)

```swift
protocol GatewayTransport {
    func connect(profile: String) async throws        // dial + gateway.ready
    func request<T: Decodable>(_ method: String, params: Encodable?, timeout: Duration) async throws -> T
    var events: AsyncStream<GatewayEvent> { get }
    func disconnect() async
}
```

- RPC surface used at MVP: `session.list`, `session.active_list`, `session.create`,
  `session.resume`, `prompt.submit`, `session.steer`, `session.interrupt`,
  `approval.respond`, `clarify.respond`, `session.info`, `model.*`.
- REST at MVP: `/api/status`, `/api/sessions`, `/api/sessions/{id}/messages`
  (paginated history), `/api/model/info|options`.
- Reconnect contract: WS has **no** `after_seq` replay. Resume = fresh dial (fresh
  ticket in OAuth mode) → `session.info` → REST history re-sync. Must be idempotent
  and cheap; it runs on every device unlock.

## Edge Cases

| Edge case | Handling |
|---|---|
| WS drops mid-stream / app backgrounded | Reconnect + re-sync path; never trust in-memory tail; splice from REST history without shrinking rendered row IDs (transcript positional-ID contract from hermex skill) |
| `prompt.submit` ack never arrives (30-min server timeout vs iOS background limits) | Treat ack as advisory; drive UI purely from events; timer-free |
| Unknown RPC error / unknown event type | Log, ignore, never fatal; surface generic error only on request paths |
| Ticket expired (30 s TTL) or single-use consumed | Mint new ticket per dial; on 4401-class close, one silent retry with fresh ticket, then surface auth error |
| Confirmed 401/403 vs timeout | Only confirmed 401/403 triggers re-auth (Desktop rule); timeouts are connectivity |
| Two profiles with live work | One WS per profile with activity (Desktop model), or MVP: single active profile, `?profile=` everywhere |
| Server version drift (unversioned protocol) | Tolerant decoding everywhere; contract tests against recorded fixtures AND one live smoke against the running Studio gateway |

## Implementation Order & Checkpoints

Each checkpoint = tests green + evidence artifact + `CURRENT.md` update + commit.
Adversarial review policy: **spec-compliance review first, quality review second**, on
the integrated diff at each checkpoint marked [R]. Reviews are delegated subagents
(adversarial prompt: report only what the diff/evidence actually shows, list
uncertainties). Findings return to the single owner; at most one narrow P0/P1
closure re-review — no review carousels.

1. **CP0 — Materialize repo** (Phase 0 above). Evidence: `gh repo view`, clean build
   of unmodified app from the new clone.
2. **CP1 — Live spike** [R]: minimal `NDJSONWebSocket` + `JSONRPCClient`; dial the
   real Studio gateway with token auth; capture `gateway.ready`, `session.list`
   result, and a full `prompt.submit` delta stream to a committed fixture log.
   **Stop-and-replan trigger**: if dial/auth fails structurally, halt and report —
   everything downstream depends on this.
3. **CP2 — GatewayKit hardened** [R]: full request map, timeouts, event bus, tolerant
   models. Unit tests replay CP1's recorded NDJSON fixtures (happy path, partial
   frames, interleaved sessions, unknown events, malformed lines).
4. **CP3 — ChatEngine** [R]: send/stream/complete + all four prompt types + steer/
   interrupt, wired into the existing transcript UI behind a feature flag
   (`--gateway-backend` launch arg). XCUITest: send a message in sim against the live
   gateway, assert streamed text renders and an approval round-trips.
5. **CP4 — Sessions & history hybrid**: RPC list/active + REST paginated history;
   preserve the positional row-ID transcript contract (no ID shrink on splice).
6. **CP5 — REST re-pointing lanes (PARALLEL)**: independent lanes, one subagent
   owner each, merged serially: (a) files/fs/media, (b) git, (c) cron,
   (d) models/profiles/settings, (e) audio (transcribe + streaming TTS). Each lane:
   its own branch, unit tests, one combined [R] review of the integrated diff after
   all lanes merge — not per-lane reviews.
7. **CP6 — Lifecycle hardening** [R]: background/foreground/unlock reconnect soak on
   a real device or long sim run; kill-network chaos test; assert idempotent re-sync.
8. **CP7 — Cleanup**: delete dead `Endpoints.swift`/SSE code paths, flip feature flag
   default, TestFlight-style signed build. Final integrated adversarial review [R].
9. **Deferred (explicitly out of MVP)**: OAuth + ws-ticket auth, kanban (plugin
   namespace), HTML export, multi-profile simultaneous WS.

## Delegation & Parallelism Rules

- **One owner** for GatewayKit/ChatEngine (CP1–CP4) — this is cohesive core work; do
  not parallelize it. Parallel subagents only for CP5 lanes and for reviews/research.
- Research scouts may run alongside implementation (e.g. extracting exact event
  vocabularies from `apps/shared` while CP2 is built) but never write code into the
  owner's lane.
- Subagents get self-contained context: repo path, the three reference docs, the
  checkpoint contract, and the evidence rule below. Default delegate: GPT-5.6 Sol
  medium for implementation lanes; adversarial reviews on a Claude lane.
- Todo discipline: maintain a live todo list mirroring checkpoints; exactly one
  in-progress item; failed items are cancelled and replaced, never silently redone.

## Testing & Verification Evidence

- Unit: fixture-replay tests for framing/RPC/events (recorded from the live gateway,
  committed). Tolerant-decoding tests feed truncated/extended JSON.
- Integration: a small `GatewayLiveSmoke` test target (env-gated, reads token from
  process env — never argv) that runs `status → dial → session.list → prompt.submit
  → interrupt` against the Studio gateway.
- UI: XCUITest in-simulator (host clicks are unreliable per hermex skill); build via
  XcodeBuildMCP with explicit session defaults; `tee` test logs and grep
  `TEST SUCCEEDED` + passed-count — never trust an empty failure-grep.
- Every "verified" claim needs an artifact: test log path, fixture file, or committed
  screenshot from inside the sim. Self-reports without artifacts are not evidence.

## Stop-and-Replan Conditions

- CP1 spike cannot authenticate or the WS protocol materially differs from
  `official-dashboard-protocol-map.md` → halt, update the map docs, replan.
- Any checkpoint needs edits to `~/.hermes/hermes-agent` (server side) → stop; that
  is a separate decision for Kosta, not this plan's scope.
- A review finds a P0 architectural flaw in GatewayKit after CP3+ → fix in place if
  narrow; if it invalidates the transport design, halt and replan rather than patch.

## Risks & Mitigations

| Risk | Mitigation |
|---|---|
| Unversioned protocol drifts with Hermes updates | Tolerant decoding + live smoke test as a canary; pin observed server version in fixtures |
| iOS sockets die constantly | Reconnect/re-sync is a first-class tested path (CP6), not an afterthought |
| Scope creep into the 151-method surface | MVP method allowlist above; anything else is a new checkpoint proposal |
| UI regressions while swapping transport | Feature flag both backends until CP7; transcript contract tests guard row-ID behavior |
