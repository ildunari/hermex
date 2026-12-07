# Composer Status Icons and Expandable Agents Pill Implementation Plan

> **For Hermes:** Implement this plan with one owner across Hermes Agent, Hermes WebUI, and Hermex. Use focused test or review agents only where the work is independent. This plan deliberately excludes a subagent session canvas.

**Goal:** Give Tasks, Goal, and Agents distinct compact icons, then add an expandable Agents composer pill that shows each delegated agent’s prompt, lifecycle status, model, reasoning effort, duration, tool activity, and final token usage in one bounded card.

**Architecture:** Hermes Agent remains authoritative for child lifecycle and metadata. Hermes WebUI preserves a small, parent-session-scoped subagent snapshot and low-volume update stream. Hermex folds those records into a session-scoped store and renders them through the existing single-expansion `ComposerStatusSurfaceRail`; tapping an agent row expands its compact details inline instead of opening another session or transcript.

**Tech Stack:** Hermes Agent Python run/delegation API, Hermes WebUI Python/SSE/run journal, Swift 6 and SwiftUI, LDSwiftEventSource, XCTest/XCUITest, XcodeBuildMCP.

---

## 1. Final scope

### Included

- Add a small semantic icon to every collapsed composer pill: checklist for Tasks, target for Goal, and agent/robot for Agents.
- Add an Agents pill with aggregate counts and one restrained running animation.
- Expand Agents into a bounded, vertically scrollable list; tapping one row reveals its full prompt and available metrics inline.
- Preserve status across reconnect/app relaunch with a parent-scoped snapshot plus ordered lifecycle updates.

### Explicitly excluded

- No child-session canvas, transcript sheet, Markdown replay, message pagination, or child watch stream.
- No child `ChatView`, child-session navigation, sidebar exposure, or read-position management.
- No live child text/reasoning token stream and no attempt to reconstruct the child’s conversation.
- No stop, steer, retry, or other child controls in the first release.

### First-release delegation boundary

- Support ordinary foreground `delegate_task` children, including a synchronous batch.
- Flatten nested agents into one readable list for now; preserve `parent_subagent_id` in the wire model so indentation can be added later without a migration.
- Defer durable `background=true` jobs until their lifecycle/delivery states can be integrated without pretending they have tool-by-tool liveness.
- Retain only a bounded recent delegation group per parent session; do not turn the card into permanent run history.

---

## 2. Product behavior

### Composer rail and icons

Use small SF Symbols as secondary recognition cues, not dominant toolbar icons:

| Surface | Recommended symbol | Collapsed example |
|---|---|---|
| Tasks | `checklist` with fallback `list.bullet.clipboard` | icon + `3 of 5 tasks` |
| Goal | `target` | icon + `Goal active` |
| Agents | `cpu` with fallback `sparkles.rectangle.stack` after simulator review | icon + `2 agents running` |

Implementation rules:

- Render every symbol at approximately 12–14 points inside the existing 44-point pill target.
- Keep symbol tint status-aware but subordinate to the text; never use color or animation as the only status signal.
- Use one shared icon/text spacing rule so all three pills feel like one family.
- Give VoiceOver the semantic surface name and state; decorative status embellishments remain hidden.

### Collapsed Agents pill

Recommended copy:

- Active: `2 agents running` or `1 agent running`.
- Settled success: `3 agents · done`.
- Mixed terminal result: `3 agents · 1 failed`.
- Transitional/unknown: `3 agents · updating` without claiming success or failure.

The leading agent symbol stays stable. A separate tiny status dot/ring may animate while any child is queued or running. Do not rotate or pulse the robot/CPU symbol itself, and do not run one animation per child.

### Expanded Agents card

The expanded card uses the same chrome, dock-height bound, single-expansion behavior, and vertical-scroll ownership as Tasks and Goal. It contains:

1. A compact summary header with aggregate state and counts.
2. One stable row per agent, sorted by task index/start order rather than completion order.
3. A two-line compact presentation: short prompt label plus status, then model/effort/duration/tool count when available.
4. Inline details under the selected row; only one row may be expanded at a time.

Compact row example:

```text
● Inspect the WebUI lifecycle contract                 Running
  Opus 5 · High · 2m 14s · 8 tools
```

Expanded row example:

```text
Prompt
Inspect WebUI and map how delegated child lifecycle events reach clients.

Current activity                         read_file
Status / duration                        Running · 2m 14s
Model / reasoning                        Claude Opus 5 · High
Tool calls                               8
Tokens                                   12.4k in · 2.1k out
```

### Row interaction and disclosure

- The whole row is a `Button`, not `onTapGesture`; tapping toggles that row’s inline details.
- Opening one agent closes the previously expanded agent, while the Agents card itself remains open.
- Long prompts are clamped in the compact row and shown fully in the expanded details inside the card’s vertical scroll.
- Status changes must not collapse the selected row, reorder rows, or reset the card’s scroll position.

### Lifecycle appearance

| Lifecycle | Compact treatment | Motion |
|---|---|---|
| queued/starting | neutral ring + `Starting` | shared indeterminate status motion |
| running | accent dot/ring + `Running` | shared subtle motion only |
| finalizing | softer accent + `Finalizing` | shared subtle motion |
| completed | checkmark + `Done` | static |
| failed/timed out/stalled | error glyph + explicit label | static |
| interrupted/cancelled | stop glyph + explicit label | static |
| unknown | question-mark glyph + `Unknown` | static |

Under Reduce Motion, replace all continuous status animation with a static glyph and text. The border beam may remain active only if the existing shared motion policy already disables or simplifies it appropriately.

### Metadata honesty

- Prompt/goal, status, model, effort, timestamps, current tool, and tool count appear only when authoritative values exist.
- Input/output token usage is terminal-only unless Hermes proves a cumulative live value; missing usage renders as unavailable, never `0`.
- Child tokens are already included in the parent run’s metering. Display per-agent usage but never add it to the parent footer again.
- Tool names may be shown; tool arguments, file contents, secrets, reasoning text, and raw child output are outside this surface.

---

## 3. Minimal normalized contract

### Record shape

```json
{
  "version": 1,
  "subagent_id": "sa-...",
  "parent_session_id": "session-...",
  "parent_run_id": "run-...",
  "parent_subagent_id": null,
  "task_index": 0,
  "task_count": 3,
  "prompt": "Inspect the WebUI lifecycle contract",
  "short_label": "Inspect the WebUI lifecycle contract",
  "lifecycle": "running",
  "raw_lifecycle": "running",
  "model": "claude-opus-5",
  "provider": "vibeproxy",
  "reasoning_effort": "high",
  "started_at": 1786802820.9,
  "updated_at": 1786802834.1,
  "completed_at": null,
  "current_tool": "read_file",
  "tool_count": 8,
  "usage": null,
  "summary": null,
  "error": null,
  "sequence": 12
}
```

Terminal usage shape:

```json
{
  "input_tokens": 12400,
  "output_tokens": 2100,
  "reasoning_tokens": 500,
  "cost_usd": null
}
```

### Lifecycle vocabulary

```text
queued
running
finalizing
completed
failed
interrupted
cancelled
timed_out
stalled
unknown
```

Normalization rules:

- Normalize historical `success`, `succeeded`, `error`, and `timeout` values in one WebUI-owned adapter; Hermex decodes the normalized value tolerantly.
- Preserve `raw_lifecycle` and map unrecognized future states to `unknown`; never map unknown to running or success.
- Terminal state is monotonic within one `parent_run_id`; a stale replay cannot reopen a finished child.
- `subagent_id` is the stable row/reducer key. No `child_session_id` is required for this feature.

### Snapshot and updates

Recommended WebUI facade:

```http
GET /api/sessions/{parent_session_id}/subagents
GET /api/sessions/{parent_session_id}/subagents/events
```

Contract behavior:

- Snapshot response: `{version, parent_session_id, cursor, children[]}`.
- SSE emits low-volume `subagent.upsert` and optional `subagent.remove` records with monotonic event IDs compatible with `Last-Event-ID`.
- Hermes Agent/WebUI may coalesce repeated tool/progress events, but start, lifecycle transitions, failures, and completion flush immediately.
- The server verifies every child belongs to the requested parent session/profile; unresolved ownership fails closed.

### Snapshot authority

The endpoint cannot be a thin wrapper around the current process-global active-agent list because that projection strips owner identity and loses terminal children. Build snapshot truth from:

- An owner-scoped active child lookup in Hermes Agent.
- Bounded terminal child records retained with the parent run/journal.
- WebUI’s ordered parent run journal for reconnect replay.
- No scan of hidden child sessions and no transcript-derived inference.

---

## 4. Implementation tasks

### Task 1: Pin the compact lifecycle contract in Hermes Agent

**Objective:** Make prompt, model, effort, status, tool count, timestamps, usage, and owner identity consistently available at the source.

**Files:**

- Modify: `/Users/Kosta/.hermes/hermes-agent/tools/delegate_tool.py`
- Modify: `/Users/Kosta/.hermes/hermes-agent/gateway/platforms/api_server.py`
- Test: `/Users/Kosta/.hermes/hermes-agent/tests/agent/test_subagent_progress.py`
- Test: `/Users/Kosta/.hermes/hermes-agent/tests/gateway/test_api_server_runs.py`

**Steps:**

1. Add failing fixtures for queued/start, tool boundary, finalizing, complete, failure, timeout, interrupt, missing optional metadata, and unknown future state.
2. Add an owner-scoped active-child projection; prove one parent cannot enumerate another parent’s children.
3. Enrich low-volume `subagent.start`/`subagent.complete` and coalesced tool-boundary updates with the normalized record fields needed by the card.
4. Retain a bounded terminal projection on the parent run so reconnect can restore recently completed rows, then run the focused Agent suites through `scripts/run_tests.sh`.

**Commit:** one contract-focused commit after focused tests pass.

### Task 2: Preserve and journal subagent lifecycle in WebUI

**Objective:** Stop dropping child lifecycle events and expose one parent-scoped compact scene.

**Files:**

- Modify: `/Users/Kosta/.hermes/hermes-webui/api/gateway_chat.py`
- Modify: `/Users/Kosta/.hermes/hermes-webui/api/streaming.py`
- Modify: the existing run-journal owner selected during implementation
- Test: `/Users/Kosta/.hermes/hermes-webui/tests/test_webui_gateway_chat_backend.py`

**Steps:**

1. Write failing tests proving direct and Gateway paths produce the same normalized child record.
2. Translate `subagent.*` before the generic tool-event branch and normalize lifecycle in one WebUI function.
3. Journal stable upserts by `subagent_id`/`parent_run_id`, coalescing noisy repeated tool updates without delaying terminal states.
4. Verify parent text, reasoning, and ordinary tool rendering are unchanged; run focused and neighboring tests through `./scripts/test.sh`.

**Commit:** one adapter/journal commit.

### Task 3: Add the parent-scoped snapshot and SSE facade

**Objective:** Make cold launch, reconnect, and continuous streaming converge to the same compact agent list.

**Files:**

- Create: `/Users/Kosta/.hermes/hermes-webui/api/subagents.py`
- Modify: `/Users/Kosta/.hermes/hermes-webui/api/routes.py`
- Modify: `/Users/Kosta/.hermes/hermes-webui/docs/CONTRACTS.md`
- Create: `/Users/Kosta/.hermes/hermes-webui/tests/test_subagent_status_surface.py`

**Steps:**

1. Add failing tests for no agents, one running agent, batch ordering, mixed terminal states, duplicate/stale replay, reconnect cursor, wrong parent/profile, and bounded retention.
2. Add a pure reducer over owner-scoped active records plus bounded parent-journal terminal records.
3. Add authenticated snapshot and lifecycle SSE routes with feature/version metadata and fail-closed ownership checks.
4. Preserve the existing hidden-subagent sidebar behavior and run route, auth, journal, and sidebar regression suites.

**Commit:** one facade/authorization commit.

### Task 4: Decode and reduce compact agent state in Hermex

**Objective:** Build a tolerant, session-scoped data layer before adding UI.

**Files:**

- Create: `HermesMobile/Models/SubagentRun.swift`
- Create: `HermesMobile/Networking/APIClient+Subagents.swift`
- Modify: `HermesMobile/Networking/APIEndpoint.swift`
- Create: `HermesMobile/Features/Chat/SubagentStore.swift`
- Create: `HermesMobileTests/SubagentRunTests.swift`

**Steps:**

1. Write decoder tests for every lifecycle state, missing optional fields, large token values, and unknown future fields/states.
2. Write reducer tests for snapshot-then-events, duplicate/stale updates, terminal monotonicity, stable order, bounded retention, and parent switch.
3. Implement parent-scoped snapshot loading and lifecycle SSE ownership with cancellation on parent/session change.
4. Run focused model/network/store tests with XcodeBuildMCP and verify no data from a prior parent session remains visible.

**Commit:** one client-contract commit.

### Task 5: Give Tasks and Goal consistent semantic icons

**Objective:** Customize the existing pills before introducing the third member of the family.

**Files:**

- Modify: `HermesMobile/Features/Chat/PlanTimelineView.swift`
- Modify: `HermesMobile/Features/Chat/ChatGoalControls.swift`
- Modify: `HermesMobile/Features/Chat/ComposerStatusSurface.swift` if a shared icon metric/helper avoids duplication
- Modify: `HermesMobile/Features/Settings/PlanTimelineGalleryView.swift`
- Modify: `HermesMobileUITests/ActivityDisclosureUITests.swift`

**Steps:**

1. Add failing UI/accessibility assertions for a Tasks checklist icon and Goal target icon in collapsed headers.
2. Introduce shared icon sizing/spacing only if both existing surfaces otherwise duplicate the same constants.
3. Add the symbols without changing existing status text, expansion, vertical scrolling, or 44-point tap targets.
4. Capture light/dark and large Dynamic Type fixtures; confirm the icons do not crowd or truncate the labels.

**Commit:** one visual-family commit.

### Task 6: Add the Agents pill and expanded accordion card

**Objective:** Present all compact child status information inside the existing composer rail.

**Files:**

- Modify: `HermesMobile/Features/Chat/ComposerStatusSurface.swift`
- Create: `HermesMobile/Features/Chat/SubagentStatusSurface.swift`
- Modify: `HermesMobile/Features/Chat/ChatView.swift`
- Modify: `HermesMobile/Features/Chat/ActivityAccessibilityID.swift`
- Modify: `HermesMobile/Features/Chat/ChatMotion.swift` only if no existing primitive fits
- Modify: `HermesMobile/Features/Settings/SurfaceGalleryView.swift`
- Create or modify: the focused surface gallery fixture for agent states
- Modify: `HermesMobileUITests/ActivityDisclosureUITests.swift`

**Steps:**

1. Add gallery fixtures for one running agent, a three-agent batch, mixed terminal states, long prompts, missing metadata, unknown status, and many rows with the keyboard raised.
2. Add `.subagents` to `ComposerStatusSurfaceID` and wire it into the existing mutually exclusive rail in `ChatView`.
3. Implement the collapsed aggregate label, tiny agent icon, one shared running indicator, and honest settled/error labels.
4. Implement the bounded vertical list and one-open-row accordion, preserving row order, selection, and scroll position across updates.

**Commit:** one Agents-surface commit after focused UI tests pass.

### Task 7: Polish details, accessibility, and motion

**Objective:** Make the three pills feel intentionally related and keep the expanded card usable under real constraints.

**Files:**

- Modify: `HermesMobile/Features/Chat/SubagentStatusSurface.swift`
- Modify: `HermesMobile/Features/Chat/PlanTimelineView.swift`
- Modify: `HermesMobile/Features/Chat/ChatGoalControls.swift`
- Modify: `HermesMobile/Features/Chat/ActivityAccessibilityID.swift`
- Modify: `HermesMobileUITests/ActivityDisclosureUITests.swift`

**Steps:**

1. Add explicit VoiceOver labels/hints for aggregate counts, lifecycle, row disclosure, model, effort, tools, and available usage.
2. Verify every header and row remains a semantic `Button` with at least a 44-point target; hide decorative glyph layers.
3. Add Reduce Motion behavior and confirm there is at most one continuous agent status animation for the entire surface.
4. Verify narrow phone, iPad split view, keyboard-up dock bounds, long prompt wrapping, extra-large Dynamic Type, light/dark, and high-contrast behavior.

**Commit:** one accessibility/polish commit.

### Task 8: Integrated verification, review, landing, and delivery

**Objective:** Prove the simplified cross-repository feature works and does not regress existing composer or stream behavior.

**Verification matrix:**

- Counts: no agents, one, batch, many retained rows.
- Lifecycle: queued, running, finalizing, done, failed, timeout, interrupted, stalled, unknown.
- Transport: continuous, disconnect/reconnect, stale replay, app relaunch, parent session switch.
- UI: all three pills, mutual exclusion, row accordion, long prompt, bounded overflow, keyboard, Dynamic Type, VoiceOver, Reduce Motion, light/dark.

**Steps:**

1. Run focused then neighboring Hermes Agent suites through `scripts/run_tests.sh`; run WebUI suites through `./scripts/test.sh`.
2. Use XcodeBuildMCP only for Hermex builds/tests and simulator exercises; run focused tests, the full unit target, and targeted UI/gallery captures.
3. Run one independent adversarial integrated-diff review because the work changes public streaming/authorization contracts, plus one adversarial visual review of real simulator evidence; fix P0/P1 findings and perform one narrow closure review.
4. Land each verified repository deliberately, safely restart changed Hermes surfaces, verify health and real SSE behavior, push the Hermex fork branch/master as appropriate, update the relevant upstream PR if applicable, and upload TestFlight only after the live server contract and app are compatible.

---

## 5. Acceptance criteria

- Tasks, Goal, and Agents each have a small recognizable icon and remain visually consistent, accessible, and readable at large Dynamic Type.
- The Agents pill appears only when the current parent session has retained child records and reports aggregate state honestly.
- Expanding Agents shows stable compact rows; tapping a row reveals the complete prompt and available status/model/effort/duration/tool/usage details inline.
- No interaction opens a child session, transcript, sheet, or writable nested chat surface.

- Reconnect and relaunch restore the same bounded agent list without duplicates, stale reopening, cross-parent leakage, or sidebar changes.
- Missing model, effort, tool, or token data never renders as zero or fabricated content.
- Tool arguments, child output, reasoning text, and secrets never enter the compact surface contract.
- Existing Tasks, Goal, parent transcript, composer, stream recovery, and session-list tests remain green.

---

## 6. Risks and mitigations

| Risk | Mitigation |
|---|---|
| Process-global active list exposes another parent’s children | Add owner-scoped lookup at the source; unresolved ownership fails closed |
| Reconnect loses completed agents | Retain a bounded terminal projection in parent run/journal state and replay after a snapshot cursor |
| Tool events overwhelm SSE or battery | Forward/coalesce tool-boundary metadata only; never forward child text or arguments |
| Stale events reopen completed rows | Key by `subagent_id` + `parent_run_id`, enforce monotonic sequence and terminal state |
| Prompt or metadata makes the card enormous | Clamp compact rows, reveal full prompt in one inline accordion, and bound the outer vertical list by `planDockHeight` |
| Token totals are wrong or doubled | Show terminal child input/output only; never aggregate into the parent footer; missing means unavailable |
| Three collapsed pills become cramped | Keep readable intrinsic widths and rely on the existing horizontal rail rather than shrinking or wrapping |
| Animation becomes distracting or expensive | One shared aggregate animator, static terminal glyphs, and Reduce Motion fallback |

---

## 7. Deferred possibilities

Only reconsider these after the compact card ships and real usage proves a need:

- Background delegation rows with separate execution and delivery states.
- Nested-agent indentation or grouping by delegation batch.
- Targeted Stop/Steer controls with owner-scoped authorization.
- A child transcript/session canvas; it is not part of this plan and requires a separate product decision.
