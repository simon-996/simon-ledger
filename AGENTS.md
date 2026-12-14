# Simon Ledger 单仓指南（`AGENTS.md`）

一个仓库覆盖三端，默认分支 `master`。三端各自独立构建、独立验证，但同一个功能在同一个分支、同一个 worktree 里改完。

| 目录 | 技术栈 | 验证命令 |
| --- | --- | --- |
| `simon_ledger_flutter/` | Flutter 客户端 | `flutter analyze --no-fatal-infos`、`flutter test` |
| `simon-ledger-api/` | Spring Boot 3.5 / Java 21（Maven） | `mvn test` |
| `simon-ledger-admin/` | React 19 + Vite + Vitest | `npm run lint`、`npm test`、`npm run build` |

## 1. 分支与 worktree

功能、修复、性能优化、重构都走独立分支 + worktree，保证主工作区的 `master` 始终干净可发布。

1. 分支命名：`feat/<slug>`、`fix/<slug>`、`perf/<slug>`、`refactor/<slug>`、`docs/<slug>`。`<slug>` 保持短小，避免 Windows 路径过长。
2. 在仓库根目录建一次即可，三端共用同一个 worktree：

   ```powershell
   git worktree add -b feat/<slug> .worktrees/<slug> master
   ```

   `.worktrees/` 已在根 `.gitignore` 中，不要提交。
3. 跨端改动（接口 + 客户端）放在同一个分支里，一次提交面覆盖三端；不再需要在多个仓库之间对齐分支名和合并顺序。

## 2. 新 worktree 的初始化

worktree 不会带上被忽略的本地配置和依赖目录，首次进入需要补齐：

- **`simon_ledger_flutter/`**：`flutter pub get`；跑 Android / Gradle 任务时把 `android/local.properties` 从主工作区复制过来，发布签名再补 `android/key.properties`。
- **`simon-ledger-admin/`**：`npm ci`；需要本地环境变量时复制 `.env.local`。
- **`simon-ledger-api/`**：直接 `mvn test`，本地 `~/.m2` 缓存跨 worktree 共享。

## 3. 合并前的验证

1. 新增行为要有测试覆盖：正常路径、边界情况、回归护栏。
2. 在 worktree 里同步最新 `master`：

   ```powershell
   git fetch origin
   git merge master
   ```

   冲突在 worktree 里解决，不要盲目覆盖。
3. 同步后按改动范围跑验证，跨端改动三端全跑：
   - `simon_ledger_flutter`：`flutter analyze --no-fatal-infos` 与 `flutter test`（若存在无关的历史失败，先确认在 `master` 上同样失败并记录）
   - `simon-ledger-api`：`mvn test`
   - `simon-ledger-admin`：`npm run lint`、`npm test`、`npm run build`

## 4. 合并与清理

验证全绿后回主工作区合并并立即清理：

```powershell
git checkout master
git merge --no-ff feat/<slug>    # 同步后也可 fast-forward
git worktree remove .worktrees/<slug>
git worktree prune
git branch -d feat/<slug>
```

合并过程中解过冲突的，回到 `master` 后重跑对应验证。仓库里不留临时 `.log`、悬空 `.worktrees/*` 目录和未合并的本地分支。

### 外部 AI 工作对话清理

派发给豆包、Codex、Claude 等外部 AI 时，记录任务编号、工作树、会话 ID 和临时终端句柄。取得最终回报、复核成果并保存交接证据后，确认无需续接，立即删除本次派单创建的工作对话，逐个关闭对应临时终端。重新查询并记录结果。只按已核对的 ID 操作，禁止按目录、标题或时间批量删除。保留用户对话、其他任务和仍在运行或待返工的会话。归属不明或清理失败时记录原因与跟进人。

工作树与分支另行核对。仅在改动已合入目标分支、验证通过、工作区干净且必要成果已保存后清理。详见[派单收尾流程](docs/workflow/README.md)。

## 5. 部署

- Admin：`./deploy_admin.sh`，默认构建 `simon-ledger-admin/` 并发布到 `simon996.com:/apps/simon_ledger`；远端脚本由 `deploy_admin_server.sh` 维护。
- 三端的 `Dockerfile`、`nginx.conf`、`.dockerignore` 各自放在自己的目录下，不共用。

## 6. 仓库来源

本仓库由原来的 `simon_ledger_flutter`、`simon-ledger-api`、`simon-ledger-admin` 三个仓库合并而来，合并时未保留逐条提交历史。三个旧仓库在 GitHub 上保留为归档，只作查阅。

## 功能文档维护

开发前按[文档入口](docs/README.md)核对[当前交接](docs/handoff/README.md)、[待办](docs/todolists/README.md)和[功能说明](docs/features/README.md)。每项功能在三个目录使用同名的 `F编号-功能名/` 文件夹。保留既有功能、任务和缺陷编号。

- 新增功能从[模板](docs/templates/README.md)建档，同步全局和分类索引。一个任务只在主责功能维护，关联模块链接过去。
- 交付前核对规则、任务状态和验收证据，更新对应入口并追加日期交接。列明实际分支、提交、验证命令、未验证事项和下一步。区分开发、验收、合入和上线。
- 文档变更检查三目录同名、相对链接可用以及历史可追溯。不要提交本机配置、个人资料或凭据。
