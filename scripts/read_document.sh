#!/usr/bin/env bash
# read_document.sh - make a large document cheap to read.
#
#   read_document.sh --file <doc> --out <dir> [--pages N-M]
#
# Reading a 51-page manual as page images costs tens of thousands of tokens, and
# extracting all of its text costs about the same. Neither is the win. The win is
# that text can be SLICED: you pay for an index, decide what matters, and read
# only that.
#
# This script writes one text file per page plus an index listing each page's
# headings and token cost. Read the index (cheap), then read the pages you need.
#
# Falls back through pdfplumber, pdftotext and markitdown, so it works with
# whatever is installed. markitdown also handles docx, pptx, xlsx and html.
set -u
IFS=$'\n\t'

FILE=""; OUT=""; PAGES=""
while [ $# -gt 0 ]; do
  case "$1" in
    --file) FILE="${2:-}"; shift 2 ;;
    --out) OUT="${2:-}"; shift 2 ;;
    --pages) PAGES="${2:-}"; shift 2 ;;
    *) echo "read_document: unknown arg: $1" >&2; exit 1 ;;
  esac
done
[ -n "$FILE" ] && [ -f "$FILE" ] || { echo "read_document: --file required" >&2; exit 1; }
[ -n "$OUT" ] || { echo "read_document: --out required" >&2; exit 1; }
mkdir -p "$OUT/pages"

case "$FILE" in
  *.pdf|*.PDF) ;;
  *)  # Everything else goes through markitdown as a single document.
      if command -v markitdown >/dev/null 2>&1; then
        markitdown "$FILE" > "$OUT/pages/page-001.txt" 2>/dev/null
        printf 'FORMAT\tsingle-file (markitdown)\n'
        printf 'PAGE\t1\t%s tokens\t%s\n' "$(( $(wc -c < "$OUT/pages/page-001.txt") / 4 ))" "$(basename "$FILE")"
        exit 0
      fi
      echo "read_document: markitdown not available for $FILE" >&2; exit 1 ;;
esac

python3 - "$FILE" "$OUT" "$PAGES" <<'PYEOF'
import sys, os, re
path, out, pages = sys.argv[1], sys.argv[2], sys.argv[3]

lo, hi = 1, 10**9
if pages:
    m = re.match(r'^(\d+)(?:-(\d+))?$', pages)
    if m:
        lo = int(m.group(1)); hi = int(m.group(2) or m.group(1))

texts = None
try:
    import pdfplumber
    with pdfplumber.open(path) as pdf:
        texts = [(i + 1, p.extract_text() or "") for i, p in enumerate(pdf.pages)]
except Exception:
    pass

if texts is None:
    # pdftotext writes form-feed separated pages, which is enough to split on.
    import subprocess, tempfile
    tmp = tempfile.mktemp()
    try:
        subprocess.run(["pdftotext", "-layout", path, tmp], check=True,
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        raw = open(tmp, encoding="utf-8", errors="replace").read()
        texts = [(i + 1, t) for i, t in enumerate(raw.split("\f"))]
        os.unlink(tmp)
    except Exception as e:
        print("read_document: no working PDF extractor:", e, file=sys.stderr)
        raise SystemExit(1)

# Running headers and footers repeat on most pages and tell the reader nothing.
# Find them by frequency and skip them, otherwise every index line reads the
# same and the index cannot be used to decide what is worth reading.
from collections import Counter
_freq = Counter()
for _n, _t in texts:
    for _ln in list(dict.fromkeys(l.strip() for l in _t.splitlines() if l.strip()))[:4]:
        _freq[_ln] += 1
_boiler = {l for l, c in _freq.items() if c > max(3, len(texts) * 0.3)}

def heading(t):
    lines = [l.strip() for l in t.splitlines() if l.strip() and l.strip() not in _boiler]
    # Prefer a numbered section heading anywhere on the page.
    for ln in lines:
        if re.match(r'^(\d+(\.\d+)*|Appendix\s+[A-Z]|[A-Z](\.\d+)+)\s+\S', ln) and len(ln) < 80:
            return ln[:72]
    # Otherwise a short title-cased line that is not a sentence.
    for ln in lines[:6]:
        if len(ln) < 60 and ln[:1].isupper() and not ln.endswith(('.', ',', ';')):
            return ln[:72]
    return (lines[0][:72] if lines else "(blank)")

total = 0
print("FORMAT\tper-page (%d pages)" % len(texts))
for n, t in texts:
    if not (lo <= n <= hi):
        continue
    fn = os.path.join(out, "pages", "page-%03d.txt" % n)
    open(fn, "w", encoding="utf-8").write(t)
    tok = len(t) // 4
    total += tok
    print("PAGE\t%d\t%d tokens\t%s" % (n, tok, heading(t)))
print("TOTAL\t%d tokens across %d pages" % (total, sum(1 for n, _ in texts if lo <= n <= hi)))
print("PAGES_DIR\t%s/pages" % out)
PYEOF
