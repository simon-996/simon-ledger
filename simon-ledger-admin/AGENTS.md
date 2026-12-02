# Simon Ledger Admin Guidelines (`AGENTS.md`)

Stack: React 19 / TypeScript / Vite / Vitest. Default branch: `master`. `.worktrees/` is already ignored in `.gitignore`.

## 1. Branch & Worktree Workflow (Required by Default)

Do not develop features, fixes, or refactors directly on `master` in the primary checkout. Isolate each task in its own branch and worktree (tiny single-file doc/typo tweaks with no concurrent work may be exempted only if explicitly agreed by the user):

```powershell
git fetch origin # when remote is reachable
git worktree add -b <type>/<short-slug> .worktrees/<short-slug> master
```

- **Branch prefixes**: `feat/`, `fix/`, `perf/`, `refactor/`, `docs/`.
- **Cross-repo coordination**: if the task also updates `simon-ledger-api` or `simon_ledger_flutter`, use the same `<type>/<short-slug>` branch and `.worktrees/<short-slug>` directory name in each repo, and merge `simon-ledger-api` first.

## 2. Worktree Environment Setup

Because `git worktree` only checks out tracked files:

1. Run `npm ci` inside `.worktrees/<short-slug>` before running lint, tests, or builds.
2. Copy `.env.local` from the primary checkout into `.worktrees/<short-slug>/` if local environment overrides are needed.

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

From the primary checkout on `master`:

```powershell
git checkout master
git merge --no-ff <type>/<short-slug> # or fast-forward after syncing master
git worktree remove .worktrees/<short-slug>
git worktree prune
git branch -d <type>/<short-slug>
```

Do not leave dangling worktrees, build artifacts, or stale local branches behind.
