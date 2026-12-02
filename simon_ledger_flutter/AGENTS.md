# Simon Ledger Flutter Guidelines (`AGENTS.md`)

Default branch: `master`. `.worktrees/` is already ignored in `.gitignore`.

## 1. Branch & Worktree Workflow (Required by Default)

Do not develop features, fixes, performance optimizations, or refactors directly on `master` in the primary checkout. Always isolate work in a branch + worktree (tiny single-file doc/typo tweaks with no concurrent work may be exempted only if explicitly agreed by the user):

```powershell
git fetch origin # when remote is reachable
git worktree add -b <type>/<short-slug> .worktrees/<short-slug> master
```

- **Branch prefixes**: `feat/`, `fix/`, `perf/`, `refactor/`, `docs/`.
- **Short slugs on Windows**: keep `<short-slug>` brief (e.g., `perf/glass-scroll`) so nested `.worktrees/<short-slug>/android/...` paths stay well below Windows path limits during Gradle builds.
- **Cross-repo coordination**: if the task also modifies `simon-ledger-api` or `simon-ledger-admin`, use the same `<type>/<short-slug>` branch and `.worktrees/<short-slug>` directory name in each repo, and merge `simon-ledger-api` first.

## 2. Worktree Environment Setup

Because `git worktree` only checks out tracked files:

1. Run `flutter pub get` inside `.worktrees/<short-slug>` before running tests or builds.
2. When building/running Android from a worktree, copy `android/local.properties` (and `android/key.properties` if release signing is needed) from the primary checkout into `.worktrees/<short-slug>/android/`.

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

From the primary checkout on `master`:

```powershell
git checkout master
git merge --no-ff <type>/<short-slug> # or fast-forward after syncing master
git worktree remove .worktrees/<short-slug>
git worktree prune
git branch -d <type>/<short-slug>
```

Do not commit temporary `*.log` files, APK outputs, or leave dangling worktrees / stale merged branches behind.
