#!/usr/bin/env bash
# verify_state.sh - check the promises the skill makes but cannot otherwise keep.
#
#   verify_state.sh --root <project-root> [--docs <dir>]
#
# Three rules in SKILL.md are load-bearing and were, until now, enforced only by
# the model remembering to follow them:
#
#   1. Region hashes. "If a region no longer matches its stored hash, a human
#      edited it, so leave it alone." This is the promise that makes it safe to
#      hand-edit a generated document. Enforced by nothing, it silently fails
#      the first time it is forgotten, and the user loses work.
#   2. Provenance. Every commit id in decisions.md must resolve. A fabricated
#      hash already shipped once.
#   3. Diagram freshness. Which diagrams changed since the last run.
#
# Exit 0 = nothing to report. Exit 5 = findings the caller must act on.
set -u
IFS=$'\n\t'

ROOT=""; DOCS=""; UPDATE=0
while [ $# -gt 0 ]; do
  case "$1" in
    --root) ROOT="${2:-}"; shift 2 ;;
    --docs) DOCS="${2:-}"; shift 2 ;;
    --update) UPDATE=1; shift ;;
    *) echo "verify_state: unknown arg: $1" >&2; exit 1 ;;
  esac
done
[ -n "$ROOT" ] || { echo "verify_state: --root required" >&2; exit 1; }
ROOT=$(cd "$ROOT" 2>/dev/null && pwd -P) || { echo "verify_state: bad --root" >&2; exit 1; }
[ -n "$DOCS" ] || DOCS="$ROOT/docs"

python3 - "$ROOT" "$DOCS" "$UPDATE" <<'PYEOF'
import sys, os, re, json, hashlib, subprocess

root, docs, update = sys.argv[1], sys.argv[2], sys.argv[3] == "1"

# The state file lives beside the docs in external mode, at the root otherwise.
state_path = None
for cand in (os.path.join(docs, ".projectdoc-state.json"),
             os.path.join(root, ".projectdoc-state.json")):
    if os.path.exists(cand):
        state_path = cand; break
if not state_path:
    print("SKIP\tno .projectdoc-state.json, nothing to verify against")
    raise SystemExit(0)

state = json.load(open(state_path))
findings = 0

def h(text):
    return hashlib.sha256(text.encode()).hexdigest()[:16]

# --- 1. region hashes ------------------------------------------------------
sources = [os.path.join(docs, "documentation.tex"),
           os.path.join(docs, "documentation.md"),
           os.path.join(root, "README.md"),
           os.path.join(docs, "README.md")]
found = {}
any_source = False
for src in sources:
    if not os.path.exists(src):
        continue
    any_source = True
    body = open(src, encoding="utf-8").read()
    # LaTeX uses "%" comments, Markdown uses "<!-- -->"; both carry the markers.
    for pat in (r"% >>> projectdoc:begin id=(\S+?)( manual)?\n(.*?)% <<< projectdoc:end id=\1",
                r"<!-- projectdoc:begin id=(\S+?)( manual)? -->\n(.*?)<!-- projectdoc:end id=\1 -->"):
        for m in re.finditer(pat, body, re.S):
            found[m.group(1)] = (h(m.group(3)), bool(m.group(2)))
if any_source:
    stored = state.get("regions", {})
    if update:
        state["regions"] = {rid: {"hash": cur, "manual": man,
                                  "last_written": state.get("last_run_at", "")}
                            for rid, (cur, man) in found.items()}
        json.dump(state, open(state_path, "w"), indent=2)
        print("REBASELINE\t%d region hashes rewritten by this script" % len(found))
        raise SystemExit(0)
    for rid, (cur, manual) in sorted(found.items()):
        rec = stored.get(rid)
        if rec is None:
            print("REGION\t%s\tNEW\tnot in state; will be written" % rid)
        elif rec.get("manual") or manual:
            print("REGION\t%s\tFROZEN\tmarked manual, must not be rewritten" % rid)
        elif rec.get("hash") != cur:
            print("REGION\t%s\tEDITED BY HAND\tstored=%s current=%s; DO NOT REWRITE"
                  % (rid, rec.get("hash"), cur)); findings += 1
        else:
            print("REGION\t%s\tunchanged" % rid)
    for rid in sorted(set(stored) - set(found)):
        print("REGION\t%s\tMISSING\tin state but not in the document" % rid); findings += 1
else:
    print("SKIP\tno region-bearing files found under %s" % docs)

# --- 2. provenance ---------------------------------------------------------
dec = os.path.join(docs, "decisions.md")
if os.path.exists(dec):
    text = open(dec, encoding="utf-8").read()
    is_git = subprocess.run(["git", "-C", root, "rev-parse", "--is-inside-work-tree"],
                            capture_output=True).returncode == 0
    bad = 0
    for sha in sorted(set(re.findall(r"src=commit:(\S+?)\s*-->", text))):
        if not re.fullmatch(r"[0-9a-f]{7,40}", sha):
            print("PROVENANCE\tcommit:%s\tNOT A HASH" % sha); bad += 1; continue
        if is_git and subprocess.run(["git", "-C", root, "cat-file", "-e", sha + "^{commit}"],
                                     capture_output=True).returncode != 0:
            print("PROVENANCE\tcommit:%s\tDOES NOT RESOLVE" % sha); bad += 1
    real = set()
    projdir = os.path.expanduser("~/.claude/projects")
    if os.path.isdir(projdir):
        for d in os.listdir(projdir):
            for f in os.listdir(os.path.join(projdir, d)):
                if f.endswith(".jsonl"):
                    real.add(f[:-6]); real.add(f[:8])
    for sid in sorted(set(re.findall(r"src=session:([0-9a-fA-F-]+)", text))):
        if sid not in real and sid[:8] not in {r[:8] for r in real}:
            print("PROVENANCE\tsession:%s\tNOT A KNOWN SESSION ID" % sid); bad += 1
    findings += bad
    print("PROVENANCE\t%d citation problem(s)" % bad)

# --- 3. diagram freshness --------------------------------------------------
for d in state.get("diagrams", []):
    src = os.path.join(docs, os.path.basename(os.path.dirname(d["source"])),
                       os.path.basename(d["source"]))
    if not os.path.exists(src):
        src = os.path.join(root, d["source"])
    if not os.path.exists(src):
        print("DIAGRAM\t%s\tMISSING" % d["source"]); findings += 1; continue
    cur = hashlib.sha256(open(src, "rb").read()).hexdigest()[:16]
    print("DIAGRAM\t%s\t%s" % (d["source"], "unchanged" if cur == d.get("hash") else "CHANGED since last run"))

print("RESULT=%s findings=%d" % ("OK" if findings == 0 else "ACTION NEEDED", findings))
raise SystemExit(0 if findings == 0 else 5)
PYEOF
