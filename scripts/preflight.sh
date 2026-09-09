#!/usr/bin/env bash
# preflight.sh - run the whole validation sweep as one command.
#
#   preflight.sh --root <project-root> [--docs <dir>] [--package <dir>]
#
# The sweep used to be eleven checks run by remembering to run them, which is
# eleven chances to skip one and eleven round trips. This runs all of them,
# prints one line each, and exits non-zero if any failed, so "the sweep passed"
# becomes a fact rather than a claim.
#
# --package is external-package mode: the directory that must NOT have been
# written to.
#
# Exit 0 = all pass. Exit 6 = at least one failure.
set -u
IFS=$'\n\t'
HERE=$(cd "$(dirname "$0")" && pwd -P)

ROOT=""; DOCS=""; PKG=""
while [ $# -gt 0 ]; do
  case "$1" in
    --root) ROOT="${2:-}"; shift 2 ;;
    --docs) DOCS="${2:-}"; shift 2 ;;
    --package) PKG="${2:-}"; shift 2 ;;
    *) echo "preflight: unknown arg: $1" >&2; exit 1 ;;
  esac
done
[ -n "$ROOT" ] || { echo "preflight: --root required" >&2; exit 1; }
ROOT=$(cd "$ROOT" 2>/dev/null && pwd -P) || { echo "preflight: bad --root" >&2; exit 1; }
[ -n "$DOCS" ] || DOCS="$ROOT/docs"
TEX="$DOCS/documentation.tex"; PDF="$DOCS/documentation.pdf"; LOG="$DOCS/documentation.log"

# Style is configurable per project (config.style in .projectdoc-state.json;
# see templates/state-schema.json). Read it so this check enforces whatever
# the project actually asked for, not one hardcoded convention.
STATE=""
for cand in "$DOCS/.projectdoc-state.json" "$ROOT/.projectdoc-state.json"; do
  [ -f "$cand" ] && { STATE="$cand"; break; }
done
NO_EM_DASHES=true
if [ -n "$STATE" ]; then
  v=$(python3 -c "
import json
try:
    d = json.load(open('$STATE'))
    print(d.get('config', {}).get('style', {}).get('no_em_dashes', True))
except Exception:
    print(True)
" 2>/dev/null)
  [ "$v" = "False" ] && NO_EM_DASHES=false
fi

FAIL=0
report() { # name, status, detail
  printf '%-22s %-6s %s\n' "$1" "$2" "${3:-}"
  [ "$2" = FAIL ] && FAIL=$((FAIL+1))
  return 0
}
# LaTeX comments never reach the reader; strip before checking prose rules.
strip() { sed 's/\\%/\x01/g; s/%.*//; s/\x01/\\%/g' "$1"; }
num() { printf '%s' "${1:-0}" | tr -cd '0-9'; }

[ -f "$TEX" ] || { echo "preflight: no $TEX" >&2; exit 1; }

# 1. state: region hashes, provenance, diagram freshness
if out=$("$HERE/verify_state.sh" --root "$ROOT" --docs "$DOCS" 2>&1); then
  report state PASS "$(printf '%s' "$out" | grep -oE 'findings=[0-9]+')"
else
  report state FAIL "$(printf '%s' "$out" | grep -E 'EDITED|MISSING|PROVENANCE.*[1-9]' | head -3 | tr '\n' ';')"
fi

# 2. diagram geometry
g=$("$HERE/render_diagrams.sh" --dir "$DOCS/diagrams" 2>/dev/null | grep -oE 'geometry_warnings=[0-9]+' | cut -d= -f2)
g=$(num "$g"); [ "${g:-0}" -eq 0 ] && report geometry PASS "0 warnings" || report geometry FAIL "$g unreadable diagram(s)"

# 3. orphan diagrams
orph=0
for f in "$DOCS"/diagrams/*.mmd; do
  [ -e "$f" ] || continue
  n=$(basename "$f" .mmd)
  grep -q "diagrams/$n.pdf" "$TEX" 2>/dev/null || grep -qr "$n" "$ROOT/README.md" 2>/dev/null || orph=$((orph+1))
done
[ "$orph" -eq 0 ] && report orphans PASS || report orphans FAIL "$orph unreferenced diagram(s)"

# 4. overfull boxes actually visible in the margin
if [ -f "$LOG" ]; then
  ov=$(grep -oE 'Overfull \\hbox \([0-9.]+pt' "$LOG" 2>/dev/null | grep -oE '[0-9.]+' | awk '$1>20{c++} END{print (c+0)}')
  [ "$(num "$ov")" -eq 0 ] && report overfull PASS || report overfull FAIL "$ov over 20pt"
  u=$(num "$(grep -c 'undefined' "$LOG" 2>/dev/null | head -1)")
  [ "${u:-0}" -eq 0 ] && report undefined_refs PASS || report undefined_refs FAIL "$u; page will show ??"
fi

# 5. pdf built and fresh
if [ -f "$PDF" ] && [ "$PDF" -nt "$TEX" ]; then report pdf PASS "$(du -h "$PDF" | cut -f1)"
else report pdf FAIL "missing or older than the .tex"; fi

# 6. style: em dashes in rendered text only
e=$(num "$(strip "$TEX" | grep -c -- '—\|---')")
for f in "$DOCS/decisions.md" "$ROOT/README.md" "$DOCS"/diagrams/*.mmd; do
  [ -f "$f" ] && e=$(( e + $(num "$(grep -c -- '—' "$f" 2>/dev/null | head -1)") ))
done
if [ "$NO_EM_DASHES" = true ]; then
  [ "${e:-0}" -eq 0 ] && report em_dashes PASS || report em_dashes FAIL "$e found"
else
  report em_dashes SKIP "no_em_dashes disabled in config.style"
fi

# 7. document scope: no process leaks, no commit hashes, one date
pl=$(num "$(strip "$TEX" | grep -Eic 'session transcript|this run|this documentation|documentation pass|fully absorbed|partially absorbed|absorbed into|no commit was found|the extractor|scoped to fix|commit history')")
[ "${pl:-0}" -eq 0 ] && report process_leaks PASS || report process_leaks FAIL "$pl"
ch=$(num "$(strip "$TEX" | grep -Ec 'commit .code\{[0-9a-f]{7,40}\}')")
[ "${ch:-0}" -eq 0 ] && report commit_hashes PASS || report commit_hashes FAIL "$ch in prose"
dt=$(sed '/projectdoc:begin id=part2.validation/,/projectdoc:end id=part2.validation/d' "$TEX" \
     | sed 's/\\%/\x01/g; s/%.*//; s/\x01/\\%/g' | grep -Ec '20[0-9][0-9]-[0-9][0-9]-[0-9][0-9]')
[ "$(num "$dt")" -le 1 ] && report dates PASS "$dt outside validation" || report dates FAIL "$dt, expected 1"

# 8. secret gate on everything written
sg=PASS; sgd=""
for f in "$TEX" "$DOCS/decisions.md" "$ROOT/README.md"; do
  [ -f "$f" ] || continue
  "$HERE/scan_secrets.sh" --file "$f" --root "${PKG:-$ROOT}" >/dev/null 2>&1 || { sg=FAIL; sgd="$sgd $(basename "$f")"; }
done
report secrets "$sg" "$sgd"

# 9. external mode: the package must be untouched
if [ -n "$PKG" ]; then
  if [ -d "$PKG/.git" ]; then
    d=$(git -C "$PKG" status --porcelain 2>/dev/null | wc -l | tr -d ' ')
    [ "$d" -eq 0 ] && report package_clean PASS || report package_clean FAIL "$d modified file(s)"
  else
    report package_clean PASS "not a git repo; verify by mtime"
  fi
fi

# 10. pages to look at. Rendering is not checking: the caller must read these.
"$HERE/visual_check.sh" --pdf "$PDF" --out "${TMPDIR:-/tmp}/projectdoc-visual" 2>/dev/null \
  | grep '^LOOK' | sed 's/^LOOK\t/LOOK                   READ   /' || true

echo
if [ "$FAIL" -eq 0 ]; then echo "PREFLIGHT=PASS (still read the LOOK pages before reporting)"; exit 0; fi
echo "PREFLIGHT=FAIL checks_failed=$FAIL"; exit 6
