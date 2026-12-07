# Provider-Neutral Stream Phases and Activity Folding — Implementation Plan

> **For Hermes:** Use subagent-driven-development skill to implement this plan task-by-task.

**Goal:** Keep Hermex thinking and tool cards visibly live while Claude/Opus and other generic providers emit intermediate prose, move that prose into the turn's Thinking history without duplication, and collapse activity only when final-answer output is semantically confirmed or the turn settles.

**Architecture:** Correct the Hermex compatibility baseline first: the documented bridge API says `token` means “append assistant prose,” not “final answer started,” so unphased tokens remain provisional and must not drive the activity fold. Add an optional, backward-compatible `phase` discriminator to WebUI token frames so runtimes with trustworthy semantics can preserve the polished first-final-token fold; clients that never receive the field stay correct by folding at `done`. Keep Agent persistence and the existing late `interim_assistant(already_streamed: true)` reconciliation intact.

**Tech Stack:** Swift 6/SwiftUI, LDSwiftEventSource, XCTest/XCUITest, Python 3.11, pytest, Hermes Agent callbacks, hermes-webui SSE/run-journal protocol.

---

## 1. Current Context and Evidence

### Exact revisions inspected

- Hermex: `/Users/Kosta/LocalDev/hermex`, `master` at `3b89e353a8c72c4ed47310306b5109893b5ea2a7`.
- Pinned third-party WebUI source: `/Users/Kosta/LocalDev/hermex/.codex-tmp/hermes-webui`, upstream `nesquena/hermes-webui` release `exp-v0.52.166` at `5f3117f81e2031361f01e557318baf1010ad21c3`.
- Kosta's live WebUI checkout: `/Users/Kosta/.hermes/hermes-webui`, `master` at `abf73a50ca2b722b4d3278d6a7c06c6d1a97505c`; the two live-only commits concern canonical compression and do not own this bug.
- Hermes Agent: `/Users/Kosta/.hermes/hermes-agent`, `local/studio-slim` at `e6d082c02e1f8ab7442083e82fc3d98f956443af`.
- Latest upstream WebUI inspected read-only through `origin/master` (`exp-v0.52.215` at `07118df5`): the same unphased `token` plus late `interim_assistant` behavior remains.

### Live Opus evidence

The running Opus session `3de9f43872c3` persisted progress narration as ordinary assistant `content` on messages that also contain `tool_calls`. The messages have no `phase: commentary` and no `codex_message_items`; therefore the completed transcript can classify them only by their position before the final assistant row.

The observed provider-neutral sequence is:

```text
token("Now the key question …")
interim_assistant({ text: "Now the key question …", already_streamed: true })
tool({ event_type: "tool.started", ... })
tool_complete(...)
token("Let me verify …")
interim_assistant({ text: "Let me verify …", already_streamed: true })
tool(...)
...
token("Final answer …")
done({ session: authoritative transcript })
stream_end
```

The `interim_assistant` event does not arrive until the Agent has a complete assistant/tool-call message and has persisted it. By then its text has already streamed as ordinary token deltas.

### Server event path

1. Generic provider deltas enter `AIAgent._fire_stream_delta` in `/Users/Kosta/.hermes/hermes-agent/run_agent.py:6570-6634`.
2. WebUI wires `stream_delta_callback=on_token` and `interim_assistant_callback=on_interim_assistant` in `/Users/Kosta/.hermes/hermes-webui/api/streaming.py:8895-8907`.
3. `on_token` emits `put('token', {'text': text})` with no semantic phase (`api/streaming.py:8240-8276` in the live checkout; later upstream has the same shape).
4. Once the assistant response is known to contain tool calls, `agent/conversation_loop.py:7043-7119` appends and persists the assistant/tool-call message, then calls `_emit_interim_assistant_message`.
5. `_emit_interim_assistant_message` compares the completed text with `_current_streamed_assistant_text` and calls the callback with `already_streamed=True` (`run_agent.py:6268-6286`, `6391-6458`).
6. WebUI emits `interim_assistant` with that flag (`api/streaming.py:8321-8341`). This is a retrospective boundary/reconciliation event, not an early phase declaration.
7. Run-journal recovery and live scene projection concatenate `token` prose and use `interim_assistant` only to mark a boundary or avoid duplication (`api/models.py:2909-2944`, `api/routes.py:3381-3415`).

### Published API contract

The current official Bridge API documentation says:

- `token { "text": "<delta>" }` → append to the live assistant message.
- `interim_assistant { "text": "<full>", "already_streamed": bool }` → replace/seed reconciled text; skip duplicate append when already streamed.
- `done` carries the authoritative completed transcript.
- Unknown event fields/types must be tolerated.

The contract does **not** state that a `token` is final-answer prose or that the first token after a tool marks the answer phase.

### Hermex failure path

1. `SSEClient.swift:224-248` decodes `token` into `.token(String)`, discarding any future payload metadata.
2. `ChatViewModel.streamCoordinatorAppendToken` in `ChatViewModel.swift:5333-5339` unconditionally closes reasoning and sets `turnPhase = .respondingText`.
3. `ChatView` passes `isAnswerPhaseActive` to `ChatTranscriptView` as `isAnswerStreaming`.
4. `ChatTranscriptView.swift:425-464` drives `TurnActivityFoldView(isCollapsed: isAnswerStreaming)`.
5. `TurnActivityFoldView` animates from rich live cards to the summary row.
6. When the late `interim_assistant(already_streamed: true)` arrives, `appendInterimAssistant` already repairs the text correctly: it flushes pending tokens, removes the already-streamed prose from the answer message, appends it to `liveReasoningText`, and returns to `.reasoning` (`ChatViewModel.swift:4196-4220`, `5341-5350`). The visible defect is therefore the premature fold/collapse interval and resulting collapse/reopen oscillation.

### Historical/restored projection is mostly correct already

`TranscriptTurnClassifier` maps all assistant rows in one user turn to a single display anchor. Codex uses explicit `final_answer`; other providers fall back to the last visible assistant. Earlier assistant rows become `progressTexts` and are rendered in reasoning history (`ChatMessage.swift:364-430`, `ChatViewModel.swift:5641-5734`). The final transcript hides non-anchor assistant progress rows (`ChatViewModel.swift:5737-5788`).

Do not replace this provider-neutral completed-turn classifier with a Codex-only solution.

---

## 2. Root Cause and Ownership Decision

### Root cause

Hermex strengthened a transport event into a semantic event:

```text
API guarantee: token = assistant prose delta
Hermex assumption: token = confirmed final-answer delta
```

That assumption is true for some Codex event shapes but false for generic Hermes providers such as Claude/Opus, which stream assistant narration before the tool-call nature of the message is known.

### Why the server cannot label every generic token correctly at first byte

For a normal streaming chat-completions response, text deltas arrive before the provider finishes emitting tool-call deltas. The system cannot know at the first text byte whether the completed message will be:

- prose plus substantive tool calls (interim progress),
- prose plus housekeeping tool calls that should remain the effective final answer, or
- prose without tool calls (final answer).

Text heuristics, timing delays, “first token after tool,” and provider-name checks are not reliable. A correct protocol must either buffer until the finish/tool-call decision is known or allow provisional prose to be retrospectively classified.

### Ownership

- **Hermex owns the immediate correctness bug** because it uses `token` as a final-answer boundary despite the published contract not promising that meaning.
- **WebUI owns an optional protocol-quality enhancement** so clients can recover first-final-token animation when the runtime has trustworthy phase metadata.
- **Hermes Agent does not need a persistence rewrite for the baseline fix.** Its late `interim_assistant(already_streamed: true)` callback is intentionally emitted only after canonical SessionDB persistence and is useful for reconciliation. Any richer semantic callback must preserve that ordering and must not expose an unpersisted assistant/tool-call row.

---

## 3. Target Behavior and Invariants

### Required behavior

1. Opus progress prose remains visible while work occurs, but it is treated as activity/Thinking rather than as the final assistant answer once the corresponding interim boundary arrives.
2. Thinking and tool cards do not collapse merely because an unphased token arrived.
3. A later tool event never causes a visible collapsed → expanded oscillation for the same live turn.
4. Codex `commentary` remains Thinking/progress and explicit `final_answer` can still fold on its first token.
5. On legacy/unphased servers, activity folds at successful `done` reconciliation rather than guessing early.
6. A no-tool, answer-only turn still streams its prose immediately. The only conservative fallback difference is when the activity summary collapses, not whether answer text appears.
7. Cancel/error/`apperror` settle the cards without pretending the turn had a successful final-answer phase.
8. Replay and reconnect do not duplicate prose or regress phase state.
9. The authoritative `done.session.messages` remains the final source of truth.
10. Old clients continue to work with new server payloads, and new clients continue to work with old servers.

### Non-goals

- Do not infer semantic phase from Opus model names, provider IDs, sentence wording, punctuation, elapsed time, or tool names.
- Do not buffer generic provider prose in Hermex; users must continue seeing tokens live.
- Do not redesign the Thought/Tools card visuals or their disclosure animation.
- Do not change the completed transcript's provider-neutral “earlier assistant rows are progress, last visible assistant is final” fallback unless a failing test proves a separate defect.
- Do not modify the read-only pinned checkout under `.codex-tmp/hermes-webui`.

---

## 4. Proposed Protocol Shape

### Backward-compatible token payload

Extend, but do not replace, the existing frame:

```json
{
  "text": "delta",
  "phase": "provisional" | "commentary" | "final_answer"
}
```

Rules:

- `phase` is optional. Missing/unknown means `provisional`.
- `commentary` means the provider/runtime knows the prose is interim activity at emission time (Codex structured commentary is the reference case).
- `final_answer` means the runtime knows this delta belongs to a settled answer segment and clients may start the fold.
- `provisional` means render now, but do not use the token as a semantic final-answer boundary.
- Existing `interim_assistant` remains the retrospective reconciliation/boundary event and retains `already_streamed`.

### Why phase belongs on token rather than in a separate mandatory event

An optional field is ignored by old clients and tolerated by current decoders. It also survives journal replay naturally when the full payload is recorded. A separate mandatory `answer_started` event would still need ordering, replay, recovery, and older-client handling and would not carry the meaning of commentary deltas.

### Initial server scope

Do not attempt to make generic chat-completion providers emit `final_answer` before the response is complete. Start with semantics that are actually known:

- Codex structured `commentary` → `commentary`/existing interim path.
- Codex structured `final_answer` or app-server final agent message where the runtime marks it final → `final_answer`.
- Generic provider raw deltas → `provisional`/omitted.
- The `done` frame confirms final settlement for all providers.

This means the client fix delivers correctness immediately, and the server enhancement incrementally restores early folding where reliable metadata exists.

---

## 5. Step-by-Step Implementation Plan

### Task 1: Lock the published contract into Hermex decoding tests

**Objective:** Represent token payloads as tolerant typed events without changing behavior yet.

**Files:**

- Modify: `HermesMobile/Networking/SSEClient.swift:67-86, 224-248`
- Test: `HermesMobileTests/SSEClientTests.swift:221-248` and token-decoding tests near the existing event cases

**Step 1: Add failing decoder tests**

Add tests for:

```swift
SSEEventDecoder.decode(
    eventType: "token",
    data: #"{"text":"Working","phase":"commentary"}"#
)
```

Expected typed value:

```swift
.token(TokenStreamEvent(text: "Working", phase: .commentary))
```

Also test:

- `phase: "final_answer"`;
- missing phase → `.provisional` or `nil` interpreted as provisional;
- unknown phase → provisional, never a decode failure;
- lossy text decoding remains intact;
- extra unknown fields remain ignored.

**Step 2: Run the focused test and verify RED**

```bash
xcodebuild test \
  -project HermesMobile.xcodeproj \
  -scheme HermesMobile \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -only-testing:HermesMobileTests/SSEClientTests
```

Expected: compile/test failure because `.token` still carries `String` and no phase model exists.

**Step 3: Implement the tolerant model**

Add:

```swift
enum AssistantStreamPhase: String, Equatable {
    case provisional
    case commentary
    case finalAnswer = "final_answer"
}

struct TokenStreamEvent: Decodable, Equatable {
    let text: String
    let phase: AssistantStreamPhase
    // Decode unknown or absent phase as .provisional.
}
```

Change `SSEEvent.token` from `String` to `TokenStreamEvent`. Keep `text` lossy/optional-safe using existing decoder helpers. Do not expose a throwing initializer for unknown phase values.

**Step 4: Update mechanical call sites**

Update coordinator and Live Activity switches to read `payload.text`. Do not change `turnPhase` in this task.

Likely files:

- `HermesMobile/Features/Chat/ChatStreamCoordinator.swift`
- `HermesMobile/LiveActivities/AgentLiveActivityManager.swift`
- tests constructing `.token("…")`

**Step 5: Re-run focused tests and verify GREEN**

Expected: all `SSEClientTests` pass.

**Step 6: Commit**

```bash
git add HermesMobile/Networking/SSEClient.swift \
  HermesMobile/Features/Chat/ChatStreamCoordinator.swift \
  HermesMobile/LiveActivities/AgentLiveActivityManager.swift \
  HermesMobileTests
git commit -m "refactor(stream): preserve assistant token phase metadata"
```

---

### Task 2: Make Hermex's turn-phase state machine protocol-correct

**Objective:** Stop unphased/provisional tokens from prematurely setting `.respondingText`; only an explicit final-answer phase may do so.

**Files:**

- Modify: `HermesMobile/Features/Chat/ChatStreamCoordinator.swift:61-76` and token handling
- Modify: `HermesMobile/Features/Chat/ChatViewModel.swift:483-522, 5333-5350`
- Test: `HermesMobileTests/ChatViewModelStreamingPaceTests.swift:400-550`
- Test: `HermesMobileTests/ChatStreamCoordinatorTests.swift`

**Step 1: Replace the existing assumption with failing tests**

Create an Opus-shaped test sequence:

```swift
.reasoning("Inspecting")
.toolStarted(tool1)
.toolCompleted(tool1)
.token(TokenStreamEvent(text: "Now I will verify.", phase: .provisional))
```

Assert:

- prose still enters the streaming assistant buffer;
- `turnPhase` does **not** become `.respondingText`;
- the current activity presentation remains open;
- a following `interimAssistant(alreadyStreamed: true)` moves the prose to `liveReasoningText` and does not duplicate it;
- a following second tool keeps `.toolCalling` and never observes an intermediate answer phase.

Add a separate explicit case:

```swift
.token(TokenStreamEvent(text: "Final answer", phase: .finalAnswer))
```

Assert `.respondingText` and `isAnswerPhaseActive == true`.

**Step 2: Run the focused tests and verify RED**

```bash
xcodebuild test \
  -project HermesMobile.xcodeproj \
  -scheme HermesMobile \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -only-testing:HermesMobileTests/ChatViewModelStreamingPaceTests \
  -only-testing:HermesMobileTests/ChatStreamCoordinatorTests
```

Expected: provisional token test fails because current code unconditionally sets `.respondingText`.

**Step 3: Change the delegate contract**

Change:

```swift
func streamCoordinatorAppendToken(_ text: String) -> Bool
```

to:

```swift
func streamCoordinatorAppendToken(_ payload: TokenStreamEvent) -> Bool
```

**Step 4: Apply semantic phase explicitly**

In `ChatViewModel.streamCoordinatorAppendToken`:

- always append `payload.text` through `appendAssistantToken`;
- on `.finalAnswer`, close the reasoning stint and set `.respondingText`;
- on `.commentary`, keep/start `.reasoning` only if the server uses token-carried commentary rather than the existing full-message interim callback;
- on `.provisional`, do not force any semantic transition. Preserve an existing `.reasoning` or `.toolCalling` phase until a tool, interim, final-answer, or terminal event provides stronger evidence.

Do not create a fourth visible phase unless tests show it is necessary. “Provisional prose exists” is transport state, not a UI phase.

**Step 5: Make terminal settlement explicit**

`done` already sets `.idle` after flushing. Confirm that unphased answer-only turns therefore show text during streaming and mount the reconciled historical activity directly collapsed at settlement. For turns with no reasoning/tools, there is no fold to animate, so this produces no visual regression.

**Step 6: Re-run focused tests and verify GREEN**

Expected: phase state-machine tests pass, including existing explicit final-token behavior after updating fixtures to `.finalAnswer` where that semantic claim is intended.

**Step 7: Commit**

```bash
git add HermesMobile/Features/Chat/ChatStreamCoordinator.swift \
  HermesMobile/Features/Chat/ChatViewModel.swift \
  HermesMobileTests/ChatViewModelStreamingPaceTests.swift \
  HermesMobileTests/ChatStreamCoordinatorTests.swift
git commit -m "fix(chat): keep provisional assistant prose from folding activity"
```

---

### Task 3: Cover the full Opus live sequence and late reconciliation

**Objective:** Prove the exact production failure sequence stays rich and deduplicated from first progress token through `done`.

**Files:**

- Test: `HermesMobileTests/ChatViewModelSendTests.swift:1922-1945, 2421-2449`
- Test: `HermesMobileTests/TranscriptDisplayModelTests.swift`
- Test fixture/helper if needed: existing stream spies in the same test targets

**Step 1: Add an end-to-end view-model regression fixture**

Drive:

```text
reasoning
provisional token(progress A)
interim_assistant(progress A, already_streamed=true)
tool 1 started/completed
provisional token(progress B)
interim_assistant(progress B, already_streamed=true)
tool 2 started/completed
provisional token(final legacy answer)
done(authoritative session with progress assistant rows + final assistant row)
```

Assertions before `done`:

- progress A and B are absent from final assistant content after reconciliation;
- both occur once in `liveReasoningText`;
- activity does not enter answer/fold state during either progress segment;
- tools retain stable IDs and completion states;
- the last unphased answer text remains visible but does not prematurely fold.

Assertions after `done`:

- exactly one visible final assistant row;
- progress A and B appear once in the completed Thought group;
- tool groups anchor to the final display row;
- historical activity is initially collapsed;
- no duplicate progress/final prose survives reconciliation.

**Step 2: Add replay variants**

Replay the same token/interim/tool events after a stale-stream reconnect and assert:

- dedupe counters prevent duplicate progress text;
- `.provisional` replay does not regress a stronger `.finalAnswer` phase already observed at the live frontier;
- event replay lands on the correct live phase.

If the current replay mechanism cannot distinguish an older provisional event from a later final-answer frontier, add monotonic phase precedence for one stream: `finalAnswer` must not be downgraded by replayed provisional events. A live tool or interim boundary may legitimately move the state back to tool/reasoning only when it is newer than the final-answer event.

**Step 3: Run focused tests**

```bash
xcodebuild test \
  -project HermesMobile.xcodeproj \
  -scheme HermesMobile \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -only-testing:HermesMobileTests/ChatViewModelSendTests \
  -only-testing:HermesMobileTests/TranscriptDisplayModelTests
```

Expected: all selected tests pass.

**Step 4: Commit**

```bash
git add HermesMobileTests/ChatViewModelSendTests.swift \
  HermesMobileTests/TranscriptDisplayModelTests.swift
git commit -m "test(chat): reproduce generic provider progress and final reconciliation"
```

---

### Task 4: Add UI-level protection against collapse/reopen oscillation

**Objective:** Verify the card hierarchy itself remains rich during Opus progress, rather than proving only view-model state.

**Files:**

- Modify test fixture only if needed: `HermesMobile/Features/Settings/SurfaceGalleryView.swift`
- Test: `HermesMobileUITests/ActivityDisclosureUITests.swift`
- Possibly test identifiers: `HermesMobile/Features/Chat/ActivityAccessibilityID.swift`

**Step 1: Add a deterministic gallery/live fixture**

The fixture should expose controls or a scripted sequence for:

1. rich live Thought + Tools;
2. provisional progress token;
3. late interim reconciliation;
4. second tool;
5. explicit final-answer token;
6. done settlement.

Use production `ChatTranscriptView`/fold logic, not a custom visual imitation.

**Step 2: Write the failing XCUITest**

Assert after provisional progress and after late interim reconciliation:

- `thinkingHeader` and `toolsHeader` remain hittable/visible;
- `turnSummaryRow` has not replaced them as the sole mounted activity view;
- frames retain the expected vertical order;
- no accessibility element disappears and reappears during sampled animation intervals.

Then emit explicit final-answer and assert the summary row becomes the automatic collapsed representation exactly once.

**Step 3: Run the focused UI tests**

Before using a simulator, follow `AGENTS.md`: list booted devices/processes, reuse an idle compatible device, and record ownership. Then run:

```bash
xcodebuild test \
  -project HermesMobile.xcodeproj \
  -scheme HermesMobile \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -only-testing:HermesMobileUITests/ActivityDisclosureUITests
```

Expected: the new test fails on current unconditional token folding, then passes after Task 2.

**Step 4: Commit**

```bash
git add HermesMobile/Features/Settings/SurfaceGalleryView.swift \
  HermesMobile/Features/Chat/ActivityAccessibilityID.swift \
  HermesMobileUITests/ActivityDisclosureUITests.swift
git commit -m "test(ui): keep live activity expanded through provisional prose"
```

Do not add identifiers or fixture changes that are unused by the test.

---

### Task 5: Extend the WebUI SSE contract additively

**Objective:** Preserve semantic phase metadata when the runtime knows it, while keeping all old clients and generic providers working.

**Repository:** Implement in a dedicated worktree from current upstream `nesquena/hermes-webui`/the intended fork base. Never edit `/Users/Kosta/LocalDev/hermex/.codex-tmp/hermes-webui`.

**Likely files:**

- Modify: `api/streaming.py` (`on_token`, `on_interim_assistant`, callback wiring)
- Modify: `api/models.py` run-journal recovery if payload metadata is currently dropped
- Modify: `api/routes.py` run-journal/live scene snapshot projection if payload metadata is currently dropped
- Modify: `static/messages.js` only if the bundled browser UI should use the phase to distinguish provisional/final presentation
- Test: add a focused Python test, suggested `tests/test_assistant_stream_phase.py`
- Test: update `tests/test_run_journal_routes.py`, `tests/test_recovered_journal_context.py`, or their current upstream equivalents
- Docs: the source for `https://get-hermes.ai/api-docs/reference/chat-streaming/` if it lives in the WebUI/docs repository

**Step 1: Write failing server tests**

Test the emitted event vocabulary, not just source substrings:

- legacy callback `on_token("x")` emits `{text: "x"}` or `{text: "x", phase: "provisional"}`;
- a phase-aware callback emits `commentary`/`final_answer` unchanged;
- unknown phase is normalized to provisional or omitted;
- run-journal replay preserves the phase field;
- journal recovery remains compatible with old records lacking phase;
- `interim_assistant(already_streamed=true)` still marks the segment boundary and never duplicates token prose.

**Step 2: Add a phase-aware callback seam**

Prefer an additive callback argument or typed event, for example:

```python
def on_token(text, *, phase=None):
    payload = {'text': text}
    normalized = normalize_assistant_stream_phase(phase)
    if normalized:
        payload['phase'] = normalized
    put('token', payload)
```

Do not break existing `stream_delta_callback(text)` call sites. If Agent cannot pass kwargs through the current callback safely, add a separate optional semantic callback/event and keep the legacy text callback untouched.

**Step 3: Preserve journal payloads byte-for-field**

Ensure phase survives:

- live `put` → run journal;
- SSE replay;
- interrupted-turn reconstruction;
- live snapshot/anchor scene generation.

The completed transcript remains authoritative; phase metadata is stream presentation data and need not be added to every persisted `messages` row unless it already has a natural field.

**Step 4: Keep browser behavior backward compatible**

The bundled WebUI may continue treating token prose as live process prose. If it adds an answer-specific fold, gate that behavior on `phase === 'final_answer'`; never make unphased token handling less visible.

**Step 5: Run focused WebUI tests**

Use the repository's current environment/test command after inspecting its README/CI. Expected minimum:

```bash
pytest -q \
  tests/test_assistant_stream_phase.py \
  tests/test_recovered_journal_context.py \
  tests/test_issue2713_streaming_segment_flush.py
```

Also run whichever current test owns SSE reconnect/replay and run-journal routes.

**Step 6: Update official API docs**

Document `phase` as optional, enumerate values, state that missing/unknown is provisional, and explicitly say clients must not interpret an unphased token as a confirmed final answer.

**Step 7: Commit**

```bash
git add api/streaming.py api/models.py api/routes.py static/messages.js tests docs
git commit -m "feat(streaming): expose optional assistant prose phase"
```

Keep this commit independently reviewable and upstream-safe; no Kosta-specific provider names or client behavior belong in it.

---

### Task 6: Add trustworthy semantic emission in Hermes Agent

**Objective:** Let runtimes that know commentary/final-answer semantics populate the additive WebUI phase without guessing for generic providers.

**Repository:** `/Users/Kosta/.hermes/hermes-agent` in a separate feature worktree from current `local/studio-slim`. Because this changes a shared protocol/public callback surface, require one independent adversarial review of the integrated diff before landing.

**Likely files:**

- Modify: `run_agent.py` around `_fire_stream_delta`, `_fire_streamed_codex_commentary`, and `_emit_interim_assistant_message`
- Modify: `agent/codex_runtime.py` around structured commentary/final-answer callbacks
- Modify: `agent/conversation_loop.py` only if a persisted, known final-answer boundary needs a callback
- Possibly modify: `gateway/stream_events.py` if a typed event is the cleaner shared seam
- Test: `tests/agent/test_codex_runtime_live_events.py`
- Test: `tests/agent/test_codex_app_server_event_bridge.py`
- Test: add generic-provider coverage near conversation-loop tool-call tests

**Step 1: Define the semantic contract**

Use a typed/additive API such as:

```python
_fire_stream_delta(text, phase=None)
```

or a structured `AssistantTextDelta(text, phase)` event. Existing one-argument callbacks must continue to work.

**Step 2: Mark only evidence-backed phases**

- Structured Codex commentary events → `commentary`.
- Structured Codex final-answer events → `final_answer`.
- Generic provider deltas → no phase/provisional.
- Do not inspect model names or infer phase from the presence/absence of a tool event that has not finished streaming yet.

**Step 3: Preserve persistence ordering**

The existing generic interim callback fires only after the assistant/tool-call row is persisted. Keep that invariant. A phase-aware raw delta is presentation metadata; it must not cause WebUI to project a durable assistant/tool-call row before SessionDB append succeeds.

**Step 4: Add tests**

Cover:

- Codex commentary reaches the semantic callback as commentary and is not duplicated through `interim_assistant`;
- Codex final answer reaches it as final-answer;
- standard Anthropic/OpenAI-style tool-call narration remains provisional until late interim reconciliation;
- substantive and housekeeping tool-call cases do not get misclassified;
- callback implementations accepting only `text` remain compatible;
- callback exceptions remain non-fatal;
- streaming writer supersession/retry fences also fence semantic metadata.

**Step 5: Run focused Agent tests**

```bash
scripts/run_tests.sh \
  tests/agent/test_codex_runtime_live_events.py \
  tests/agent/test_codex_app_server_event_bridge.py \
  <new generic-provider phase test>
```

Then run the repository's full required suite before landing.

**Step 6: Independent integrated-diff review**

Ask one adversarial reviewer to focus on:

- callback backward compatibility;
- incorrect early final-answer claims;
- persistence-before-projection invariant;
- retries/replay/superseded stream writers;
- gateway surfaces that consume the same callbacks.

Fix P0/P1 findings, then allow at most one narrow closure review.

**Step 7: Land deliberately**

Cherry-pick the verified commit onto a fresh worktree from current `local/studio-slim`, run focused/full tests there, confirm patch content with `git grep`, and fast-forward the live branch. Do not leave the fix stranded on a feature branch.

---

### Task 7: Integrate Hermex with the enhanced server while retaining legacy behavior

**Objective:** Verify new-server phase handling and old-server fallback in one client build.

**Files:**

- Test: `HermesMobileTests/SSEClientTests.swift`
- Test: `HermesMobileTests/ChatViewModelStreamingPaceTests.swift`
- Test: `HermesMobileTests/ChatViewModelSendTests.swift`
- Possibly docs: `PROJECT_SPEC.md:207-230` to replace the stale SSE vocabulary with the current official contract

**Step 1: Add a compatibility matrix**

| Server/event shape | Expected fold behavior |
|---|---|
| Old server, unphased progress token → late interim | No early fold; reconcile to Thinking |
| Old server, unphased final token → done | Fold at settlement |
| New server, `commentary` token | Keep rich activity; commentary belongs to Thinking |
| New server, `final_answer` token | Fold once at first final token |
| Codex structured commentary → final | Commentary rich; fold once at final |
| Token-only answer, no activity | Stream answer normally; no visible fold difference |
| Cancel/error after provisional prose | Settle without successful-answer fold semantics |
| SSE replay with mixed old/new payloads | No duplicate text; strongest current semantic phase wins |

**Step 2: Update the local product spec**

`PROJECT_SPEC.md:218-226` is stale (`tool_call`/`tool_result` rather than current `tool`/`tool_complete`, and it omits `interim_assistant`/`done`/`apperror`). Update it from the official docs and include the optional token phase after the server docs land. This is documentation alignment, not a new API invention.

**Step 3: Run all focused suites**

```bash
xcodebuild test \
  -project HermesMobile.xcodeproj \
  -scheme HermesMobile \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -only-testing:HermesMobileTests/SSEClientTests \
  -only-testing:HermesMobileTests/ChatStreamCoordinatorTests \
  -only-testing:HermesMobileTests/ChatViewModelStreamingPaceTests \
  -only-testing:HermesMobileTests/ChatViewModelSendTests \
  -only-testing:HermesMobileTests/TranscriptDisplayModelTests
```

Expected: all selected tests pass with both phased and unphased fixtures.

**Step 4: Commit**

```bash
git add PROJECT_SPEC.md HermesMobileTests
git commit -m "docs(streaming): define provisional and final assistant prose"
```

---

### Task 8: Full validation against real WebUI and model families

**Objective:** Verify the fix on the actual API and app, not only mocks.

**Prerequisites:**

- Land/restart server changes only after its repository tests pass and no active WebUI run remains.
- Use the safe restart boundary from `HERMES.md`: `python -m hermes_cli.restart_surfaces --scope hermes --delay 10 --safe-wait-timeout 86400 --enqueue-detached` or the corresponding `/restart-hermes` surface. Never raw-kick launchd from the serving turn.
- Confirm fresh PIDs and HTTP 200 health after restart.

**Step 1: Capture the live SSE frame sequence**

Against a disposable test session, log event names and sanitized payload metadata only:

- `event`;
- `phase`;
- `already_streamed`;
- stable tool ID;
- text length/hash, not raw sensitive content.

Confirm Opus generic progress remains provisional and receives a late interim boundary; confirm Codex emits explicit phase where implemented.

**Step 2: Run the real model matrix**

At minimum:

- Claude Opus through the same provider route that reproduced session `3de9f43872c3`;
- one other generic tool-calling provider/model;
- GPT Codex model with commentary and tools;
- answer-only no-tool turn;
- reasoning → tool → progress → tool → final turn;
- cancellation during provisional prose;
- background/foreground reconnect during progress.

**Step 3: Visual acceptance in Hermex**

For each tool-using turn, verify:

- progress prose appears in Thought, not as a lasting final bubble;
- live Thought/Tools remain rich until explicit final-answer or settlement;
- no collapse/reopen flicker;
- tool running/completed indicators remain correct;
- final answer is the only visible assistant response row after settlement;
- tapping the settled summary still expands the complete Thought and Tools history;
- viewport anchoring remains stable through the one legitimate fold.

**Step 4: Full Hermex test suite**

```bash
xcodebuild test \
  -project HermesMobile.xcodeproj \
  -scheme HermesMobile \
  -destination 'platform=iOS Simulator,name=iPhone 17'
```

Expected: zero failures; existing intentional skips remain documented.

**Step 5: Signed build and launch**

Use XcodeBuildMCP `build_run_sim` or a normal signed Debug build. Do not install a `CODE_SIGNING_ALLOWED=NO` build. Exercise the live-server autoconnect path from `CURRENT.md` without exposing the password in argv/error output.

**Step 6: Final integrated review**

Because this spans a public protocol plus a native client state machine, obtain one adversarial review of the integrated diffs and live evidence. Review specifically for:

- protocol compatibility;
- replay ordering;
- false final-answer transitions;
- duplicate/lost prose;
- settlement on error/cancel;
- accidental regressions to Codex animation.

**Step 7: Land Hermex according to repository policy**

Hermex `AGENTS.md` requires explicit human approval before push/PR/merge. Commit verified work locally, report the exact test evidence, and wait for approval before pushing `fork` or opening/updating an upstream PR. The separate `CURRENT.md` standing rule about automatic fork push/TestFlight applies only once the human-selected verified checkpoint is intentionally placed on this fork's `master`; do not silently put feature work directly on protected `master`.

---

## 6. Files Likely to Change

### Hermex

| Path | Planned change |
|---|---|
| `HermesMobile/Networking/SSEClient.swift` | Decode a typed token payload with optional phase; tolerate old/unknown payloads |
| `HermesMobile/Features/Chat/ChatStreamCoordinator.swift` | Pass token semantics through to the view model and Live Activity layer |
| `HermesMobile/Features/Chat/ChatViewModel.swift` | Stop treating provisional tokens as final-answer phase; retain late interim reconciliation |
| `HermesMobile/LiveActivities/AgentLiveActivityManager.swift` | Read typed token text; only apply phase behavior if needed |
| `HermesMobileTests/SSEClientTests.swift` | Token phase decoder compatibility matrix |
| `HermesMobileTests/ChatViewModelStreamingPaceTests.swift` | Semantic phase transitions and provisional-token non-fold behavior |
| `HermesMobileTests/ChatViewModelSendTests.swift` | Full Opus token/interim/tool/final/done sequence |
| `HermesMobileTests/ChatStreamCoordinatorTests.swift` | Event transport and replay semantics |
| `HermesMobileTests/TranscriptDisplayModelTests.swift` | Completed generic-provider progress/final projection |
| `HermesMobileUITests/ActivityDisclosureUITests.swift` | No collapse/reopen oscillation; one fold on confirmed final |
| `HermesMobile/Features/Settings/SurfaceGalleryView.swift` | Production-path deterministic phase fixture only if required by UI tests |
| `PROJECT_SPEC.md` | Refresh stale SSE vocabulary and optional phase contract after upstream docs |

### hermes-webui

| Path | Planned change |
|---|---|
| `api/streaming.py` | Optional phase on token payload; additive callback wiring |
| `api/models.py` | Preserve phase in journal recovery if currently dropped |
| `api/routes.py` | Preserve phase in live snapshot/replay projection if currently dropped |
| `static/messages.js` | Optional phase-aware browser presentation without harming legacy tokens |
| `tests/test_assistant_stream_phase.py` | Behavioral protocol tests |
| Existing run-journal/recovery tests | Old/new payload replay compatibility |
| API documentation source | State optional values and provisional default explicitly |

### Hermes Agent

| Path | Planned change |
|---|---|
| `run_agent.py` | Additive semantic delta seam; preserve old callbacks and writer fences |
| `agent/codex_runtime.py` | Emit evidence-backed commentary/final phases |
| `agent/conversation_loop.py` | Only if a persisted known-final boundary needs emission; preserve persistence ordering |
| `gateway/stream_events.py` | Typed semantic event only if this is the canonical shared seam |
| Existing Codex event bridge tests | Commentary/final phase and callback compatibility |
| New generic-provider test | Provisional narration before tool calls |

---

## 7. Test and Validation Matrix

### Client unit/integration cases

1. Missing token phase.
2. Unknown token phase.
3. Explicit commentary.
4. Explicit final answer.
5. Progress token → late interim already-streamed.
6. Two progress/tool rounds → final answer.
7. Housekeeping tool attached to otherwise final prose.
8. Reasoning echo plus already-streamed interim.
9. Reconnect/replay with duplicate tokens and interim events.
10. Replay containing old unphased and new phased frames.
11. `done` with full authoritative transcript.
12. `done` without session requiring refresh.
13. Cancel/error/`apperror` during provisional prose.
14. Answer-only turn with no activity cards.
15. Reduced Motion and reader-scrolled-away fold behavior.

### Server cases

1. Existing text-only callback remains valid.
2. Optional phase callback is passed through.
3. Unknown phase fails closed to provisional.
4. Journal stores/replays optional metadata.
5. Old journals lacking metadata recover.
6. Interim already-streamed still deduplicates.
7. Tool boundary retains stable ordering.
8. Persistence failure emits no canonical interim projection.
9. Superseded writer cannot leak phase/text.
10. Browser client remains compatible.

### Real-model acceptance

| Model/runtime | Expected live behavior |
|---|---|
| Claude Opus generic tool loop | Provisional prose stays rich; late interim moves it to Thought; settle/final folds once |
| Other generic provider | Same conservative behavior |
| Codex Responses/app-server | Commentary is explicit activity; final answer folds on first confirmed final token |
| Answer-only model | Text streams normally; no activity fold exists |

---

## 8. Risks and Tradeoffs

### Risk: conservative legacy behavior folds later

On an old server, a genuine final answer after tools will leave live cards expanded until `done`, because the client has no semantic evidence earlier. This is intentional fail-safe behavior: a slightly later fold is preferable to repeatedly flattening active work. New phase-capable servers recover the polished early fold.

### Risk: generic prose plus housekeeping tools

Hermes Agent explicitly supports prose that may be the effective final answer while calling memory/todo/skill housekeeping tools. This proves that “message has tool calls” cannot universally mean commentary. Keep the server phase provisional unless the runtime supplies explicit semantics; let the authoritative completed transcript decide final ownership.

### Risk: replay can regress phase

Journal replay may race quickly through old provisional events before reaching the live frontier. Phase transitions must follow event order and replay identity, not simply use “last enum assignment” if an older replay can arrive after newer live state. Tests must prove a confirmed final phase is not downgraded by duplicate/replayed provisional data.

### Risk: protocol work spans repositories

A client-only fix is sufficient for correctness, while server/Agent enhancements improve animation fidelity. Keep these as separately testable commits and do not block the Hermex correction on upstream release timing.

### Risk: local WebUI is not at newest upstream

The live checkout is older than `origin/master`, while the pinned Hermex copy is older still. Develop against the intended current upstream base, then verify patch applicability to Kosta's live branch. Avoid carrying a broad local fork diff solely for this feature if it can be upstreamed cleanly.

---

## 9. Decisions Resolved by This Plan

- **Do we fix only animations?** No. The animation follows a semantically wrong phase; fix phase ownership first.
- **Do we special-case Opus?** No. The failure is provider-neutral and the API contract is provider-neutral.
- **Do we wait for WebUI?** No. Hermex must conform to the current contract now; server phase metadata is additive polish.
- **Do we remove `interim_assistant`?** No. It is the necessary late reconciliation/persistence boundary for generic providers.
- **Do we fold every token at the first byte?** Only when `phase == final_answer`; otherwise fold at settlement.
- **Do we change completed transcript anchoring?** Not unless the new regression tests expose a separate failure. Existing non-Codex fallback is correct for the observed Opus session.

---

## 10. Completion Criteria

The work is complete only when all of the following are true:

1. The exact Opus sequence has a deterministic Hermex regression test.
2. Provisional tokens never trigger `.respondingText` or automatic activity collapse.
3. Late `interim_assistant(already_streamed: true)` reclassifies progress without duplicate/lost prose.
4. Explicit final-answer phase folds once and preserves current Codex polish.
5. Legacy unphased servers remain fully usable and fold at settlement.
6. Replay, cancel, error, and `apperror` cases are covered.
7. WebUI's optional phase survives journal/replay and is documented.
8. Hermes Agent emits phases only when the runtime knows them.
9. Focused and full Hermex suites pass, plus signed simulator/live-server QA.
10. One adversarial integrated review reports no unresolved P0/P1 findings.
11. Each repository's branch/landing policy is followed, and no verified fix is left stranded on an unmerged branch.
