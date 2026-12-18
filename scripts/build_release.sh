#!/usr/bin/env bash
# build_release.sh - build a clean zip of the skill for a marketplace upload.
#
#   build_release.sh [--out <dir>]
#
# The zip has one top-level folder, codelore/, with SKILL.md directly inside
# it. It leaves out git history, the release folder, the listing copy and any
# editor files. The version comes from the VERSION file.
set -eu
IFS=$'\n\t'

HERE=$(cd "$(dirname "$0")/.." && pwd -P)
OUT="$HERE/release"
while [ $# -gt 0 ]; do
  case "$1" in
    --out) OUT="${2:-}"; shift 2 ;;
    *) echo "build_release: unknown arg: $1" >&2; exit 1 ;;
  esac
done

command -v zip >/dev/null 2>&1 || { echo "build_release: zip not found" >&2; exit 1; }
[ -f "$HERE/SKILL.md" ] || { echo "build_release: no SKILL.md in $HERE" >&2; exit 1; }
VERSION=$(tr -d '[:space:]' < "$HERE/VERSION")
case "$VERSION" in ''|*[!0-9.]*) echo "build_release: bad VERSION" >&2; exit 1 ;; esac

# The skill's own name must match the folder name inside the zip.
NAME=$(sed -n 's/^name:[[:space:]]*//p' "$HERE/SKILL.md" | head -1 | tr -d '[:space:]')
[ "$NAME" = "codelore" ] || { echo "build_release: SKILL.md name is '$NAME', expected codelore" >&2; exit 1; }

STAGE=$(mktemp -d "${TMPDIR:-/tmp}/codelore-build.XXXXXX")
trap 'rm -rf "$STAGE"' EXIT
mkdir -p "$STAGE/codelore" "$OUT"

# Copy everything except what must not ship.
( cd "$HERE" && find . -mindepth 1 \
    \( -name .git -o -name release -o -name .DS_Store -o -name LISTING.md \) -prune -o -type f -print ) \
  | while IFS= read -r f; do
      mkdir -p "$STAGE/codelore/$(dirname "$f")"
      cp "$HERE/$f" "$STAGE/codelore/$f"
    done

ZIP="$OUT/codelore-$VERSION.zip"
rm -f "$ZIP"
( cd "$STAGE" && zip -qr "$ZIP" codelore )

# Sanity: SKILL.md must sit directly inside the top folder.
unzip -l "$ZIP" | grep -q ' codelore/SKILL.md$' || { echo "build_release: SKILL.md missing from zip" >&2; exit 1; }
echo "BUILT $ZIP ($(du -h "$ZIP" | cut -f1), $(unzip -l "$ZIP" | tail -1 | awk '{print $2}') files)"
