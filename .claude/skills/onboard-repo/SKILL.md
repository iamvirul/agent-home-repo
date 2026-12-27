---
name: onboard-repo
description: Add a new project repo to this workspace. Use when the user wants to add, register or connect another repository.
---

# Onboard a repo

1. **Get the git URL or local path** from the user. Do not search the machine for it. Never put credentials in the URL.
2. **Add an entry to `workspace.json`:** `name`, `url` or `path`, `role`, `stack` and `dependsOn`. Leave out `commands` for now. If existing repos consume the new one, add it to their `dependsOn`.
3. **Choose the stack.** Reuse a file from `rules/stacks/` if one fits. Otherwise create `rules/stacks/<stack>.md` with a few specific rules the user confirms.
4. **Run `./scripts/setup.sh`.**
5. **Fill in `commands`** from what the repo really defines, such as `package.json` scripts, `pom.xml` or its CI config. Leave out any that do not exist.
6. **Add `rules/repos/<name>.md` only if needed,** for facts an agent cannot work out from the code. Then rerun setup.
7. **If it shares a contract,** add it to `contracts`.
8. **Run `./scripts/verify.sh --install <name>`** and report the result. If a check already fails, say so and do not fix it without asking.

The project repo itself needs no changes.
