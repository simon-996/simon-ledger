# F001 · 账本与流水

[功能说明](../../features/F001-账本与流水/README.md) · [交接入口](../../handoff/F001-账本与流水/README.md) · [总览](../../README.md)

## 接手时核对

沿用原旅行账本实施计划的任务编号，核对最近变更与历史验收范围。

现有材料见对应功能说明。此处为资料迁移后的复核入口，未据此认定新任务已验收。

## T2.2 分摊回归修复计划

2026-12-13 从 `master` 的 `94a39c6` 创建 `fix/split`。由豆包在同一工作区处理 Flutter、API 与验收记录。沿用[原计划 T2.2](../../../simon_ledger_flutter/docs/v2-travel-ledger-implementation-plan.md)，关联 [F005](../../features/F005-多币种与汇率/README.md)。

1. [x] `BUG001` 优先修正外币按金额分摊。先在 `person_transaction_stats_test.dart` 重现[错误结算](BUGS.md#bug001)，再修复 `person_transaction_stats.dart`。按原币校验明细，按展示币总分配额保留各人原占比，确定性分配余分，保持总额守恒。保留原始流水、同币种、旧数据兼容与缺汇率提示。
   - 2026-12-13：先写 7 个用例，修复前 CNY 展示 350、汇率 7.2 时 360、三人余分用例退回均摊；修复后分别 490、504、47.69 且总额守恒。
2. [x] `BUG002` 统一按份数分摊。先在 Flutter 和 `SplitRulesTests.java` 写相同输入和期望，再对齐 Flutter 与 `SplitRules.java` 的人员顺序、十进制运算及余分规则。覆盖[反向份数与边界](BUGS.md#bug002)，核查历史已保存的份额和同步往返。
   - 2026-12-13：两端各补 10 个用例；2:1 由 66.66/33.34 改为 66.67/33.33，与 API 一致；补历史份额读取与上传映射用例。
3. [x] 交叉验收。检查流水详情、统计、结算、分享图、CSV 在相同币种下的每人金额。覆盖切换币种再切回、修改汇率、均摊、还款、多人和离线身份映射。记录无法实测的场景。不得批量改写历史流水。
   - 2026-12-13：详情、统计、结算、分享图、CSV 统一走 `splitTransactionMinorUnits`；新增同币种对账、还款清零、三人分摊、离线身份映射用例。未做物理真机与真实服务器联调。
4. [x] 按 AGENTS.md 同步基线并验证。在各端目录运行 `flutter analyze --no-fatal-infos`、`flutter test`、`mvn test`、`npm run lint`、`npm test`、`npm run build`。记录修复前失败、修复后通过的证据及未通过项。更新功能说明、缺陷状态与日期交接，保留分支供复核。
   - 2026-12-13：本地 `master` 仍为 `94a39c6`，未 fetch 远端；三端验证通过，证据见[日期交接](../../handoff/F001-账本与流水/2026-12-13-T2.2.md)。未合入、未推送，待复核。

本轮只改分摊及相关测试和文档。后续优先验证多设备断网重连与冲突，再评估备份恢复和事务型存储迁移，最后按页面拆分交互代码。后续工作另行立项。

- [x] T2.2 · 分摊换算与同步一致性。自动化验收通过，提交 fd0758d。[验收记录](../../handoff/F001-账本与流水/2026-12-14-T2.2.md)

关联任务见 [F008 T006 · 记账交互、共同钱包和 2.2.1 发布](../F008-界面与交互/TODO.md)。

## T008 纯记账模式

2026-12-14 从 `master` 的 `b8596f4` 创建 `simon-996/纯记账模式`，三端在同一工作树处理。口径见[功能说明](../../features/F001-账本与流水/README.md#纯记账模式)。

1. [x] API：新增 `accountingMode`（`SETTLE` / `RECORD_ONLY`）与 `012` 迁移；`TransactionServiceImpl` 校验结清、垫付人、人员与自定义分摊；`StatsServiceImpl.peopleBalances` 排除纯记账，`summary` / `categories` 保持计入。已补 `AccountingModesTests`、`AccountingModeServiceTests`、`AccountingModeStatsTests` 与 `mvn test`；2026-12-15 已在生产库执行 `012` 并上线。
2. [x] Flutter：模型、本地库、远端同步、冲突快照、备份、草稿、人员结算、记账/编辑/详情/分享图与 CSV 全部支持纯记账；支出三选一、收入二选一；补对应单测与 Widget 测试；已随 `2.3.0+16` 发布 Web 与正式签名 APK。
3. [x] 文档与验证：更新本任务、功能说明与[交接记录](../../handoff/F001-账本与流水/2026-12-14-T008.md)；`mvn test`（732，18 skipped）、`flutter analyze --no-fatal-infos --no-pub` 与 `flutter test --no-pub`（800）通过；2026-12-15 已推送 `697565f` 完成生产 SQL 012、全量部署（`#49475665764`）及 [GitHub Release app-v2.3.0](https://github.com/simon-996/simon-ledger/releases/tag/app-v2.3.0)（SHA-256 `c443f422...ad60e`）。后续在真机抽检窄屏排版与跨设备同步。

