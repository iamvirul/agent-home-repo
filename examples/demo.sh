#!/usr/bin/env bash
# Builds a working demo workspace in a new folder, using the sample repos as
# local git remotes. Does not change this template, and contacts no git server.
set -euo pipefail

TEMPLATE_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SAMPLES="$TEMPLATE_ROOT/examples/sample-repos"

case "${1:-}" in
  -h | --help) echo "Usage: ./examples/demo.sh <new-folder>"; exit 0 ;;
  "" | -*) echo "Usage: ./examples/demo.sh <new-folder>" >&2; exit 2 ;;
esac

"$TEMPLATE_ROOT/scripts/new-workspace.sh" "$@" > /dev/null
DEMO="$(cd "$1" && pwd)"

# Demo commits use a placeholder identity, not yours.
commit_all() {
  git -C "$1" add -A
  git -C "$1" -c user.name="Demo" -c user.email="demo@example.invalid" -c commit.gpgsign=false commit -q -m "$2"
}

for repo in api bff frontend; do
  work="$DEMO/.demo-remotes/$repo-source"
  mkdir -p "$work"
  tar -cf - -C "$SAMPLES/$repo" --exclude node_modules --exclude dist --exclude target . \
    | { tar -xf - -C "$work" && cat > /dev/null; } # cat: see new-workspace.sh
  git init -q -b main "$work"
  commit_all "$work" "Initial sample"
  git clone -q --bare "$work" "$DEMO/.demo-remotes/$repo.git"
  rm -rf "$work"
done

jq --arg remotes "$DEMO/.demo-remotes" '.repos |= map(.url |= sub("^__REMOTES__"; $remotes))' \
  "$TEMPLATE_ROOT/examples/workspace.sample.json" > "$DEMO/workspace.json"
echo "/.demo-remotes/" >> "$DEMO/.git/info/exclude"
commit_all "$DEMO" "Demo workspace"

echo "Demo workspace created in $DEMO"
echo "Next:"
echo "  cd \"$DEMO\""
echo "  ./scripts/setup.sh --install"
echo "  ./scripts/verify.sh"
