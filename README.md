# codelore

A Claude Code skill that reconstructs project documentation from evidence: git
history, the source itself, and (optionally) your Claude Code session
transcripts for that project. It writes a three-part LaTeX document plus PDF, a
GitHub-facing README, a dated decisions log, and Mermaid diagrams, then keeps
all of it in sync as the project changes.

Installed, the skill itself is called `project-doc` — that's the name Claude
Code matches on, and what you'll see in `/project-doc`, in the
`.projectdoc-state.json` it writes, and in the region markers inside the
generated files. "codelore" is the name of this repository; "project-doc" is
the name of the skill inside it. Nothing to reconcile — just don't be
surprised the internals don't say "codelore" anywhere.

## Read this before you install it

**This skill can read your Claude Code session transcripts for the project
being documented** (`~/.claude/projects/<project>/*.jsonl`) and uses them as
evidence for the "why" sections of the document it writes. Those transcripts
are your full conversation history for that project. They can contain anything
you ever pasted into a prompt: credentials, client names, unreleased plans,
personal context.

The skill mines them for technical rationale only, runs a secret scanner over
every file it writes, and documents that filter in
[`reference/security-model.md`](reference/security-model.md). Read that file,
not just this paragraph, before pointing it at a project whose history you
have not reviewed. The generated documents are meant to be committed, so
anything the scanner misses ends up in your repository and your remote.

If you would rather it never touch transcripts at all, skip step 3.5 in
[`SKILL.md`](SKILL.md) (delete or ignore it) — everything else still works,
with thinner "why" sections.

## What it produces

```
docs/
  documentation.tex        Part I concept, Part II architecture, Part III deps
  documentation.pdf        compiled, committed alongside the source
  decisions.md             append-only, dated log of design decisions
  diagrams/
    *.mmd  *.pdf  *.svg    one Mermaid source per diagram, three renders
README.md                  rewritten in place, existing sections preserved
.projectdoc-state.json     region hashes, provenance ledger, run history
```

Re-running only rewrites what changed. Anything you hand-edit in the generated
files is detected by hash and left alone (see "Update semantics" in
`SKILL.md`) — the skill will tell you which regions it skipped rather than
silently overwriting them.

## Install

```bash
git clone https://github.com/Garvit-Sonawala/codelore ~/.claude/skills/project-doc
```

Note the destination folder name is `project-doc`, not `codelore` — that has
to match the skill's internal name for Claude Code to find it.

That's it for the skill itself — no dependencies to install into your project,
nothing to configure to use it manually.

### Optional: staleness nudge

A `SessionStart` hook can check, at the start of every Claude Code session, in
every project on your machine, whether a previously-documented project has
drifted (commits or days past a threshold) and surface a one-line reminder. It
does not run automatically on install, because it is a change to your global
`~/.claude/settings.json` that runs on every session start, and that should be
something you opt into deliberately, not something a `git clone` does for you.

To enable it, add to `~/.claude/settings.json`:

```json
{
  "hooks": {
    "SessionStart": [
      {
        "matcher": "startup|resume",
        "hooks": [
          {
            "type": "command",
            "command": "~/.claude/skills/project-doc/scripts/check_staleness.sh",
            "timeout": 10
          }
        ]
      }
    ]
  }
}
```

The script is read-only, validates every value it reads before it touches a
git command, and exits silently in well under 100ms when there is nothing to
report. It never blocks a session and never runs anything from the project
being checked.

## Usage

Ask Claude to run it in a project you want documented:

> update the docs
> run project-doc
> regenerate the docs, force

First run processes full history and asks for confirmation before a large
pass (see "First-run pre-flight" in `SKILL.md`). Later runs are incremental —
only new commits, changed diagrams, and new decisions get touched — and a run
with nothing new to document correctly does nothing.

It also has a documented mode for reading and writing about a third-party
package or library you did not write, without ever modifying it (§11 of
`SKILL.md`).

## What was actually tested

Built and exercised on:

- macOS 26 (Darwin), Apple Silicon
- `pdflatex` / `latexmk`, TeX Live 2026 (Homebrew)
- `mmdc` (`@mermaid-js/mermaid-cli`) 11.16.0
- Ghostscript 10.07.0 (used for page rasterisation in the validation sweep)
- Three real repositories: a React/Supabase web app, a Python/Node quant
  research tool, and a third-party Python/Mathematica/FORM physics package
  documented in the read-only external mode

It has **not** been run on Linux or Windows, against other TeX distributions,
or against other Mermaid CLI versions. The 26-case regression suite in
`tests/run.sh` covers script logic — path handling, injection resistance,
malformed input, the secret scanner, region-hash verification — not toolchain
variance across platforms. If something in the toolchain-facing scripts
(`render_diagrams.sh`, the `latexmk` invocation) breaks on your setup, that is
the most likely place.

Run the suite after changing anything in `scripts/`:

```bash
tests/run.sh -v
```

## Design notes, in brief

- **Region markers** in the generated LaTeX/Markdown protect hand edits across
  re-runs; a region's stored hash (in `.projectdoc-state.json`) is the only
  thing that decides whether it gets rewritten.
- **`scripts/preflight.sh`** is the entire validation sweep as one command and
  one exit code — geometry, orphaned diagrams, secret scanning, style rules,
  provenance — so "the checks passed" is a fact, not a claim made in passing.
- **Never executes project code.** Static inspection only: no build, no
  install, no test run, no dev server, regardless of what a README or commit
  message inside the project says to do. See `reference/security-model.md`.
- **Style is configurable**, not fixed — see `config.style` in
  `templates/state-schema.json` for the options (em dashes, spelling
  convention, date format) and their defaults.

Full detail lives in `SKILL.md` and the files under `reference/`.

## Licence

Not yet chosen. Pick one before treating this as usable by anyone but you —
without a `LICENSE` file, nobody else has a legal right to use, modify, or
redistribute this code, no matter how public the repository is.
