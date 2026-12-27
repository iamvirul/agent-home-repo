#!/usr/bin/env bash
# Runs the checks from workspace.json in each repo, then compares contract copies.
# The commands come from workspace.json: review changes to it as you would code.
set -euo pipefail
# shellcheck source=scripts/lib/common.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/common.sh"

readonly LOG_DIR="$HOME_ROOT/.logs"
readonly MAX_PARALLEL="${VERIFY_MAX_PARALLEL:-4}"
readonly LOG_TAIL_LINES=30

usage() {
  cat << 'USAGE'
Usage: ./scripts/verify.sh [--install] [--affected | repo...]

  (no option)  check every repo
  --affected   check changed repos and everything that depends on them
  --install    run each repo's install command first

Steps run in the order build, lint, test. Full output goes to .logs/<repo>.log.
VERIFY_MAX_PARALLEL sets how many repos run at once (default 4).

Exit codes: 0 all passed or skipped, 1 a check failed, 2 invalid usage or configuration
USAGE
}

# Runs one repo's steps; writes "<RESULT> <detail>" to .logs/<repo>.result
check_repo() {
  local name="$1" log="$LOG_DIR/$1.log" result="$LOG_DIR/$1.result" step command summary=""
  shift
  : > "$log"
  if ! is_checkout "$name"; then echo "FAIL not set up; run ./scripts/setup.sh" > "$result"; return; fi
  for step in "$@"; do
    command="$(repo_field "$name" ".commands.$step")"
    [ -n "$command" ] || continue
    echo "\$ $command" >> "$log"
    if (cd "$REPOS_DIR/$name" && bash -c "$command") >> "$log" 2>&1 < /dev/null; then
      summary="$summary $step:ok"
    else
      echo "FAIL$summary $step:failed" > "$result"
      return
    fi
  done
  if [ -n "$summary" ]; then echo "PASS$summary" > "$result"; else echo "SKIPPED no checks configured" > "$result"; fi
}

same_content() {
  case "$1" in
    *.json) [ "$(jq -S . "$1" 2> /dev/null)" = "$(jq -S . "$2" 2> /dev/null)" ] ;;
    *) cmp -s "$1" "$2" ;;
  esac
}

# Prints one line per contract copy that involves a selected repo; returns 1 on any mismatch.
check_contracts() {
  local selected="$1" provider file consumer copy bad=0
  while IFS=$'\t' read -r provider file consumer copy; do
    [ -n "$provider" ] || continue
    case "$selected" in *" $provider "* | *" $consumer "*) ;; *) continue ;; esac
    if [ ! -f "$REPOS_DIR/$provider/$file" ]; then
      echo "contract  FAIL     repos/$provider/$file is missing"; bad=1
    elif [ ! -f "$REPOS_DIR/$consumer/$copy" ]; then
      echo "contract  FAIL     repos/$consumer/$copy is missing"; bad=1
    elif same_content "$REPOS_DIR/$provider/$file" "$REPOS_DIR/$consumer/$copy"; then
      echo "contract  PASS     $consumer/$copy matches $provider/$file"
    else
      echo "contract  FAIL     repos/$consumer/$copy differs from repos/$provider/$file"; bad=1
    fi
  done <<< "$(jq -r '(.contracts // [])[] | . as $c | .consumers[] | [$c.provider, $c.file, .repo, .file] | @tsv' <<< "$MANIFEST")"
  return "$bad"
}

main() {
  local affected=0 name selected running=0 failed=0 result reason="not selected" width
  local steps=(build lint test) names=()
  while [ $# -gt 0 ]; do
    case "$1" in
      -h | --help) usage; exit 0 ;;
      --affected) affected=1 ;;
      --install) steps=(install build lint test) ;;
      -*) usage >&2; exit "$EXIT_CONFIG" ;;
      *) names+=("$1") ;;
    esac
    shift
  done
  case "$MAX_PARALLEL" in '' | *[!0-9]* | 0) die_config "VERIFY_MAX_PARALLEL must be a positive number" ;; esac
  [ "$affected" -eq 0 ] || [ ${#names[@]} -eq 0 ] || die_config "use either --affected or repo names, not both"
  require_tools
  load_manifest

  if [ "$affected" -eq 1 ]; then
    selected=" $(affected_repos | tr '\n' ' ') "; reason="not affected"
  elif [ ${#names[@]} -gt 0 ]; then
    require_known_repos "${names[@]}"
    selected=" ${names[*]} "
  else
    selected=" $(repo_names | tr '\n' ' ') "
  fi

  if [ -n "$(stale_rules)" ]; then warn "generated rules are out of date; run ./scripts/setup.sh"; fi
  mkdir -p "$LOG_DIR"
  rm -f "$LOG_DIR"/*.result
  for name in $(repo_names); do
    case "$selected" in *" $name "*) ;; *) echo "SKIPPED $reason" > "$LOG_DIR/$name.result"; continue ;; esac
    check_repo "$name" "${steps[@]}" &
    running=$((running + 1))
    # Bash 3.2 has no "wait -n", so repos run in batches.
    if [ $((running % MAX_PARALLEL)) -eq 0 ]; then wait; fi
  done
  wait

  for name in $(repo_names); do
    result="$(cat "$LOG_DIR/$name.result" 2> /dev/null || echo "FAIL stopped before finishing")"
    case "$result" in FAIL*)
      failed=1
      if [ -s "$LOG_DIR/$name.log" ]; then
        echo "--- $name: last $LOG_TAIL_LINES lines of .logs/$name.log"
        tail -n "$LOG_TAIL_LINES" "$LOG_DIR/$name.log"
        echo
      fi ;;
    esac
  done
  width="$(name_width)"
  for name in $(repo_names); do
    result="$(cat "$LOG_DIR/$name.result" 2> /dev/null || echo "FAIL stopped before finishing")"
    printf "%-${width}s %-8s %s\n" "$name" "${result%% *}" "${result#* }"
  done
  check_contracts "$selected" || failed=1
  [ "$failed" -eq 0 ] || exit "$EXIT_FAILED"
}

main "$@"
