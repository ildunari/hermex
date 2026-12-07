# Four additional Hermex tool lifecycle directions

Use case: Explore four substantially different ways to represent parallel tool calls and their lifecycle states.

Canvas: 16:9 landscape comparison collages.

## Shared brief

Image 1 is the visual-system reference only: preserve its Hermex dark warm-gray palette, native iOS typography, restrained orange accent, subtle borders, and quiet rounded materials. Do not copy its detached tool pills. Image 2 is the icon reference only: reuse the simple three-connected-node “Trace” glyph and its neutral, running-orange, finished-check, and error-red states.

Create a polished 16:9 landscape product-design collage with four equal close-up mobile activity panels titled exactly “Called”, “Running”, “Finished”, and “Errored”. Each panel shows the identical execution graph: a group labeled “Parallel · 2” contains two simultaneous calls both labeled “skill_view”; only after both finish, “read_file · AGENTS.md” can run; then “execute_code” can run. Show exact aggregate summaries “4 called”, “2 running · 2 waiting”, “4 finished”, and “1 error”.

Called uses hollow neutral nodes with no glow. Running makes both skill_view calls orange at the same time with only short fading motion cues; downstream work stays neutral and waiting. Finished uses neutral off-white checks with no orange remaining. Errored shows one skill_view finished, the other with a muted-red x and “Timed out”; downstream calls are dimmed and labeled “Not run”. The four panels must keep identical geometry and content so only lifecycle styling changes.

Do not show a full phone, status bar, conversation header, composer, paragraphs, legends, green success, neon, gradients, particle bursts, or decorative filler. All labels must be exact and readable.

## Swimlane lifecycle

Design each panel as one rounded card with a compact Tool chain header and two narrow vertical lanes beneath it. The lane headings are two equal “skill_view” columns grouped by a shared bracket labeled “Parallel · 2”. Each lane has its own small status node and vertical progress stroke. At the bottom of the two lanes, both strokes feed into one thin shared join bar; below the join bar, “read_file · AGENTS.md” and “execute_code” span the full card width as sequential rows. In Running, both lane strokes animate visually at the same time through orange leading dots, while the join bar remains hollow and gray. In Errored, the successful lane reaches the join bar with a check, the failed lane stops in red before the join, the join bar becomes red-outlined, and downstream rows say “Not run”. Keep the column structure compact enough for a phone-width card and avoid a conventional tree diagram.

## Stage cards lifecycle

Design each panel as one parent card containing three vertically stacked execution stages with no connector tree. Stage one is a wide group block titled “Parallel · 2” and contains two equal side-by-side compact tiles, both labeled “skill_view”. Stage two is one full-width slim block labeled “read_file · AGENTS.md”. Stage three is one full-width slim block labeled “execute_code”. A narrow state strip along the left edge of each stage communicates waiting, running, finished, error, or blocked. In Running, both side-by-side skill_view tiles have orange left strips and a subtle inward-moving highlight, while later stages stay hollow and gray. In Finished, each stage strip ends with a check and all surfaces settle neutral. In Errored, one tile is checked, the other has a red strip, red x, and “Timed out”; later stages become low-contrast blocks labeled “Not run”. Make this the most compact and touch-friendly option, using spacing and surfaces rather than rails or branches.

## Execution ribbon lifecycle

Design each panel around one elegant horizontal-to-vertical execution ribbon inside a rounded card. The Trace glyph at the upper left emits one thin path that smoothly divides into two parallel strands. Place one “skill_view” label beside each strand. The strands run side by side for a short distance, then visibly weave back into one clean merge node before the path continues through “read_file · AGENTS.md” and “execute_code”. Use smooth purposeful curves resembling a restrained transit map, not a circuit board. In Running, a small orange leading dot travels on each parallel strand simultaneously and the orange trails end before the merge. In Finished, the ribbon is quiet gray with compact check nodes. In Errored, one strand reaches the merge with a check, the other breaks cleanly at a muted-red x labeled “Timed out”; the merge node is red-outlined and the downstream ribbon is dashed and labeled “Not run”. Keep line weight crisp and maintain generous negative space.

## Trace ledger lifecycle

Design each panel as a low-chrome developer-friendly execution ledger inside one rounded card. Use a compact Tool chain header, monospaced tool names, and a single graphical indentation guide at the left. A bracketed subsection labeled “Parallel · 2” contains two tightly aligned “skill_view” rows. Beneath the subsection, “read_file · AGENTS.md” and “execute_code” appear as sequential ledger rows. Each row has one small leading Trace-derived status glyph and a concise trailing state label; there are no individual pill backgrounds, no branching diagram, and only hairline row dividers. In Running, both parallel rows show orange activity dots and the trailing word “Running”, while downstream rows say “Waiting”. In Finished, every row shows a neutral check and “Finished”. In Errored, one parallel row shows “Finished”, the other shows a muted-red x with “Timed out”, and downstream rows show “Not run”. Make this option dense, precise, and highly scannable, like an Apple-native activity inspector rather than a terminal window.

## Validation

- The four directions must differ in information architecture, not merely styling.
- Both parallel tools must visibly run at the same time.
- Finished states must contain no residual activity animation.
- Error states must preserve the successful sibling and block downstream work.
