# Simon Ledger Admin Guidelines (`AGENTS.md`)

Stack: React 19 / TypeScript / Vite / Vitest. This directory is part of the `simon-ledger` monorepo: branches and worktrees are managed once at the repo root (see the root `AGENTS.md`), where `.worktrees/` lives and is already ignored.

## 1. Branch & Worktree Workflow (Required by Default)

Do not develop features, fixes, or refactors directly on `master` in the primary checkout. Isolate each task in its own branch and worktree (tiny single-file doc/typo tweaks with no concurrent work may be exempted only if explicitly agreed by the user):

```powershell
# run at the monorepo root, shared by all three packages
git fetch origin # when remote is reachable
git worktree add -b <type>/<short-slug> .worktrees/<short-slug> master
```

- **Branch prefixes**: `feat/`, `fix/`, `perf/`, `refactor/`, `docs/`.
- **Cross-package changes**: if the task also updates `simon-ledger-api/` or `simon_ledger_flutter/`, edit them in the same branch and the same worktree and commit together. No per-repo branch alignment or merge ordering is needed any more.

## 2. Worktree Environment Setup

Because `git worktree` only checks out tracked files:

1. Run `npm ci` inside `.worktrees/<short-slug>/simon-ledger-admin` before running lint, tests, or builds.
2. Copy `.env.local` from the primary checkout into `.worktrees/<short-slug>/simon-ledger-admin/` if local environment overrides are needed.

## 3. Testing & Pre-Merge Gate

1. Add or update Vitest / React Testing Library tests covering new components, hooks, and regression cases.
2. Sync latest `master` into your worktree branch and resolve any conflicts:
   ```powershell
   git merge master
   ```
3. Run full verification after syncing `master`:
   ```powershell
   npm run lint
   npm test
   npm run build
   ```

## 4. Merge Back & Cleanup (Mandatory)

From the monorepo root, on `master`:

```powershell
git checkout master
git merge --no-ff <type>/<short-slug> # or fast-forward after syncing master
git worktree remove .worktrees/<short-slug>
git worktree prune
git branch -d <type>/<short-slug>
```

Do not leave dangling worktrees, build artifacts, or stale local branches behind.
