# Session List Refresh: Bugs + Performance Implementation Plan

> **For Hermes:** Implement task-by-task on a worktree branch; adversarial review of the integrated diff before landing (touches core list refresh = broad user-facing surface).

**Goal:** Make the session list reliably and near-instantly up to date on return-from-chat and app foreground, with strictly less network/battery cost than today.

**Architecture:** Event-driven refresh (no idle polling). Three layers: (1) local-first row patch on chat exit so the list is correct with zero network wait, (2) coalesced, staleness-gated background reconcile fetches triggered by return/foreground events, (3) hardened active-stream monitor that can't get stuck (cached-data poison, dead streams).

**Tech Stack:** SwiftUI, Swift Concurrency, existing `SessionListViewModel` / `SessionListView` / `SessionNavigationState`. No server changes.

**Branch:** `fix/sessionlist-refresh` worktree at `~/LocalDev/.worktrees/hermex/sessionlist-refresh`, cut from current fork `master` (1e37530).

---

## Verified current-state facts (do not re-derive)

- `SessionListView.swift` triggers: initial `.task` (212), `.task(id: activeSessionMonitorTaskID)` (234) → `monitorActiveSessionRows()` (1079), `.task(id: returnRefreshID)` (237), `.onAppear` → `refreshAfterReturningIfNeeded()` (241/1074), `.onChange(of: navigationState.destination)` → `SessionListNewChatReturn.run` (262/1345), `.refreshable` (270).
- `monitorActiveSessionRows()` (1079-1100): `guard taskID.hasActiveRows, !taskID.isViewingCachedData else { return }` — RETURNS (loop dies) on cached data.
- `SessionListViewModel.load()` (219-…): sets `isViewingCachedData = false` on success (242), `true` on cache fallback (270). No single-flight guard, no timestamp.
- `refreshActiveSessionStatesIfNeeded` (415-442): guards `!isViewingCachedData, !isLoading`; empty streamIDs → full load; per-stream `chatStreamStatus`, `active == false` → load; **catch → `continue` (dead-stream infinite poll)**; unauthorized → `.failed`.
- `loadSessions()` (1116-1130): sequential `viewModel.load` → `viewModel.loadProjects()`.
- `ContentView.swift:35-41`: scene-active only imports shared drafts + reconciles Live Activities. Session list unaware of foregrounding.
- `SessionListNewChatReturn.run` (1345-1360): refresh ONLY when `oldValue` is `.newChat`.
- `SessionRowView.isActiveStreaming` (41-43): `isStreaming == true || activeStreamId != nil`.

## Fix inventory

| # | Type | Problem | Where |
|---|------|---------|-------|
| 1 | Bug | No refresh on app foreground | SessionListView (new scenePhase hook) |
| 2 | Bug | `isViewingCachedData` permanently kills monitor + auto-refresh after one network blip | SessionListView:1082, ViewModel:419 |
| 3 | Bug | Dead stream (gone from server) polls forever, row stuck "active" | ViewModel:431-438 |
| 4 | Bug | Return-from-existing-chat doesn't refresh in split view (iPad) | SessionListView:1345-1360 |
| 5 | Perf | Sessions → projects → profile fetched serially | SessionListView:1116, refreshSessionsAndActiveProfile |
| 6 | Perf | Full network round-trip before list reflects the chat you just left | New local patch path |
| 7 | Perf | Stacked duplicate fetches (onAppear + returnRefreshID + scene-active) | ViewModel.load single-flight + staleness gate |
| 8 | Perf | 1s monitor keeps polling while app inactive | monitorActiveSessionRows |

## Design decisions

- **Staleness gate:** automatic triggers (scene-active, return-from-chat) skip network if last successful load < 5s ago. Pull-to-refresh and initial load always run. Constant `automaticRefreshStaleness: TimeInterval = 5`.
- **Single-flight:** `load()` keeps `activeLoadTask: Task<Bool, Never>?`; concurrent callers await the same task. Parameters of the in-flight call win (callers are all list-shaped; archived/allProfiles variants pass through unchanged — if params differ from in-flight, await it then run own).
- **Dead-stream threshold:** per-streamID consecutive-failure count; at 3 failures treat as ended → reload once, clear counters on success/active. Stored in ViewModel (`streamStatusFailureCounts: [String: Int]`).
- **Local patch:** `SessionListViewModel.applyLocalSessionUpdate(_ update: SessionLocalUpdate)` where update carries sessionId, title?, lastActive?, isStreaming?, activeStreamId??. Patches matching row, re-sorts by existing comparator, no network. Chat exit path publishes it via `SessionNavigationState` (add `pendingSessionUpdate: SessionLocalUpdate?`), consumed in the existing `.onChange(of: navigationState.destination)` handler.
- **Monitor loop:** `continue` (sleep again) instead of `return` when rows aren't active or data is cached — the `.task(id:)` identity still cancels/restarts it as before, so no leak; loop exits only on cancellation. Add scenePhase check: skip poll body when not `.active`.
- **Scene-active refresh:** in `SessionListView`, `@Environment(\.scenePhase)` + `.onChange(of: scenePhase)`: on `.active`, if `didCompleteInitialLoad`, call `refreshAfterReturningIfNeeded()` (which now respects the staleness gate through load()).

## Tasks

### Task 1: ViewModel — single-flight + staleness metadata
Files: Modify `HermesMobile/Features/SessionList/SessionListViewModel.swift`; Test `HermesMobileTests/SessionListViewModelTests.swift` (extend existing).
1. Failing tests: concurrent `load()` calls perform one network fetch (mock client counts); `lastSuccessfulLoadAt` set on success, untouched on failure; `isAutomaticRefreshStale` false immediately after load, true when forced past 5s (injectable clock or settable date for tests).
2. Implement `activeLoadTask` single-flight in `load()`, `private(set) var lastSuccessfulLoadAt: Date?`, `func shouldRunAutomaticRefresh(now:) -> Bool`.
3. Tests pass; commit `fix(sessions): coalesce concurrent session loads and track staleness`.

### Task 2: ViewModel — dead-stream failure threshold (Bug 3)
Files: same pair.
1. Failing tests: 3 consecutive status errors on a streamID → triggers reload (mock client throwing); success/active resets counter; unauthorized still returns `.failed` immediately; cancellation unchanged.
2. Implement failure counters in `refreshActiveSessionStatesIfNeeded`.
3. Commit `fix(sessions): reconcile rows whose stream status repeatedly fails`.

### Task 3: ViewModel — local session patch (Perf 6)
Files: same pair + `SessionLocalUpdate` struct (new file `HermesMobile/Features/SessionList/SessionLocalUpdate.swift`, register in pbxproj with the idempotent Python helper).
1. Failing tests: patch updates title/lastActive/streaming of matching row; list re-sorted; unknown sessionId is a no-op; nil fields leave values untouched.
2. Implement `applyLocalSessionUpdate`.
3. Commit `feat(sessions): apply local row updates without a network round-trip`.

### Task 4: Navigation state — pending update channel
Files: Modify session navigation state type (locate via `navigationState.destination` usage); Chat view model publishes update on exit/stream-completion; Test at ViewModel level where feasible.
1. Add `pendingSessionUpdate`; chat sets it when leaving/completing (title, lastActive=now, streaming state).
2. Commit `feat(sessions): publish chat exit metadata for the session list`.

### Task 5: View — consume patch + refresh on any return (Bugs 4, 1, 8; Perf 5, 7)
Files: Modify `HermesMobile/Features/SessionList/SessionListView.swift`.
1. Rename/extend `SessionListNewChatReturn.run` → applies for any destination change ending a chat: consume `pendingSessionUpdate` (synchronous patch), then staleness-gated `refreshAfterReturningIfNeeded()`. Keep the `.newChat` placeholder-suppression behavior exactly as is for the newChat case.
2. `refreshAfterReturningIfNeeded` consults `viewModel.shouldRunAutomaticRefresh` before bumping `returnRefreshID`.
3. `monitorActiveSessionRows`: `continue` instead of `return` on inactive/cached; skip body when `scenePhase != .active` (Bug 2 loop-exit + Perf 8).
4. `.onChange(of: scenePhase)`: on `.active` call `refreshAfterReturningIfNeeded()` (Bug 1). Note: monitor task keyed `.task(id:)` restarts naturally.
5. `loadSessions()` + `refreshSessionsAndActiveProfile()`: `async let` sessions/projects/profile concurrently (Perf 5). Preserve `isViewingCachedData` gating for projects (fetch concurrently but discard/skip apply when cached — simplest: keep projects sequential-after-load but run profile concurrent with sessions; decide in-code, document).
6. Unit-testable pieces live in enums like existing `SessionListInitialLoad`; extract `SessionListReturnRefreshPolicy` with tests in `HermesMobileTests`.
7. Commit `fix(sessions): refresh on foreground and any chat return; keep monitor alive past cache fallback`.

### Task 5b: Before/after benchmark (required evidence)
Files: Create `HermesMobileTests/SessionListRefreshBenchmarkTests.swift`.
1. Harness: MockURLProtocol handler with injected per-endpoint artificial latency (e.g. sessions 300ms, projects 200ms, profiles 200ms — realistic RTTs) plus a fetch counter.
2. Metrics: (a) wall time of `refreshSessionsAndActiveProfile` equivalent path; (b) total `/api/sessions` request count for a burst of 3 automatic triggers within 1s; (c) time-to-row-correct for return-from-chat (local patch = 0 network).
3. Run the same harness on the BASE commit (checkout worktree at 1e37530 first, or run against a thin policy shim replicating old serial flow) and on the fix branch. Record numbers in the PR/commit message and final report. Expected: (a) ~700ms → ~300ms, (b) 3 → 1, (c) network-RTT → <16ms.
4. On-sim: timestamped log lines around return-from-chat, before/after builds.

### Task 6: Full local verification
1. `xcodebuild build` scheme HermesMobile (worktree, Local.xcconfig copied in).
2. Full unit test suite → tee log, verify `TEST SUCCEEDED` + passed count (never trust empty grep).
3. Commit any stragglers.

### Task 7: Subagent sim verification (XcodeBuildMCP)
Delegate to GPT-5.6 Sol (per delegate policy) with xcodebuildmcp session defaults pinned to worktree project/scheme/sim UDID/bundle `com.ildunari.crafthermex`. Scenarios:
- Cold launch → list populates.
- Open chat, send message, return → row updated instantly (title/recency), no full-list flash.
- Background app (home), foreground after >5s → list refreshes (verify via a session created server-side while backgrounded, e.g. `curl` the gateway to create a session).
- Airplane-mode style failure sim: unreachable server → cache fallback → server back → next return/foreground recovers live data (no permanent staleness).
- Streaming row: start a run, watch 1s monitor resolve it at completion.
- Edge: rapid chat-enter/exit spam (no duplicate fetch storm — inspect via proxy/log), pull-to-refresh during in-flight load.
Pitfalls from skill: `snapshot_ui` broken → drive with XCUITest inside sim; `waitForExistence` after back-nav; UI lab launch args via `XCUIApplication.launchArguments`.

### Task 8: Adversarial review + closure
One integrated-diff review (Opus lane). P0/P1 fixed by owner, one narrow closure review max.

### Task 9: Land + ship
1. `git cherry fork/master` check, cherry-pick/ff onto `master`, full tests on master.
2. `git push fork master`.
3. TestFlight: STAMP build number, archive `Config/CraftHermex.xcconfig`, export `Config/CraftHermexExportOptionsLocal.plist`, `ASC_BYPASS_KEYCHAIN=1 asc publish testflight --app 6798117779 --ipa <ipa> --group "16657486-91b3-4663-962c-30e1ccfd24ed" --wait`.
4. Update `CURRENT.md` (keep standing-rule sections).

## Risks / notes
- `.task(id:)` monitor restart semantics: changing `return`→`continue` must not create a second loop when taskID changes — SwiftUI cancels the old task on id change; rely on cancellation, verify with a test on the extracted policy if possible.
- Local patch must mirror `replacingTitle` pitfall: any new stored property handling must not drop badges (skill warning).
- Don't touch `SessionListSection.Kind`, positional transcript IDs, or desktop-parity behaviors.
- Another agent (Codex) recently active on this repo — check `hey.md` and worktree cleanliness before starting; work only in the new worktree.
