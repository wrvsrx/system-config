## Git Worktrees

- When editing a Git repository, prefer creating a dedicated Git worktree under `<repo-root>/.worktrees/<task-name>` on a new named branch (avoid detached HEAD), especially when the main working tree has uncommitted changes, when doing multi-step or risky changes, or when working in parallel with other sessions/agents.
- Direct in-place edits are fine when you are already inside a dedicated worktree, when the user asks for in-place changes, or for small localized edits on a clean main working tree (or when local `path:` / dev-server workflows depend on the main checkout path).
- Ensure `.worktrees/` is git-ignored before creating a worktree; if it is not ignored by global gitignore, add `.worktrees/` to `.git/info/exclude` instead of modifying the repository's tracked `.gitignore`.
- Watch for untracked local files (such as `.env`) or path-based references (such as Nix `path:` inputs) that remain in the main checkout, and follow any relevant worktree build skill (e.g., Rust worktree caching) when building inside a linked worktree.
- When finishing, clearly report the worktree path and branch name, and remove temporary worktrees once their changes are merged or no longer needed.
