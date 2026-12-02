# Simon Ledger 项目接手说明

本文档是继续维护 Simon Ledger 前请先阅读的入口。更完整的功能规则见 [产品功能说明](product-features.md)。

## 仓库

工作区包含三个独立仓库：

```text
simon_ledger_flutter   # Flutter 多端客户端
simon-ledger-api       # Spring Boot 后端 API
simon-ledger-admin     # React 后台管理 Web
```

远程仓库：

```text
git@github.com:simon-996/simon_ledger_flutter.git
git@github.com:simon-996/simon-ledger-api.git
git@github.com:simon-996/simon-ledger-admin.git
```

默认分支均为 `master`。

## 产品目标

Simon Ledger 是一个本地优先的多人账本工具。它要同时满足：

- 未登录用户可以在本机完整记账。
- 登录用户可以使用云端账本和多人协作。
- 弱网或离线时，写操作不阻塞，恢复网络后自动同步。
- 账本成员和账本参与人分离，避免把登录账号和分摊对象强行绑定。

## 前端客户端

入口：

```text
lib/main.dart
lib/app.dart
lib/features/home/presentation/screens/home_page.dart
```

核心目录：

```text
lib/core/database        # shared_preferences 本地数据层
lib/core/di              # Riverpod Provider
lib/core/repositories    # 本地/远端 Repository
lib/core/services        # 同步、导入、邀请、资料同步
lib/features             # 页面和业务组件
lib/features/conflicts   # 冲突入口、分组列表、字段对比和逐项处理
```

本地存储键：

```text
local_store.people.v1
local_store.ledgers.v1
local_store.transactions.v1
local_store.conflicts.v1
```

重要原则：

- 写操作优先保存本地。
- 登录态通过 Provider 决定使用本地仓库还是远端仓库。
- 本地 UUID 与远端 UUID 的映射只能通过 `SyncIdentityResolver` 处理。
- HTTP 409 / `409001` 是需要用户选择的数据冲突，不等于普通同步失败；冲突实体停止自动重试，但不能阻塞其他实体。
- “使用云端”离线可直接应用持久化快照；“保留本机”离线时进入 `queuedLocal`，联网后由 `SyncCoordinator` 优先重试。
- 平台差异集中在 `core/common`，业务层不要直接依赖 `dart:io` 或浏览器 API。

冲突链路核心文件：

```text
lib/core/models/conflict_record.dart
lib/core/services/conflict_store.dart
lib/core/services/conflict_snapshot_codec.dart
lib/core/services/conflict_coordinator.dart
lib/features/conflicts/presentation/screens
```

常用检查：

```bash
flutter analyze
flutter test
flutter build web
```

当前邀请加入链路已完成：API 的加入响应兼容旧版扁平邀请字段，并附带账本、成员和关联参与人快照；Flutter 会在加入响应返回后立即写入/恢复本地云账本和参与人，按 UUID 映射并保留待同步编辑。请求使用新的加入幂等键，并在写缓存前校验账号会话是否切换。邀请角色选择、成员管理 UI 和权威云端统计仍是后续切片。

## 后端 API

入口：

```text
src/main/java/com/simon/ledger/controller
src/main/java/com/simon/ledger/service
sql
```

核心表：

```text
user_account
ledger
ledger_member
ledger_person
ledger_transaction
ledger_transaction_person
ledger_invite
idempotency_record
ledger_change_log
```

配置：

- `application-dev.yml` 本地使用，不提交。
- `application-prod.yml.example` 是生产配置模板。
- SQL 迁移文件放在 `sql/`，改表时必须新增 SQL，不只改实体。

常用检查：

```bash
mvn test
```

## 后台管理

后台项目使用 React + TypeScript + Vite，第一阶段做运维和客服排查：

- 用户搜索和账号状态查看。
- 账本搜索和账本详情排查。
- 邀请码查看和禁用。
- 同步/变更日志查看。
- 系统健康检查。
- 后台操作日志。

后台第一阶段应尽量只读，不直接修改流水金额或账本核心数据。

常用检查：

```bash
npm run lint
npm run build
```

## 文档索引

- [产品功能说明](product-features.md)
- [UI 方向](ui-direction.md)
- [v2.0 短期旅行账本实施计划与新人开发手册](v2-travel-ledger-implementation-plan.md)
- [v2.0 上线前收尾修复与发布实操手册](v2-release-remediation-and-checklist.md)
- [账本邀请功能](ledger-invite-feature.md)
- [邀请链接部署](invite-link-deployment.md)

## 提交流程

1. 修改前分别检查相关仓库的 `git status --short`。
2. 不覆盖用户或他人已有未提交修改。
3. 文档和代码变更尽量按仓库分开提交。
4. 提交信息使用 Conventional Commits，例如：

```text
docs: update project documentation
feat: add admin user list
fix: preserve pending sync state
```

5. 提交前运行与改动范围匹配的检查。

## 当前维护重点

- **下一步接手入口（直接照做即可上线）**：`T1.1`–`T1.8`、`T2.1`–`T2.5`、`T3.1`–`T3.4` 及 Android App Links（`web/.well-known/assetlinks.json`）已全部完成并合入本地 `master`。接手人请直接按 **[v2.0 上线前收尾修复与发布实操手册](v2-release-remediation-and-checklist.md)** 逐项完成 `R1`–`R6`：
  - `R1`：修复 `LedgerServiceImpl.update` 允许 `viewer` 只读成员修改账本共享分类的越权问题（并补充单测）；
  - `R2`：在 `application-prod.yml.example` 补齐 `trusted-proxies` 说明（线上 Docker + Nginx 必须配置 `LEDGER_AUTH_TRUSTED_PROXIES`）；
  - `R3`–`R4`：递增 Flutter `pubspec.yaml` 版本号并将三仓尚未推送的提交推到 `origin/master`；
  - `R5`–`R6`：物理 Android 真机与 AI 实测补齐后，按顺序完成 SQL 迁移（注意同时核对 `010_add_transaction_split_mode.sql` 与 `011_add_ledger_categories.sql`，不能只跑 `011`）、API、Admin、Web 与 APK 发布。
- **模拟器验收基线**：附录 B.2 模拟器替代冒烟记录见 [B.2 冒烟记录](b2-smoke-evidence.md)；B.1 代码侧修补已完成（`nginx.conf` 入口文件禁止缓存、`ClientIpResolver` 可信代理 IP、`CurrencyReferenceService` 启动构造器、业务异常消息日志）。
- 继续补齐离线同步组合场景测试，在真实多设备环境继续验证冲突恢复、重复冲突、离线选择与邀请/权限/统计口径。
- 后台管理已接入独立 `/api/admin/*` 接口；设备同步进度与云端数据状态应区分。
- 数据量增长后评估把本地 JSON 存储迁移到结构化本地数据库。
- 手动汇率以 `currencyRatesToCny` 保存，兼容旧基础币种汇率；修改基础币种保留旧币种配置，全部历史使用最新手动汇率重算。
- 旧游客空间中可验证归属的云缓存会迁移到所属账户，无法验证归属的缓存保留在隔离键中，避免跨账号展示；当前无用户恢复界面。
