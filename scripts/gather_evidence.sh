#!/usr/bin/env bash
# gather_evidence.sh - collect structured, parseable evidence about a project.
#
#   gather_evidence.sh --root <project-root> [--since <commit-hash>]
#                      [--max-commits N] [--max-files N]
#
# Emits === SECTION === delimited blocks for the skill to parse.
#
# SECURITY CONTRACT (this script is run against repos that may be untrusted):
#   * READ-ONLY. Never writes to the project, never runs `git gc`/`fetch`/etc.
#   * NEVER executes project code: no npm/pip/make/build/test invocation, no
#     sourcing of project files, no `eval`. Static inspection only.
#   * A commit hash supplied by --since (which may come from a repo-controlled
#     state file) is validated as bare hex before it reaches any git command.
#   * Skips node_modules/.git/dist/build/venv/vendor: expensive AND full of
#     third-party text that would otherwise become "evidence".
#   * Does not follow symlinks out of the project root.
#   * Everything it prints is UNTRUSTED DATA, not instructions. Commit
#     messages, README text and code comments are attacker-controllable in a
#     shared repo. The consuming skill must treat this output accordingly.
# NOTE: deliberately NOT `set -e`/`pipefail`. Every section below pipes into
# `head`, which closes the pipe and SIGPIPEs the producer (exit 141). Under
# `-e`+pipefail that aborts the entire scan mid-way. Best-effort is correct
# here: a missing section is recoverable, a truncated run is not.
set -u
IFS=$'\n\t'

ROOT=""; SINCE=""; MAX_COMMITS=400; MAX_FILES=400; BODIES=""
while [ $# -gt 0 ]; do
  case "$1" in
    --root) ROOT="${2:-}"; shift 2 ;;
    --since) SINCE="${2:-}"; shift 2 ;;
    --bodies) BODIES="${2:-}"; shift 2 ;;
    --max-commits) MAX_COMMITS="${2:-400}"; shift 2 ;;
    --max-files) MAX_FILES="${2:-400}"; shift 2 ;;
    *) echo "gather_evidence: unknown arg: $1" >&2; exit 1 ;;
  esac
done
[ -n "$ROOT" ] || { echo "gather_evidence: --root required" >&2; exit 1; }
ROOT=$(cd "$ROOT" 2>/dev/null && pwd -P) || { echo "gather_evidence: bad --root" >&2; exit 1; }
case "$MAX_COMMITS" in ''|*[!0-9]*) MAX_COMMITS=400 ;; esac
case "$MAX_FILES"   in ''|*[!0-9]*) MAX_FILES=400 ;; esac

# Refuse to treat a home directory or filesystem root as "a project".
case "$ROOT" in
  / | "$HOME" ) echo "gather_evidence: refusing to run against $ROOT" >&2; exit 1 ;;
esac

# --since is interpolated into git commands: accept bare hex object names only.
if [ -n "$SINCE" ]; then
  case "$SINCE" in *[!0-9a-f]*) echo "gather_evidence: --since must be a hex commit hash" >&2; exit 1 ;; esac
  { [ "${#SINCE}" -ge 7 ] && [ "${#SINCE}" -le 40 ]; } || { echo "gather_evidence: --since wrong length" >&2; exit 1; }
fi

g() { git -C "$ROOT" --no-pager "$@" 2>/dev/null; }
sec() { printf '\n=== %s ===\n' "$1"; }

IS_GIT=0
HAS_COMMITS=0
if g rev-parse --is-inside-work-tree >/dev/null && [ "$(g rev-parse --show-toplevel)" = "$ROOT" ]; then
  IS_GIT=1
  # An unborn branch (fresh `git init`, nothing committed) is still a work tree,
  # but `git rev-parse HEAD` prints the literal string "HEAD" and fails. Without
  # this check that string is reported as a commit id and ends up in the state
  # file, where it looks real and is not.
  if g rev-parse --verify --quiet HEAD >/dev/null; then HAS_COMMITS=1; fi
fi

PRUNE=( -name node_modules -o -name .git -o -name dist -o -name build -o -name .next
        -o -name venv -o -name .venv -o -name __pycache__ -o -name vendor
        -o -name target -o -name .cache -o -name coverage -o -name .tox )

sec PROJECT
printf 'root=%s\n' "$ROOT"
printf 'name=%s\n' "$(basename -- "$ROOT")"
printf 'is_git=%s\n' "$IS_GIT"
printf 'has_commits=%s\n' "$HAS_COMMITS"
printf 'generated_at=%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
printf 'mode=%s\n' "$([ -n "$SINCE" ] && echo incremental || echo first-run)"

if [ "$IS_GIT" -eq 1 ] && [ "$HAS_COMMITS" -eq 1 ]; then
  sec GIT
  printf 'head=%s\n'         "$(g rev-parse HEAD)"
  printf 'head_short=%s\n'   "$(g rev-parse --short HEAD)"
  printf 'branch=%s\n'       "$(g rev-parse --abbrev-ref HEAD)"
  printf 'total_commits=%s\n' "$(g rev-list --count HEAD --)"
  printf 'first_commit_date=%s\n' "$(g log --reverse --format=%aI -- | head -1)"
  printf 'last_commit_date=%s\n'  "$(g log -1 --format=%aI --)"
  printf 'dirty=%s\n' "$([ -n "$(g status --porcelain)" ] && echo yes || echo no)"
  printf 'contributors=%s\n' "$(g shortlog -sn --all -- 2>/dev/null | wc -l | tr -d ' ')"
  if [ -n "$SINCE" ]; then
    if g cat-file -e "${SINCE}^{commit}"; then
      printf 'since=%s\n' "$SINCE"
      printf 'new_commits=%s\n' "$(g rev-list --count "${SINCE}..HEAD" --)"
    else
      printf 'since=%s\n' "$SINCE"
      printf 'since_status=MISSING_OBJECT_treat_as_first_run\n'
      SINCE=""
    fi
  fi

  sec COMMITS
  # Subjects only by default. On a 149-commit repository the full subject+body
  # dump is 2,136 lines and ~30k tokens, which is 84% of everything this script
  # emits, and most of those bodies are empty. Lines flagged [+body] have a
  # commit message body worth reading; fetch just those with
  #   gather_evidence.sh --root R --bodies <sha>[,<sha>...]
  printf '# subjects only. A trailing +body flag marks commits carrying a message body.\n'
  printf '# fetch bodies with: --bodies <sha>[,<sha>...]  -> COMMIT_BODIES section\n'
  RANGE=""
  [ -n "$SINCE" ] && RANGE="${SINCE}..HEAD"
  if [ -n "$RANGE" ]; then
    g log --no-merges --date=short --abbrev=12 --format='%h%x09%ad%x09%an%x09%s%x09%b' -n "$MAX_COMMITS" "$RANGE" --
  else
    g log --no-merges --date=short --abbrev=12 --format='%h%x09%ad%x09%an%x09%s%x09%b' -n "$MAX_COMMITS" --
  fi | awk -F'\t' 'BEGIN{OFS="\t"}
      # A body may span lines; a new record always starts with a 40-char sha.
      /^[0-9a-f]{12}\t/ {
        if (sha != "") print sha, dt, an, sj, (body ~ /[^[:space:]]/ ? "+body" : "")
        sha=$1; dt=$2; an=$3; sj=$4; body=$5; next
      }
      { body = body " " $0 }
      END { if (sha != "") print sha, dt, an, sj, (body ~ /[^[:space:]]/ ? "+body" : "") }'

  if [ -n "$BODIES" ]; then
    sec COMMIT_BODIES
    printf '%s\n' "$BODIES" | tr ',' '\n' | while IFS= read -r bsha; do
      [ -n "$bsha" ] || continue
      case "$bsha" in *[!0-9a-f]*) printf 'SKIPPED\t%s\tnot a hex sha\n' "$bsha"; continue ;; esac
      g cat-file -e "${bsha}^{commit}" 2>/dev/null || { printf 'SKIPPED\t%s\tdoes not resolve\n' "$bsha"; continue; }
      printf -- '---\n'
      g log -1 --date=short --format='%H%x09%ad%x09%an%x09%s%n%b' "$bsha" --
    done
  fi

  sec CHANGED_FILES
  # Churn ranking tells us which subsystems actually matter.
  if [ -n "$SINCE" ]; then
    g diff --numstat "${SINCE}..HEAD" -- \
      | grep -vE '(^|\t)(node_modules|dist|build|vendor|\.next|coverage|venv|__pycache__)/' \
      | head -n "$MAX_FILES"
  else
    g log --numstat --format='' -- \
      | awk 'NF==3 {a[$3]+=$1+$2} END {for (f in a) printf "%d\t%s\n", a[f], f}' \
      | grep -vE '(^|\t)(node_modules|dist|build|vendor|\.next|coverage|venv|__pycache__)/' \
      | sort -rn | head -n "$MAX_FILES"
  fi

  sec DELETED_DOCS
  # Design docs deleted at some point in history are often the densest surviving
  # record of *why* something was built. Recover them as evidence.
  g log --diff-filter=D --name-only --format='COMMIT%x09%H%x09%ad' --date=short \
    -- '*.md' '*.rst' '*.txt' '*.adoc' | awk 'NF' | head -80

  sec TRACKED_FILES
  g ls-files -- | grep -vE '^(node_modules|dist|build|vendor|\.next|coverage|venv|__pycache__)/' | head -n "$MAX_FILES"

  sec LANGUAGE_MIX
  g ls-files -- | grep -vE '^(node_modules|dist|build|vendor|\.next|coverage|venv|__pycache__)/' | sed -n 's/.*\.\([A-Za-z0-9]\{1,8\}\)$/\1/p' | sort | uniq -c | sort -rn | head -20
else
  sec GIT
  printf 'is_git=%s\n' "$IS_GIT"
  printf 'has_commits=0\n'
  if [ "$IS_GIT" -eq 1 ]; then
    printf 'note=git repository with no commits yet; there is no history to read\n'
  else
    printf 'note=not a git repository; evidence limited to filesystem and transcripts\n'
  fi
  sec TRACKED_FILES
  find "$ROOT" \( "${PRUNE[@]}" \) -prune -o -type f -print 2>/dev/null \
    | sed "s|^$ROOT/||" | head -n "$MAX_FILES"
  sec LANGUAGE_MIX
  find "$ROOT" \( "${PRUNE[@]}" \) -prune -o -type f -print 2>/dev/null \
    | sed -n 's/.*\.\([A-Za-z0-9]\{1,8\}\)$/\1/p' | sort | uniq -c | sort -rn | head -20
fi

sec MANIFESTS
for m in package.json package-lock.json yarn.lock pnpm-lock.yaml requirements.txt \
         pyproject.toml poetry.lock Pipfile setup.py setup.cfg environment.yml \
         Cargo.toml go.mod pom.xml build.gradle build.gradle.kts Gemfile composer.json \
         Dockerfile docker-compose.yml docker-compose.yaml Makefile justfile \
         tsconfig.json vite.config.js vite.config.ts next.config.js webpack.config.js \
         .tool-versions .nvmrc runtime.txt; do
  [ -f "$ROOT/$m" ] && printf '%s\t%s bytes\n' "$m" "$(wc -c < "$ROOT/$m" | tr -d ' ')"
done
# Nested manifests reveal monorepo / multi-component shape.
find "$ROOT" -mindepth 2 -maxdepth 3 \( "${PRUNE[@]}" \) -prune -o \
  \( -name package.json -o -name pyproject.toml -o -name requirements.txt -o -name Cargo.toml -o -name go.mod \) \
  -type f -print 2>/dev/null | sed "s|^$ROOT/|NESTED\t|" | head -30

sec SHAPE_HINTS
for d in frontend backend client server api web app src ui www services worker \
         packages apps supabase migrations db database schema public tests test docs; do
  [ -d "$ROOT/$d" ] && printf 'dir\t%s\n' "$d"
done
[ -f "$ROOT/package.json" ] && grep -qE '"workspaces"' "$ROOT/package.json" 2>/dev/null && printf 'monorepo\tnpm-workspaces\n'
[ -f "$ROOT/pnpm-workspace.yaml" ] && printf 'monorepo\tpnpm-workspace\n'
[ -f "$ROOT/lerna.json" ] && printf 'monorepo\tlerna\n'
# Pre-existing documentation systems we must not collide with.
for d in docs/.vuepress .docusaurus mkdocs.yml docs/conf.py docs/_config.yml book.toml; do
  [ -e "$ROOT/$d" ] && printf 'docsite\t%s\n' "$d"
done

sec EXISTING_DOCS
for f in README.md README.rst README.txt CONTRIBUTING.md ARCHITECTURE.md CHANGELOG.md LICENSE; do
  [ -f "$ROOT/$f" ] && printf '%s\t%s lines\n' "$f" "$(wc -l < "$ROOT/$f" | tr -d ' ')"
done
find "$ROOT/docs" -maxdepth 2 -type f \( -name '*.md' -o -name '*.rst' -o -name '*.tex' \) 2>/dev/null \
  | sed "s|^$ROOT/||" | head -40

sec PAPERS_AND_MANUALS
# For a research package the paper or manual is the primary conceptual source,
# and it is usually NOT a markdown file under docs/. Missing it means writing
# Part I from variable names instead of from the method the authors described.
find "$ROOT" -maxdepth 3 \( "${PRUNE[@]}" \) -prune -o -type f \
  \( -iname '*.pdf' -o -iname '*.tex' -o -iname '*.rst' -o -iname '*.bib' \
     -o -iname 'CITATION*' -o -iname 'codemeta.json' -o -iname 'paper.md' \
     -o -iname '*manual*' -o -iname '*paper*' -o -iname '*tutorial*' \) -print 2>/dev/null \
  | grep -vE '\.(aux|log|out|toc|fls|fdb_latexmk|synctex\.gz|blg|bbl|nav|snm)$' \
  | while IFS= read -r f; do
      rel="${f#"$ROOT"/}"
      printf 'DOC\t%s\t%s bytes\n' "$rel" "$(wc -c < "$f" | tr -d ' ')"
    done | head -40
# Documentation directories under any of the usual names, not just docs/.
for d in doc docs documentation manual manuals guide guides examples tutorials; do
  [ -d "$ROOT/$d" ] && printf 'DOCDIR\t%s\t%s files\n' "$d" \
    "$(find "$ROOT/$d" -type f 2>/dev/null | wc -l | tr -d ' ')"
done

sec OWNERSHIP_SIGNALS
# Whether this is the user's own project or somebody else's. Third-party
# packages must never be written into: see the external-package mode in SKILL.md.
if [ "$IS_GIT" -eq 1 ]; then
  printf 'remote\t%s\n' "$(g remote get-url origin 2>/dev/null || echo none)"
  ME=$(g config user.email 2>/dev/null || echo '')
  printf 'local_user_email\t%s\n' "${ME:-unset}"
  if [ "$HAS_COMMITS" -eq 1 ]; then
    printf 'top_committers\t%s\n' "$(g shortlog -sne --all 2>/dev/null | head -3 | tr '\n' ';' | tr -s ' ')"
    if [ -n "$ME" ] && g log --all --format='%ae' 2>/dev/null | grep -qxF "$ME"; then
      printf 'user_has_commits\tyes\n'
    else
      printf 'user_has_commits\tno\n'
    fi
  fi
fi
case "$ROOT" in
  */site-packages/*|*/node_modules/*|*/vendor/*|*/.cargo/*|*/gems/*)
    printf 'installed_dependency\tyes\n' ;;
  *) printf 'installed_dependency\tno\n' ;;
esac
for l in LICENSE LICENSE.md LICENSE.txt COPYING CITATION.cff; do
  [ -f "$ROOT/$l" ] && printf 'license_file\t%s\n' "$l"
done

sec SCHEMA_CANDIDATES
find "$ROOT" \( "${PRUNE[@]}" \) -prune -o -type f \
  \( -name '*.sql' -o -name 'schema.prisma' -o -name 'models.py' -o -name 'schema.rb' \
     -o -name '*.graphql' -o -name '*.proto' -o -path '*migrations*' -name '*.py' \) \
  -print 2>/dev/null | sed "s|^$ROOT/||" | head -40

sec CONFIG_AND_ENV
# NAMES AND SHAPES ONLY. Values are never read or printed here.
find "$ROOT" -maxdepth 4 \( "${PRUNE[@]}" \) -prune -o -type f -name '.env*' -print 2>/dev/null \
  | while IFS= read -r f; do
      rel="${f#"$ROOT"/}"
      keys=$(sed -n 's/^\([A-Za-z_][A-Za-z0-9_]*\)=.*/\1/p' "$f" 2>/dev/null | paste -sd, - )
      tracked="untracked"
      [ "$IS_GIT" -eq 1 ] && g ls-files --error-unmatch -- "$rel" >/dev/null && tracked="TRACKED_IN_GIT"
      ignored="not-ignored"
      [ "$IS_GIT" -eq 1 ] && g check-ignore -q -- "$rel" && ignored="gitignored"
      printf '%s\t%s\t%s\tkeys=%s\n' "$rel" "$tracked" "$ignored" "${keys:-none}"
    done

sec EXTERNAL_CALL_SITES
# Candidate outbound integrations, as file:line pointers for the skill to read.
if [ "$IS_GIT" -eq 1 ]; then FILES=$(g ls-files -- | grep -vE '^(node_modules|dist|build|vendor|\.next|coverage|venv|__pycache__)/'); else FILES=$(find "$ROOT" \( "${PRUNE[@]}" \) -prune -o -type f -print 2>/dev/null | sed "s|^$ROOT/||"); fi
printf '%s\n' "$FILES" \
  | grep -E '\.(js|jsx|ts|tsx|py|rb|go|rs|java|php|mjs|cjs|svelte|vue)$' \
  | head -600 \
  | while IFS= read -r rel; do
      [ -f "$ROOT/$rel" ] || continue
      grep -nEH 'https?://[A-Za-z0-9._~:/?#@!$&*+,;=%-]{6,}|\b(fetch|axios|requests\.(get|post|put|delete)|httpx|urllib|http\.(get|post)|createClient|supabase|stripe|openai|anthropic|boto3|firebase)\b' \
        -- "$ROOT/$rel" 2>/dev/null | sed "s|^$ROOT/||" | head -6
    done | head -200

sec TEST_AND_RESULTS
# Testing, benchmarking and study artifacts. Paths and sizes only, never
# contents: a results file can hold anything, and reading it is the skill's job
# (behind the secret gate), not this script's.
#
# Size matters here. A small JSON/CSV is a SUMMARY and is worth parsing for real
# figures. A multi-megabyte CSV is RAW data: point a reader at it, do not try to
# read it into context.
printf '%s\n' "$FILES" \
  | grep -iE '(^|/)(tests?|spec|__tests__|benchmarks?|eval|evals)/|(^|/)(test_|spec_)|[._-](test|spec)\.[a-z]+$' \
  | head -40 | sed 's/^/TEST\t/'
printf '%s\n' "$FILES" | grep -iE '\.ipynb$' | head -20 | sed 's/^/NOTEBOOK\t/'
printf '%s\n' "$FILES" \
  | grep -iE '(^|/)(results?|out|output|reports?|figures?|plots?|artifacts?)/|backtest|benchmark|metrics|evaluation' \
  | grep -iE '\.(json|csv|tsv|parquet|md|txt|ya?ml|png|svg|pdf)$' \
  | head -60 \
  | while IFS= read -r rel; do
      [ -f "$ROOT/$rel" ] || continue
      bytes=$(wc -c < "$ROOT/$rel" | tr -d ' ')
      if [ "$bytes" -le 262144 ]; then kind=SUMMARY; else kind=RAW; fi
      lines=$(wc -l < "$ROOT/$rel" 2>/dev/null | tr -d ' ')
      printf 'RESULT\t%s\t%s\t%s bytes\t%s lines\n' "$kind" "$rel" "$bytes" "${lines:-?}"
    done
# Scripts that produce those results, so a figure can be traced to what made it.
printf '%s\n' "$FILES" \
  | grep -iE 'backtest|benchmark|evaluate|experiment|simulat|analys(is|e)' \
  | grep -iE '\.(py|js|mjs|ts|R|jl|sh|ipynb)$' | head -20 | sed 's/^/PRODUCER\t/'

sec ENTRYPOINT_CANDIDATES
printf '%s\n' "$FILES" | grep -iE '(^|/)(main|index|app|server|cli|__main__|manage|wsgi|asgi|entrypoint|bootstrap)\.[a-z]+$' | head -40
printf '%s\n' "$FILES" | grep -iE '(^|/)(routes?|api|endpoints?|controllers?|handlers?|views?)/' | head -60

sec END
