# Workspace instructions

This is a home repo. The projects are separate git repositories in `repos/<name>/`. `workspace.json` lists each one with its role, stack, dependencies and commands.

## Working across repos

- Read `workspace.json` first to decide which repos a task affects. Leave the others alone.
- For a change that touches more than one repo, use the skills in order: `plan-cross-repo-change`, `implement-cross-repo-change`, `verify-cross-repo-change`.
- Change providers before consumers, following `dependsOn`.
- Run git and build commands inside the project repo, for example `git -C repos/api status`. The home repo's git does not see project changes.
- Run `./scripts/...` from the home repo root. If you `cd` into a project repo, `cd` back first.
- Searches from the root skip linked repos. Search those by path: `repos/<name>`.

## Rules for each repo

Before changing anything in `repos/<name>`, read `.claude/rules/generated/<name>.md`, unless a section titled "Rules for repos/<name>" is already in your context. Also read `repos/<name>/CLAUDE.md` or `repos/<name>/AGENTS.md` if one exists.

Do this even when you edit through shell commands. Some agents load these rules automatically, but only when you open a file with a file-reading or editing tool.

When rules conflict, the more specific one wins: this file, then the stack rules, then the repo rules, then the project's own file. Nothing overrides the safety section. If two rules at the same level conflict, ask.

## Shared engineering rules

- Match the existing style and structure of the repo you are in.
- Add or update tests for every behavior change, in each repo you change.
- Validate input where it enters a service. Do not hide errors: handle them or pass them on with context.
- Keep API changes backward compatible, because the repos deploy separately. Ask before making a breaking change.
- Do not hand-edit generated files. Rerun the generator.

## Safety: no other rule can relax these

- Never write secrets, tokens or personal data to files, logs or commits.
- Never push, force-push, open a PR, or discard uncommitted work unless the user asks.
- Report checks as they happened. A skipped or unrun check is not a pass.

## Commands

- `./scripts/setup.sh`: clone or link repos and refresh rules
- `./scripts/repos.sh status`: branch and changes in every repo
- `./scripts/repos.sh branch <name> <repo...>`: one branch across repos
- `./scripts/verify.sh --affected`: checks for changed repos and their dependents
