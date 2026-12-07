# Final tool-chain polish prompts

All four concepts were edited from their previous approved image rather than regenerated from scratch.

## Shared portrait direction

Use the supplied polished Hermex portrait screenshot as the exact base image for a final refinement pass. Preserve the entire canvas, device framing, status bar, navigation, conversation title and author, prompt bubble and wording, Thinking capsule when present, composer, footer controls, dark warm palette, and every existing tool name and result string. Change only the expanded tool activity component. This is refinement, not redesign. Use a strict eight-point spacing rhythm, 16-point outer corner radius, one subtle one-pixel keyline per hierarchy level, no decorative shadow under a border, native iOS text proportions, 44-point minimum tap rows, 26-point activity glyphs, and restrained orange only for real activity or selection. Remove optical misalignment, redundant status icons, duplicated borders, large empty padding, and unnecessary tonal layers.

## 1. Chronological timeline

Refine the chronological timeline. The header is one 48-point row: the Trace glyph at left, “Tool chain”, then “4 completed” and one up chevron aligned at right. Remove the extra standalone circled check beside the summary. Beneath it, keep one slim left rail with four optically centered nodes. Both skill_view calls remain separate 44-point rows with hairline separators beginning at the text column. The selected read_file row is 52 points tall and contains “read_file”, “AGENTS.md”, and the small right-aligned label “Completed” on one baseline. Its Trace node has a thin orange selection ring without a glow cloud. Directly below, use a borderless inline transcript area with exactly two compact sections: one 32-point metadata row reading “Input   path   AGENTS.md”, then a hairline, then “Result” above the exact two-line monospaced preview. Do not draw a rounded box around the transcript area and do not draw separate boxes around input or result. Keep execute_code as the next 44-point row. Make the entire Tool chain component roughly one third shorter than the reference while preserving readability and clear separation from the composer.

## 2. Nested disclosure

Refine the nested disclosure. Keep the self-sized Thinking capsule above. The expanded Ran 4 tools group uses one full-width 16-point-radius outer surface and nothing behind it. Make “Ran 4 tools” a 48-point header row with a single leading completed icon and one right chevron. Use three 44-point tool rows: “skill_view ×2”, selected “read_file” with “AGENTS.md” as its subdued inline subject, and “execute_code”. Keep one thin vertical rail and the 26-point Trace glyph at the selected row. Remove every interior rounded outline. Show selection through a quiet tonal row background only. Directly under read_file, reveal a flat indented transcript with “Input   path   AGENTS.md” on one line, one hairline divider, “Result”, the exact two-line preview, and small “Completed” text below. The transcript has no border and no container fill distinct from the parent. Tighten the group so its bottom sits well above the composer, with related rows close together and generous space only between Thinking, the tool group, and the composer.

## 3. Semantic tree

Refine the semantic tree. The outer card has one border and no secondary elevation. Use a 48-point header containing one completed icon, “Tool chain · complete”, and one right chevron. The rail is a precise one-pixel line with compact elbows and three 48-point step rows. Each row uses one baseline and the available width: “Inspect context” followed by muted “skill_view ×2”; “Read instructions” followed by muted “AGENTS.md”; “Run update” followed by muted “execute_code”. Keep node centers aligned and shorten every vertical segment. Under Read instructions, attach one flat indented details region with no rounded outline: a compact “Tool details” header with Completed right-aligned, one metadata line “Input   path   AGENTS.md”, a hairline, then “Result” and the exact two-line monospaced preview. The tiny selected Trace glyph remains attached to the rail with a thin orange accent, not a glow. Reduce the total card height substantially so it feels like a transcript component rather than a diagram while keeping every label readable.

## 4. Nested lifecycle state board

Use the supplied polished Nested lifecycle board as the exact base image for a final craft pass. Preserve the title, four state names, lifecycle meanings, summaries, tool labels, Trace glyph, and 16:9 dark Hermex visual system. Use a 24-point outer margin, 20-point gutters, identical quadrant dimensions, and optically aligned baselines. Make the title slightly smaller and reduce the gap beneath it so the four panels occupy more of the canvas. Each state panel has exactly one 16-point-radius border and no shadow. Its 44-point header contains the Trace glyph, Tool chain, the right-aligned summary, and one chevron. Render Parallel · 2 as a quiet borderless tonal band rather than a second card: one compact group label row and two 32-point skill_view rows. Place read_file · AGENTS.md and execute_code directly below as 36-point rows with a shared hairline between them. Called and waiting states are subdued but legible; Running uses two precise orange nodes with very short trails; Finished has neutral checks and no orange; Errored places “Timed out” immediately after the failed skill_view label and keeps “Not run” right-aligned on blocked rows. Use consistent icon stroke weights, one text column, even padding, and no redundant surfaces or oversized blank areas.

## Acceptance checks

- One border per hierarchy level and no border-plus-shadow stacking.
- Minimum 44-point tappable tool rows and 26-point activity glyphs.
- Only code, paths, and literal output use monospaced type.
- Orange indicates current activity or selection; settled states return to neutral.
- Input and result content read naturally from left to right without nested cards.
