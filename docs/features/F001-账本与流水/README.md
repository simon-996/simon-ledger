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

## 结清与共同钱包

选好双方后，按录入币种预填双方代付明细中的净欠款，支持手动修改。无正数欠款时留空。异步加载完成不会覆盖手填金额。共同钱包仅可作为收款方，单成员账本也能使用。个人欠钱包的金额等于共同支出中本人的分摊额减去本人分得的收入和已还钱包金额。个人垫付单独核算。

归还共同钱包使用 type=2、category=归还共同钱包、还款人的 payerPersonUuid、显式空的 personUuids 和 EQUAL，不新增成员或表字段。只冲抵还款人欠款，不增加收支。普通结清仍需一个不同的收款成员。旧版客户端未支持钱包还款的余额计算和备份恢复，协作成员应一同升级。[T006 验收记录](../../handoff/F008-界面与交互/2026-12-14-T006.md)。
