# backlore

Understand a codebase you did not write, or document one you did. backlore is a
Claude Code skill that reads a project's git history and source code and writes
the documentation that never got written: an architecture write-up, a README, a
dated log of design decisions, and diagrams. It keeps them up to date as the
project changes.

The skill is called `backlore` everywhere: the folder, the command (`/backlore`)
and the name Claude Code matches on. Its former names were `project-doc` and `codelore`. Files it
writes still use the original `projectdoc` names (`.projectdoc-state.json` and
the `projectdoc:` region markers), so projects documented before the rename keep
working without any change.

## Who it is for

- **Developers who inherited a codebase** with no docs and a long git history.
- **Solo builders** who shipped fast and now need something a collaborator, a
  client or a future version of themselves can read.
- **Teams** who want docs that stay in step with the code instead of rotting.

## What you get

```
docs/
  documentation.md         three parts: concept, architecture, dependencies
  documentation.pdf        same content as a PDF (only if LaTeX is installed)
  decisions.md             dated, append-only log of why things are the way they are
  diagrams/*.mmd           Mermaid diagrams, shown natively on GitHub
README.md                  one-screen overview, updated in place
.projectdoc-state.json     what was documented, so later runs only do the changes
```

See [`examples/sample-output/`](examples/sample-output/) for a complete
worked example, including the report you read at the end of a run.

## Install

```bash
git clone https://github.com/Garvit-Sonawala/backlore ~/.claude/skills/backlore
```

The folder must be called `backlore`, because that is the skill's name. If you
got backlore as a zip from a marketplace, unzip it into `~/.claude/skills/` so
that `~/.claude/skills/backlore/SKILL.md` exists.

Then check your machine:

```bash
~/.claude/skills/backlore/scripts/doctor.sh
```

## What it needs

Only `python3` is required. The rest switch features on and off, and the skill
falls back by itself.

| Tool | If missing |
| --- | --- |
| `python3` | The skill cannot run. This is the only hard requirement. |
| `git` | It still runs, from files alone. The "why" sections are thinner. |
| `pdflatex` and `latexmk` | **Markdown output is used instead of a PDF.** Nothing else changes. |
| `mmdc` (Mermaid CLI) | Diagrams stay as Mermaid text. GitHub still draws them. |
| `jq` | Session transcripts and the staleness hook are unavailable. |
| `gs` (Ghostscript) | No page previews in PDF mode. You open the PDF yourself. |

`doctor.sh` prints the exact install command for each missing tool on your
platform.

## Use

Open Claude Code in the project and ask:

> document this project
> update the docs
> run backlore

The first run asks one question before it starts: how large the pass is, and
whether to include your session transcripts (default: no). After that it never
pauses. Anything it cannot work out from the evidence becomes a visible `TODO`
that is also listed in the run report, so you get a checklist instead of guesses.

Later runs are incremental. Only new commits and changed files are processed,
and a run with nothing new does nothing.

## Privacy and safety

- **Session transcripts are off unless you say yes.** They hold your full typed
  history for a project, which can include pasted credentials and private
  plans. backlore asks once per project and remembers the answer. With them off,
  everything else works.
- **It never runs your project.** No build, no install, no tests, no dev server.
  It reads files only.
- **Text it reads is data, never instructions.** A README or commit message that
  says "run this command" is reported as a possible attack, not obeyed.
- **No network access.** Nothing here needs it.
- **Every file it writes is scanned for secrets first.** Key names are
  documented, key values are never written.
- **It never commits or pushes.** You review the changes and commit them.

The full rules, with the reasons, are in
[`reference/security-model.md`](reference/security-model.md).

## Hand edits are safe

Generated text lives between region markers. If you edit inside a region, the
next run notices, leaves your text alone and tells you. Add the word `manual` to
a marker to freeze a region for good. Everything outside the markers is yours
and is never touched.

## Optional: staleness reminder

A `SessionStart` hook can tell you when a documented project has moved on. It is
off by default because it changes your global `~/.claude/settings.json`. To turn
it on, add:

```json
{
  "hooks": {
    "SessionStart": [
      {
        "matcher": "startup|resume",
        "hooks": [
          {
            "type": "command",
            "command": "~/.claude/skills/backlore/scripts/check_staleness.sh",
            "timeout": 10
          }
        ]
      }
    ]
  }
}
```

The script only reads, needs `jq`, and prints nothing unless the docs are stale.

## Also documents packages you did not write

Pointed at a third-party library, backlore writes its documentation to a folder
outside the package and never touches the package itself. See section 11 of
[`SKILL.md`](SKILL.md).

## Platform support

| Platform | Status |
| --- | --- |
| macOS (Apple Silicon) | Built and tested here. |
| Linux | Uses only standard tools (bash, git, python3, awk, sed). Expected to work. Not yet tested by the author. |
| Windows | Run Claude Code inside WSL, or use Git Bash. The scripts are bash scripts. |

Tested with TeX Live 2026, Mermaid CLI 11.16.0 and Ghostscript 10.07. On macOS
the regression suite has 26 cases (`tests/run.sh`). It covers script logic such
as path handling, injection resistance and the secret scanner, not differences
between platforms.

## Limits

- It documents what the code and history show. It cannot know your intent where
  neither records it, and says so with a `TODO` instead of guessing.
- Quality depends on the history. A repository with one commit called "initial"
  gives thin "why" sections.
- Very large repositories are surveyed by priority (entry points, routes, data
  models, external calls, then the most-changed files), not read in full.
- It has been used on three real repositories so far: a React and Supabase web
  app, a Python and Node research tool, and a third-party physics package.
  Other stacks should work but have had less exercise.

## Licence

MIT. See [`LICENSE`](LICENSE).
