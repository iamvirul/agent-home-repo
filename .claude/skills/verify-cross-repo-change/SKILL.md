---
name: verify-cross-repo-change
description: Verify every repo affected by a change in this workspace and report the results. Use after changing one or more project repos, or when asked whether the workspace is healthy.
---

# Verify a cross-repo change

1. Run `./scripts/verify.sh --affected`. If dependencies changed or were never installed, add `--install`.
2. If something fails, read `.logs/<repo>.log`, fix the cause in the repo that owns it, and rerun. Do not weaken a test or a check to make it pass.
3. Follow the new or changed field through each repo's diff (`git -C repos/<name> diff`). Confirm that its name, type and optionality agree in every repo.
4. Run `./scripts/repos.sh status` and confirm that the affected repos share one branch and that no other repo changed.
5. Report:

   | Repo | Change | Build | Lint | Test |
   |---|---|---|---|---|

   Then add the contract check results, anything skipped or not run and why, and the PR merge order (providers first).
