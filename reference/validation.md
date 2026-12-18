# codelore: what preflight checks, and why

`scripts/preflight.sh` runs all of these. This file explains each one; you do not
need to read it to run the sweep, only to understand or extend it.

| Check | Fails when | Why it exists |
| --- | --- | --- |
| `state` | a region's hash differs from the stored one, a provenance id does not resolve, or a diagram changed | The hand-edit protection. A region reported `EDITED BY HAND` must never be rewritten. |
| `geometry` | a diagram is `TOO_TALL` or `TOO_LARGE` | A diagram scaled to 0.32 is grey mush on the page and nothing else notices. |
| `orphans` | a rendered `.mmd` is referenced nowhere | Three dead files per orphan, committed forever. |
| `overfull` | a box exceeds 20pt | Text visibly in the margin. |
| `undefined_refs` | the log mentions an undefined reference | A broken `\ref` does not fail the build. LaTeX exits 0 and the page shows `??`. |
| `pdf` | missing, or older than the `.tex` | "Compiled successfully" with no fresh PDF is a false report. |
| `em_dashes` | any survive in rendered text | House style. Comments are stripped first, since they never reach the reader. |
| `process_leaks` | the document talks about its own construction | Readers do not care which evidence existed. That belongs in the run report. |
| `commit_hashes` | a sha appears in prose | History belongs in `decisions.md`, not in the document. |
| `dates` | more than one date outside `part2.validation` | The title page carries one. Measurement dates inside the validation section are exempt. |
| `secrets` | `scan_secrets.sh` blocks any written file | Generated docs get committed and pushed. |
| `package_clean` | an external package was modified | Section 11: the package is read, never written. |

## Two output modes

`preflight.sh` prints `MODE=pdf` or `MODE=markdown` first. In markdown mode
(`docs/documentation.md`, no LaTeX installed) the checks that need a compiled
page, `geometry`, `overfull`, `undefined_refs` and `pdf`, are skipped. A
`diagram_sync` check runs in their place: every `<!-- diagram: name -->` fence
must be identical to `docs/diagrams/name.mmd`, because in this mode the fence is
the only copy a reader sees. All other checks run in both modes, and an em dash
check in markdown mode looks only for the em dash character, since `---` is a
legal table separator there.

## Region hashes have one owner

Hashes are written by `verify_state.sh --root <root> --update` and checked by the
same script. Never write them by hand. Hashes computed one way and checked
another cannot match, which makes the protection decorative: that happened once,
and every region in a real project reported as edited when none had been.

## Regression suite

```bash
tests/run.sh          # 26 checks, about 10 seconds
```

Every case is a bug that actually shipped or a safety property that fails
silently: CRLF `.env` files defeating the secret scanner, monorepo `.env` at
depth 3, an unborn HEAD reported as a real commit, command injection through
`--since` and `--bodies`, a hostile state file reaching the session hook, a
missing trailing newline making a `while read` loop never execute.

Run it after touching anything in `scripts/`. When adding a defence, delete it
again and confirm a test fails: a test that passes with the code removed is
testing nothing. Doing exactly that revealed that the explicit carriage-return
strip in `scan_secrets.sh` is redundant with the whitespace trim beside it,
either one alone being sufficient, which is defence in depth rather than dead
code.
