# Example run report

This is what you read in chat when a run finishes. It never goes into the
documents.

- **Mode**: first run, Markdown output (LaTeX not installed). To get a PDF later:
  `brew install --cask basictex`, then ask for a forced regeneration.
- **Evidence**: 42 commits and 31 source files read. Session transcripts were
  skipped, because you answered no to the transcript question.
- **Files written**: `README.md`, `docs/documentation.md`, `docs/decisions.md`,
  `docs/diagrams/architecture.mmd`, `.projectdoc-state.json`.
- **Regions skipped (edited by hand)**: none.
- **Absorbed documents**: none present.
- **Diagrams**: 1 reviewed, 1 written, 0 left unchanged.
- **Security events**: none. 0 secrets blocked.
- **Checks**: preflight passed, 9 run, 3 skipped (they only apply to PDF output).
- **Open TODOs**:
  - [ ] Retry policy for a failed SendGrid call is not stated in the source.
