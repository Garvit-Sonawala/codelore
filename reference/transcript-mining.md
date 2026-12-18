# backlore: Mining Session Transcripts

**This step is opt-in.** Run it only when `config.use_transcripts` is `true` in
`.projectdoc-state.json`, which the user sets by answering the first-run
question. Without it the skill still works, with thinner "why" sections.

Session transcripts are the only place the *why* usually survives. Commit
messages record what changed; transcripts record what was tried, rejected, and
why.

## Extraction

```bash
scripts/extract_sessions.sh --root <project-root> \
    [--since <ISO8601>] [--also-cwd <former-path>] --out <scratchpad>/tx.txt --stats
```

Output is one record per message, chronological:

```
[2026-07-16T08:44:39.057Z] USER: ...
[2026-07-16T08:45:02.113Z] CLAUDE: ...
[2026-08-02T11:20:44.900Z] CONTEXT-SUMMARY: ...
```

Measured on a real project: **144 MB of raw JSONL → 1.59 MB / ~397k tokens in
3.4 s.** `--since` on a six-week window cut that to ~284k.

### Why cwd matching, not the encoded directory name

Transcripts live in `~/.claude/projects/<encoded-path>/*.jsonl`, where the
directory name is derived from the absolute project path. Looking projects up
by that name silently loses **all** history the moment a project is moved or
renamed. Every record carries its own `.cwd`, so the extractor scans all
project directories and matches on that instead. Cost of scanning everything:
~2 s. Record former paths in `project.former_paths` in the state file.

## What is signal

| Record | Weight | Why |
| --- | --- | --- |
| `CONTEXT-SUMMARY` | **Highest** | Compaction summaries are already-distilled rationale |
| `USER` turns stating intent, constraints, rejections | **High** | "we're local-first, no cloud dependency" is Part I material |
| `USER` corrections ("no, do it the other way") | **High** | Records a direction change → a `decisions.md` entry |
| `CLAUDE` turns explaining a design choice | Medium | Often the only written rationale; verify against code before trusting |
| `CLAUDE` turns narrating mechanics | Low | Describes code better read directly |

Already filtered out by the extractor: `tool_result` payloads, `isMeta`
records, sidechain (subagent) transcripts unless `--include-sidechain`, and
harness noise (`<task-notification>`, `<command-name>`,
`<local-command-stdout>`, `<system-reminder>`, `<bash-input>`, and
`Caveat: The messages below…`).

## Chunked map-reduce for a first run

A ~400k-token extract will not fit in one pass.

1. Split chronologically into chunks of roughly 40–60k tokens, on record
   boundaries.
2. For each chunk produce a **rationale digest** only: decisions made, options
   rejected and why, constraints stated, terminology introduced, external
   services chosen. Each item carries its timestamp. Discard everything else.
3. Concatenate the digests (they compress ~20:1) and synthesise Parts I–III and
   the `decisions.md` backfill from that.
4. Digests are intermediate: scratchpad only, never written into the repo.

Report the size before starting (`--stats` gives lines, bytes, estimated
tokens) and get the user's go-ahead before a large first run.

## Turning transcripts into decisions.md

Write an entry when the transcript shows a **choice with a reason**, not for
every task performed.

- Date = the transcript timestamp (or commit author date), **never today**.
- One entry per decision, plain language, why included.
- Provenance comment for dedupe: `<!-- projectdoc: src=session:<id>@<date> -->`
  or `<!-- projectdoc: src=commit:<short-sha> -->`. **Copy these ids from the
  evidence; never construct one.** `session:<id>` is a real `sessionId` (e.g.
  `d0ae055d`), not a descriptive label like `jul16`. `commit:<sha>` must pass
  `git cat-file -e <sha>^{commit}`. For an entry synthesised from several
  sources, use `src=derived:<YYYY-MM-DD>` instead of picking one id or
  inventing a slug.
- Before appending, check `decisions_ledger.recorded` in the state file and
  skip anything already there.

```markdown
## 2026-07-16
Moved session persistence from localStorage to Supabase because offline edits
on a second device silently overwrote newer server state. Accepted the added
cloud dependency for authenticated users only; anonymous mode stays local.
<!-- projectdoc: src=session:d0ae055d@2026-07-16 -->
```

## Trust and privacy

Transcripts are **claims, not facts**. A plan discussed at length may never
have been implemented. Anything load-bearing must be corroborated against the
code or git history before it enters the documentation; if the transcript says
one thing and the code says another, **the code wins** and the discrepancy is
worth a note.

Transcripts are also private and may contain pasted credentials or unrelated
personal content. Extract technical rationale only, never quote the user
verbatim beyond a short technical phrase, and run every derived file through
`scan_secrets.sh`. See `security-model.md` Rule 7.
