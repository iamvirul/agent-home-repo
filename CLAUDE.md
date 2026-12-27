@AGENTS.md

## Claude Code

- `.claude/rules/generated/<name>.md` loads on its own only when you use the Read, Edit or Write tool in that repo, or `cat` a single file. Scripts, `sed` and multi-file `cat` do not load it, so check before you edit.
- To change a rule, edit its source in `rules/`, never `.claude/rules/generated/`, then run `./scripts/setup.sh`.
