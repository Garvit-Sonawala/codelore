# Changelog

## 1.1.0

- **Renamed from `project-doc` (briefly `codelore`) to `backlore`.** Folder, skill
  name and command all change. State files and region markers keep their
  `projectdoc` names, so existing projects need no migration. "run project-doc"
  and "run codelore" still trigger it.
- **Markdown mode.** If LaTeX is not installed, the skill writes
  `docs/documentation.md` instead of a PDF. Same three parts, same region
  markers, same checks. A `diagram_sync` check keeps diagram fences identical to
  their `.mmd` files.
- **`scripts/doctor.sh`.** Checks the toolchain first, prints one install line
  per missing tool for your platform, and picks the output mode.
- **Transcripts are opt-in.** They are read only after a yes at the first-run
  question, once per project. The default is no.
- README rewritten for people installing it from a marketplace. Stale licence
  text fixed.
- Added `examples/sample-output/`, a worked example with a run report.
- Added `scripts/build_release.sh`, which builds a clean zip.

## 1.0.0

- First release. LaTeX and PDF output, README, decisions log, Mermaid diagrams,
  incremental updates, hand-edit protection, secret scanning, external package
  mode, 26-case regression suite.
