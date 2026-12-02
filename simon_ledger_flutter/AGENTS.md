# Simon Ledger Flutter Guidelines (`AGENTS.md`)

This directory is part of the `simon-ledger` monorepo: branches and worktrees are managed once at the repo root (see the root `AGENTS.md`), where `.worktrees/` lives and is already ignored.

## 1. Branch & Worktree Workflow (Required by Default)

Do not develop features, fixes, performance optimizations, or refactors directly on `master` in the primary checkout. Always isolate work in a branch + worktree (tiny single-file doc/typo tweaks with no concurrent work may be exempted only if explicitly agreed by the user):

```powershell
# run at the monorepo root, shared by all three packages
git fetch origin # when remote is reachable
git worktree add -b <type>/<short-slug> .worktrees/<short-slug> master
```

- **Branch prefixes**: `feat/`, `fix/`, `perf/`, `refactor/`, `docs/`.
- **Short slugs on Windows**: keep `<short-slug>` brief (e.g., `perf/glass-scroll`). Worktree paths are one level deeper than before (`.worktrees/<short-slug>/simon_ledger_flutter/android/...`), so long slugs push Gradle builds closer to the Windows path limit.
- **Cross-package changes**: if the task also modifies `simon-ledger-api/` or `simon-ledger-admin/`, edit them in the same branch and the same worktree and commit together. No per-repo branch alignment or merge ordering is needed any more.

## 2. Worktree Environment Setup

Because `git worktree` only checks out tracked files:

1. Run `flutter pub get` inside `.worktrees/<short-slug>/simon_ledger_flutter` before running tests or builds.
2. When building/running Android from a worktree, copy `android/local.properties` (and `android/key.properties` if release signing is needed) from the primary checkout into `.worktrees/<short-slug>/simon_ledger_flutter/android/`.

## 3. Testing & Pre-Merge Gate

1. Add or update unit/widget tests (`test/*_test.dart`) covering new functionality and bug/performance regressions.
2. Sync latest `master` into your worktree branch and resolve any conflicts:
   ```powershell
   git merge master
   ```
3. Run verification after the sync:
   ```powershell
   flutter analyze --no-fatal-infos
   flutter test
   ```
   If Android native code (`android/`) was modified, also run a Gradle compilation check (e.g., `.\gradlew.bat compileProfileKotlin` or `flutter build apk --debug`).

## 4. Merge Back & Cleanup (Mandatory)

From the monorepo root, on `master`:

```powershell
git checkout master
git merge --no-ff <type>/<short-slug> # or fast-forward after syncing master
git worktree remove .worktrees/<short-slug>
git worktree prune
git branch -d <type>/<short-slug>
```

Do not commit temporary `*.log` files, APK outputs, or leave dangling worktrees / stale merged branches behind.
