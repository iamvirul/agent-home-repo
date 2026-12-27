# Verification

Run on **2026-12-27** on macOS with Claude Code 2.1.358, Copilot CLI 1.0.128, Java 21 and 25, Maven 3.9.11, Node 24.11.1, Bash 3.2.57, jq 1.7.1 and shellcheck 0.11.0.

Each check used a separate workspace built with `./examples/demo.sh`. Paths are shortened.

| # | Check | Result |
|---|---|---|
| 1 | Setup twice from a clean copy | **Pass** |
| 2 | Failure cases | **Pass** |
| 3 | End-to-end change in one session | **Pass** on the third run; see the first two below |
| 4 | Which rules and skills load per repo | **Pass** |
| 5 | Add a fourth repo | **Pass** |
| 6 | shellcheck and script tests | **Pass** |
| 7 | Other agents | Copilot CLI **pass**. Gemini, Codex and Cursor **not run** |
| 8 | Create a workspace from a cloned template | **Pass** |
| 9 | Real public projects | **Pass**, after fixing a rule-loading problem it exposed |
| 10 | Linux, through GitHub Actions | **Pass** |
| 11 | Windows, through GitHub Actions | **Pass**, after fixing the problems it exposed |

## 1. Setup is repeatable

```bash
./examples/demo.sh <folder> && cd <folder>
./scripts/setup.sh --install    # first run: clones 3 repos, writes 3 rule files, exit 0
./scripts/setup.sh              # second run
```

```
Setting up 3 repos
Nothing to change.
exit 0
```

A checksum over every file outside `.git`, `node_modules` and `.logs`, plus each repo's commit, branch and status, was identical before and after the second run. Each repo reported its own git root, and the home repo's `git status` was empty.

## 2. Failures are clear

| Case | Output | Exit |
|---|---|---|
| Missing path | `error: api: path does not exist: /no/such/api` | 2 |
| Invalid entries | `repo 'API Service': unsafe or invalid name...`, `repo 'bff': 'dependsOn' names unknown repo 'apii'`, `repo 'frontend': unknown field 'comands'` | 2 |
| Failing check in the BFF | The test failure from the log, then the summary below | 1 |

```
api                  PASS     build:ok test:ok
bff                  FAIL     build:ok lint:ok test:failed
frontend             PASS     build:ok lint:ok test:ok
```

The template as shipped also stops with `is still a placeholder` and exit 2 until `workspace.json` is edited.

## 3. End-to-end change

One `claude -p` session on the Sonnet model, started in the home repo with this prompt:

> Add a stockCount field (whole number of units in stock) to products in the API, pass it through the BFF, and show it on the product page in the frontend as "12 in stock". Use the branch feature/stock-count. Do not commit. Verify everything and summarize.

Edits and common commands were pre-approved, and pushing was blocked. In all three runs the agent chose the workspace skills itself.

| Run | Outcome | What changed afterwards |
|---|---|---|
| 1 | **Incomplete.** The BFF build failed because the test setup did not allow the type generator to run. The agent reported the failure and did not hand-edit the generated file | Allowed `npm` in the test setup |
| 2 | Change complete, checks passed. The agent could not use the workspace scripts after `cd` into a repo, so it ran the checks directly | Allowed `scripts/...` as well as `./scripts/...`, and told agents to return to the root |
| 3 | **Complete**, using the workspace scripts, in 80 seconds | See the note below |

Checked separately after run 3:

```
$ ./scripts/verify.sh --affected
api                  PASS     build:ok test:ok
bff                  PASS     build:ok lint:ok test:ok
frontend             PASS     build:ok lint:ok test:ok
contract  PASS     bff/contracts/api.openapi.json matches api/openapi.json
contract  PASS     frontend/contracts/bff.openapi.json matches bff/openapi.json
exit 0
```

- **Git:** all three repos were on `feature/stock-count` with 4, 6 and 4 uncommitted files. The home repo was clean.
- **Live page:** with the real API, BFF and frontend running, headless Chrome rendered `Desk lamp`, `$24.99` and `12 in stock`.

**Note.** In run 3 the BFF returned an error when an older API omitted the new field, which would break a staggered deployment. A line was then added to `rules/stacks/typescript-bff.md`. The end-to-end run was **not repeated** after that one-line change.

## 4. What loads for each repo

Separate sessions each read one file. An `InstructionsLoaded` hook recorded what loaded:

| File read | Loaded at start | Loaded on demand |
|---|---|---|
| `workspace.json` | `CLAUDE.md`, `AGENTS.md` | Nothing |
| `repos/api/pom.xml` | Same | `generated/api.md` only |
| `repos/bff/src/server.ts` | Same | `generated/bff.md` only |
| `repos/frontend/src/ProductCard.jsx` | Same | `generated/frontend.md` only |

All four workspace skills were listed in every session. `claude -p "/context all"` measured `CLAUDE.md` plus `AGENTS.md` at 929 tokens and the four skill descriptions at about 250. Both instruction files have since grown by a few lines.

The generated rules, in the run-3 session, loaded once each as the agent reached each repo. The agent also read the stack rule files by hand while planning, which duplicates a small amount of text. At that point the instructions told it not to. Check 9 showed that reading them is necessary, so the instructions now ask for it.

**To recheck after a Claude Code upgrade,** put this in a file and pass it with `--settings`. Then read one file in one repo and inspect the log:

```json
{ "hooks": { "InstructionsLoaded": [ { "hooks": [
  { "type": "command", "command": "jq -c '[.load_reason, .file_path]' >> /tmp/loaded.log" } ] } ] } }
```

## 5. A fourth repo

A Python repo on a new stack was added by following the README. Changes in the home repo:

```
 M workspace.json
?? rules/stacks/python-job.md
```

Setup cloned it and wrote its rules, `verify.sh worker` passed, and a session that read one of its files loaded only `generated/worker.md`.

## 6. Scripts

```
$ shellcheck -x scripts/*.sh scripts/lib/common.sh examples/demo.sh tests/run.sh    # no findings
$ ./tests/run.sh
36 tests, 0 failed
```

The tests cover preserving uncommitted work, failed clones, linked checkouts, stale rules, contract drift, 16 kinds of invalid manifest, keeping credentials out of error messages, and creating clean workspaces.

## 7. Other agents

- **Copilot CLI: pass.** After reading one BFF file it reported the shared rules, only the BFF's scoped rules, and all four skills.
- **Gemini CLI: not run.** It is installed, but the account requires a `GOOGLE_CLOUD_PROJECT` setting.
- **Codex and Cursor: not run.** They are not installed.

## 8. A workspace from a cloned template

`new-workspace.sh` was added after checks 1 to 5 and 7, and `demo.sh` now uses it. The template was committed to a local repository, cloned with `git clone`, and used as a new user would:

| Step | Result |
|---|---|
| `./scripts/new-workspace.sh ../shop-workspace` | Exit 0. No `examples/`, `tests/` or `docs/`. Own git repository, no commits, no remote |
| `./scripts/setup.sh` in it, unedited | Exit 2, naming the three placeholder URLs |
| `git status` in the cloned template | Clean |
| `./examples/demo.sh ../demo`, then `setup.sh --install` | Exit 0. A second `setup.sh` reported `Nothing to change.` |
| `./scripts/verify.sh` in the demo | All three repos and both contracts passed, exit 0 |

The agent sessions in checks 3, 4 and 7 were **not repeated** after this change. It did not alter the instructions, rules, skills or settings they rely on.

## 9. Real projects

The template was used on three active open-source projects, cloned over HTTPS:

| Repo | What it is | Part in the test |
|---|---|---|
| `spring-petclinic-rest` | Spring Boot API that owns an OpenAPI file | Affected |
| `spring-petclinic-angular` | Angular UI for that API | Affected; a stack the template had no rules for |
| `spring-petclinic-microservices` | A separate system with very similar code | Must be left alone |

### Ease of setup

- Creating the workspace, filling in `workspace.json` and running `setup.sh` was enough. Cloning took 14 seconds. The repos use different default branches, which needed no configuration.
- `verify.sh` found a problem before any code changed: the Angular repo needs Node 24.15 and the machine had 24.11. It was fixed for that repo only, in its manifest commands.
- Adding rules for the new stack took one short file.

### Effectiveness

The same request was given to separate Sonnet sessions: add an optional owner email, stored and validated by the API and editable in the UI. One used the template, and a control used the same clones in a plain folder with no template. Each case ran **once**.

| | Template, first version | Control, no template | Template, after the fix |
|---|---|---|---|
| Task complete | Yes | Yes | Yes |
| Build, lint and tests, rerun separately | Pass | Pass | Pass |
| Unrelated repo left alone | Yes | Yes | Yes |
| Updated the test of every changed UI component | Yes | No, missed one | Yes |
| Time | 888 s | 811 s | 249 s |
| Cost | $1.18 | $0.91 | $0.71 |

- **The template did not make the agent more capable.** Without it, a strong model found both repos, followed the requested branch name and tested thoroughly. This matches the studies in [research.md](research.md).
- **The third column cannot be compared on time or cost.** That run was told not to use Docker or browsers because disk space was low, so it tested less.
- **What the template adds** is repeatable setup on any machine, one command to check every repo, one place for team rules, and the same steps and report each time.

### The problem it exposed

In the first run **no scoped rule loaded automatically**. The agent read and edited files through shell commands, which do not trigger loading. It saw the rules only because it opened the files itself, against an instruction in `CLAUDE.md` that said not to.

`AGENTS.md`, `CLAUDE.md`, the implement skill and `repos.sh branch` now all point to the generated rule file. In the rerun the agent read the rules for the two affected repos, and only those, before its first edit. Automatic loading still did not happen, so the instruction is what delivers the rules.

Long repo names also broke the alignment of the result tables. That is fixed and covered by a test.

## 10. Linux

`.github/workflows/tests.yml` runs on every push and pull request. On Ubuntu with Bash 5.3, git 2.56 and jq 1.8:

- All 36 script tests passed, and shellcheck reported nothing.
- The demo was created and set up, a second setup reported `Nothing to change.`, and all three sample repos and both contracts passed.

The workflow also runs the script tests on macOS.

## 11. Windows

The script tests also run on Windows, in Git Bash 5.3 with git 2.56 and jq 1.8. Before the fixes, no test finished within 15 minutes. All of them pass now. The runs exposed these problems, all fixed:

- `setup.sh` hung. It piped each rule into `cmp`, which stops reading early, and the writer then waited forever.
- A path such as `C:/code/api` was taken as relative.
- A new workspace got a copy of the skills in place of the link.

A separate run started the scripts from PowerShell, in a folder with a space in its name. It created the demo, set it up twice, and linked a repo by its Windows path. The link was a junction, and an edit through it changed the original checkout.

## Not tested

- Your own private repos, and cloning over SSH. Check 9 used public repos over HTTPS.
- A real BFF. The real projects in check 9 were an API, a UI that calls it directly, and an unrelated system.
- Agent sessions on Windows, and the sample repos' own builds there. Check 11 covers the scripts.
- Agent sessions on Linux. Check 10 covers the scripts there, not an agent.
- An interactive Claude Code session, including the trust prompt. All sessions used `claude -p`.
