---
name: implement-cross-repo-change
description: Implement an agreed change across several repos in this workspace, in dependency order, on one shared branch name. Use after plan-cross-repo-change.
---

# Implement a cross-repo change

You need a plan that names the affected repos, the contract change and a branch. If there is none, use `plan-cross-repo-change` first.

1. **Branch:** `./scripts/repos.sh branch <name> <repo...>` with only the affected repos. If it reports uncommitted work, ask the user what to do with it.
2. **Contract first.** Edit the provider's contract file. If `contracts` in `workspace.json` lists consumer copies, copy the file to each one now.
3. **For each repo, providers before consumers:**
   1. Read `.claude/rules/generated/<repo>.md` unless its rules are already in your context.
   2. Rerun code generators if the contract changed.
   3. Make the change and add or update its tests.
   4. Run `./scripts/verify.sh <repo>` and fix failures before moving on. A contract mismatch with a repo you have not reached yet is expected.
4. **If the contract turns out to be wrong,** stop, fix it at the provider, and redo the repos that depend on it. Do not work around it in a consumer.
5. Continue with `verify-cross-repo-change`.

Commit only if the user asked for commits. Commit in each project repo separately, and never push.
