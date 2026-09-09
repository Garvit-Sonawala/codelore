# project-doc: Diagram Conventions

## The one-source rule

Each diagram has exactly one source of truth: `docs/diagrams/<name>.mmd`.
It feeds three consumers:

| Consumer | Form |
| --- | --- |
| `documentation.tex` | `<name>.pdf` via `\pdocdiagram{}` |
| `README.md` | the `.mmd` text inlined in a ` ```mermaid ` fence (GitHub renders it natively) |
| anything else | `<name>.svg` |

Never hand-draw a second version of a diagram for the README.

## Fixed filenames

Stable names so re-runs update in place instead of accumulating
`architecture-v3-final.mmd`:

| File | Purpose | When |
| --- | --- | --- |
| `architecture.mmd` | System architecture | **Always** |
| `dataflow.mmd` | How data moves through the system | When there is a non-trivial pipeline |
| `schema-er.mmd` | Entity relationships | When a schema/model file exists |
| `auth-sequence.mmd` | Auth / critical-path sequence | When authentication exists |
| `components.mmd` | Frontend↔backend communication | When shape is frontend+backend or multi-component |
| `deployment.mmd` | Build and deploy topology | When CI/Docker/hosting config exists |

Additional diagrams are fine when a subsystem genuinely warrants one; use a
descriptive kebab-case name and record it in `diagrams` in the state file.

## Rendering

```bash
scripts/render_diagrams.sh --dir docs/diagrams [--force]
```

Emits `.pdf` (with `--pdfFit`) and `.svg` for every `.mmd`, skipping any whose
outputs are already newer than the source.

`--pdfFit` is mandatory: without it mmdc produces a full US-Letter page
(612×792 pt) with the diagram floating inside, so `\includegraphics` embeds a
mostly-blank slab. With it the page crops to the diagram's true bounds.

If `mmdc` is missing the script exits 3 with an install hint; the `.mmd` files
and README fences remain valid and the LaTeX gets a boxed placeholder (see
`latex-conventions.md`).

## Readability budget (mechanical, not a matter of taste)

A diagram is embedded at `min(1, textwidth/width)` and capped at
`0.78*textheight`. Two failure modes follow, and both are silent. The LaTeX
log reports no warning, and the PDF just contains something nobody can read:

| Flag | Condition | What it looks like |
| --- | --- | --- |
| `TOO_TALL` | height/width > 1.6 | height cap collapses the width to an illegible vertical sliver |
| `TOO_LARGE` | embed scale < 0.5 | labels shrink below ~7px; the diagram is a grey smudge |

`render_diagrams.sh` prints natural size, embed scale, and these flags for every
diagram. **A `GEOMETRY_WARNING` must be fixed, not shipped.** In practice:

- Keep a diagram to roughly **12 nodes**. A 22-node pipeline is two diagrams.
- A long linear pipeline is `flowchart LR`, not `TD`, because the page is wider
  than it is tall in the space a figure gets.
- Split by phase when a flow has natural stages (e.g. *dump → proposal* and
  *confirm → write → next briefing* are two diagrams, not one 22-node column).
- Re-render after restructuring and confirm the flags clear.

Measured example of getting this wrong: a 22-node `flowchart TD` rendered at
478 x 1692 pt, embedded at scale 0.32, and occupied a quarter of the page width
as unreadable grey boxes.

## No orphans

Every rendered diagram must be referenced, either by `\pdocdiagram{}` in the
`.tex` or inlined as a ` ```mermaid ` fence in the README. Before finishing a run, check
each `.mmd` against the document. A diagram with no home should not be created
at all; deleting the `.mmd` beats committing a dead `.mmd`/`.pdf`/`.svg` trio.

## Style

- `flowchart TD` for architecture, `sequenceDiagram` for interactions,
  `erDiagram` for schemas.
- Label every edge with the actual mechanism (`HTTPS`, `PostgREST`,
  `supabase-js`, `WebSocket`), not a bare arrow.
- Use `[(Cylinder)]` for datastores, `[[Subroutine]]` for external services,
  plain boxes for owned components.
- Keep node labels under ~30 characters and avoid characters Mermaid treats
  specially. Parentheses, braces and quotes inside labels break the parse.
  Rename rather than escape.
- One diagram, one idea. An architecture diagram with 25 nodes communicates
  less than three diagrams with eight.
- Diagrams must reflect what the **code** does, not what a transcript said the
  plan was.
