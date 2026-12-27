#!/usr/bin/env bash
# Looks at or branches several project repos at once. Never pushes, pulls,
# resets or deletes anything.
set -euo pipefail
# shellcheck source=scripts/lib/common.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/common.sh"

usage() {
  cat << 'USAGE'
Usage: ./scripts/repos.sh <command>

  status                    branch and uncommitted files in every repo
  affected                  changed repos and everything that depends on them
  branch <name> <repo...>   create or switch to one branch in the named repos

Exit codes: 0 success, 1 the operation failed, 2 invalid usage or configuration
USAGE
}

status() {
  local name dir base ahead width
  width="$(name_width)"
  printf "%-${width}s %-32s %-12s %s\n" REPO BRANCH UNCOMMITTED AHEAD
  for name in $(repo_names); do
    dir="$REPOS_DIR/$name"
    if ! is_checkout "$name"; then printf "%-${width}s %s\n" "$name" "not set up; run ./scripts/setup.sh"; continue; fi
    if base="$(base_ref "$name")"; then ahead="$(git -C "$dir" rev-list --count "$base..HEAD") vs $base"; else ahead="unknown"; fi
    printf "%-${width}s %-32s %-12s %s\n" "$name" "$(git -C "$dir" branch --show-current | grep . || echo '(detached)')" \
      "$(git -C "$dir" status --porcelain | wc -l | tr -d ' ')" "$ahead"
  done
}

branch() {
  local branch="${1:-}" name dir base bad=0
  [ $# -ge 2 ] || { usage >&2; exit "$EXIT_CONFIG"; }
  shift
  git check-ref-format --branch "$branch" > /dev/null 2>&1 || die_config "invalid branch name '$branch'"
  require_known_repos "$@"

  # Check every repo before touching any, so the set never ends up half-switched.
  for name in "$@"; do
    dir="$REPOS_DIR/$name"
    if ! is_checkout "$name"; then error "$name: not set up; run ./scripts/setup.sh"; bad=1; continue; fi
    [ "$(git -C "$dir" branch --show-current)" != "$branch" ] || continue
    if is_dirty "$name"; then error "$name: has uncommitted changes; commit or stash them first"; bad=1; fi
    if ! base_ref "$name" > /dev/null; then error "$name: no default branch found; set defaultBranch in workspace.json"; bad=1; fi
  done
  [ "$bad" -eq 0 ] || exit "$EXIT_FAILED"

  for name in "$@"; do
    dir="$REPOS_DIR/$name"
    if [ "$(git -C "$dir" branch --show-current)" = "$branch" ]; then
      echo "$name: already on $branch"
    elif git -C "$dir" show-ref --verify --quiet "refs/heads/$branch"; then
      git -C "$dir" switch --quiet "$branch"
      echo "$name: switched to existing $branch"
    else
      if git -C "$dir" remote get-url origin > /dev/null 2>&1; then
        git -C "$dir" fetch --quiet origin || warn "$name: fetch failed; branching from the last known state"
      fi
      base="$(base_ref "$name")"
      git -C "$dir" switch --quiet --no-track -c "$branch" "$base"
      echo "$name: created $branch from $base"
    fi
  done

  # Scoped rules do not load for edits made through a shell, so name them here,
  # right before the work starts.
  echo "Before editing, read the rules that are not already in your context:"
  for name in "$@"; do echo "  .claude/rules/generated/$name.md"; done
}

main() {
  local command="${1:-}"
  case "$command" in
    -h | --help) usage; exit 0 ;;
    status | affected | branch) shift ;;
    *) usage >&2; exit "$EXIT_CONFIG" ;;
  esac
  require_tools
  load_manifest
  case "$command" in
    status) status ;;
    affected) affected_repos ;;
    branch) branch "$@" ;;
  esac
}

main "$@"
