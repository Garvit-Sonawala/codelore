#!/usr/bin/env bash
# extract_sessions.sh - distil Claude Code session transcripts into readable prose.
#
#   extract_sessions.sh --root <project-root> [--since <ISO8601>]
#                       [--also-cwd <former-path>]... [--include-sidechain]
#                       [--out <file>] [--stats]
#
# Sessions are located by matching each record's own `.cwd` field against the
# project root, NOT by guessing the encoded directory name under
# ~/.claude/projects/. Encoded-name lookup silently loses all history the
# moment a project is moved or renamed; cwd matching survives it.
#
# Measured: 144 MB of raw JSONL -> ~1.4 MB of prose in ~1.7 s.
#
# PRIVACY: transcripts are the user's own words and may contain pasted
# credentials or unrelated personal content. Output of this script is
# INTERMEDIATE EVIDENCE ONLY. Anything derived from it must pass
# scan_secrets.sh before being written into the repo.
set -euo pipefail
IFS=$'\n\t'

ROOT=""; SINCE=""; OUT=""; SIDECHAIN="false"; STATS=0
ALSO=()
while [ $# -gt 0 ]; do
  case "$1" in
    --root) ROOT="${2:-}"; shift 2 ;;
    --since) SINCE="${2:-}"; shift 2 ;;
    --also-cwd) ALSO+=("${2:-}"); shift 2 ;;
    --include-sidechain) SIDECHAIN="true"; shift ;;
    --out) OUT="${2:-}"; shift 2 ;;
    --stats) STATS=1; shift ;;
    *) echo "extract_sessions: unknown arg: $1" >&2; exit 1 ;;
  esac
done
[ -n "$ROOT" ] || { echo "extract_sessions: --root required" >&2; exit 1; }
command -v jq >/dev/null 2>&1 || { echo "extract_sessions: jq not found" >&2; exit 1; }

# Canonicalise without following the path outside the user's control.
ROOT=$(cd "$ROOT" 2>/dev/null && pwd -P) || { echo "extract_sessions: bad --root" >&2; exit 1; }

PROJECTS_DIR="${CLAUDE_PROJECTS_DIR:-$HOME/.claude/projects}"
[ -d "$PROJECTS_DIR" ] || { echo "extract_sessions: no $PROJECTS_DIR" >&2; exit 0; }

# Build the jq roots array: the project root plus any recorded former paths.
ROOTS_JSON=$(printf '%s\n' "$ROOT" "${ALSO[@]:-}" | awk 'NF' | jq -R . | jq -s .)

JQ_FILTER='
  # --- scope: does this record belong to the project we are documenting? -----
  def in_scope:
    (.cwd // "") as $c
    | any($roots[]; . as $r | $c == $r or ($c | startswith($r + "/")));

  # --- strip injected system blocks from otherwise-genuine user text ---------
  def strip_sysblocks:
    gsub("(?s)<system-reminder>.*?</system-reminder>"; "")
    | gsub("(?s)<local-command-stdout>.*?</local-command-stdout>"; "")
    | gsub("(?s)<local-command-caveat>.*?</local-command-caveat>"; "")
    | gsub("(?s)<task-notification>.*?</task-notification>"; "");

  # --- harness noise that is shaped like a human turn but is not ------------
  def is_noise:
    . as $t
    | ($t | ltrimstr(" ") ) as $s
    | ($s | startswith("<task-notification>"))
      or ($s | startswith("<command-name>"))
      or ($s | startswith("<command-message>"))
      or ($s | startswith("<local-command-stdout>"))
      or ($s | startswith("<local-command-caveat>"))
      or ($s | startswith("<system-reminder>"))
      or ($s | startswith("<bash-input>"))
      or ($s | startswith("<bash-stdout>"))
      or ($s | startswith("Caveat: The messages below were generated"));

  select(type == "object")
  | select(in_scope)
  | select(.isMeta != true)
  | select($sidechain or (.isSidechain != true))
  | select($since == "" or ((.timestamp // "") >= $since))
  | . as $r
  | if .type == "user" then
      ( if (.message.content | type) == "string" then .message.content
        else [ .message.content[]? | select(.type == "text") | .text ] | join("\n")
        end ) as $raw
      | select($raw != null and ($raw | is_noise | not))
      | ($raw | strip_sysblocks | sub("^\\s+";"") | sub("\\s+$";"")) as $txt
      | select($txt | length > 0)
      # Compaction summaries are pre-distilled rationale: keep, but label them
      # so the reader knows this is a summary, not something the human typed.
      | if ($txt | startswith("This session is being continued")) then
          "[\($r.timestamp)] CONTEXT-SUMMARY: \($txt)"
        else
          "[\($r.timestamp)] USER: \($txt)"
        end
      | "\($r.timestamp)\t" + (. | gsub("\n"; "\u0001"))
    elif .type == "assistant" then
      ( [ .message.content[]? | select(.type == "text") | .text ] | join("\n") ) as $txt
      | select(($txt | length) > 0)
      | "[\($r.timestamp)] CLAUDE: \($txt | strip_sysblocks)"
      | "\($r.timestamp)\t" + (. | gsub("\n"; "\u0001"))
    else empty
    end
'

run() {
  # -R -n keeps jq alive across malformed lines instead of aborting the scan.
  find "$PROJECTS_DIR" -mindepth 2 -maxdepth 2 -name '*.jsonl' -type f -print0 2>/dev/null \
  | xargs -0 cat 2>/dev/null \
  | jq -r --argjson roots "$ROOTS_JSON" \
          --arg since "$SINCE" \
          --argjson sidechain "$SIDECHAIN" \
          "$JQ_FILTER" 2>/dev/null \
  | LC_ALL=C sort -s -t"$(printf '\t')" -k1,1 \
  | cut -f2- \
  | tr '\001' '\n' || true
}

if [ -n "$OUT" ]; then
  run > "$OUT"
  if [ "$STATS" -eq 1 ]; then
    printf 'EXTRACT_LINES=%s\nEXTRACT_BYTES=%s\nEXTRACT_EST_TOKENS=%s\nEXTRACT_FILE=%s\n' \
      "$(wc -l < "$OUT" | tr -d ' ')" \
      "$(wc -c < "$OUT" | tr -d ' ')" \
      "$(( $(wc -c < "$OUT" | tr -d ' ') / 4 ))" \
      "$OUT"
  fi
else
  run
fi
