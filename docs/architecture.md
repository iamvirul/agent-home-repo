# Architecture

This repo is a template. `scripts/new-workspace.sh` creates a **home repo** (a workspace) from it for each group of projects, leaving out the template-only files marked below.

Evidence for the claims here is in [research.md](research.md). Test IDs such as "Test G" refer to its test table.

## Decision

A small **home repo** holds a manifest, shared rules, skills and scripts. Each project is an ordinary git clone inside it, at `repos/<name>/`, ignored by the home repo's git. You start one agent session in the home repo.

**Why this one**

- The clones sit inside the working directory, so one session can read and edit all of them.
- Claude Code's path-scoped rules only match files inside the working directory. This layout is what lets a repo's rules load only when that repo is touched.
- Each project keeps its own history, branches, remotes and PRs. Nothing is added to the project repos.

**Rejected alternatives**

| Alternative | Why not |
|---|---|
| Sibling clones with `--add-dir` | Path-scoped rules never load from added directories |
| Submodules | Detached HEADs by default, plus an extra pointer commit for every change |
| Subtree or monorepo | Changes how each project's history, CI or PRs work |
| Symlinks as the default | Skipped by root searches and need extra registration. Supported as an option |
| Adopting `gitkb/meta` as the base | Strong at managing clones, but its README describes no scoped rules, per-repo checks or contract comparison, and it adds a binary. Good optional add-on |

## Structure

```
AGENTS.md                   shared instructions for every agent
CLAUDE.md                   imports AGENTS.md, adds Claude-only notes
workspace.json              the manifest: the file you edit
workspace.schema.json       editor autocomplete for the manifest
workspace.local.json        your own checkout paths (gitignored, optional)
rules/stacks/<stack>.md     rules for every repo with that stack
rules/repos/<name>.md       rules for one repo (optional)
.claude/skills/             the four workflow skills
.agents/skills              link to .claude/skills, for other agents
.claude/settings.json       permissions for the workspace scripts
.claude/rules/generated/    written by setup (gitignored)
.ignore                     lets root searches see repos/
scripts/setup.sh            validate, clone or link, generate rules
scripts/repos.sh            status, branch and affected across repos
scripts/verify.sh           run each repo's checks and compare contracts
scripts/new-workspace.sh    create a workspace from the template (template only)
repos/                      the project clones (gitignored)
docs/                       workspace guide, design docs (template only)
examples/                   sample repos and a demo workspace builder (template only)
tests/                      tests for the scripts (template only)
```

## Rules

### One source, generated scoping

You write rules in `rules/`. Setup combines the stack and repo files into one generated file per repo, which begins with the paths it applies to:

```
rules/stacks/java-api.md ──┐
                           ├─► .claude/rules/generated/api.md   (paths: repos/api/**)
rules/repos/api.md ────────┘
```

The generated file contains the rule text instead of an `@` import. This is deliberate: imports inside path-scoped rules loaded for every repo at session start (Tests A and B). Generated files are build output: gitignored, never edited, and checked for staleness by `setup.sh --check` and `verify.sh`.

### Precedence

From weakest to strongest:

1. **Shared**: `AGENTS.md`
2. **Stack**: `rules/stacks/<stack>.md`
3. **Repo-specific**: `rules/repos/<name>.md`
4. **The project's own** `CLAUDE.md` or `AGENTS.md`

The more specific rule wins, with one exception: the safety rules in `AGENTS.md` cannot be relaxed. Agents concatenate instruction files instead of overriding them, so this order is written in both `AGENTS.md` and every generated file. If two rules at the same level conflict, the agent must stop and ask.

### What loads when

| Content | Loaded |
|---|---|
| `AGENTS.md`, `CLAUDE.md` | Every session. Kept short |
| Skill names and descriptions | Every session. The body loads only on use |
| Stack and repo rules | On its own when the agent opens a file there with its file tools (Test G). Otherwise when the agent follows the instruction to read them |
| The project's own `CLAUDE.md` | When a file in that repo is touched (Test B) |
| The project's own `AGENTS.md` | Claude does not load it here (Test A), so the generated rule says to read it before editing |

**Why there is also an instruction.** Automatic loading is not enough. On a real task the agent read and edited files through shell commands, and no scoped rule loaded (see [verification.md](verification.md), check 9). So the rules are also delivered in a way that works with any agent:

- `AGENTS.md` says to read `.claude/rules/generated/<name>.md` before changing a repo.
- `repos.sh branch` prints the exact files for the repos in the task, just before editing starts.

This relies on the agent following an instruction. Anything that must always hold belongs in a test, linter or permission.

## Cross-repo task flow

```mermaid
flowchart LR
  A[Describe task] --> B[Identify affected repos]
  B --> C[Plan]
  C --> D[Agree the contract]
  D --> E[Implement: API, BFF, frontend]
  E --> F[Verify each repo]
  F --> G[Summarize and list PR order]
```

1. **Identify impact.** Read the manifest for roles and `dependsOn`, then search the clones for real usages.
2. **Plan.** List each affected repo, its change and its tests.
3. **Agree the contract.** Edit the provider's contract file first. A breaking change needs your approval.
4. **Implement in dependency order**, on one branch name across the repos.
5. **Verify.** `verify.sh --affected` covers the changed repos and everything that depends on them.
6. **Summarize.** Changes and results per repo, and the PR merge order.

### Contracts

A provider owns its contract file, and each consumer keeps a copy so it can build alone. The manifest records the pairs, and `verify.sh` fails when a copy differs. This catches a stale copy. It does not prove the provider's code matches its contract, so the provider repo needs its own test for that, as the sample API has.

## Git strategy

- Each project keeps independent history, branches and PRs. The home repo tracks only its own files.
- One branch name per task: `./scripts/repos.sh branch feature/x api bff frontend`.
- One PR per repo, merged in dependency order. Each change must stay backward compatible with consumers that have not merged yet.
- The scripts never push, pull, reset or delete branches. `git push` asks for permission in Claude Code.

## Scripts

- **Dependencies:** `git`, Bash 3.2 or later and `jq`. `jq` is the only addition, used because Bash cannot parse JSON safely. JSON was chosen over YAML to avoid needing a YAML parser.
- **Setup validates everything before changing anything.** It leaves existing checkouts alone, and a failed clone leaves nothing half-finished.
- **Exit codes:** `0` success, `1` a check or clone failed, `2` invalid configuration or usage.
- **Trust:** `verify.sh` runs commands written in `workspace.json`. Review changes to that file as you would review code.

## Known limitations

- **Workspaces do not follow the template.** Script and skill improvements have to be copied into existing workspaces by hand.
- **One task at a time per home clone**, because each project has one working tree. For parallel tasks, use a second home clone or `gitkb/meta` worktree sets.
- **No atomic merge across repos.** Backward-compatible contracts are the mitigation.
- **Instructions are guidance, not enforcement.** Put must-hold rules into tests, linters or permissions.
- **Shell edits skip automatic rule loading.** The agent then depends on the instruction described above.
- **Skills inside a project repo** did not appear in Test J. Put shared skills in the home repo.
- **Hooks and settings inside a project repo** do not apply to a session started in the home repo.
- **Linked checkouts** are skipped by root searches. Search them by path, as in `repos/<name>`.
- **Windows** needs Git Bash and `jq`. The scripts are tested there, but not an agent session. `.agents/skills` is a link only where Windows allows symlinks. Otherwise it is a small file, and agents other than Claude Code may not find the skills.
- **Version dependence.** The loading behavior was tested on Claude Code 2.1.358. Recheck after major upgrades with the steps in [verification.md](verification.md).
