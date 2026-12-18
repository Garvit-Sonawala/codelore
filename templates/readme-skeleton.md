<!-- projectdoc:begin id=readme.title -->
# <PROJECT_NAME>

<ONE_OR_TWO_LINE_DESCRIPTION>
<!-- projectdoc:end id=readme.title -->

<!-- projectdoc:begin id=readme.stack -->
## Tech Stack

- **<Layer>**: <technology and version>
<!-- projectdoc:end id=readme.stack -->

<!-- projectdoc:begin id=readme.setup -->
## Running Locally

### Prerequisites

- <runtime and version, from the manifests>

### Setup

```bash
<commands derived from manifests, lockfiles and existing scripts>
```

### Configuration

Copy `<env example file>` to `<env file>` and fill in:

| Variable | Purpose |
| --- | --- |
| `<KEY>` | <what it is for, never the value> |
<!-- projectdoc:end id=readme.setup -->

<!-- projectdoc:begin id=readme.architecture -->
## Architecture

<!-- diagram: architecture -->
```mermaid
<CONTENTS_OF_docs/diagrams/architecture.mmd>
```
<!-- projectdoc:end id=readme.architecture -->

<!-- projectdoc:begin id=readme.docs-pointer -->
## Full Documentation

For the full write-up, see [`docs/documentation.pdf`](docs/documentation.pdf)
(source: [`docs/documentation.tex`](docs/documentation.tex)). In Markdown mode,
link [`docs/documentation.md`](docs/documentation.md) instead and drop the
source link. It covers the
domain glossary, the subsystem-by-subsystem breakdown, the data model, the
security model and the full dependency list.
Design decisions are logged in [`docs/decisions.md`](docs/decisions.md).
<!-- projectdoc:end id=readme.docs-pointer -->
