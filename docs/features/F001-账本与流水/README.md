# F001 · 账本与流水

[任务清单](../../todolists/F001-账本与流水/TODO.md) · [交接入口](../../handoff/F001-账本与流水/README.md) · [总览](../../README.md)

支持本地记账、共享账本和多人分摊。先落本地再同步。

## 分摊口径

- `EXACT` 与 `SHARES` 都以 API 保存的原始币份额为准；切换到其他展示币时按原占比换算，余分按规范身份顺序补齐，各人之和等于展示总额。
- `SHARES` 在尚未同步的本地流水上按交易参与人顺序计算，非末位 `HALF_UP`、末位补余分，与 API `SplitRules.resolve` 一致。
- 份额或份数无效、总额不足以分给每个人时明确报错，不再静默改为均摊；没有份额字段的旧流水仍按均摊。
- 详情、统计、结算、分享图和 CSV 共用同一套分摊结果。回归背景见 [BUG001 / BUG002](../../todolists/F001-账本与流水/BUGS.md)。

## 验收要点

离线新增、编辑、删除后重新启动，核对余额、分摊和参与人。

## 相关资料

[product-features.md](../../../simon_ledger_flutter/docs/product-features.md) · [bookkeeping-hardening-plan.md](../../../simon_ledger_flutter/docs/bookkeeping-hardening-plan.md) · [v2-travel-ledger-implementation-plan.md](../../../simon_ledger_flutter/docs/v2-travel-ledger-implementation-plan.md)

分摊换算与同步一致性。[规则与验收](../../handoff/F001-账本与流水/2026-12-14-T2.2.md)
