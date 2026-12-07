# Hermex Palette Unification & Warm-Tone Fix — Implementation Plan

> **For Hermes:** Use subagent-driven-development skill to implement this plan task-by-task.

**Goal:** Make the warm palette perceptible in light mode, make palette changes re-render live, and extend the chat-session polish (palette, markdown, typography) to the five feature areas still rendering stock iOS chrome.

**Architecture:** `ChatPalette` already centralizes every semantic color and `MarkdownRenderer` is already shared across features. This is not a redesign — it is (a) retuning three light-mode hex values, (b) fixing one `UserDefaults`-vs-`@AppStorage` reactivity defect, and (c) mechanical adoption of the existing `appSurfaceBackground(_:)` modifier in un-converted views.

**Tech Stack:** SwiftUI, iOS, `@AppStorage`/`UserDefaults`, Xcode + `xcodebuild` simulator builds.

---

## Current Context / Assumptions

Verified by static source audit on 2026-08-13 (read-only; not yet confirmed against a rendered build):

- Theme source of truth: `HermesMobile/Config/ChatPalette.swift` (354 lines).
- `ChatPaletteTemperature` (`Config/ChatPalette.swift:6-35`) defaults to `.warm`, storage key `appearance.chatPaletteTemperature`.
- Light-mode warm canvas is `#FAF9F7` (`Config/ChatPalette.swift:266`) — ~2% off pure white.
- Dark-mode warm canvas is `#232220` vs neutral `#1C1C1E` — clearly perceptible, needs no change.
- `ChatPalette.appChrome(colorScheme:)` (`Config/ChatPalette.swift:290-300`) reads `UserDefaults.standard` **directly**, not via `@AppStorage`.
- Palette adoption: 21 of 147 view files under `Features/`.
- Zero adoption: `Features/Insights` (0/4), `Features/Kanban` (0/6), `Features/Memory` (0/2), `Features/Onboarding` (0/9), `Features/Share` (0/1).
- `MarkdownRenderer` (`Features/Chat/MarkdownRenderer.swift`, 1597 lines) is already consumed by Kanban, Memory, Skills, FilePreview, and Settings labs.
- 24 uses of `.thinMaterial` / `.ultraThinMaterial` in `Features/Chat/` — adaptive materials that legitimately shift tone as content scrolls.

**Assumption to confirm before Task 1:** the reported "white background" is a combination of (a) the too-subtle `#FAF9F7` value and (b) iPhone True Tone / Night Shift ambient white-balance shift, not a rendering regression. Task 0 exists to falsify this.

---

## Proposed Approach

Three phases, sequenced so the cheapest, highest-signal fix lands first.

1. **Phase A — Perceptibility & reactivity.** Retune the light warm ramp so it survives True Tone drift, and make `appChrome` observable so the toggle visibly takes effect immediately.
2. **Phase B — Palette adoption.** Convert Kanban, Memory, Insights to `appSurfaceBackground`. These are full screens Kosta navigates to, so they produce the strongest "unified app" gain per edit.
3. **Phase C — Onboarding & hardcoded color cleanup.** Convert Onboarding/Share and remove the hardcoded amber that ignores the header-color preference.

---

## Step-by-Step Plan

### Task 0: Confirm the diagnosis on-device before changing any color

**Objective:** Prove the white background is a value/True-Tone issue, not a regression, so we do not "fix" working code.

**Files:** none (read-only verification).

**Step 1:** On the iPhone, open Settings → Display & Brightness and disable **True Tone** and **Night Shift**.

**Step 2:** Reopen Hermex, go to a chat, and confirm Settings → Appearance → Chat Palette is set to **Warm**.

**Step 3:** Observe the canvas for ~30 seconds without changing ambient lighting.

Expected if diagnosis is correct: background is stable, very slightly ivory, and does not drift.
Expected if there is a real bug: background is pure white, or still drifts with True Tone off.

**Step 4:** Record the outcome in this plan file under "Findings" before proceeding.

**Gate:** If the background is stable-but-subtle, continue to Task 1. If it is pure white or still drifting, stop and open a separate diagnosis task — do not proceed with the retune.

---

### Task 1: Retune the light-mode warm ramp

**Objective:** Raise the light warm canvas above the True Tone noise floor so the Warm setting is actually visible.

**Files:**
- Modify: `HermesMobile/Config/ChatPalette.swift:266-270`

**Step 1: Change the light warm values**

Current (lines 266-270):

```swift
chatBackground = Self.color(isWarm ? "#FAF9F7" : "#FFFFFF")
surface       = Self.color(isWarm ? "#F1EFEA" : "#F2F2F7")
surfaceInset  = Self.color(isWarm ? "#E9E6E0" : "#E5E5EA")
codeSlab      = Self.color(isWarm ? "#F4F2ED" : "#F2F2F7")
userBubble    = Self.color(isWarm ? "#EDEAE4" : "#E9E9EE")
```

Proposed:

```swift
chatBackground = Self.color(isWarm ? "#F7F4EE" : "#FFFFFF")
surface       = Self.color(isWarm ? "#EFEBE2" : "#F2F2F7")
surfaceInset  = Self.color(isWarm ? "#E6E1D6" : "#E5E5EA")
codeSlab      = Self.color(isWarm ? "#F2EEE5" : "#F2F2F7")
userBubble    = Self.color(isWarm ? "#EAE5DA" : "#E9E9EE")
```

Rationale: canvas moves from ~2% off-white to ~5% with a stronger yellow bias, and the surface ramp keeps its existing step spacing so depth relationships are preserved. Critically, `chatBackground` must remain *lighter* than `surface` — the current values already satisfy this and the new ones must too.

**Step 2: Verify contrast is not broken**

`textPrimary` in light warm is `#1B1A18`. Against `#F7F4EE` the contrast ratio must stay above 15:1 (it will — both are near the extremes). Confirm with any contrast checker; do not skip, because `textSecondary` is `textPrimary.opacity(0.55)` and rides on the canvas.

**Step 3: Build to simulator**

```bash
cd /Users/Kosta/LocalDev/hermex
xcodebuild -scheme HermesMobile -destination 'platform=iOS Simulator,name=iPhone 16 Pro' build
```

Expected: BUILD SUCCEEDED.

**Step 4: Visual verification**

Run in the simulator (True Tone does not exist there, so the value is seen raw). Toggle Chat Palette between Warm and Standard in Settings → Appearance. Expected: an obvious ivory-vs-white difference.

**Step 5: Commit**

```bash
git add HermesMobile/Config/ChatPalette.swift
git commit -m "fix(theme): raise light-mode warm canvas above ambient noise floor"
```

---

### Task 2: Make `appChrome` re-render on palette change

**Objective:** Fix the reactivity defect so flipping Warm/Standard updates chrome immediately instead of on the next incidental view rebuild.

**Files:**
- Modify: `HermesMobile/Config/ChatPalette.swift:290-300`
- Modify: `HermesMobile/Features/Chat/ChatView.swift:584`
- Modify: `HermesMobile/Features/SessionList/SessionListView.swift:485`

**Step 1: Understand the defect**

`appChrome(colorScheme:)` calls `UserDefaults.standard.string(forKey:)`. SwiftUI has no dependency edge on a raw `UserDefaults` read, so the view is never invalidated when the value changes. `@AppStorage` creates that edge; a bare read does not.

**Step 2: Add an overload that accepts the stored raw values**

Add to the `extension ChatPalette` block:

```swift
/// Reactive variant: callers pass `@AppStorage`-backed raw values so SwiftUI
/// registers a dependency and re-renders when the preference changes.
static func appChrome(
    colorScheme: ColorScheme,
    backgroundRawValue: String?,
    temperatureRawValue: String?
) -> ChatPalette {
    ChatPalette(
        colorScheme: colorScheme,
        backgroundStyle: ChatBackgroundStyle.storedValue(backgroundRawValue),
        temperature: ChatPaletteTemperature.storedValue(temperatureRawValue)
    )
}
```

Keep the existing no-argument version for non-view call sites, but mark it:

```swift
/// Non-reactive. Only for call sites outside a SwiftUI `body`.
```

**Step 3: Update `ChatView`**

Confirm `ChatView` already declares `@AppStorage(ChatPaletteTemperature.storageKey)` — the audit shows it reads the key. Ensure both raw values are declared, then change line 584 to pass them into the new overload.

**Step 4: Update `SessionListView`**

Add the two `@AppStorage` properties and change line 485 the same way.

**Step 5: Verify**

Build, then in the simulator open a chat, background the Settings sheet, flip the palette, and confirm the canvas changes **without** navigating away and back.

**Step 6: Commit**

```bash
git add HermesMobile/Config/ChatPalette.swift HermesMobile/Features/Chat/ChatView.swift HermesMobile/Features/SessionList/SessionListView.swift
git commit -m "fix(theme): make appChrome palette reads reactive via AppStorage"
```

---

### Task 3: Adopt the palette in Kanban

**Objective:** Kanban (0/6 files) stops rendering stock `systemGroupedBackground`.

**Files:**
- Modify: all six files under `HermesMobile/Features/Kanban/`

**Step 1: Find the system backgrounds**

```bash
cd /Users/Kosta/LocalDev/hermex/HermesMobile
grep -rn "systemBackground\|systemGroupedBackground\|Color(.systemGray\|\.background(Color" Features/Kanban/
```

**Step 2: Replace each with the semantic equivalent**

- Full-screen container → `.appSurfaceBackground(.canvas)`
- Card / raised element → `.appSurfaceBackground(.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))`
- Recessed field / well → `.appSurfaceBackground(.inset, in: ...)`

**Step 3: Handle `List`/`Form` screens**

Any `List` or `Form` needs `.scrollContentBackground(.hidden)` *before* the background modifier, otherwise the system background paints over it. This is the single most common failure mode in this conversion — `SessionListView.swift:481` is the reference implementation.

**Step 4: Build and verify**

Build to simulator, navigate to Kanban in warm light mode, confirm the canvas matches chat.

**Step 5: Commit**

```bash
git add HermesMobile/Features/Kanban
git commit -m "feat(kanban): adopt shared chat palette surfaces"
```

---

### Task 4: Adopt the palette in Memory

**Objective:** Same conversion for `Features/Memory` (0/2 files).

**Files:**
- Modify: `HermesMobile/Features/Memory/MemoryView.swift` and its sibling

Follow the identical Step 1-5 sequence from Task 3. Memory already calls `MarkdownRenderer` at lines 91 and 190, so the text rendering is correct once the canvas behind it is.

**Commit:** `feat(memory): adopt shared chat palette surfaces`

---

### Task 5: Adopt the palette in Insights

**Objective:** Same conversion for `Features/Insights` (0/4 files).

Follow Task 3's sequence. Watch for chart/graph fills that may have their own hardcoded colors — those need a judgment call, and any chart color that is *data-encoding* rather than *chrome* should be left alone.

**Commit:** `feat(insights): adopt shared chat palette surfaces`

---

### Task 6: Convert Onboarding and remove the hardcoded amber

**Objective:** Onboarding (0/9) stops looking like a different app, and stops overriding the user's header-color choice.

**Files:**
- Modify: `HermesMobile/Features/Onboarding/OnboardingComponents.swift:33,180`
- Modify: `HermesMobile/Features/Onboarding/OnboardingTailscalePage.swift:58`
- Modify: remaining files under `HermesMobile/Features/Onboarding/`

**Step 1: Replace the hardcoded amber**

`Color(red: 1.0, green: 0.74, blue: 0.10)` ignores the header-logo-color preference entirely. Replace with the resolved accent the rest of the app uses.

**Step 2:** Apply the Task 3 surface conversion to the remaining onboarding files.

**Step 3:** Verify by resetting onboarding state in the simulator and walking the full flow in warm light mode.

**Commit:** `feat(onboarding): adopt shared palette and honor header accent`

---

### Task 7: Sweep remaining system-background stragglers

**Objective:** Close out the known one-off offenders outside the five feature dirs.

**Files:**
- `HermesMobile/Features/Settings/StreamingLabView.swift:41`
- `HermesMobile/Features/Chat/ChatMessageActions.swift:116`
- `HermesMobile/Features/Chat/ApprovalRequestOverlay.swift:67,82`
- `HermesMobile/Features/Share/` (1 file)

Note: `AdaptiveGlassDebugFixture.swift:71` is a debug fixture — intentionally leave it on system colors so it can be compared against the palette.

**Commit:** `chore(theme): convert remaining system-background stragglers`

---

## Files Likely to Change

| Path | Change |
|---|---|
| `HermesMobile/Config/ChatPalette.swift` | Light warm ramp retune (266-270); reactive `appChrome` overload (290-300) |
| `HermesMobile/Features/Chat/ChatView.swift` | Line 584 reactive palette read |
| `HermesMobile/Features/SessionList/SessionListView.swift` | Line 485 reactive palette read |
| `HermesMobile/Features/Kanban/*` | 6 files, surface adoption |
| `HermesMobile/Features/Memory/*` | 2 files, surface adoption |
| `HermesMobile/Features/Insights/*` | 4 files, surface adoption |
| `HermesMobile/Features/Onboarding/*` | 9 files, surface adoption + accent fix |
| `HermesMobile/Features/Share/*` | 1 file, surface adoption |
| `HermesMobile/Features/Settings/StreamingLabView.swift` | Single background |
| `HermesMobile/Features/Chat/ApprovalRequestOverlay.swift` | Two backgrounds |

---

## Tests / Validation

There is no color-regression test harness in this repo, so validation is build + visual.

**Per task:**

```bash
cd /Users/Kosta/LocalDev/hermex
xcodebuild -scheme HermesMobile -destination 'platform=iOS Simulator,name=iPhone 16 Pro' build
```

**Final acceptance matrix** — capture simulator screenshots of Chat, Session List, Kanban, Memory, Insights, and Onboarding across all four combinations: {warm, standard} x {light, dark}. Every screen's canvas must match chat's canvas within each combination. Any screen that does not is an incomplete conversion.

**Adoption count check:**

```bash
cd /Users/Kosta/LocalDev/hermex/HermesMobile
for d in Insights Kanban Memory Onboarding Share Skills Tasks Shared; do
  n=$(find Features/$d -name "*.swift" | wc -l | tr -d ' ')
  a=$(grep -rl "appSurfaceBackground\|ChatPalette" Features/$d 2>/dev/null | wc -l | tr -d ' ')
  echo "$d: $a/$n"
done
```

Expected after Task 7: Insights 4/4, Kanban 6/6, Memory 2/2, Onboarding 9/9, Share 1/1.

---

## Risks, Tradeoffs, Open Questions

**Risk — the retune is a taste call made without a device.** Simulator rendering does not include True Tone, so `#F7F4EE` may look right in the simulator and still read subtle on the phone under bright daylight. Mitigation: after Task 1, view on-device before continuing, and treat the hex as tunable rather than final.

**Risk — `scrollContentBackground(.hidden)` is easy to forget.** Every `List`/`Form` conversion that omits it silently keeps the system background, producing a "the fix didn't work" result that looks like a palette bug. This is the most likely source of wasted debugging in Tasks 3-6.

**Tradeoff — materials will still shift tone.** The 24 `.thinMaterial` uses in chat are adaptive by design and will continue to shift as content scrolls behind them. This plan does not change that. If the turn-start/turn-end shimmer is unwanted, that is a separate decision about replacing materials with solid palette fills, and it would cost the depth effect.

**Open question — Insights chart colors.** Unclear whether Insights uses semantic or data-encoding colors. Data-encoding colors should not be palette-ized. Needs a look during Task 5 before deciding.

**Open question — does Task 2's reactivity fix actually matter after Task 1?** It is possible the toggle always worked and only *looked* broken because the values were imperceptible. The fix is still correct on its own merits, but its user-visible impact may be smaller than expected.

---

## Findings

_(Fill in after Task 0.)_

- True Tone disabled test result:
- On-device appearance after Task 1 retune:
