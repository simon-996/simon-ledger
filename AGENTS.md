# Simon Ledger Workspace Guidelines (`AGENTS.md`)

This workspace coordinates three independent Git repositories (default branch: `master`):

| Repository | Stack | Default Branch | Verification Commands |
| --- | --- | --- | --- |
| `simon_ledger_flutter/` | Flutter client | `master` | `flutter analyze --no-fatal-infos`, `flutter test` |
| `simon-ledger-api/` | Spring Boot 3.5 / Java 21 (Maven) | `master` | `mvn test` |
| `simon-ledger-admin/` | React 19 + Vite + Vitest | `master` | `npm run lint`, `npm test`, `npm run build` |

All three repositories already list `.worktrees/` in `.gitignore` and contain their own repo-level `AGENTS.md`.

---

## 1. Branch & Worktree Workflow (Required by Default)

Every feature, bug fix, performance change, or refactor MUST be developed in an isolated branch and `git worktree` so the primary checkout stays clean on `master` and parallel tasks do not collide.

1. **Keep the primary checkout clean on `master`**
   - Do not implement feature/fix code directly on `master` in the primary checkout.
   - Narrow exemption: tiny, single-file doc/typo/config tweaks with no concurrent work may be edited directly only if explicitly agreed by the user.
2. **Branch naming**
   - `feat/<short-slug>` — new features
   - `fix/<short-slug>` — bug fixes
   - `perf/<short-slug>` — performance work
   - `refactor/<short-slug>` — refactoring
   - `docs/<short-slug>` — standalone documentation
   - Keep `<short-slug>` concise (e.g., `feat/ledger-export`) to avoid Windows MAX_PATH issues with Gradle/Node paths.
3. **Create a branch + worktree**
   From the target repository root:
   ```powershell
   git fetch origin # when remote is reachable
   git worktree add -b <type>/<short-slug> .worktrees/<short-slug> master
   ```
4. **Cross-repo changes**
   - When a feature spans multiple repos, use the **same `<type>/<short-slug>` branch name and `.worktrees/<short-slug>` directory name** in every affected repo.
   - Merge back in dependency order: `simon-ledger-api` first, then `simon_ledger_flutter` and/or `simon-ledger-admin`.

---

## 2. Worktree Environment Setup

Untracked/gitignored local configuration and dependency directories are not copied automatically into `.worktrees/<short-slug>`:

- **`simon_ledger_flutter/`**:
  - Run `flutter pub get` inside the worktree before testing or building.
  - Copy/link `android/local.properties` (and `android/key.properties` if release signing is needed) into the worktree when running Android/Gradle tasks.
- **`simon-ledger-admin/`**:
  - Run `npm ci` inside the worktree before running `lint`, `test`, or `build`.
  - Copy `.env.local` if local dev environment variables are needed.
- **`simon-ledger-api/`**:
  - Maven shares the local `~/.m2` cache automatically across worktrees.

---

## 3. Testing, Sync & Merge Gate

Before merging any branch back into `master`:

1. **Test coverage**: Add or update automated tests covering new behavior, edge cases, and regression guards.
2. **Sync latest `master` inside the worktree**:
   ```powershell
   git fetch origin # if available
   git merge master
   ```
   Resolve any merge conflicts in the worktree (never blindly overwrite).
3. **Run full verification after syncing `master`**:
   - `simon_ledger_flutter`: `flutter analyze --no-fatal-infos` and `flutter test` (if unrelated pre-existing failures exist, verify they already fail identically on `master` and document them).
   - `simon-ledger-api`: `mvn test`.
   - `simon-ledger-admin`: `npm run lint`, `npm test`, and `npm run build`.

---

## 4. Merge Back & Cleanup (Mandatory)

Once verified green in the worktree:

1. Return to the primary checkout on `master` and merge the feature branch:
   ```powershell
   git checkout master
   git merge --no-ff <type>/<short-slug> # or fast-forward after syncing master
   ```
   If any conflict resolution happened during merge, re-run verification on `master`.
2. Clean up the worktree and merged branch immediately:
   ```powershell
   git worktree remove .worktrees/<short-slug>
   git worktree prune
   git branch -d <type>/<short-slug>
   ```
3. Keep repositories clean: do not leave temporary `.log` files, dangling `.worktrees/*` folders, or unmerged stale local branches behind.
