# Hermex unified tool-chain concepts

Use case: Broad visual exploration of a clearer unified tool-call chain in the existing Hermex iPhone chat screen.

Canvas: Preserve the supplied portrait screenshot and its full-device framing.

## Shared preservation brief

Use the supplied screenshot as the exact base image for a high-fidelity mobile UI edit. Preserve the full portrait canvas, black rounded device corners, iOS status bar, top navigation, conversation title and author, user message bubble and all its exact wording, bottom composer, model and effort controls, Home and gpt chips, typography, margins, dark warm-gray palette, and orange stop button. Do not crop, zoom, restyle, recolor, or invent any content outside the activity area between the user message and the composer. Keep the interface recognizably the same Hermex screen. Render all requested UI text once, spelled exactly, with crisp native iOS typography and no watermark.

## Option 1 — Timeline rail

In the activity area, replace the separate “Thinking…”, “Ran 4 tools”, and four detached tool capsules with one unified expanded execution card. The card begins with a single header row reading “Tool chain” on the left and “4 completed” on the right, with a circular check icon and an upward chevron. Directly beneath, show a slim continuous vertical connector rail on the left with four evenly spaced circular completed nodes. Align four compact rows to that rail in chronological order: “skill_view”, “skill_view”, “read_file  AGENTS.md”, and “execute_code”. Use no individual pill outlines around the rows; instead use one outer rounded rectangle, subtle horizontal separators, 44-point minimum row height, muted gray tool labels, brighter filename text, and one faint warm-orange highlight at the currently selected header edge. The result should read as one calm, chronological timeline rather than five floating bubbles. Leave generous dark negative space below the card.

## Option 2 — Nested disclosure

In the activity area, replace the detached tool capsules with a compact nested disclosure card that clearly communicates parent and children. Keep a small separate “Thinking…” capsule above it, but turn the expanded “Ran 4 tools” row into the top edge of one connected container. The parent header must read “Ran 4 tools” with a completed check at left and an upward chevron at right. Under that same outer border, place an inset child list connected by a thin vertical tree stem. Compress the two duplicate calls into a single child row reading “skill_view  ×2”, then show “read_file” with a smaller secondary label “AGENTS.md”, then “execute_code”. Each child row has a tiny completed node on the stem, no surrounding pill, and only subtle separators. Use a slightly lighter inner surface than the page, 16-point corner radius, tight but breathable spacing, and exact alignment with the existing left margin. This should feel like an Apple-native disclosure group: compact when scanned, detailed when expanded, and unmistakably one unit.

## Option 3 — Semantic execution tree

In the activity area, replace the five separate capsules with a single rounded “execution tree” panel that emphasizes hierarchy and dependency. Its root header reads “Tool chain · complete” and includes a check icon plus an upward chevron. From the root, draw one thin muted connector line downward, then branch it cleanly to three grouped nodes inside the same panel. The first branch is labeled “Inspect context” and contains a secondary monospaced line “skill_view ×2”. The second branch is labeled “Read instructions” with the secondary line “AGENTS.md”. The final branch is labeled “Run update” with the secondary line “execute_code”. Put a small completed check node at each branch junction and connect the branches in top-to-bottom execution order. Avoid separate pill shapes; use a single panel surface, delicate tree lines, restrained indentation, compact semantic grouping, and a single warm-orange accent only on the final completed node. Keep every label readable at phone size and leave the rest of the screenshot exactly unchanged.

## Iteration checks

- Verify that all labels are exact and readable at phone size.
- Confirm that the tool calls read as children of one parent container.
- Confirm that the original screen outside the activity region remains unchanged.
- Compare collapsed-state compactness and expanded-state scanning before implementation.
