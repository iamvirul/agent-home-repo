# agent-home-repo

[![Tests](https://github.com/iamvirul/agent-home-repo/actions/workflows/tests.yml/badge.svg)](https://github.com/iamvirul/agent-home-repo/actions/workflows/tests.yml)

Work on several related repositories from one AI agent session. Shared rules and skills live in one place. Your projects stay ordinary, separate git repositories.

This repo is a template. You create a separate workspace from it for each group of projects.

## Create a workspace

You need `git`, `jq` and Bash 3.2 or later, plus an AI coding agent such as Claude Code. On Windows, run the commands in Git Bash, which comes with Git for Windows, and install `jq` with `winget install jqlang.jq`.

**1. Clone the template once**

```bash
git clone https://github.com/iamvirul/agent-home-repo.git
cd agent-home-repo
```

**2. Create a workspace in a new folder**

```bash
./scripts/new-workspace.sh ../shop-workspace
cd ../shop-workspace
```

**3. List your repos in `workspace.json`, then set up**

```bash
./scripts/setup.sh --install
./scripts/verify.sh
claude
```

The [workspace guide](docs/workspace-guide.md) covers `workspace.json`, daily use, adding repos and rules, other agents, and troubleshooting. Each new workspace gets it as its `README.md`.

### What a workspace contains

| Copied | Left in the template |
|---|---|
| `workspace.json` and its schema | `examples/` |
| `AGENTS.md`, `CLAUDE.md`, `rules/` | `tests/` |
| `.claude/skills/` and `.claude/settings.json` | `docs/`, apart from the workspace guide |
| `setup.sh`, `repos.sh` and `verify.sh` in `scripts/` | `new-workspace.sh` |
| `LICENSE`, as `TEMPLATE-LICENSE` | `.github/` |

The new workspace has its own git repository with nothing committed yet. Commit it and share it with your team like any other repo.

Workspaces do not follow the template. If you improve a script or skill here later, copy the change into existing workspaces yourself.

**If you used GitHub's "Use this template" button,** you got everything in the right-hand column too. Clone your copy and run `new-workspace.sh` from it, or delete `examples/`, `tests/` and `docs/` once you have read the guide.

## Try the demo

This creates a workspace with a small Java API, TypeScript BFF and React frontend. It needs Java 21 or later, Maven, and a current Node LTS release (22 or 24).

```bash
./examples/demo.sh ../home-repo-demo
cd ../home-repo-demo
./scripts/setup.sh --install
./scripts/verify.sh
claude
```

Then ask:

> Add a `stockCount` field to the product API, pass it through the BFF and show it in the frontend.

## How it works

- [Architecture](docs/architecture.md): the design and its limits
- [Research](docs/research.md): why it is built this way
- [Verification](docs/verification.md): what was tested, with results

## Change the template

- Keep `workspace.json` as placeholders here. Put real repos in a workspace.
- Edit the workspace guide in `docs/workspace-guide.md`. It becomes every new workspace's README, so it must not mention files that stay in the template.
- Run the checks before committing. GitHub also runs them, plus the full demo, on every push and pull request:

```bash
./tests/run.sh
shellcheck -x scripts/*.sh scripts/lib/common.sh examples/demo.sh tests/run.sh
```

## License

[MIT](LICENSE). In a workspace, the notice covers only the files that came from this template. Your rules and the projects in `repos/` keep their own licenses.
