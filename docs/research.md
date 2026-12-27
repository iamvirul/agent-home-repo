# Research: one agent session across several repositories

All links were accessed on **2026-12-27**. Tests ran on macOS with Claude Code 2.1.358 and GitHub Copilot CLI 1.0.128.

Every significant claim carries one of these labels:

- **[Documented]**: stated by the project's own documentation or source.
- **[Tested]**: observed here. Method and limits are in [Tests](#tests).
- **[Reported]**: from an issue or a third-party post, not confirmed here.
- **[Inference]**: my conclusion from the above.

## Summary

1. The best fit is a home repo that holds **independent clones inside it**, at `repos/<name>/`, driven by a manifest.
2. Path-scoped rules keep unrelated rules out of context, but they load on their own only when the agent uses its file tools. An explicit instruction to read them is needed as well.
3. Three behaviors would break a simple version of this design without any error message:
   - `@` imports inside a path-scoped rule load for **every** repo at session start.
   - A search from the home root skips the clones, because they are gitignored.
   - A linked checkout gets no scoped rules unless it is also registered as an additional directory.
4. No existing tool found covers scoped rules, per-repo checks and contract drift together. `gitkb/meta` is the strongest neighbor and works as an optional add-on.

## Claude Code: what loads, and from where

| Configuration | Working directory | Subfolder (nested clone) | `--add-dir` directory |
|---|---|---|---|
| `CLAUDE.md` | At launch, with parent folders' files [Documented][mem] | When a file there is touched [Documented][mem] [Tested: B, K] | Only with `CLAUDE_CODE_ADDITIONAL_DIRECTORIES_CLAUDE_MD=1` [Documented][mem] [Tested: E1, E2] |
| `AGENTS.md` | Only if no `CLAUDE.md` exists there or above, by default [Documented][mem] | Same condition [Documented][mem] [Tested: A] | Never [Documented][mem] |
| Rules without `paths` | At launch [Documented][mem] | When a file there is touched [Documented][mem] | With the same variable [Documented][mem] [Tested: E2] |
| Rules with `paths` | When a matching file is touched [Documented][mem] [Tested: G, K] | Not tested | **Never** [Documented][mem] [Tested: E2] |
| Skills | At launch [Documented][skills] | After a file there is touched [Documented][skills]. **Did not appear** in one test (J) | At launch [Documented][perm] [Tested: E1] |
| Subagents and commands | At launch [Documented][perm] | Not tested | At launch [Documented][perm] |
| Hooks and most settings | Yes [Documented][perm] | No [Documented][perm] | No, apart from two plugin keys [Documented][perm] |

Further points that shaped the design:

- Files are **concatenated, not overridden**. If two conflict, Claude may pick either one. [Documented][mem] Precedence therefore has to be written into the text.
- Imports help organization but do not save context. [Documented][mem] The docs do not say how imports behave inside a path-scoped rule. Here they loaded at session start, for all repos. [Tested: A, B]
- Edits made through shell commands such as `sed -i` do not trigger path-scoped rules. [Documented][mem]
- Grep skips gitignored files; Glob does not. [Documented][tools]
- Plugins can share skills, hooks and agents, but a `CLAUDE.md` in a plugin is not loaded. [Documented][plug] A plugin can distribute the skills here, but not the always-on rules. [Inference]
- Claude Code recommends under 200 lines per `CLAUDE.md`. [Documented][mem]

## Cross-agent conventions

| Agent | Shared instructions | Scoping | Project skills |
|---|---|---|---|
| Claude Code | `CLAUDE.md`, or `AGENTS.md` by import or fallback [Documented][mem] | `.claude/rules` with `paths` [Documented][mem] | `.claude/skills` [Documented][skills] |
| Codex | `AGENTS.md`, project root down to the launch folder, 32 KiB limit [Documented][codex] | By launch folder only [Documented][codex] | `.agents/skills`, follows symlinks [Documented][codexskills] |
| GitHub Copilot | `AGENTS.md`; the nearest file takes precedence [Documented][copilot] | `applyTo` globs [Documented][copilot]. The CLI also applied only the relevant `.claude/rules` file [Tested: X1] | `.github/skills`, `.claude/skills` or `.agents/skills` [Documented][copilotskills] |
| Cursor | `AGENTS.md`, root and nested [Documented][cursor] | Nested files; users report reliability problems [Reported][cursorbug] | `.agents/skills`, `.cursor/skills` [Documented][cursorskills] |
| Gemini CLI | `GEMINI.md`; `AGENTS.md` through `context.fileName` [Documented][gemini] | Loads files near the ones it touches [Documented][gemini] | `.gemini/skills`, `.agents/skills` [Documented][geminiskills] |

`AGENTS.md` is plain Markdown, and the closest file to the edited one wins. [Documented][agentsmd] `SKILL.md` is an open format that needs only `name` and `description`. [Documented][agentskills]

**Consequence:** write shared rules in `AGENTS.md`, import it from `CLAUDE.md`, and expose one skills folder under both paths. [Inference]

## Multi-repo layouts

| Layout | Strength | Problem for this goal |
|---|---|---|
| Nested, gitignored clones | Every feature that depends on the working directory applies | Root search needs an `.ignore` file [Tested: D1, D2] |
| Sibling clones with `--add-dir` | Leaves existing folders alone | Path-scoped rules never load [Documented][mem] |
| Git submodules | Pins exact versions | By default `submodule update` checks out a detached HEAD [Documented][submodule], and each change also needs a pointer commit in the parent [Inference] |
| Git subtree | One repository, no extra metadata [Documented][subtree] | Merges project history into the home repo, so PRs are no longer native to each project [Inference] |
| Symlinks to checkouts | Reuses existing clones | Skipped by root search [Tested]; scoped rules need extra registration [Tested: C, F, I] |
| Git worktrees | Several branches of one repo at once [Documented][worktree] | Solves parallel work, not multi-repo work. A complement to the others [Inference] |
| Monorepo migration | Atomic changes, one PR | Needs changes to every project, its CI and its ownership [Inference] |

## Prior art

| Project | State on 2026-12-27 | Already solves | Gap for this goal |
|---|---|---|---|
| [gitkb/meta][meta] | 2,602 stars, v0.4.1, pushed 2026-12-18, MIT | Manifest, cloning, running commands across repos, dependency data, worktree sets, MCP server, agent skills | Its README describes no stack-scoped rules, per-repo lint/test definitions or contract comparison. Adds a Rust binary |
| [agentspace][agentspace] | 1 star, MIT | Generates a manifest, per-repo agents and a contracts layer | Close in concept, but very little adoption. Contract commands need another tool |
| [ai-workspace-template][aiws] | 9 stars, **archived** | Shared `AGENTS.md`, skills distribution, repo status at session start | Unmaintained, uses submodules, needs Python tooling |
| [ruler][ruler] | 3,029 stars, active, MIT | Copies one rule set to many agents | Does not manage multiple repos |
| [git-repo][gitrepo] | Active, Apache-2.0 | Large multi-repo checkouts | No agent features |

A March 2026 [write-up of the "agents meta-repo" pattern][seylox] describes workflow guides for cross-repo changes and an agent that sets up the workspace itself. This template uses the same idea.

### Does context help?

- A study of repository context files found they do **not generally improve task success** and raise inference cost by **over 20% on average**. Agents did follow specific instructions; repository overviews did not help. [Documented][arxiv1]
- A second study, using Claude Code and Codex on 17 tasks, found no measurable effect on correctness. Failures came from implementation skill, not missing repository knowledge. [Documented][arxiv2]

Neither study tested cross-repo work. For this template: keep always-loaded text short, state only what an agent cannot discover, and rely on checks more than prose. [Inference]

## Cross-repo contracts

- **OpenAPI file owned by the provider.** Works for Java and TypeScript, and can be reviewed before implementation starts. [Inference]
- **Generated types.** `openapi-typescript` creates runtime-free TypeScript types from OpenAPI 3.0 and 3.1 without Java. [Documented][oats] A removed or renamed field then becomes a compile error in the BFF. [Inference] Version 7.13.0 declares a peer dependency on TypeScript 5.x. [Tested: `npm view`]
- **Contract testing.** Pact checks that messages between applications match a shared contract. [Documented][pact] It adds libraries, and usually a broker, to the project repos, so it is an optional later step. [Inference]
- **Chosen baseline.** Each consumer keeps a copy of the provider's contract, and the home repo fails verification when a copy differs. This needs no service and no extra dependency. [Inference]

## Comparison

Scores run from 1 (poor) to 5 (strong). They are judgments based on the evidence above, not measurements. "Context size" means how well irrelevant rules stay out of context.

| Architecture | Setup effort | Rule reuse | Context size | Cross-repo changes | Git and PR workflow | Team sharing | Portability | Total |
|---|---|---|---|---|---|---|---|---|
| **A. Home repo with nested clones and a manifest** | 4 | 5 | 5 | 5 | 5 | 5 | 4 | **33** |
| B. Sibling clones with `--add-dir` | 4 | 3 | 2 | 4 | 5 | 3 | 2 | 23 |
| C. Home repo with submodules | 3 | 5 | 5 | 4 | 2 | 4 | 4 | 27 |
| D. Hub of symlinks | 3 | 4 | 4 | 3 | 5 | 2 | 2 | 23 |
| E. `gitkb/meta` without added rules | 4 | 3 | 2 | 5 | 5 | 5 | 4 | 28 |
| F. Shared plugin installed in every repo | 3 | 4 | 4 | 1 | 5 | 4 | 1 | 22 |
| G. Monorepo migration | 1 | 5 | 4 | 5 | 3 | 5 | 5 | 28 |

**A** leads because nothing else gives scoped rules and untouched project repos together. **E** is the closest alternative, and the two combine well: `meta` can manage the clones while this template supplies the rules, skills and checks.

## Recommendation: build thin, borrow the rest

Build a small template on Claude Code's own features, `AGENTS.md` and `SKILL.md`. Do not rebuild what `meta` does well, such as worktree sets, bulk git commands or nested workspaces. Consider adding it at around ten repos, or when parallel tasks become routine.

**Gaps that remain with every option found:**

- No tool merges PRs in several repos atomically. Changes must stay backward compatible between merges.
- Only Claude Code and Copilot CLI were seen loading scoped rules automatically, and Claude Code did not when it worked through shell commands on a real task. Every agent therefore also gets a written instruction to read them.
- In a comparison on real projects, a capable model finished the task equally well without any template. See [verification.md](verification.md), check 9.

## Tests

Each test was a separate `claude -p` session on the Haiku model, using small fixture repos with unique codewords. An `InstructionsLoaded` hook recorded what loaded and why. **Each case ran once** unless noted, so read these as observations rather than guarantees.

| ID | Setup | Result |
|---|---|---|
| A, B | Scoped rule containing an `@` import | The rule loaded only for the touched repo, but **imports for all repos loaded at session start** |
| B, K | Nested clone with its own `CLAUDE.md` | Loaded when a file there was read |
| A | Nested clone with only `AGENTS.md`, root `CLAUDE.md` present | The nested `AGENTS.md` did not load |
| G | Rule content written directly into the scoped file | Only the touched repo's rules loaded. The agent followed a pointer to the repo's own `AGENTS.md` before editing |
| K | `cat` on one repo, Read on another | Both repos' rules loaded, each when touched |
| H | Root `AGENTS.md` with no `CLAUDE.md` | The root `AGENTS.md` **did not load**, contrary to the docs. Cause not found, so the template keeps a `CLAUDE.md` that imports it |
| J | Skill inside a nested clone | Not listed after touching the repo, contrary to the docs. One run, inconclusive |
| C | Symlinked repo | Readable, but **no scoped rule loaded** |
| F, I | Symlinked repo also added with `--add-dir` (F) or `additionalDirectories` (I) | The scoped rule loaded, and editing worked (I) |
| D1 | Search from the root, `repos/` gitignored | **"None found"**, although two files matched |
| D2 | Same, with an `.ignore` file containing `!/repos/` | Both files found. Adding `!/repos/**` also exposed `node_modules`, so it is not used |
| E1, E2 | Sibling directory through `--add-dir` | Its skills loaded. `CLAUDE.md` and unscoped rules loaded only with the variable. The scoped rule never loaded |
| X1 | Copilot CLI in the home repo (ran twice) | Saw the shared rules, only the touched repo's scoped rules, and the skills. In the first run it also saw that repo's `AGENTS.md` |

**Not run**

- Gemini CLI: installed, but the account requires a `GOOGLE_CLOUD_PROJECT` setting.
- Codex and Cursor: not installed.

**Discarded run.** A first round ran in the session's temporary folder and loaded no instructions at all. The debug log showed Claude Code skips instruction files there on purpose. Those results were thrown away and the tests repeated in a normal folder.

[mem]: https://code.claude.com/docs/en/memory
[skills]: https://code.claude.com/docs/en/skills
[perm]: https://code.claude.com/docs/en/permissions#additional-directories-grant-file-access-not-configuration
[tools]: https://code.claude.com/docs/en/tools-reference
[plug]: https://code.claude.com/docs/en/plugins/components
[codex]: https://developers.openai.com/codex/guides/agents-md
[codexskills]: https://developers.openai.com/codex/skills
[copilot]: https://docs.github.com/en/copilot/how-tos/configure-custom-instructions/add-repository-instructions
[copilotskills]: https://docs.github.com/en/copilot/concepts/agents/about-agent-skills
[cursor]: https://cursor.com/docs/rules.md
[cursorskills]: https://cursor.com/docs/skills.md
[cursorbug]: https://forum.cursor.com/t/nested-agents-md-files-not-being-loaded/138411
[gemini]: https://github.com/google-gemini/gemini-cli/blob/main/docs/cli/gemini-md.md
[geminiskills]: https://github.com/google-gemini/gemini-cli/blob/main/docs/cli/skills.md
[agentsmd]: https://agents.md/
[agentskills]: https://agentskills.io/specification
[submodule]: https://git-scm.com/docs/git-submodule
[subtree]: https://github.com/git/git/blob/master/contrib/subtree/git-subtree.adoc
[worktree]: https://git-scm.com/docs/git-worktree
[meta]: https://github.com/gitkb/meta
[agentspace]: https://github.com/irucsS-9/agentspace
[aiws]: https://github.com/MichaelYochpaz/ai-workspace-template
[ruler]: https://github.com/intellectronica/ruler
[gitrepo]: https://gerrit.googlesource.com/git-repo/
[seylox]: https://seylox.github.io/2026/03/05/blog-agents-meta-repo-pattern.html
[arxiv1]: https://arxiv.org/abs/2602.11988
[arxiv2]: https://arxiv.org/abs/2607.27250
[oats]: https://openapi-ts.dev/introduction
[pact]: https://docs.pact.io/
