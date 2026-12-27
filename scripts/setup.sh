#!/usr/bin/env bash
# Prepares the workspace described in workspace.json. Safe to run repeatedly:
# it never pulls, resets, overwrites or deletes a project checkout.
set -euo pipefail
# shellcheck source=scripts/lib/common.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/common.sh"

usage() {
  cat << 'USAGE'
Usage: ./scripts/setup.sh [--check | --install]

  (no option)  validate workspace.json, clone or link repos, generate rules
  --check      validate and report missing repos or stale rules; change nothing
  --install    also run each repo's install command

Exit codes: 0 success, 1 something failed or is out of date, 2 invalid configuration
USAGE
}

CHANGED=0
FAILED=0
note_change() { echo "  $*"; CHANGED=1; }

# Absolute, symlink-free form of a manifest path (relative paths start at the home repo).
resolve_path() {
  local path="$1"
  # C:/code/api and C:\code\api are absolute too, which Bash would not know.
  if [ "$ON_WINDOWS" -eq 1 ]; then path="$(cygpath -u "$path")"; fi
  case "$path" in
    \~/*) path="$HOME/${path#\~/}" ;;
    /*) ;;
    *) path="$HOME_ROOT/$path" ;;
  esac
  (cd "$path" 2> /dev/null && pwd -P)
}

# link_folder <target> <link>
link_folder() {
  if [ "$ON_WINDOWS" -eq 0 ]; then ln -s "$1" "$2"; return; fi
  # Git Bash's ln copies the folder, so work would go into the copy. A junction
  # is a real link and, unlike a symlink, needs no administrator rights.
  # The paths go through the environment, so no shell has to quote them.
  # shellcheck disable=SC2016 # PowerShell expands these, not Bash
  LINK_TARGET="$(native_path "$1")" LINK_PATH="$(native_path "$2")" powershell.exe -NoProfile -NonInteractive -Command \
    '$ErrorActionPreference = "Stop"; New-Item -ItemType Junction -Path $env:LINK_PATH -Target $env:LINK_TARGET | Out-Null'
}

# Whether a clone came from this address. Git for Windows stores a local path in its own form.
has_origin() {
  local origin
  origin="$(git -C "$1" remote get-url origin 2> /dev/null)" || return 1
  if [ "$origin" = "$2" ]; then return 0; fi
  [ "$ON_WINDOWS" -eq 1 ] && [ -d "$2" ] && [ "$(cygpath -m "$2")" = "$(cygpath -m "$origin")" ]
}

# Finds every conflict up front, so a bad configuration changes nothing.
preflight() {
  local name url path target checkout bad=0
  for name in $(repo_names); do
    url="$(repo_field "$name" .url)"
    path="$(repo_field "$name" .path)"
    checkout="$REPOS_DIR/$name"
    if [ -n "$path" ]; then
      if ! target="$(resolve_path "$path")"; then
        error "$name: path does not exist: $path"; bad=1; continue
      fi
      if [ ! -e "$target/.git" ]; then
        error "$name: path is not the root of a git repository: $path"; bad=1
      elif [ -e "$checkout" ] || [ -L "$checkout" ]; then
        if [ ! -L "$checkout" ] || [ "$(cd "$checkout" 2> /dev/null && pwd -P)" != "$target" ]; then
          error "$name: repos/$name exists but is not a link to $path; move it away and rerun"; bad=1
        fi
      fi
    elif [ -L "$checkout" ]; then
      error "$name: repos/$name is a link, but the manifest gives a url; remove the link and rerun"; bad=1
    elif [ -e "$checkout" ]; then
      if [ ! -e "$checkout/.git" ]; then
        error "$name: repos/$name exists but is not a git repository; move it away and rerun"; bad=1
      elif ! has_origin "$checkout" "$url"; then
        error "$name: the origin of repos/$name does not match the url in workspace.json"; bad=1
      fi
    fi
    if [ ! -f "$HOME_ROOT/rules/stacks/$(repo_field "$name" .stack).md" ]; then
      warn "$name: no rules/stacks/$(repo_field "$name" .stack).md, so only shared rules apply"
    fi
  done
  [ "$bad" -eq 0 ] || exit "$EXIT_CONFIG"
}

clone_repo() {
  local name="$1" url="$2" branch staging
  branch="$(repo_field "$name" .defaultBranch)"
  # Clone beside the target and rename, so a failure leaves nothing half-done.
  staging="$(mktemp -d "$REPOS_DIR/.cloning-$name.XXXXXX")"
  if git clone --quiet ${branch:+--branch "$branch"} -- "$url" "$staging/repo"; then
    mv "$staging/repo" "$REPOS_DIR/$name"
    note_change "cloned $name"
  else
    error "$name: clone failed"; FAILED=1
  fi
  rm -rf "$staging"
}

# Claude Code applies scoped rules to a linked repo only if its real path is registered.
register_directory() {
  local settings="$HOME_ROOT/.claude/settings.local.json" current='{}' updated
  if [ -f "$settings" ]; then
    current="$(jq . "$settings" 2> /dev/null)" || { error ".claude/settings.local.json is not valid JSON; left unchanged"; FAILED=1; return; }
  fi
  updated="$(jq --arg p "$1" '.permissions.additionalDirectories |= ((. // []) | if index([$p]) then . else . + [$p] end)' <<< "$current")"
  if [ "$current" != "$updated" ]; then
    mkdir -p "$(dirname "$settings")"
    printf '%s\n' "$updated" > "$settings"
    note_change "registered $1 in .claude/settings.local.json"
  fi
}

connect_repos() {
  local name path target
  mkdir -p "$REPOS_DIR"
  for name in $(repo_names); do
    path="$(repo_field "$name" .path)"
    if [ -n "$path" ]; then
      target="$(resolve_path "$path")"
      if [ ! -L "$REPOS_DIR/$name" ]; then
        if ! link_folder "$target" "$REPOS_DIR/$name"; then error "$name: could not link to $target"; FAILED=1; continue; fi
        note_change "linked $name to $target"
      fi
      register_directory "$(native_path "$target")"
    elif [ ! -e "$REPOS_DIR/$name" ]; then
      clone_repo "$name" "$(repo_field "$name" .url)"
    fi
  done
}

write_rules() {
  local name
  mkdir -p "$RULES_OUT"
  for name in $(stale_rules); do
    if [ -n "$(repo_field "$name" .name)" ]; then
      render_rule "$name" > "$RULES_OUT/$name.md"
      note_change "wrote rules for $name"
    else
      rm -f "$RULES_OUT/$name.md"
      note_change "removed rules for $name (no longer in workspace.json)"
      if [ -e "$REPOS_DIR/$name" ]; then warn "repos/$name was left in place; delete it yourself if you no longer need it"; fi
    fi
  done
}

install_repos() {
  local name command
  for name in $(repo_names); do
    command="$(repo_field "$name" .commands.install)"
    if [ -z "$command" ] || ! is_checkout "$name"; then continue; fi
    echo "  installing $name: $command"
    if ! (cd "$REPOS_DIR/$name" && bash -c "$command" < /dev/null); then error "$name: install failed"; FAILED=1; fi
  done
}

check_only() {
  local name
  for name in $(repo_names); do
    if ! is_checkout "$name"; then echo "  $name: not set up"; FAILED=1; fi
  done
  for name in $(stale_rules); do echo "  $name: generated rules are out of date"; FAILED=1; done
  [ "$FAILED" -eq 0 ] || { echo "Run ./scripts/setup.sh to fix this."; exit "$EXIT_FAILED"; }
  echo "Workspace is up to date."
}

main() {
  local mode="${1:-}"
  case "$mode" in
    -h | --help) usage; exit 0 ;;
    "" | --check | --install) ;;
    *) usage >&2; exit "$EXIT_CONFIG" ;;
  esac
  require_tools
  load_manifest
  if [ "$mode" = --check ]; then check_only; return; fi
  preflight
  echo "Setting up $(repo_names | wc -l | tr -d ' ') repos"
  connect_repos
  write_rules
  [ -d "$HOME_ROOT/.agents/skills" ] || [ ! -d "$HOME_ROOT/.claude/skills" ] \
    || warn ".agents/skills does not point to .claude/skills, so agents other than Claude may not find the skills"
  if [ "$mode" = --install ]; then install_repos; fi
  [ "$FAILED" -eq 0 ] || { error "setup finished with errors"; exit "$EXIT_FAILED"; }
  if [ "$CHANGED" -eq 1 ]; then echo "Done."; else echo "Nothing to change."; fi
}

main "$@"
