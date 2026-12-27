# shellcheck shell=bash
# Shared by the workspace scripts. Source it; do not run it.
# Compatible with Bash 3.2, the version macOS ships.

# shellcheck disable=SC2034 # used by the scripts that source this file
readonly EXIT_FAILED=1 EXIT_CONFIG=2

HOME_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
readonly HOME_ROOT
readonly REPOS_DIR="$HOME_ROOT/repos"
readonly RULES_OUT="$HOME_ROOT/.claude/rules/generated"

case "$(uname -s)" in
  MINGW* | MSYS* | CYGWIN*) readonly ON_WINDOWS=1 ;;
  *) readonly ON_WINDOWS=0 ;;
esac

# jq ends its lines with CRLF on Windows, and the CR would end up in names and paths.
if [ "$ON_WINDOWS" -eq 1 ]; then
  jq() { command jq --binary "$@"; }
fi

# Never let git block on a password prompt when nobody can answer it.
[ -t 0 ] || export GIT_TERMINAL_PROMPT=0

error() { echo "error: $*" >&2; }
warn() { echo "warning: $*" >&2; }
die_config() { error "$*"; exit "$EXIT_CONFIG"; }

install_hint() {
  if [ "$1" = jq ] && [ "$ON_WINDOWS" -eq 1 ]; then echo "; install it with: winget install jqlang.jq"; fi
}

require_tools() {
  local tool
  for tool in git jq; do
    # type -P looks past the jq function above.
    type -P "$tool" > /dev/null || die_config "'$tool' is required but not installed$(install_hint "$tool")"
  done
}

# Reads workspace.json plus the optional workspace.local.json into $MANIFEST.
load_manifest() {
  local file="$HOME_ROOT/workspace.json" local_file="$HOME_ROOT/workspace.local.json" problems overrides='{}'
  [ -f "$file" ] || die_config "workspace.json not found in $HOME_ROOT"
  jq empty "$file" 2> /dev/null || die_config "workspace.json is not valid JSON: $(jq empty "$file" 2>&1)"
  if [ -f "$local_file" ]; then
    jq -e '(.repos | type) == "object" and (.repos | all(.[]; (.path | type) == "string"))' "$local_file" > /dev/null 2>&1 \
      || die_config "workspace.local.json must look like {\"repos\": {\"<name>\": {\"path\": \"...\"}}}"
    overrides="$(jq -c '.repos' "$local_file")"
    problems="$(jq -r --argjson o "$overrides" '($o | keys) - [.repos[]?.name] | .[]' "$file")"
    [ -z "$problems" ] || die_config "workspace.local.json names unknown repos: $problems"
  fi
  MANIFEST="$(jq -c --argjson o "$overrides" \
    'if (.repos | type) == "array" then
       .repos |= map(if type == "object" and (.name | type) == "string" and $o[.name] then del(.url) + {path: $o[.name].path} else . end)
     else . end' "$file")"
  problems="$(jq -r -f "$HOME_ROOT/scripts/lib/validate.jq" <<< "$MANIFEST")" || die_config "could not validate workspace.json"
  if [ -n "$problems" ]; then
    error "workspace.json is invalid:"
    while IFS= read -r line; do echo "  - $line" >&2; done <<< "$problems"
    exit "$EXIT_CONFIG"
  fi
}

# Repo names, dependencies first.
repo_names() {
  jq -r '{left: .repos, done: []}
    | until(.left == [];
        .done as $d | (.left | map(select((.dependsOn // []) - $d == []) | .name)) as $ready
        | {left: (.left | map(select(.name as $n | $ready | index([$n]) | not))), done: ($d + $ready)})
    | .done[]' <<< "$MANIFEST"
}

# Width of the name column, so tables line up whatever the repos are called.
name_width() { jq -r '[.repos[].name | length] | max + 2' <<< "$MANIFEST"; }

# repo_field <name> <jq path>: prints the value, or nothing when unset
repo_field() {
  jq -r --arg n "$1" ".repos[] | select(.name == \$n) | $2 // empty" <<< "$MANIFEST"
}

# Exits unless every argument is a repo in the manifest.
require_known_repos() {
  local name
  for name in "$@"; do
    [ -n "$(repo_field "$name" .name)" ] || die_config "unknown repo '$name'; workspace.json has: $(repo_names | tr '\n' ' ')"
  done
}

# A path the way programs outside Git Bash write it: C:\code\api instead of /c/code/api.
native_path() { if [ "$ON_WINDOWS" -eq 1 ]; then cygpath -w "$1"; else echo "$1"; fi; }

is_checkout() { [ -e "$REPOS_DIR/$1/.git" ]; }

# The ref a repo's work is compared with: origin's default branch, or a local one.
base_ref() {
  local dir="$REPOS_DIR/$1" branch ref
  branch="$(repo_field "$1" .defaultBranch)"
  if [ -z "$branch" ]; then
    branch="$(git -C "$dir" symbolic-ref --quiet --short refs/remotes/origin/HEAD 2> /dev/null || true)"
    branch="${branch#origin/}"
  fi
  for ref in "origin/${branch:-main}" "${branch:-main}"; do
    if git -C "$dir" rev-parse --verify --quiet "$ref^{commit}" > /dev/null; then echo "$ref"; return 0; fi
  done
  return 1
}

is_dirty() { [ -n "$(git -C "$REPOS_DIR/$1" status --porcelain)" ]; }

# True when a repo has uncommitted work or commits its base branch lacks.
# An unknown base counts as changed, so work is never silently left unchecked.
is_changed() {
  local base
  is_dirty "$1" && return 0
  base="$(base_ref "$1")" || { warn "$1: no default branch found; treating it as changed"; return 0; }
  [ "$(git -C "$REPOS_DIR/$1" rev-list --count "$base..HEAD")" -gt 0 ]
}

# Changed repos plus everything that depends on them, dependencies first.
affected_repos() {
  local name changed='[]'
  for name in $(repo_names); do
    if is_checkout "$name" && is_changed "$name"; then changed="$(jq -c --arg n "$name" '. + [$n]' <<< "$changed")"; fi
  done
  local all
  all="$(jq -c --argjson seen "$changed" '
    .repos as $repos | {seen: $seen, grew: true}
    | until(.grew | not;
        .seen as $s
        | ($repos | map(select((.dependsOn // []) - ((.dependsOn // []) - $s) != []) | .name) - $s) as $more
        | {seen: ($s + $more), grew: ($more != [])})
    | .seen' <<< "$MANIFEST")"
  for name in $(repo_names); do
    if jq -e --arg n "$name" 'index([$n]) != null' <<< "$all" > /dev/null; then echo "$name"; fi
  done
}

# --- generated rules -------------------------------------------------------

render_rule() {
  local name="$1" stack file
  stack="$(repo_field "$name" .stack)"
  # The rule text is written out because Claude Code loads @imports in scoped
  # rules at session start, for every repo. Tested on Claude Code 2.1.358.
  cat << RULE
---
paths:
  - "repos/$name/**"
---
<!-- Generated by scripts/setup.sh. Edit rules/ and rerun setup instead. -->

# Rules for repos/$name ($(repo_field "$name" .role), stack: $stack)

When rules conflict, later ones win: AGENTS.md, stack rules, repo rules, then the project's own instructions. The safety rules in AGENTS.md always apply.

If \`repos/$name/AGENTS.md\` exists and its content is not already in your context, read it before editing this repo.
RULE
  for file in "rules/stacks/$stack.md" "rules/repos/$name.md"; do
    if [ -f "$HOME_ROOT/$file" ]; then printf '\n'; cat "$HOME_ROOT/$file"; fi
  done
}

# Prints the generated rule files that are missing, outdated or left over.
stale_rules() {
  local name file
  for name in $(repo_names); do
    # Not piped into cmp: it stops reading at the first difference, and in Git
    # Bash the program still writing to it then waits forever.
    file="$RULES_OUT/$name.md"
    if [ ! -f "$file" ] || [ "$(render_rule "$name")" != "$(cat "$file")" ]; then echo "$name"; fi
  done
  for file in "$RULES_OUT"/*.md; do
    [ -f "$file" ] || continue
    name="$(basename "$file" .md)"
    if [ -z "$(repo_field "$name" .name)" ]; then echo "$name"; fi
  done
}
