# F001 · 账本与流水

[任务清单](../../todolists/F001-账本与流水/TODO.md) · [交接入口](../../handoff/F001-账本与流水/README.md) · [总览](../../README.md)

支持本地记账、共享账本和多人分摊。先落本地再同步。

## 分摊口径

- `EXACT` 与 `SHARES` 都以 API 保存的原始币份额为准；切换到其他展示币时按原占比换算，余分按规范身份顺序补齐，各人之和等于展示总额。
- `SHARES` 在尚未同步的本地流水上按交易参与人顺序计算，非末位 `HALF_UP`、末位补余分，与 API `SplitRules.resolve` 一致。
- 份额或份数无效、总额不足以分给每个人时明确报错，不再静默改为均摊；没有份额字段的旧流水仍按均摊。
- 详情、统计、结算、分享图和 CSV 共用同一套分摊结果。回归背景见 [BUG001 / BUG002](../../todolists/F001-账本与流水/BUGS.md)。

## 纯记账模式

支出的记账方式有三种：共同支出、个人垫付、纯记账；收入有两种：共同收入、纯记账。结清不支持纯记账，API 与客户端都会拒绝。

纯记账流水计入账本总支出、总收入、结余、每日汇总、分类统计、趋势统计、分享长图的总收支与结余，也计入后端 `summary` 与 `categories`。它不参与成员余额、共同钱包欠款、按代付明细、最少转账、记账页结清欠款，也不计入后端 `peopleBalances`。

纯记账必须关联至少 1 名成员，用于账本详情按人筛选；不填写垫付人，不支持按金额或按份数分摊，`splitMode` 固定为 `EQUAL`，不保存 `personShareAmounts` / `personShareRatios`。详情和列表明确标注「纯记账」，详情展示关联成员但不展示各自分摊额；CSV 的付款方式为「纯记账」，垫付人与分摊方式为「—」，参与人列只列姓名。

API 用显式字段 `accountingMode` 表达：`SETTLE`（默认，旧数据与旧客户端行为）与 `RECORD_ONLY`（纯记账）。数据库列 `accounting_mode VARCHAR(16) NOT NULL DEFAULT 'SETTLE'` 由 `012_add_transaction_accounting_mode.sql` 增加；请求缺省或空串按 `SETTLE` 处理，更新时缺省保留原值，非法值返回 400。备份格式升级为 `simon-ledger/2`，旧 `simon-ledger/1` 备份仍可恢复且按 `SETTLE` 处理；旧版客户端会拒绝新备份，避免把纯记账误当结算流水。旧客户端仍未升级时编辑纯记账流水会收到明确报错，协作成员应一同升级。

## 验收要点

离线新增、编辑、删除后重新启动，核对余额、分摊和参与人。

## 相关资料

[product-features.md](../../../simon_ledger_flutter/docs/product-features.md) · [bookkeeping-hardening-plan.md](../../../simon_ledger_flutter/docs/bookkeeping-hardening-plan.md) · [v2-travel-ledger-implementation-plan.md](../../../simon_ledger_flutter/docs/v2-travel-ledger-implementation-plan.md)

分摊换算与同步一致性。[规则与验收](../../handoff/F001-账本与流水/2026-12-14-T2.2.md)

## 结清与共同钱包

2.2.2 起，记账和账本详情都只能一次还清所选的一笔净欠款。金额按当前币种计算，确认时重新核对收款方和分币值。债务消失、对象或金额变化时必须重新选择。历史部分还款仍计入余额。

记账页只列还款人直接欠款的成员和共同钱包。共同钱包仅可作为收款方，单成员账本也能使用。钱包欠款从本人的共同支出分摊额扣除分得的收入、已还钱包金额和已由代偿抵扣的部分。

账本详情的「最少转账」允许按当前净余额代偿。计算明细时先冲抵直接还款，再沿欠款路径冲抵代偿。例如甲欠乙、乙欠丙各 50 元，甲直接还丙 50 元后两笔均清零。筛选可能隐藏已还款记录，清除筛选后才可确认。两处校验基于客户端已同步的数据，未增加跨设备互斥。[T007 验收记录](../../handoff/F008-界面与交互/2026-12-14-T007.md)。

归还共同钱包使用 type=2、category=归还共同钱包、还款人的 payerPersonUuid、显式空的 personUuids 和 EQUAL，不新增成员或表字段。只冲抵还款人欠款，不增加收支。普通结清仍需一个不同的收款成员。旧版客户端未支持钱包还款的余额计算和备份恢复，协作成员应一同升级。[T006 验收记录](../../handoff/F008-界面与交互/2026-12-14-T006.md)。
