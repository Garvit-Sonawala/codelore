#!/usr/bin/env bash
# render_diagrams.sh - render Mermaid sources to PDF (for LaTeX) and SVG (for web).
#
#   render_diagrams.sh --dir <docs/diagrams> [--force]
#
# Why PDF and not SVG for the LaTeX doc: pdflatex cannot read SVG. The `svg`
# LaTeX package can, but only by shelling out to Inkscape with --shell-escape,
# which is both an extra dependency and an arbitrary-code-execution surface we
# refuse to enable. mmdc emits PDF directly; pdflatex embeds it as vector art.
#
# --pdfFit is MANDATORY: without it mmdc emits a full US Letter page (612x792pt)
# with the diagram floating inside, so \includegraphics embeds a mostly-blank
# slab. With it, the page is cropped to the diagram's true bounds.
#
# SECURITY:
#   * No --iconPacks: that flag makes mermaid-cli fetch icon sets over the
#     network at render time. Rendering stays fully offline.
#   * mermaid securityLevel=strict (see config below) disables click handlers
#     and raw HTML in diagram labels.
#   * Only *.mmd directly inside --dir are rendered; no recursion, no symlinks.
set -u
IFS=$'\n\t'

DIR=""; FORCE=0
while [ $# -gt 0 ]; do
  case "$1" in
    --dir) DIR="${2:-}"; shift 2 ;;
    --force) FORCE=1; shift ;;
    *) echo "render_diagrams: unknown arg: $1" >&2; exit 1 ;;
  esac
done
[ -n "$DIR" ] || { echo "render_diagrams: --dir required" >&2; exit 1; }
DIR=$(cd "$DIR" 2>/dev/null && pwd -P) || { echo "render_diagrams: bad --dir" >&2; exit 1; }

if ! command -v mmdc >/dev/null 2>&1; then
  cat >&2 <<'MSG'
RESULT=MMDC_MISSING
mermaid-cli is not installed, so diagrams cannot be rasterised.
The .mmd sources and the README mermaid fences are still valid (GitHub renders
them natively). The LaTeX document will show a boxed placeholder listing the
diagram source instead of the picture.
To enable rendering:  npm install -g @mermaid-js/mermaid-cli
MSG
  exit 3
fi

# Config files live OUTSIDE the repo: anything written into $DIR gets committed.
WORK="${TMPDIR:-/tmp}/projectdoc-mermaid"
mkdir -p "$WORK"
CFG="$WORK/mermaid-config.json"
[ -f "$CFG" ] || cat > "$CFG" <<'JSON'
{
  "securityLevel": "strict",
  "theme": "neutral",
  "flowchart": { "curve": "basis", "useMaxWidth": false },
  "sequence": { "useMaxWidth": false },
  "themeVariables": { "fontFamily": "Helvetica, Arial, sans-serif", "fontSize": "14px" }
}
JSON

# Puppeteer sandbox fallback. Not needed on a normal macOS desktop (verified),
# but required in containers and some hardened setups.
PCFG="$WORK/puppeteer-config.json"
[ -f "$PCFG" ] || printf '{ "args": ["--no-sandbox", "--disable-setuid-sandbox"] }\n' > "$PCFG"

# Geometry is reported for EVERY diagram, including ones skipped as unchanged.
# Otherwise a bad diagram rendered by an earlier run is never flagged again --
# the warning only ever fires on the run that happened to re-render it.
geom_report() { # $1 = basename without extension, $2 = display name, $3 = status word
  local geom
  geom=$(python3 - "$1.pdf" "$1.mmd" <<'PYGEOM'
import re, sys
try:
    d = open(sys.argv[1], 'rb').read()
except OSError:
    print("? ? ? UNKNOWN"); raise SystemExit
m = re.search(rb'/MediaBox\s*\[([^\]]*)\]', d)
if not m: print("? ? ? UNKNOWN"); raise SystemExit
x0, y0, x1, y1 = (float(v) for v in m.group(1).split())
w, h = x1 - x0, y1 - y0
TW, TH = 449.5, 697.0          # a4paper, margin=2.6cm
scale = min(1.0, TW / w, (0.78 * TH) / h)
flags = []
if h / w > 1.6:  flags.append("TOO_TALL")
if scale < 0.5:  flags.append("TOO_LARGE")

# Fitting the page is not the same as being readable. A diagram can sit well
# within the width and height bounds and still be unreadable because it packs
# too many boxes into that space: 12 entities across 450pt leaves 37pt each,
# which renders as illegible smudges. Measure placed width per labelled node.
try:
    src = open(sys.argv[2], encoding="utf-8").read()
    import re as _re
    nodes = len(set(_re.findall(r'^\s*([A-Za-z0-9_]+)\s*[\[\({]', src, _re.M)))
    nodes = max(nodes, len(_re.findall(r'^\s+[A-Z_]+\s*\{', src, _re.M)))
    nodes = max(nodes, len(_re.findall(r'^\s*participant\s', src, _re.M)))
    # An erDiagram entity is a table of attribute rows, not a single label, so
    # it needs far more width per node than a flowchart box before its text
    # becomes readable. One threshold for both under-reports ER diagrams.
    limit = 90 if src.lstrip().startswith("erDiagram") else 55
    if nodes and (w * scale) / nodes < limit:
        flags.append("TOO_DENSE")
except OSError:
    pass
print(f"{w:.0f} {h:.0f} {scale:.2f} {','.join(flags) or 'OK'}")
PYGEOM
)
  # NB: IFS is \n\t here, so split on spaces explicitly.
  IFS=' ' read -r gw gh gscale gflags <<< "${geom:-? ? ? UNKNOWN}"
  printf '%s\t%s\t%spt x %spt\tscale=%s\t%s\n' "$3" "$2" "$gw" "$gh" "$gscale" "$gflags"
  if [ "${gflags:-OK}" != "OK" ] && [ "${gflags:-OK}" != "UNKNOWN" ]; then
    printf 'GEOMETRY_WARNING\t%s\t%s\tthis diagram will be unreadable in the PDF: restructure it (split it, drop detail, or use `flowchart LR` for a long linear pipeline) rather than shipping it\n' "$2" "$gflags"
    WARN=$((WARN+1))
  fi
}

OK=0; FAIL=0; SKIP=0; WARN=0
shopt -s nullglob
for src in "$DIR"/*.mmd; do
  [ -f "$src" ] || continue
  [ -L "$src" ] && { echo "SKIP_SYMLINK\t$(basename -- "$src")"; continue; }
  base="${src%.mmd}"
  name=$(basename -- "$base")

  if [ "$FORCE" -eq 0 ] && [ -f "$base.pdf" ] && [ "$base.pdf" -nt "$src" ] \
     && [ -f "$base.svg" ] && [ "$base.svg" -nt "$src" ]; then
    geom_report "$base" "$name" "SKIP_UNCHANGED"; SKIP=$((SKIP+1)); continue
  fi

  render() { # $1 = output path, $2... = extra flags
    local out="$1"; shift
    if mmdc -i "$src" -o "$out" -c "$CFG" -q "$@" >/dev/null 2>&1; then return 0; fi
    # Retry once with an explicit no-sandbox Chromium config.
    mmdc -i "$src" -o "$out" -c "$CFG" -p "$PCFG" -q "$@" >/dev/null 2>&1
  }

  pdf_ok=0; svg_ok=0
  render "$base.pdf" --pdfFit && pdf_ok=1
  render "$base.svg"           && svg_ok=1

  if [ "$pdf_ok" -eq 1 ] && [ "$svg_ok" -eq 1 ]; then
    geom_report "$base" "$name" "RENDERED"
    OK=$((OK+1))
  else
    printf 'FAILED\t%s\tpdf=%s svg=%s\n' "$name" "$pdf_ok" "$svg_ok"
    FAIL=$((FAIL+1))
  fi
done

printf 'RESULT=%s rendered=%d failed=%d skipped=%d geometry_warnings=%d\n' \
  "$([ "$FAIL" -eq 0 ] && echo OK || echo PARTIAL)" "$OK" "$FAIL" "$SKIP" "$WARN"
[ "$FAIL" -eq 0 ] || exit 4
exit 0
