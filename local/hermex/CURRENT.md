# CURRENT — session-resumable state

_Last updated: 2026-08-15 by Codex._

## Latest checkpoint (2026-08-15)

Session canvas latency, delegated-agent status, self-hosted crash diagnostics,
and the composer-pill regression fixes are on `master` at `22e1cce`, pushed to
`fork/master`, and shipped as Craft-Hermex internal TestFlight
`1.5 (202608161947)` (build ID
`8860ef9d-2b3b-4201-801e-c989f5a9b902`, VALID and linked to Internal Testers).

The latency root cause was WebUI's bare `/api/models` rebuild holding the
model-cache lock while `/api/session` waited for model resolution. WebUI now
uses nonblocking cache-preferred reads under contention; Hermex automatic
composer hydration requests `freshness=session_visit`, while explicit model
picker/settings refreshes remain authoritative. Live contention checks kept
session-visit model reads to 2.6–25.2 ms and a 560-message session load to
111–370 ms while competing cold model rebuilds took 4.1–7.6 s. Signed simulator
row-tap measurements were 1.959, 1.998, and 1.673 s; one 5.586 s outlier
coincided with the known `SBMainWorkspace RequestDenied` launch disturbance.

The attached delegated-agent plan is implemented end-to-end across Hermes
Agent, WebUI, and Hermex. The mobile surface uses a bounded snapshot plus the
existing journaled session SSE, preserves stable ordering and terminal states,
and exposes only compact safe metadata. Fable's final verdict was PASS after
fixing the WebUI nested-payload normalization that had dropped provider,
effort, and sequence. Final Hermex suite: 1,762 passed, 0 failed, 2 skipped.

No local `.ips`, Gmail crash attachment/message, or App Store Connect
TestFlight crash submission was available for the two reported crashes, so no
signature was attributable. New MetricKit coverage now queues Apple crash,
hang, CPU, disk-write, and launch diagnostics on-device and uploads them only
to the configured authenticated WebUI. It does not send Gmail, Sentry, or
Crashlytics messages. Sharing can be disabled in Settings; opt-out is
generation-gated, purges queued files fail-closed, and re-enable never replays
the disabled interval. WebUI storage is profile-scoped, private, bounded to
100 reports/50 MB, and retained for 30 days. The client/server security,
privacy, consent, retention, and crash tests received independent PASS reviews
with no P0/P1 blockers.

Composer pills again retain one view identity while expanding, so the card
morphs outward from the tapped pill instead of entering from the bottom.
Duplicate semantic icons were removed, the original compact 44-point resting
height restored, and collapsed shadows are now per-pill, softer, and
unclipped. Four focused UI regressions plus the compact-dimension rerun passed;
the final independent UI and test reviews were PASS with no P0/P1 blockers.

Latency-only fixes were also pushed to upstream PR heads #263
(`99bf3aa`) and #272 (`4f124f4`); each focused configuration suite passed.
Hermes Agent `ildunari/local/studio-slim` remains at `6313d168fe`. WebUI
`ildunari/master` is at `c51471f1`. A detached safe restart is queued and will
activate that revision only after the live Claude run drains; never force it
while `/health` reports `active_runs=1`.

## Standing rule (Kosta, 2026-08-11) — keep this section when overwriting

**Every verified checkpoint on this fork's `master` gets BOTH:**

1. `git push fork master` (`fork` = `ildunari/hermex`, Kosta's personal fork)
2. A Craft-Hermex **internal TestFlight upload**

Do not wait for a separate prompt for either. "Push" implies both here.
Never push upstream `origin` (`uzairansaruzi/hermex`) without an explicit ask.

## Standing rule (Kosta, 2026-08-14) — keep this section when overwriting

**Fix bugs you find. Don't ask.** A defect discovered while building or
verifying — wrong label, broken lookup, a hex ID shown as a title, a test you
made flake — gets fixed in the same pass. Report what you found and what you
shipped. Ask only when the fix is out of scope, destructive, or another owner
is already on that file.

This belongs in `AGENTS.md` hard-rule 6 as well. The 2026-08-14 write was
blocked by the protected-instruction approval timeout; re-apply it there on
the next approved edit.

TestFlight recipe (verified 2026-08-11, builds `202608110620` + `202608110835`):

```zsh
STAMP=$(date +%Y%m%d%H%M)
xcodebuild -project HermesMobile.xcodeproj -scheme HermesMobile -configuration Release \
  -destination 'generic/platform=iOS' -archivePath build/CraftHermex-$STAMP.xcarchive \
  -xcconfig Config/CraftHermex.xcconfig CURRENT_PROJECT_VERSION=$STAMP \
  archive -allowProvisioningUpdates -quiet
xcodebuild -exportArchive -archivePath build/CraftHermex-$STAMP.xcarchive \
  -exportOptionsPlist Config/CraftHermexExportOptionsLocal.plist \
  -exportPath build/CraftHermexExport-$STAMP -allowProvisioningUpdates
ASC_BYPASS_KEYCHAIN=1 asc publish testflight --app 6798117779 \
  --ipa build/CraftHermexExport-$STAMP/HermesMobile.ipa \
  --group "16657486-91b3-4663-962c-30e1ccfd24ed" --wait
```

Notes: use `CraftHermexExportOptionsLocal.plist` (local export) — the
upload-destination plist fails headless with "Failed to Use Accounts".
Marketing version stays `1.5`; the build number is the timestamp. App is
`Craft-Hermex` / `6798117779` / `com.ildunari.crafthermex`, team `SV9Z2RG2A6`.

## Live-server simulator QA — keep this section when overwriting

DEBUG launch arguments connect the sim to the real Hermes server on the Studio,
so QA runs against real sessions instead of fixtures (added `8589f37`):

```zsh
HERMEX_PW=$(ps eww $(pgrep -f 'hermes-webui/server.py') | tr ' ' '\n' \
  | sed -n 's/^HERMES_WEBUI_PASSWORD=//p' | head -1)
xcrun simctl launch <SIM_UDID> com.ildunari.crafthermex \
  --auto-connect-server http://100.69.228.58:8787 \
  --auto-connect-password "$HERMEX_PW"
xcrun simctl spawn <SIM_UDID> log show --last 1m \
  --predicate 'eventMessage CONTAINS "AUTOCONNECT"'
```

**ATS gotcha:** iOS blocks plain `http://` to the MagicDNS hostname
(`macstudio.tailf7342a.ts.net:3101`) but allows a Tailscale IP in
100.64.0.0/10. Use `http://100.69.228.58:8787` — the WebUI answers directly
there. `http://100.69.228.58:3101` 404s (that serve binding is hostname-only).

**Never pass the password as argv to a call that can raise** — a
`subprocess.TimeoutExpired` traceback printed it once. Use env/stdin instead.

### Driving the UI — known issue

`cliclick` taps can silently stop reaching the Simulator mid-session, most
likely after a drag sequence (`dd:`/`dm:`/`du:`). Diagnosed 2026-08-12: the
app is fine (`sample` shows an idle main thread), the device still accepts
programmatic input (XcodeBuildMCP `button` home worked), and mouse *moves*
still work — only synthetic **clicks** stop being delivered, even to a plain
home-screen icon. Not fixed by releasing buttons/modifiers, relaunching
Simulator.app, `AXRaise`, or re-activating; screen is unlocked. Treat it as a
WindowServer-level input-delivery failure; recovery needs a macOS log out/in.

XcodeBuildMCP `snapshot_ui`/`tap` fail on these sims ("No translation object
returned"), so only `button`/`screenshot` are reliable there.

**Fixed by the `HermesMobileUITests` target** (`c7f330f`) — XCUITest runs
inside the simulator and needs no host mouse events, so it is immune to this.
Use it for all gesture verification:

```zsh
xcodebuild test -project HermesMobile.xcodeproj -scheme HermesMobile \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -only-testing:HermesMobileUITests
```

Elements are addressed via `ActivityAccessibilityID` (app target) because the
VoiceOver labels are dynamic. Add an identifier there when a new surface needs
UI-test coverage.

## State

- Branch: `master` at `3d7ae27` (session-canvas latency fix, delegated-agent
  status surface, and observable live benchmark), pushed to `fork/master`.
  Upstream `origin` was not pushed directly;
  the scroll fix went upstream as PR uzairansaruzi/hermex#276 from branch
  `fix/upstream-turn-end-scroll` (cut clean from `origin/master`, worktree
  `.worktrees/hermex/upstream-scroll-fix` — keep until the PR resolves).
- `1e37530` unifies chat appearance into one Warm/Standard palette: deletes
  `ChatBackgroundStyle`, dark Standard becomes pure black `#000000`, startup
  migration moves stored `black` users to Standard and clears the legacy key.
  Rebased onto `cb70b8e` cleanly (0 conflicts; master had added no new
  `backgroundStyle` call sites). Verified: full `HermesMobileTests` 1,703
  passed / 0 failed, TEST SUCCEEDED.
- 2026-08-14 branch audit: `feat/session-attention-sort`,
  `feat/session-inbox-mode`, `fix/photos-video-save-3300`,
  `perf/markdown-layout-cache` (incl. the `$$ $$` empty-delimiter fix
  30291f2), and all canvas-polish/model-picker content are confirmed
  content-landed on master (patch-id / symbol-grep, not SHA). Deleted local
  branches `feat/session-attention-sort` + `feat/session-inbox-mode` and
  removed worktrees `/private/tmp/hermex-sort`,
  `/private/tmp/hermex-provider-ship`,
  `.worktrees/hermex/session-inbox-mode`. Remaining local branches
  `feat/model-provider-picker` + `feat/session-canvas-polish` exist only to
  back open upstream PRs #272/#263 (their residual diff vs master is
  upstream-identity noise + accessibility-ID/test-routing differences master
  intentionally superseded). Open upstream PRs: #261, #263, #270, #272, #276.
- Latest TestFlight: Craft-Hermex `1.5 (202608161947)` VALID and linked to
  Internal Testers. Build ID `8860ef9d-2b3b-4201-801e-c989f5a9b902`.
- `cb70b8e` fixes the turn-end scroll reset: `applyReloadedMessages` now trims
  a widened reload window (shrunken or missing `_messages_offset`) back to the
  on-screen window when they overlap, keeping positional renderIDs stable so
  SwiftUI never remounts the list mid-read. Non-overlapping reloads still
  fully replace. New tests:
  `testCompletedStreamSessionKeepsCurrentOffsetWhenDoneReturnsWidenedWindow`,
  `…WhenDoneOmitsOffset`, `testReloadWithoutOverlapStillReplacesTranscript`.
- Verification of `cb70b8e`: focused tests + full non-UI suite on the fix
  branch — 1,702 passed, 0 failed, TEST SUCCEEDED. Upstream branch `a742653`:
  `ChatViewModelSendTests` 145 passed, TEST SUCCEEDED.
- `899a2f2` makes the header inbox control a real view-mode toggle, matching
  desktop `$sidebarCardRows`. It is always tappable (the previous bell was
  disabled when nothing was pending) and switches rows to three-line cards
  (project/workspace · age / title / model · size) instead of filtering the
  list. All profiles is the desktop `$showAllProfiles` switch, wired to the
  already-shipped `?all_profiles=1` query.

### Known gaps

- **Unread** exists in the filter engine but is hidden in the menu: the API has
  no unread field, and the desktop derives it from live socket state. Showing it
  would let a tap silently empty the list. Implementing it needs a local
  last-seen store per session.
- Archived is an inclusion toggle that refetches with `include_archived`, since
  the default list request omits archived rows entirely.
- `AGENTS.md` hard-rule 6 ("Fix bugs you find. Don't ask.") is still missing;
  re-apply on the next approved instruction-file edit.

## Spec Read

- None required; the session-list work is UI-local plus one already-shipped
  server field.
