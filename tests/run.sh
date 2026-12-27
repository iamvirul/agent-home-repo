#!/usr/bin/env bash
# Tests for the workspace scripts. Needs only git, jq and bash; no network.
# Each test gets its own throwaway workspace, and all tests run in parallel.
set -uo pipefail

TEMPLATE_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
case "$(uname -s)" in MINGW* | MSYS* | CYGWIN*) ON_WINDOWS=1 ;; *) ON_WINDOWS=0 ;; esac
# As in scripts/lib/common.sh: jq writes CRLF on Windows otherwise.
if [ "$ON_WINDOWS" -eq 1 ]; then jq() { command jq --binary "$@"; }; fi

TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/home-repo-tests.XXXXXX")"
trap 'rm -rf "$TMP_ROOT"' EXIT

export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid

# --- helpers ---------------------------------------------------------------

fail() { echo "    $*"; exit 1; }

# run <expected exit code> <command...>: output is kept in $OUT
run() {
  local expected="$1" actual=0
  shift
  OUT="$("$@" 2>&1)" || actual=$?
  [ "$actual" -eq "$expected" ] || fail "expected exit $expected, got $actual from: $*
$OUT"
}

has() { case "$OUT" in *"$1"*) ;; *) fail "output lacks '$1':
$OUT" ;; esac; }
hasnt() { case "$OUT" in *"$1"*) fail "output should not contain '$1':
$OUT" ;; esac; }

make_remote() {
  git init -q -b main "remotes/$1"
  echo '{"v":1}' > "remotes/$1/openapi.json"
  mkdir -p "remotes/$1/contracts"
  echo '{ "v": 1 }' > "remotes/$1/contracts/api.json"
  git -C "remotes/$1" add -A
  git -C "remotes/$1" commit -qm init
}

# edit <jq filter>: change the manifest in place
edit() { jq "$1" workspace.json > w.tmp && mv w.tmp workspace.json; }

new_workspace() {
  mkdir -p "$TMP_ROOT/$1" && cd "$TMP_ROOT/$1" || exit 1
  cp -R "$TEMPLATE_ROOT/scripts" .
  mkdir -p rules/stacks rules/repos remotes .claude
  echo 'STACK-JAVA' > rules/stacks/java-api.md
  echo 'STACK-TS' > rules/stacks/typescript-bff.md
  echo 'REPO-API' > rules/repos/api.md
  make_remote api
  make_remote bff
  jq -n --arg r "$PWD/remotes" '{name: "t", repos: [
    {name: "bff", url: ($r + "/bff"), role: "BFF", stack: "typescript-bff", dependsOn: ["api"], commands: {test: "true"}},
    {name: "api", url: ($r + "/api"), role: "API", stack: "java-api", dependsOn: [], commands: {build: "true", test: "true"}}],
    contracts: [{provider: "api", file: "openapi.json", consumers: [{repo: "bff", file: "contracts/api.json"}]}]}' > workspace.json
}

snapshot() {
  find . -type f -not -path './.logs/*' -not -path '*/.git/*' -exec shasum {} + | sort
  for r in repos/*; do git -C "$r" rev-parse HEAD; git -C "$r" status --porcelain=v1 -b; done
}

# --- setup -----------------------------------------------------------------

test_setup_clones_and_generates_scoped_rules() {
  run 0 ./scripts/setup.sh
  [ -d repos/api/.git ] && [ -d repos/bff/.git ] || fail "clones missing"
  grep -q 'repos/api/\*\*' .claude/rules/generated/api.md || fail "api scope missing"
  grep -q 'STACK-JAVA' .claude/rules/generated/api.md || fail "stack rule missing"
  grep -q 'REPO-API' .claude/rules/generated/api.md || fail "repo rule missing"
  ! grep -q 'STACK-TS' .claude/rules/generated/api.md || fail "wrong stack rule in api"
}

test_setup_second_run_changes_nothing() {
  run 0 ./scripts/setup.sh
  local before; before="$(snapshot)"
  run 0 ./scripts/setup.sh
  has "Nothing to change"
  [ "$before" = "$(snapshot)" ] || fail "second run changed files"
}

test_setup_preserves_uncommitted_work() {
  run 0 ./scripts/setup.sh
  echo work > repos/api/wip.txt
  git -C repos/api switch -qc my-branch
  run 0 ./scripts/setup.sh
  [ -f repos/api/wip.txt ] || fail "work lost"
  [ "$(git -C repos/api branch --show-current)" = my-branch ] || fail "branch changed"
}

test_setup_links_local_path_and_registers_it() {
  edit '.repos[1] |= (del(.url) | .path = "remotes/api")'
  echo '{"permissions":{"allow":["Read"]}}' > .claude/settings.local.json
  run 0 ./scripts/setup.sh
  [ -L repos/api ] || fail "not linked"
  local target; target="$(cd remotes/api && pwd -P)"
  if [ "$ON_WINDOWS" -eq 1 ]; then target="$(cygpath -w "$target")"; fi
  jq -e --arg p "$target" '.permissions.additionalDirectories == [$p] and .permissions.allow == ["Read"]' \
    .claude/settings.local.json > /dev/null || fail "settings wrong: $(cat .claude/settings.local.json)"
  echo work > repos/api/through-link.txt
  [ -f remotes/api/through-link.txt ] || fail "a copy was made instead of a link"
  run 0 ./scripts/setup.sh
  has "Nothing to change"
}

test_setup_links_a_path_written_the_windows_way() {
  [ "$ON_WINDOWS" -eq 1 ] || return 0
  local style
  for style in -w -m; do
    jq -n --arg p "$(cygpath "$style" "$PWD/remotes/api")" '{repos: {api: {path: $p}}}' > workspace.local.json
    run 0 ./scripts/setup.sh
    [ -L repos/api ] || fail "not linked with $style"
  done
  has "Nothing to change"
}

test_setup_local_override_wins_over_url() {
  jq -n '{repos: {api: {path: "remotes/api"}}}' > workspace.local.json
  run 0 ./scripts/setup.sh
  [ -L repos/api ] || fail "override ignored"
}

test_setup_missing_path_fails_before_changes() {
  edit '.repos[1] |= (del(.url) | .path = "no/such/dir")'
  run 2 ./scripts/setup.sh
  has "api"; has "no/such/dir"
  [ ! -e repos ] || fail "changed something before failing"
}

test_setup_failed_clone_reports_and_continues() {
  edit '.repos[1].url = "/no/such/remote"'
  run 1 ./scripts/setup.sh
  has "api"
  [ ! -e repos/api ] || fail "partial clone left behind"
  [ -d repos/bff/.git ] || fail "good repo was not cloned"
}

test_setup_refuses_unrelated_folder() {
  mkdir -p repos/api && echo mine > repos/api/file
  run 2 ./scripts/setup.sh
  has "repos/api"
  [ "$(cat repos/api/file)" = mine ] || fail "folder was changed"
}

test_setup_refuses_different_origin() {
  run 0 ./scripts/setup.sh
  edit '.repos[1].url = "/somewhere/else"'
  run 2 ./scripts/setup.sh
  has "origin"
}

test_check_detects_stale_rules() {
  run 0 ./scripts/setup.sh
  run 0 ./scripts/setup.sh --check
  echo 'NEW' >> rules/stacks/java-api.md
  run 1 ./scripts/setup.sh --check
  has "api"
  run 0 ./scripts/setup.sh
  grep -q NEW .claude/rules/generated/api.md || fail "rule not refreshed"
}

test_removed_repo_loses_rule_but_keeps_clone() {
  run 0 ./scripts/setup.sh
  edit 'del(.repos[0]) | del(.contracts)'
  run 0 ./scripts/setup.sh
  [ ! -e .claude/rules/generated/bff.md ] || fail "stale rule kept"
  [ -d repos/bff/.git ] || fail "clone deleted"
}

test_install_runs_and_reports_failure() {
  edit '.repos[1].commands.install = "touch installed" | .repos[0].commands.install = "exit 3"'
  run 1 ./scripts/setup.sh --install
  [ -f repos/api/installed ] || fail "install not run"
  has "bff"
}

# --- validation ------------------------------------------------------------

# invalid <expected text> <jq filter>
invalid() {
  cp workspace.json w.bak
  edit "$2"
  run 2 ./scripts/setup.sh
  has "$1"
  [ ! -e repos ] || fail "changed something on invalid input: $2"
  mv w.bak workspace.json
}

test_validation_messages() {
  invalid "unsafe or invalid name" '.repos[0].name = "../evil"'
  invalid "duplicate" '.repos[0].name = "api"'
  invalid "unknown repo 'nope'" '.repos[0].dependsOn = ["nope"]'
  invalid "circular" '.repos[1].dependsOn = ["bff"]'
  invalid "exactly one of" '.repos[0].path = "x"'
  invalid "exactly one of" 'del(.repos[0].url)'
  invalid "placeholder" '.repos[0].url = "https://git.example.com/your-org/bff.git"'
  invalid "credentials" '.repos[0].url = "https://me:secret@host.test/x.git"'
  invalid "must not start with" '.repos[0].url = "--upload-pack=evil"'
  invalid "unknown field 'comands'" '.repos[0].comands = {}'
  invalid "unknown command 'tests'" '.repos[0].commands.tests = "x"'
  invalid "must be a non-empty string" '.repos[0].commands.test = 5'
  invalid "'stack'" 'del(.repos[0].stack)'
  invalid "at least one repo" '.repos = []'
  invalid "contract" '.contracts[0].provider = "nope"'
  invalid "relative path" '.contracts[0].file = "../../etc/passwd"'
}

test_credentials_are_not_echoed() {
  edit '.repos[0].url = "https://me:s3cr3t@host.test/x.git"'
  run 2 ./scripts/setup.sh
  hasnt "s3cr3t"
}

test_malformed_json() {
  echo '{ "repos": [ }' > workspace.json
  run 2 ./scripts/setup.sh
  has "not valid JSON"
}

# --- verify ----------------------------------------------------------------

test_verify_passes() {
  run 0 ./scripts/setup.sh
  run 0 ./scripts/verify.sh
  has "PASS"; hasnt "FAIL"
}

test_verify_reports_failure_and_still_runs_others() {
  edit '.repos[1].commands.test = "echo boom-detail; exit 7"'
  run 0 ./scripts/setup.sh
  run 1 ./scripts/verify.sh
  has "boom-detail"
  echo "$OUT" | grep -E '^api .*FAIL' > /dev/null || fail "api not FAIL: $OUT"
  echo "$OUT" | grep -E '^bff .*PASS' > /dev/null || fail "bff not PASS: $OUT"
}

test_verify_skips_repo_without_checks() {
  edit '.repos[0].commands = {}'
  run 0 ./scripts/setup.sh
  run 0 ./scripts/verify.sh
  echo "$OUT" | grep -E '^bff .*SKIPPED' > /dev/null || fail "bff not SKIPPED: $OUT"
}

test_verify_missing_checkout_fails() {
  run 1 ./scripts/verify.sh
  has "setup.sh"
}

test_verify_named_repo_only() {
  run 0 ./scripts/setup.sh
  run 0 ./scripts/verify.sh api
  echo "$OUT" | grep -E '^bff .*SKIPPED' > /dev/null || fail "bff not skipped: $OUT"
  run 2 ./scripts/verify.sh nope
  has "nope"
}

test_verify_affected_includes_dependents() {
  run 0 ./scripts/setup.sh
  run 0 ./scripts/verify.sh --affected
  hasnt "PASS"
  echo x > repos/api/new.txt
  run 0 ./scripts/verify.sh --affected
  echo "$OUT" | grep -E '^bff .*PASS' > /dev/null || fail "dependent not checked: $OUT"
  git -C repos/api stash -qu
  echo x > repos/bff/new.txt
  run 0 ./scripts/verify.sh --affected
  echo "$OUT" | grep -E '^api .*SKIPPED' > /dev/null || fail "api should be skipped: $OUT"
}

test_verify_contract_drift() {
  run 0 ./scripts/setup.sh
  echo '{"v":2}' > repos/api/openapi.json
  run 1 ./scripts/verify.sh
  has "contracts/api.json"
  echo '{"v":2}' > repos/bff/contracts/api.json
  run 0 ./scripts/verify.sh
}

test_columns_line_up_with_long_repo_names() {
  edit '(.. | strings | select(. == "bff")) = "a-repo-with-a-very-long-name"'
  run 0 ./scripts/setup.sh
  run 0 ./scripts/verify.sh
  [ "$(echo "$OUT" | awk '/build:|test:/ {print index($0, "PASS")}' | sort -u | wc -l | tr -d ' ')" = 1 ] || fail "verify columns differ: $OUT"
  run 0 ./scripts/repos.sh status
  [ "$(echo "$OUT" | awk '{print match($0, /BRANCH|main/)}' | sort -u | wc -l | tr -d ' ')" = 1 ] || fail "status columns differ: $OUT"
}

# --- repos.sh --------------------------------------------------------------

test_branch_created_in_named_repos() {
  run 0 ./scripts/setup.sh
  run 0 ./scripts/repos.sh branch feature/x api bff
  [ "$(git -C repos/api branch --show-current)" = feature/x ] || fail "api branch"
  [ "$(git -C repos/bff branch --show-current)" = feature/x ] || fail "bff branch"
  run 0 ./scripts/repos.sh branch feature/x api bff
}

test_branch_names_the_rules_to_read() {
  run 0 ./scripts/setup.sh
  run 0 ./scripts/repos.sh branch feature/x api
  has ".claude/rules/generated/api.md"
  hasnt ".claude/rules/generated/bff.md"
}

test_branch_refuses_dirty_repo_before_changing_any() {
  run 0 ./scripts/setup.sh
  echo x > repos/bff/new.txt
  run 1 ./scripts/repos.sh branch feature/x api bff
  has "bff"
  [ "$(git -C repos/api branch --show-current)" = main ] || fail "api was switched"
}

test_branch_rejects_bad_name_and_missing_repos() {
  run 0 ./scripts/setup.sh
  run 2 ./scripts/repos.sh branch 'bad..name' api
  run 2 ./scripts/repos.sh branch feature/x
}

test_status_and_affected() {
  run 0 ./scripts/setup.sh
  run 0 ./scripts/repos.sh status
  has "main"
  echo x > repos/api/new.txt
  git -C repos/api add -A && git -C repos/api commit -qm c
  run 0 ./scripts/repos.sh affected
  [ "$OUT" = "api
bff" ] || fail "wrong affected list: $OUT"
}

# --- new-workspace.sh ------------------------------------------------------

# A copy of the template holding personal and generated files that must not spread.
make_used_template() {
  mkdir template
  (cd "$TEMPLATE_ROOT" && tar -cf - --exclude ./.git --exclude ./repos --exclude node_modules .) \
    | { tar -xf - -C template && cat > /dev/null; } # cat: see new-workspace.sh
  mkdir -p template/repos/api template/.logs template/.claude/rules/generated
  echo PRIVATE | tee template/workspace.local.json template/CLAUDE.local.md template/.claude/settings.local.json \
    template/repos/api/code template/.logs/api.log template/.claude/rules/generated/api.md template/rules/.DS_Store > /dev/null
}

test_new_workspace_contains_only_what_a_workspace_needs() {
  make_used_template
  run 0 template/scripts/new-workspace.sh "shop workspace"
  [ "$(cd "shop workspace" && find . -mindepth 1 -maxdepth 1 | sed 's|^\./||' | LC_ALL=C sort | tr '\n' ' ')" = \
    ".agents .claude .git .gitattributes .gitignore .ignore AGENTS.md CLAUDE.md README.md TEMPLATE-LICENSE rules scripts workspace.json workspace.schema.json " ] \
    || fail "unexpected contents: $(ls -A "shop workspace")"
  ! grep -rq PRIVATE "shop workspace" || fail "personal files copied: $(grep -rl PRIVATE "shop workspace")"
  [ -z "$(find "shop workspace" -name .DS_Store)" ] || fail ".DS_Store copied"
  [ ! -e "shop workspace/scripts/new-workspace.sh" ] || fail "template-only script copied"
  # Git for Windows checks a symlink out as a file unless symlinks are turned on.
  [ "$ON_WINDOWS" -eq 1 ] || [ -f "shop workspace/.agents/skills/onboard-repo/SKILL.md" ] || fail "skills link broken"
  [ "$(jq -r .name "shop workspace/workspace.json")" = "shop workspace" ] || fail "name not set"
  cmp -s template/docs/workspace-guide.md "shop workspace/README.md" || fail "README is not the workspace guide"
  cmp -s template/LICENSE "shop workspace/TEMPLATE-LICENSE" || fail "license notice not copied"
}

test_new_workspace_does_not_mention_template_files() {
  run 0 "$TEMPLATE_ROOT/scripts/new-workspace.sh" out
  local leftovers
  leftovers="$(grep -rnE 'examples/|docs/|tests/run|new-workspace|demo' out --exclude-dir=.git || true)"
  [ -z "$leftovers" ] || fail "mentions files it does not have: $leftovers"
}

test_new_workspace_has_its_own_git_history() {
  run 0 "$TEMPLATE_ROOT/scripts/new-workspace.sh" out
  [ "$(cd "$(git -C out rev-parse --show-toplevel)" && pwd -P)" = "$(cd out && pwd -P)" ] || fail "not its own repository"
  [ -z "$(git -C out remote)" ] || fail "has a remote"
  ! git -C out rev-parse --verify --quiet HEAD > /dev/null || fail "should leave the first commit to the user"
}

test_new_workspace_commits_the_same_modes_everywhere() {
  run 0 "$TEMPLATE_ROOT/scripts/new-workspace.sh" out
  git -C out add -A
  git -C out commit -qm first
  run 0 git -C out ls-tree -r HEAD
  has "100755 blob $(git -C out rev-parse HEAD:scripts/setup.sh)"
  has "120000 blob $(git -C out rev-parse HEAD:.agents/skills)"
  [ "$(git -C out show HEAD:.agents/skills)" = ../.claude/skills ] || fail "skills link points elsewhere"
}

test_scripts_are_checked_out_with_unix_line_endings() {
  [ "$(git -C "$TEMPLATE_ROOT" check-attr eol -- scripts/setup.sh)" = "scripts/setup.sh: eol: lf" ] || fail "no eol=lf"
  ! grep -q $'\r' "$TEMPLATE_ROOT"/scripts/*.sh || fail "a script has CRLF"
}

test_new_workspace_can_be_set_up() {
  run 0 "$TEMPLATE_ROOT/scripts/new-workspace.sh" out
  run 2 out/scripts/setup.sh
  has "placeholder"
  jq '.name = "out"' workspace.json > out/workspace.json
  run 0 out/scripts/setup.sh
  run 0 out/scripts/verify.sh
}

test_new_workspace_refuses_folder_with_files() {
  mkdir out && echo mine > out/file
  run 2 "$TEMPLATE_ROOT/scripts/new-workspace.sh" out
  has "not an empty folder"
  [ "$(ls -A out)" = file ] || fail "folder was changed"
}

test_new_workspace_refuses_folder_inside_template() {
  make_used_template
  run 2 template/scripts/new-workspace.sh template/nested/out
  has "outside the template"
  [ ! -e template/nested ] || fail "created a folder anyway"
}

test_new_workspace_usage() {
  run 2 "$TEMPLATE_ROOT/scripts/new-workspace.sh"
  run 2 "$TEMPLATE_ROOT/scripts/new-workspace.sh" --unknown
  run 0 "$TEMPLATE_ROOT/scripts/new-workspace.sh" --help
  has "Usage"
}

test_demo_builds_a_workspace_that_sets_up() {
  run 0 "$TEMPLATE_ROOT/examples/demo.sh" out
  [ ! -e out/examples ] || fail "examples copied"
  run 0 out/scripts/setup.sh
  [ -z "$(git -C out status --porcelain)" ] || fail "demo is not clean: $(git -C out status --porcelain)"
}

# --- runner ----------------------------------------------------------------

tests="$(declare -F | awk '$3 ~ /^test_/ {print $3}')"
[ $# -eq 0 ] || tests="$*"
# Prints its result as soon as it is known, so a slow or stuck test can be told apart.
run_test() {
  local started=$SECONDS
  if ( new_workspace "$1" && "$1" ) > "$TMP_ROOT/$1.out" 2>&1 < /dev/null; then
    touch "$TMP_ROOT/$1.ok"
    echo "ok    $1 ($((SECONDS - started))s)"
  else
    echo "FAIL  $1 ($((SECONDS - started))s)
$(cat "$TMP_ROOT/$1.out")"
  fi
}

# Starting programs is slow in Git Bash, so running everything at once only makes each test wait.
if [ "$ON_WINDOWS" -eq 1 ]; then batch=6; else batch=1000; fi
started_tests=0
for t in $tests; do
  run_test "$t" &
  started_tests=$((started_tests + 1))
  if [ $((started_tests % batch)) -eq 0 ]; then wait; fi
done
wait
failed=0
for t in $tests; do [ -f "$TMP_ROOT/$t.ok" ] || failed=$((failed + 1)); done
echo "$(echo "$tests" | wc -w | tr -d ' ') tests, $failed failed"
[ "$failed" -eq 0 ]
