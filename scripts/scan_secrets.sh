#!/usr/bin/env bash
# scan_secrets.sh - mandatory pre-write gate for project-doc.
#
# Scans a candidate output file for credential-shaped content BEFORE it is
# written into a repo that will be committed and pushed.
#
#   scan_secrets.sh --file <candidate> [--root <project-root>]
#
# Exit 0 = clean. Exit 2 = secrets found (caller MUST NOT write the file).
# Exit 1 = usage/internal error (fail closed: treat as "do not write").
#
# NEVER prints a matched value. Reports only line number + pattern name.
set -euo pipefail
IFS=$'\n\t'

FILE=""; ROOT=""
while [ $# -gt 0 ]; do
  case "$1" in
    --file) FILE="${2:-}"; shift 2 ;;
    --root) ROOT="${2:-}"; shift 2 ;;
    *) echo "unknown arg: $1" >&2; exit 1 ;;
  esac
done
[ -n "$FILE" ] && [ -f "$FILE" ] || { echo "scan_secrets: --file required and must exist" >&2; exit 1; }

FOUND=0
report() { printf 'SECRET_RISK\tline=%s\tpattern=%s\n' "$1" "$2"; FOUND=1; }

# --- 1. Known provider credential shapes -------------------------------------
# name<TAB>ERE. Values are never echoed.
while IFS=$'\t' read -r name pat; do
  [ -z "${name:-}" ] && continue
  while IFS=: read -r ln _; do
    [ -n "${ln:-}" ] && report "$ln" "$name"
  done < <(grep -nE "$pat" -- "$FILE" 2>/dev/null | cut -d: -f1 | sed 's/$/:/' || true)
done <<'PATTERNS'
aws-access-key	(A3T[A-Z0-9]|AKIA|ASIA|ABIA|ACCA)[A-Z0-9]{16}
google-api-key	AIza[0-9A-Za-z_-]{35}
github-token	(ghp|gho|ghu|ghs|ghr)_[A-Za-z0-9]{36,}|github_pat_[A-Za-z0-9_]{60,}
slack-token	xox[abposr]-[A-Za-z0-9-]{10,}
stripe-key	(sk|rk)_(live|test)_[A-Za-z0-9]{16,}
openai-key	sk-[A-Za-z0-9]{32,}
anthropic-key	sk-ant-[A-Za-z0-9_-]{20,}
private-key-block	-----BEGIN [A-Z ]*PRIVATE KEY-----
jwt	eyJ[A-Za-z0-9_-]{10,}\.eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}
supabase-service-role	service_role[^\n]{0,40}eyJ
slack-webhook	hooks\.slack\.com/services/[A-Za-z0-9/]{20,}
pg-conn-string	postgres(ql)?://[^:/@[:space:]]+:[^@[:space:]]+@
generic-url-cred	[a-z][a-z0-9+.-]*://[^:/@[:space:]]+:[^@[:space:]]{6,}@
PATTERNS

# --- 2. High-entropy assignment to a secret-ish key name ---------------------
while IFS=: read -r ln _; do
  [ -n "${ln:-}" ] && report "$ln" "assigned-secret-value"
done < <(grep -nEi '(secret|passwd|password|token|api[_-]?key|access[_-]?key|private[_-]?key|credential|auth[_-]?token)[[:space:]]*[:=][[:space:]]*["'"'"']?[A-Za-z0-9/+_-]{16,}' -- "$FILE" 2>/dev/null | cut -d: -f1 | sed 's/$/:/' || true)

# --- 3. Literal values lifted from the project's own .env files --------------
# The strongest check: if a real env value appears in the output, block it.
# Values are held in memory only and never printed.
if [ -n "$ROOT" ] && [ -d "$ROOT" ]; then
  while IFS= read -r envfile; do
    # .env.example / .env.sample / .env.template hold placeholders, not secrets.
    case "$envfile" in *.example|*.sample|*.template|*.dist) continue ;; esac
    while IFS= read -r line; do
      # Strip a trailing CR first. A CRLF .env (Windows-authored, or touched by
      # some editors) otherwise leaves the CR inside the value, so the literal
      # search below looks for "secret\r", never matches, and every real value
      # in that file sails straight through the scanner. Silent, and total.
      line="${line%$'\r'}"
      case "$line" in ''|'#'*) continue ;; esac
      val="${line#*=}"
      # Trim surrounding whitespace ("KEY = value") before unquoting.
      val="${val#"${val%%[![:space:]]*}"}"
      val="${val%"${val##*[![:space:]]}"}"
      val="${val%\"}"; val="${val#\"}"; val="${val%\'}"; val="${val#\'}"
      # Ignore short / obviously-placeholder values to avoid false positives.
      [ "${#val}" -ge 8 ] || continue
      case "$val" in
        your-*|YOUR_*|changeme|CHANGEME|xxx*|XXX*|'<'*|placeholder*|example*|todo*|TODO*) continue ;;
      esac
      if grep -qF -- "$val" "$FILE" 2>/dev/null; then
        ln=$(grep -nF -- "$val" "$FILE" 2>/dev/null | head -1 | cut -d: -f1)
        key="${line%%=*}"
        printf 'SECRET_RISK\tline=%s\tpattern=env-value-leak\tkey=%s\n' "${ln:-?}" "$key"
        FOUND=1
      fi
    done < "$envfile"
  # depth 4, not 2: a monorepo keeps secrets at packages/<name>/.env, which a
  # shallow scan never sees. Missing one of those means its values can be
  # copied into a document and committed.
  done < <(find "$ROOT" -maxdepth 4 -name '.env*' -type f \
             -not -path '*/node_modules/*' -not -path '*/.git/*' \
             -not -path '*/vendor/*' -not -path '*/venv/*' -not -path '*/.venv/*' \
             2>/dev/null || true)
fi

if [ "$FOUND" -ne 0 ]; then
  echo "RESULT=BLOCKED" >&2
  exit 2
fi
echo "RESULT=CLEAN"
exit 0
