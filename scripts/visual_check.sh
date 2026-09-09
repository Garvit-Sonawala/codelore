#!/usr/bin/env bash
# visual_check.sh - rasterise the pages worth looking at before reporting.
#
#   visual_check.sh --pdf <documentation.pdf> --out <dir> [--max N]
#
# Every serious defect found in this skill's output so far was found by LOOKING
# at a rendered page, never by a textual check: a diagram scaled down to an
# illegible sliver, and an undefined cross-reference rendering as "??". Both
# compiled with exit 0 and passed every grep.
#
# This picks the pages most likely to carry such a defect (every page holding a
# figure, plus the first page and a couple of prose pages) and renders them.
# The caller must then actually read the images.
set -u
IFS=$'\n\t'

PDF=""; OUT=""; MAX=6
while [ $# -gt 0 ]; do
  case "$1" in
    --pdf) PDF="${2:-}"; shift 2 ;;
    --out) OUT="${2:-}"; shift 2 ;;
    --max) MAX="${2:-6}"; shift 2 ;;
    *) echo "visual_check: unknown arg: $1" >&2; exit 1 ;;
  esac
done
[ -n "$PDF" ] && [ -f "$PDF" ] || { echo "visual_check: --pdf required and must exist" >&2; exit 1; }
[ -n "$OUT" ] || { echo "visual_check: --out required" >&2; exit 1; }
case "$MAX" in ''|*[!0-9]*) MAX=6 ;; esac
mkdir -p "$OUT"

command -v gs >/dev/null 2>&1 || { echo "visual_check: ghostscript not found, cannot rasterise" >&2; exit 3; }

AUX="${PDF%.pdf}.aux"
LOG="${PDF%.pdf}.log"

# Figure pages come from the .aux: \newlabel{fig:...}{{n}{PAGE}...}
FIGPAGES=""
[ -f "$AUX" ] && FIGPAGES=$(grep -oE '\\newlabel\{fig:[^}]*\}\{\{[^}]*\}\{[0-9]+\}' "$AUX" 2>/dev/null \
  | grep -oE '\{[0-9]+\}$' | tr -d '{}' | sort -un)

TOTAL=$(gs -q -dNODISPLAY -dBATCH -dNOSAFER -c "($PDF) (r) file runpdfbegin pdfpagecount = quit" 2>/dev/null || echo 0)
case "$TOTAL" in ''|*[!0-9]*) TOTAL=0 ;; esac

# Figure pages first, then page 1, then a page from the middle and near the end.
CANDIDATES=$(printf '%s\n1\n' "$FIGPAGES")
if [ "$TOTAL" -gt 2 ]; then
  CANDIDATES=$(printf '%s\n%d\n%d\n' "$CANDIDATES" "$(( TOTAL / 2 ))" "$(( TOTAL - 1 ))")
fi

SEEN=""; N=0
for p in $CANDIDATES; do
  [ -n "$p" ] || continue
  case " $SEEN " in *" $p "*) continue ;; esac
  [ "$p" -ge 1 ] 2>/dev/null || continue
  [ "$TOTAL" -eq 0 ] || [ "$p" -le "$TOTAL" ] || continue
  SEEN="$SEEN $p"
  N=$((N+1)); [ "$N" -gt "$MAX" ] && break
  img="$OUT/page-$(printf '%03d' "$p").png"
  if gs -dNOPAUSE -dBATCH -dNOSAFER -sDEVICE=png16m -r75 \
        -dFirstPage="$p" -dLastPage="$p" -sOutputFile="$img" "$PDF" >/dev/null 2>&1; then
    why="content"
    printf '%s\n' "$FIGPAGES" | grep -qx "$p" && why="figure"
    printf 'LOOK\t%s\t%s\n' "$img" "$why"
  fi
done

# Textual smells that specifically show up as visible damage on the page.
if [ -f "$LOG" ]; then
  printf 'UNDEFINED_REFS\t%s\n' "$(grep -c 'undefined' "$LOG" 2>/dev/null | head -1)"
  printf 'OVERFULL_OVER_20PT\t%s\n' "$(grep -oE 'Overfull \\hbox \([0-9.]+pt' "$LOG" 2>/dev/null \
    | grep -oE '[0-9.]+' | awk '$1>20{c++} END{print (c+0)}')"
fi
printf 'RESULT=rendered %d page(s); READ THEM, do not just count them\n' "$N"
