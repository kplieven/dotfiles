---
name: starting-development-work
description: Choose the workspace for repository changes before implementation begins. Use when asked to implement, modify, or otherwise make changes in a repository.
---

# Starting Development Work

Before beginning repository-modifying work, establish where the work should happen. Do not apply code or run commands that can mutate the repository until the location is settled.

## When to use

Use this skill when a task will edit repository files or run commands that may change the checkout. Do not use it for read-only questions, codebase exploration, reviews, or branch-finishing tasks.

## Choose the workspace

1. If the user already specified in-place or worktree for this task, use that choice; do not ask again.
2. Otherwise, ask one concise question with exactly these choices:
   - **In-place** — use the current checkout and its working tree.
   - **Worktree** — use a separate, isolated checkout for this task.
3. If the user's answer is unclear, clarify before making changes.
4. Do not treat silence, a general request to proceed, or a previous task's choice as a location selection for this task.

## Start in the selected workspace

- For **in-place**, make changes only in the current checkout. First inspect its status and preserve any existing user changes; do not overwrite or discard them.
- For **worktree**, create or use a separate worktree for the same repository and task. Do not silently use the current checkout if worktree creation is unavailable.
- In a chat or other context without a repository workspace, identify the configured repository and use the environment's supported coding-session/workspace mechanism. Match the user's selection: in-place means the shared/current checkout; worktree means an isolated checkout.
- If the requested repository or workspace type is unavailable, explain the constraint and wait for the user to choose how to proceed. Never silently substitute the other workspace type.
- Once the selected workspace is ready, state where work will happen and proceed with the requested task. Continue to follow all higher-priority instructions and repository permissions.

Use `finishing-a-development-branch` separately when the user later asks to wrap up or integrate completed branch work.

