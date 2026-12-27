# Workspace guide

This workspace lets one AI agent session work across several related repositories. Shared rules and skills live here once. The projects in `repos/` stay ordinary, separate git repositories.

You need `git`, `jq` and Bash 3.2 or later, plus an AI coding agent such as Claude Code. On Windows, run the commands in Git Bash, which comes with Git for Windows, and install `jq` with `winget install jqlang.jq`.

## Quick start

**1. List your repos in `workspace.json`**

Replace each placeholder `url`. Set `role`, `stack` and `dependsOn`, and correct `commands` to match what each repo really uses.

```json
{
  "name": "api",
  "url": "git@github.com:acme/api.git",
  "role": "REST API; owns the API contract",
  "stack": "java-api",
  "dependsOn": [],
  "commands": { "build": "mvn -q -DskipTests package", "test": "mvn -q test" }
}
```

**2. Set up and check**

```bash
./scripts/setup.sh --install
./scripts/verify.sh
```

**3. Start one session and describe the task**

```bash
claude
```

> Add a `stockCount` field to the product API, pass it through the BFF and show it in the frontend.

Claude Code asks whether you trust the folder on first start. Its pre-approved workspace commands only take effect after you accept.

**4. Commit the workspace**

Commit this folder so your team can clone it. They then only run `./scripts/setup.sh --install`. The projects in `repos/` are ignored here and keep their own git history.

## Daily use

| Task | Command |
|---|---|
| See the branch and changes in every repo | `./scripts/repos.sh status` |
| Start one branch across repos | `./scripts/repos.sh branch feature/x api bff` |
| Check changed repos and their dependents | `./scripts/verify.sh --affected` |
| Check one repo | `./scripts/verify.sh api` |
| Refresh rules after editing them | `./scripts/setup.sh` |
| Check that the setup is current | `./scripts/setup.sh --check` |

The agent has four skills. It can choose them itself, or in Claude Code you can type them:

- `/plan-cross-repo-change`
- `/implement-cross-repo-change`
- `/verify-cross-repo-change`
- `/onboard-repo`

Commit, push and open PRs in each project repo as usual. The scripts never push or pull.

## Add a repo

1. Add an entry to `workspace.json`.
2. If its stack is new, add `rules/stacks/<stack>.md`.
3. Run `./scripts/setup.sh --install`, then `./scripts/verify.sh <name>`.

**If a repo needs a different tool version** than your machine has, put it in that repo's commands. For example, this runs the build on Node 24.15 without changing your installed Node:

```json
"build": "npx -y -p node@24.15 -- npm run build"
```

**To use a checkout you already have**, set `path` instead of `url`. To do that only on your machine, create `workspace.local.json`, which git ignores:

```json
{ "repos": { "api": { "path": "~/code/api" } } }
```

Cloning is the better default. A linked repo works, but searches from the root skip it. On Windows the link is a junction, which needs no administrator rights, and `path` can be written as `C:/code/api`.

**To remove a repo,** delete its entry and rerun setup. The clone stays in `repos/` until you delete it yourself.

## Keep contracts in sync

If a consumer keeps a copy of a provider's contract file, list the pair. `verify.sh` then fails when they differ.

```json
"contracts": [
  {
    "provider": "api",
    "file": "openapi.json",
    "consumers": [{ "repo": "bff", "file": "contracts/api.openapi.json" }]
  }
]
```

JSON files are compared by content, so formatting does not matter.

## Add a rule or skill

| What | Where | Then |
|---|---|---|
| A rule for everything | `AGENTS.md`; keep it short, as it loads every session | Nothing |
| A rule for one stack | `rules/stacks/<stack>.md` | Run setup |
| A rule for one repo | `rules/repos/<name>.md` | Run setup |
| A multi-step procedure | `.claude/skills/<name>/SKILL.md` | Nothing |

- Put anything starting with `@` in backticks, such as `` `@Test` ``. Otherwise Claude Code may treat it as a file to import.
- Do not edit `.claude/rules/generated/`. Setup rewrites it.
- For things that must always hold, use a test or linter. Rules are guidance.

## Other agents

| Agent | Shared rules | Repo rules | Skills |
|---|---|---|---|
| Claude Code | Automatic | Automatic when it opens files with its own tools, otherwise read on instruction | Automatic |
| GitHub Copilot CLI | Automatic | Automatic when it opened a file in our test | Automatic |
| Codex, Cursor | `AGENTS.md` | Read on instruction | `.agents/skills` |
| Gemini CLI | Needs the settings below | Read on instruction | `.agents/skills` |

"Read on instruction" means the agent follows `AGENTS.md`, which tells it to read `.claude/rules/generated/<name>.md` before editing a repo.

Only Claude Code and Copilot CLI were tested. The other rows come from their documentation.

For Gemini CLI, create `.gemini/settings.json`:

```json
{
  "context": {
    "fileName": ["AGENTS.md", "GEMINI.md"],
    "fileFiltering": { "respectGitIgnore": false }
  }
}
```

The second setting lets its searches see `repos/`, which git ignores here.

## Optional changes in your project repos

None are required. These help if you control the repos:

- Add an `AGENTS.md` for rules that should also apply when someone opens that repo alone.
- Test that the provider's responses match its contract file. `verify.sh` only compares copies.
- Generate client types from the contract, for example with `openapi-typescript`.

## Troubleshooting

| Problem | Fix |
|---|---|
| `'jq' is required but not installed` on Windows | Run `winget install jqlang.jq`, then open a new Git Bash window |
| `is still a placeholder` | Replace the example URLs in `workspace.json` |
| `clone failed` | Try `git clone <url>` yourself. It is usually access or SSH keys |
| `exists but is not a git repository` | Move that folder out of `repos/`, then rerun setup |
| `the origin ... does not match` | Correct the `url`, or run `git remote set-url origin` in that clone |
| `generated rules are out of date` | Run `./scripts/setup.sh` |
| A check fails | Read `.logs/<repo>.log` |
| The agent finds nothing when searching | Check that `.ignore` exists, and search linked repos by path |
| A repo's rules do not load | Start the agent in the home repo root, run `./scripts/setup.sh --check`, then `/memory` in Claude Code |
| Two tasks at the same time | Use a second clone of the home repo |

`verify.sh` and `setup.sh --install` run the commands in `workspace.json`. Review changes to that file as you would review code.
