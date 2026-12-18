#!/usr/bin/env bash
# doctor.sh - check which tools are installed and pick the output mode.
#
#   doctor.sh [--quiet]
#
# Run this first, before anything else in a documentation run. It reads
# nothing from the project and writes nothing. It answers three questions:
#
#   1. Can the skill run at all?         (python3 is the only hard requirement)
#   2. Which output mode should it use?  MODE=pdf or MODE=markdown
#   3. Which optional features are off?  diagrams, transcripts, page previews
#
# MODE=pdf       pdflatex and latexmk are both present. Writes
#                docs/documentation.tex and docs/documentation.pdf.
# MODE=markdown  LaTeX is missing. Writes docs/documentation.md instead, with
#                the same three parts, the same region markers and the same
#                checks. Nothing else changes, so a user with no TeX install
#                still gets the full document.
#
# Exit 0 = can run (MODE line says how). Exit 4 = cannot run (python3 missing).
set -u
IFS=$'\n\t'

QUIET=0
while [ $# -gt 0 ]; do
  case "$1" in
    --quiet) QUIET=1; shift ;;
    *) echo "doctor: unknown arg: $1" >&2; exit 1 ;;
  esac
done

have() { command -v "$1" >/dev/null 2>&1; }

case "$(uname -s 2>/dev/null)" in
  Darwin) PLATFORM=macos ;;
  Linux) PLATFORM=linux ;;
  MINGW*|MSYS*|CYGWIN*) PLATFORM=windows-bash ;;
  *) PLATFORM=unknown ;;
esac

hint() { # tool -> one install line for this platform
  case "$PLATFORM:$1" in
    macos:python3)  echo "brew install python" ;;
    macos:jq)       echo "brew install jq" ;;
    macos:latex)    echo "brew install --cask basictex   (small)  or  brew install --cask mactex-no-gui" ;;
    macos:gs)       echo "brew install ghostscript" ;;
    linux:python3)  echo "sudo apt install python3   (or your distribution's package manager)" ;;
    linux:jq)       echo "sudo apt install jq" ;;
    linux:latex)    echo "sudo apt install texlive-latex-extra latexmk" ;;
    linux:gs)       echo "sudo apt install ghostscript" ;;
    windows-bash:*) echo "install inside WSL or Git Bash, then use the Linux command for $1" ;;
    *:mmdc)         echo "npm install -g @mermaid-js/mermaid-cli" ;;
    *:git)          echo "install git from https://git-scm.com" ;;
    *)              echo "install $1 with your package manager" ;;
  esac
}

line() { # status name what-it-is-for [hint-key]
  [ "$QUIET" -eq 1 ] && return 0
  printf '%-8s %-10s %s\n' "$1" "$2" "$3"
  if [ "$1" = "MISSING" ] && [ -n "${4:-}" ]; then
    printf '%-8s %-10s   fix: %s\n' "" "" "$(hint "$4")"
  fi
  return 0
}

fatal=0

# Required.
if have python3; then line OK python3 "region hashes, state file, document reading"
else line MISSING python3 "required: region hashes and the state file need it" python3; fatal=1; fi

# Strongly recommended.
if have git; then line OK git "history evidence (without it the run uses files only)"
else line MISSING git "history evidence; the run still works but the 'why' is thinner" git; fi

# Optional, each switches one feature.
TRANSCRIPTS=available
if have jq; then line OK jq "reading Claude Code session transcripts, staleness hook"
else line MISSING jq "needed only for session transcripts and the staleness hook" jq; TRANSCRIPTS=unavailable; fi

if have pdflatex && have latexmk; then
  MODE=pdf; line OK latex "pdflatex and latexmk: PDF output"
else
  MODE=markdown
  line MISSING latex "PDF output. Markdown output is used instead, which is fully supported" latex
fi

if have mmdc; then DIAGRAMS=render; line OK mmdc "renders Mermaid diagrams to PDF and SVG"
else
  DIAGRAMS=source-only
  line MISSING mmdc "diagram pictures for the PDF. Diagrams still show on GitHub as Mermaid text" mmdc
fi

if have gs; then PREVIEW=available; line OK gs "page previews for the visual check (PDF mode only)"
else
  PREVIEW=skipped
  [ "$MODE" = pdf ] && line MISSING gs "page previews. You must open the PDF yourself and look at it" gs
fi

[ "$QUIET" -eq 1 ] || echo
echo "PLATFORM=$PLATFORM"
echo "MODE=$MODE"
echo "DIAGRAMS=$DIAGRAMS"
echo "TRANSCRIPTS=$TRANSCRIPTS"
echo "PAGE_PREVIEW=$PREVIEW"

if [ "$fatal" -ne 0 ]; then
  echo "DOCTOR=BLOCKED python3 is missing, so the skill cannot run"
  exit 4
fi
echo "DOCTOR=READY"
exit 0
