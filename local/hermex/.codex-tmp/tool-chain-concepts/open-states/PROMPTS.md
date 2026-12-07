# Hermex opened tool states and Trace motion concept

Use case: Compare how one selected tool reveals its input and result without losing the surrounding tool-chain context.

Canvas: Preserve each supplied Hermex portrait concept as the high-fidelity base image. The motion board uses a separate 16:9 landscape canvas.

## Shared opened-state preservation brief

Use the supplied Hermex iPhone screenshot as the exact base image for a high-fidelity UI-state edit. Preserve the full portrait canvas, device framing, iOS status bar, navigation, conversation title, author, user message bubble and exact wording, dark warm-gray materials, typography, margins, bottom composer and controls. Preserve the existing unified tool-chain concept and its labels unless the prompt explicitly changes the selected row. Do not crop, zoom, recolor, restyle, or invent content outside the tool-chain activity area. Render every requested label once and verbatim with crisp native iOS typography. This is the opened state after the user taps the “read_file  AGENTS.md” tool.

## Option 1 — Timeline opened state

Inside the existing full-width timeline card, highlight the “read_file  AGENTS.md” row with a very subtle lighter surface and a thin warm-orange accent on its left timeline node. Expand that row inline, directly beneath its label and above “execute_code”, while keeping everything inside the same outer card. The expanded detail region must have two compact sections. The first section is labeled “Input” and shows the key “path” followed by the monospaced value “AGENTS.md”. The second section is labeled “Result” and shows exactly this two-line preview: “# AGENTS.md — working agreement for Hermex” and “Hermex is a native SwiftUI iPhone app.” Put “Completed” in muted text at the upper-right of the expanded detail. Use soft separators, a slightly inset background, readable wrapping, and no new floating pills. Replace the generic circular icon in the selected row with a small original tool-call glyph made from three connected nodes; the middle node has a restrained orange halo to imply the moment of selection. The other timeline nodes remain completed gray checks. The expanded card may grow downward into the existing negative space, but the composer remains fixed and unchanged.

## Option 2 — Nested disclosure opened state

Inside the existing compact nested disclosure card, keep “Thinking…” and the “Ran 4 tools” parent exactly where they are. Highlight the “read_file” child row and expand an indented detail drawer immediately beneath its “AGENTS.md” secondary label, still inside the same parent container. The drawer is visually attached to the child’s vertical tree stem, not a separate modal or floating card. It contains “Input” with the monospaced line “path  AGENTS.md”, then “Result” with exactly two readable lines: “# AGENTS.md — working agreement for Hermex” and “Hermex is a native SwiftUI iPhone app.” Show “Completed” as small muted status text. Keep “skill_view ×2” above and “execute_code” below so chain context is never lost. Use one outer border, a slightly lighter inset surface, compact spacing, and restrained separators. At the selected child node, use an original connected-three-node tool glyph in place of the generic check; show a faint orange traveling-dot afterimage on the short connector immediately above it to suggest motion without a large glow. Preserve the rest of the screen exactly.

## Option 3 — Semantic tree opened state

Inside the existing semantic execution tree, keep the root “Tool chain · complete” and all three branches visible. Select the “Read instructions” branch and expand a compact result panel directly below its “AGENTS.md” secondary line, aligned with and connected to that branch node. The result panel must remain inside the single outer tree container. It contains the small heading “Tool details”, then “Input” with the monospaced line “path  AGENTS.md”, then “Result” with exactly this two-line preview: “# AGENTS.md — working agreement for Hermex” and “Hermex is a native SwiftUI iPhone app.” Show “Completed” in muted text in the panel header. Dim the unselected “Inspect context” and “Run update” branches only slightly; keep them legible. Replace the selected branch’s check node with an original glyph of three connected nodes, using a thin orange outline on the final node and a tiny fading orange trail along the incoming connector. Do not create a second floating card or obscure the branch hierarchy. Preserve all other screenshot content exactly.

## Trace icon and motion board

Create a polished 16:9 landscape interaction-design motion board for an original Hermex tool-call icon named “Trace”. This is a practical handoff board for a native iOS engineer, not a marketing poster. Use a near-black warm-gray background, white and muted-gray strokes, and one restrained warm-orange accent matching the supplied Hermex UI. Across the center, show five large sequential keyframes of the same simple 24-point glyph. The glyph is made from three circular nodes connected by a single thin path and must remain recognizable at small size. Frame 1, idle: three gray nodes connected, completely still. Frame 2, invoked: the first node brightens and the first connector begins drawing. Frame 3, running: one small orange dot travels along the connector toward the active node, with only a short fading trail. Frame 4, result received: the final node gains an orange outline and a white checkmark draws inside it. Frame 5, settled: all motion stops, the trail disappears, and the compact glyph becomes a neutral completed gray icon. Beneath the frames, show a compact dark Hermex tool-chain row using the settled glyph beside “read_file” and “AGENTS.md”, plus small dark-mode and light-mode 24-point samples. Exact visible text only: “Trace”, “Idle”, “Invoked”, “Running”, “Result”, “Settled”, “read_file”, and “AGENTS.md”. Do not add paragraphs, fake specifications, logos, gradients, particle bursts, bouncing, orbiting, spinning, neon effects, or decorative clutter. Make the icon geometry crisp, symmetrical, aligned to a pixel grid, and suitable for implementation as SwiftUI vector paths. The motion personality is calm and confident: no overshoot.

## Proposed implementation timing

- Tap feedback: 120 milliseconds.
- Detail-card expansion: 280 milliseconds using the standard Apple ease curve.
- Connector draw: 180 milliseconds.
- Traveling orange dot: 600 milliseconds per pass, active only while the tool is running.
- Completion outline and check draw: 180 milliseconds.
- Settle to neutral gray: 220 milliseconds.
- Reduce Motion: replace connector travel with a crossfade and color change.

## Iteration checks

- The selected tool, input, and result must remain readable without hiding sibling calls.
- No detail drawer may appear as an unrelated floating card.
- The Trace icon must remain recognizable at 20 to 24 points.
- The running animation must stop immediately when the tool settles.
