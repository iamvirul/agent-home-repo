---
name: plan-cross-repo-change
description: Plan a change that spans more than one repo in this workspace. Use before editing when a task may touch several of the repos in workspace.json, such as adding a field from the API through to the UI.
---

# Plan a cross-repo change

Do not edit project files in this skill.

1. **Read `workspace.json`.** Use `role` and `dependsOn` to list the repos that could be affected.
2. **Confirm with evidence.** Search each candidate for the entity, endpoint or field involved. Drop repos with no real usage, and add any you did not expect.
3. **Check the starting point** with `./scripts/repos.sh status`. Point out uncommitted work or unexpected branches.
4. **Define the contract change.** Name the contract file, the exact field or endpoint, its type, whether it is required, and an example value. State whether it is backward compatible.
5. **Write the plan** in this form:

   - **Goal:** one sentence
   - **Branch:** one name for all affected repos
   - **Contract:** the change from step 4
   - **Repos, in dependency order:** for each one, the files to change and the tests to add
   - **Not affected:** each remaining repo, with the reason
   - **Risks and open questions**

6. **Get approval** if the change is breaking, if the contract is ambiguous, or if the user asked to review the plan. Otherwise continue with `implement-cross-repo-change`.
