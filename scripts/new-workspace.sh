#!/usr/bin/env bash
# Creates a clean workspace from this template, in a new folder with its own
# git repository. Leaves out the examples, tests, template docs and this script.
set -euo pipefail

TEMPLATE_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
readonly TEMPLATE_ROOT EXIT_USAGE=2

usage() {
  cat << 'USAGE'
Usage: ./scripts/new-workspace.sh <new-folder>

The folder must be outside the template, and either new or empty.

Exit codes: 0 success, 2 invalid usage
USAGE
}

die() { echo "error: $*" >&2; exit "$EXIT_USAGE"; }

# Absolute path of a folder that may not exist yet.
absolute_path() {
  local existing="$1" rest=""
  while [ ! -d "$existing" ]; do
    rest="/$(basename "$existing")$rest"
    existing="$(dirname "$existing")"
  done
  echo "$(cd "$existing" && pwd -P)$rest"
}

# Windows keeps no executable flag and usually no symlinks, so a commit made there
# would break both for everyone on macOS and Linux. Staging them once keeps them.
stage_modes() {
  local target="$1" link
  (cd "$target" && git add --chmod=+x -- scripts/*.sh)
  link="$(printf '../.claude/skills' | git -C "$target" hash-object -w --stdin)"
  git -C "$target" update-index --add --cacheinfo "120000,$link,.agents/skills"
  # tar made a copy of the skills here. Git writes a link, or a small file in its
  # place where Windows allows none, and commits either as the link.
  rm -rf "$target/.agents/skills"
  git -C "$target" checkout-index -- .agents/skills
}

main() {
  local target tool
  case "${1:-}" in
    -h | --help) usage; exit 0 ;;
    "" | -*) usage >&2; exit "$EXIT_USAGE" ;;
  esac
  [ $# -eq 1 ] || { usage >&2; exit "$EXIT_USAGE"; }
  for tool in git jq tar; do
    command -v "$tool" > /dev/null || die "'$tool' is required but not installed"
  done

  if [ -e "$1" ] && { [ ! -d "$1" ] || [ -n "$(ls -A "$1")" ]; }; then
    die "$1 already exists and is not an empty folder"
  fi
  target="$(absolute_path "$1")"
  # Inside the template, agents would also load the template's own instructions.
  case "$target/" in "$TEMPLATE_ROOT"/*) die "choose a folder outside the template: $TEMPLATE_ROOT" ;; esac

  mkdir -p "$target"
  # Copy a fixed list, so personal or generated files are never included. tar
  # stops reading at the end marker, so cat takes the padding after it. Without
  # that the first tar fails now and then with a write error.
  tar -cf - -C "$TEMPLATE_ROOT" --exclude '.DS_Store' --exclude 'scripts/new-workspace.sh' \
    .agents .claude/settings.json .claude/skills .gitattributes .gitignore .ignore AGENTS.md CLAUDE.md rules scripts workspace.schema.json \
    | { tar -xf - -C "$target" && cat > /dev/null; }
  cp "$TEMPLATE_ROOT/docs/workspace-guide.md" "$target/README.md"
  # MIT asks for the notice in every copy. Not named LICENSE, because it covers
  # the template's files and must not license the user's own work.
  cp "$TEMPLATE_ROOT/LICENSE" "$target/TEMPLATE-LICENSE"
  jq --arg name "$(basename "$target")" '.name = $name' "$TEMPLATE_ROOT/workspace.json" > "$target/workspace.json"
  git init -q -b main "$target"
  case "$(uname -s)" in MINGW* | MSYS* | CYGWIN*) stage_modes "$target" ;; esac

  echo "Workspace created in $target"
  echo "Next:"
  echo "  1. cd \"$target\""
  echo "  2. List your repos in workspace.json"
  echo "  3. ./scripts/setup.sh --install"
}

main "$@"
