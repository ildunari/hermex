# Hermex parallel tool lifecycle collages

Use case: Compare three unified tool-chain layouts across called, running, finished, and errored states, including a true parallel group.

Canvas: 16:9 landscape product-design board with a strict two-by-two state grid.

## Shared lifecycle brief

Use the supplied Hermex screenshot only as the exact visual reference for the dark warm-gray materials, native iOS typography, rounded card geometry, thin connector strokes, muted white hierarchy, and restrained orange accent. Recompose that design into a polished 16:9 landscape product-design collage. Create a strict two-by-two grid of four equally sized close-up mobile activity panels, with generous outer margins and consistent spacing. Each panel shows the same four-tool execution graph: two identical “skill_view” calls begin together as one group labeled “Parallel · 2”; after both branches rejoin, “read_file · AGENTS.md” runs; then “execute_code” runs. Put one exact state title above each panel: “Called”, “Running”, “Finished”, and “Errored”. Keep all four panels identical in scale, structure, tool order, and content so only state styling changes.

The lifecycle vocabulary must be visually consistent: called or waiting equals hollow neutral-gray nodes with no glow; running equals warm-orange active nodes with one short fading motion trail; finished equals neutral off-white checks with no continuing animation; errored equals one muted-red x and a small “Timed out” label. In the errored panel, the sibling parallel call remains visibly finished, while “read_file · AGENTS.md” and “execute_code” are dimmed and labeled “Not run”. Show group summaries as “4 called”, “2 running · 2 waiting”, “4 finished”, and “1 error”. Use the original three-connected-node Trace glyph at the group header, adapting it to each state.

Do not show the iPhone status bar, conversation header, prompt bubble, composer, explanatory paragraphs, legends, gradients, neon, green success color, particle bursts, or decorative clutter. Every label must be spelled exactly and remain readable at normal laptop viewing size.

## Timeline lifecycle

Inside each panel, use one unified rounded card with a vertical execution rail. At the first step, split the rail into two short side-by-side branches for the two parallel “skill_view” calls, clearly enclose them with the label “Parallel · 2”, then merge the branches back into one rail before “read_file · AGENTS.md” and “execute_code”. In Called, all four nodes are hollow and the split rail is fully visible. In Running, both parallel skill_view branch nodes are orange at the same time and each has a tiny traveling-dot afterimage, while downstream nodes stay hollow. In Finished, all four nodes are checks and the split-and-merge rail is quiet gray. In Errored, one parallel node is a finished check, the other is a muted-red x with “Timed out”, the merge point shows a small red interruption marker, and downstream rows are visibly “Not run”. Title the board exactly “Timeline lifecycle”. Avoid separate pill outlines for individual tools.

## Nested lifecycle

Inside each panel, use one compact parent disclosure card whose header contains the Trace glyph, “Tool chain”, and the group summary. Under the header, create a clearly bounded but border-light subsection labeled “Parallel · 2” containing two sibling rows both labeled “skill_view”; below that subsection, keep the sequential rows “read_file · AGENTS.md” and “execute_code”. Use indentation, a single thin tree stem, and subtle row separators rather than multiple nested floating cards. In Called, all child status icons are hollow. In Running, both skill_view children are orange simultaneously and the parent summary reads “2 running · 2 waiting”. In Finished, all children are checks and the parent reads “4 finished”. In Errored, one skill_view child is checked, the other has a muted-red x and “Timed out”, the parent reads “1 error”, and the two downstream rows say “Not run”. Title the board exactly “Nested lifecycle”.

## Execution tree lifecycle

Inside each panel, show a compact directed execution tree within one rounded card. A root Trace glyph labeled “Tool chain” splits into two equal parallel branches, both labeled “skill_view”, then visibly joins at one merge node before continuing downward to “read_file · AGENTS.md” and “execute_code”. The split, concurrent branches, merge, and downstream dependency must be unmistakable without arrows or explanatory text. In Called, all nodes are hollow. In Running, both parallel branch nodes and only the branch connectors leading to them are orange simultaneously; the merge and downstream nodes remain hollow. In Finished, the whole path is quiet gray and every tool node is checked. In Errored, one parallel branch is checked, the other has a muted-red x and “Timed out”, the merge node is red-outlined to show the dependency cannot continue, and downstream nodes are dimmed with “Not run”. Title the board exactly “Execution tree lifecycle”.

## Validation

- Called, running, finished, and errored must remain distinguishable without reading the panel titles.
- Both parallel skill_view calls must appear active simultaneously in Running.
- Errored must preserve the successful sibling and show blocked downstream dependencies.
- Finished must contain no residual orange activity treatment.
