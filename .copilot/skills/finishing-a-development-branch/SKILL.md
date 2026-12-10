---
name: finishing-a-development-branch
description: Finish an implemented development branch by checking its state, reporting validation, and helping choose how to integrate it. Use when asked to finish, wrap up, or integrate completed branch work.
---

# Finishing a Development Branch

Help the user decide what to do with completed work, then do only what they explicitly choose. Do not continue implementation under this skill.

## 1. Inspect before recommending

- Read the repository's contribution and test instructions, and follow the user's current instructions.
- Identify the current branch, repository root, working-tree changes, upstream, remotes, and whether this is a linked worktree or detached checkout. Do not assume the default branch is `main`, that GitHub is the forge, or that this workspace is yours to remove.
- Review the staged and unstaged diffs and recent branch history enough to describe what is being finished. Do not stage, commit, amend, or discard changes during inspection.
- Determine the proposed base branch from explicit user direction or reliable repository context. If it is ambiguous, ask which base to target before offering merge or PR actions.
- If the tree has uncommitted changes, identify them and ask how the user wants to handle them before any action that could incorporate, overwrite, or require removing them. Never stage everything as a shortcut.

## 2. Report validation status

- Reuse recent validation only if it applies to the exact current tree. Otherwise, identify the appropriate checks from repository guidance.
- Run suitable quick local tests when allowed by the user's instructions. Before a build or intensive/long-running check, ask first and provide the exact command and a concise load estimate.
- If the user specifically asks for a commit, push, or amend, follow that instruction without running tests, builds, or reviews first unless the user asks for them.
- If a check fails, report the relevant failure and stop before integration. Do not hide failures or claim the branch is ready.
- Do not imply that tests alone prove integration is safe; report what was and was not checked.

## 3. Offer only applicable choices

Summarize the branch, base, workspace state, and validation status. Then present concise choices supported by the actual environment, typically:

1. Merge locally into the confirmed base branch.
2. Push the branch and create a pull request against the confirmed base.
3. Keep the branch and workspace unchanged.

Do not offer an unavailable or unsafe option. Explain briefly if, for example, the workspace is detached, the base is uncertain, or the required forge tooling is unavailable. Wait for the user's selection; do not infer it from statements like “looks good” or “we're done.”

## 4. Perform only the selected action

- **Local merge:** Use only the confirmed target branch. Check that the operation will not overwrite uncommitted work or require an unsafe branch/worktree switch. Stop and report conflicts or unexpected repository state; never force a merge or reset to make it proceed.
- **Push and pull request:** The user's selection authorizes the requested push and PR creation. Use the existing remote and repository conventions, never force-push, and check for an existing PR before creating one. If the remote has moved or the push is rejected, stop and explain; do not rewrite history to bypass it.
- **Keep as-is:** Make no integration or cleanup changes. Report the branch and workspace location when available.

After an action, verify its result using a proportionate, non-destructive check and report the outcome. Keep the worktree and branch unless the user separately asks to remove them. Do not automatically delete branches, remove worktrees, or prune worktree registrations after merging or opening a PR.

## Safety boundaries

- A merge, push, PR, commit, branch deletion, worktree removal, and discard are distinct actions. Permission for one does not authorize the others.
- Never force-push, force-remove a worktree, reset, or discard user changes to “clean up.” If the user asks to discard or delete work, first identify exactly what would be lost and obtain clear confirmation before proceeding.
- If worktree ownership or cleanup responsibility is uncertain, leave it in place.
- The in-place-versus-worktree choice belongs at the start of a task, not when finishing it. Do not ask that question here; use a separate start-work workflow for it.

