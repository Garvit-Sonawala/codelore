# project-doc: LaTeX Conventions

## Escaping (the #1 cause of failed builds)

Any string lifted from source code, filenames, commit messages or config keys
must be escaped before it enters the `.tex` file:

| Character | Written as |
| --- | --- |
| `_` | `\_` |
| `&` | `\&` |
| `%` | `\%` |
| `#` | `\#` |
| `$` | `\$` |
| `{` `}` | `\{` `\}` |
| `~` | `\textasciitilde{}` |
| `^` | `\textasciicircum{}` |
| `\` | `\textbackslash{}` |

Escaping the backslash is also what prevents absorbed repo text from smuggling
live LaTeX (`\input{/etc/passwd}`, `\write18{...}`) into the document.

**Identifiers always go in `\code{}`**, never bare in prose:

- Wrong: `The user_id column is indexed.` → underscore is a math subscript; build fails.
- Right: `The \code{user\_id} column is indexed.`

Multi-line code goes in `lstlisting`, which needs no escaping:

```latex
\begin{lstlisting}[language=JavaScript,caption={Supabase client construction}]
const supabase = createClient(url, anonKey, { auth: { persistSession: true } })
\end{lstlisting}
```

Unicode from commit messages needs care. Curly quotes are fine under
`utf8`+`T1`. **Strip emoji**, which have no glyph and cause a missing-character
build failure. **Rewrite em dashes away** rather than passing them through: see
the writing-style rules in `SKILL.md`.

## Tables that hold long identifiers

A `longtable` column holding filenames or identifiers will overflow into the
margin. `\code{20260820130000\_transcription\_rate\_limiting.sql}` is one
unbreakable word wider than any sensible column. `\code{}` is `\texttt`, which
does not hyphenate.

Give such a column `\raggedright` and allow breaking:

```latex
\begin{longtable}{@{}>{\raggedright\arraybackslash}p{0.40\textwidth}p{0.55\textwidth}@{}}
```

and for the worst offenders use `\seqsplit` (package `seqsplit`) or insert
`\allowbreak` after underscores. Check the log afterwards: `Overfull \hbox`
above ~20pt means text is visibly in the margin and needs fixing, not ignoring.

## Region markers

```latex
% >>> projectdoc:begin id=part2.security
...generated content...
% <<< projectdoc:end id=part2.security
```

- Rewrite **only** what is between a matched pair. Never move, rename or delete
  a marker, and never write outside one.
- `manual` on the begin line freezes the region permanently:
  `% >>> projectdoc:begin id=part2.security manual`
- Before rewriting, compare the region's current content against the hash in
  `.projectdoc-state.json`. Mismatch means the human edited it → **leave it
  alone** and report `region part2.security: edited by hand, skipped`.
- After writing, store the new hash (sha256, first 16 hex chars).
- An unmatched or duplicated marker is a corrupt file: stop, report, change
  nothing.

## Diagrams

Use the helper, never a bare `\includegraphics`:

```latex
\pdocdiagram{diagrams/architecture.pdf}{System architecture}
```

It applies `max width=\textwidth, max height=0.78\textheight`, which scales an
oversized diagram down but leaves a small one at natural size instead of
upscaling it into a blurry slab.

Reference the **`.pdf`**, not the `.svg`. pdflatex cannot read SVG.

If `mmdc` is unavailable, emit a placeholder instead of a broken include:

```latex
\begin{figure}[htbp]\centering
\fbox{\begin{minipage}{0.9\textwidth}
\textbf{Diagram: System architecture} \\ \small
Not rendered: \code{mermaid-cli} is not installed.
Source: \code{docs/diagrams/architecture.mmd}. Install with
\code{npm install -g @mermaid-js/mermaid-cli}.
\end{minipage}}
\caption{System architecture (unrendered)}
\end{figure}
```

## Building

```bash
latexmk -pdf -norc -no-shell-escape -interaction=nonstopmode documentation.tex
```

`-norc` is mandatory, see `security-model.md` Rule 6. `latexmk` handles the
multiple passes the table of contents needs. If it is unavailable, run
`pdflatex -no-shell-escape` three times.

**Verify, do not assume.** After compiling, confirm `documentation.pdf` exists
and is newer than the `.tex`. On failure, read `documentation.log`, find the
first line starting with `!`, fix the cause, and retry, up to 3 attempts. Then
report the actual LaTeX error verbatim. Never report success without a
PDF on disk.

Aux files (`.aux .log .out .toc .fls .fdb_latexmk .synctex.gz`) go in
`.gitignore`. The `.tex` and the `.pdf` are both committed.

## Structure rules

- Exactly three `\part` blocks. Do not add a fourth.
- Part I must define every domain term Part II uses. If Part II introduces a
  term, add it to the glossary in the same run.
- For frontend+backend, Part II gets one subsection per side plus an explicit
  interface subsection and a communication diagram. Never one merged
  narrative.
- `\pdoctodo{...}` renders visibly in red, so gaps are obvious in the PDF, not
  just in the source. Mirror every one into `open_todos` in the state file.
