# F001 分摊缺陷

关联 [T2.2 修复计划](TODO.md)。2026-12-13 在 `94a39c6` 用独立样例调用项目计算函数复现；同日于 `fix/split` 修复并通过自动化测试，待复核。尚未合入或发布。

## BUG001

**状态**：已修复，待复核（2026-12-13，`fix/split`）。

切换展示币种后，按金额分摊退回均摊。甲垫付 100 USD，甲乙分别承担 30 和 70 USD。设置 1 USD 换 7 CNY，用 `transactionAmountForDisplay` 向 `calculatePersonTransactionStats` 提供展示金额。

| 展示币 | 总额 | 乙应还甲 | 修复前输出 |
| --- | ---: | ---: | ---: |
| USD | 100 | 70 | 70 |
| CNY | 700 | 490 | 350 |

**根因**：`splitTransactionMinorUnits` 用展示币总额校验原币的 `personShareAmounts`。币种一变总额就对不上，函数静默退回均摊，份额信息整体丢失。

**修复**：`person_transaction_stats.dart` 先用原始流水金额校验份额，再把原币份额当作权重，按展示币总额重新分配；余分按规范身份顺序补齐，总额严格守恒。汇率缺失仍在进入分摊前提示；没有份额字段的旧流水继续按均摊；同币种仍直接返回已保存份额。

**验收**：USD 展示 70；CNY 展示 490；切回 USD 仍为 70；汇率改为 7.2 时为 504 CNY；换算产生不足一分的余数时，各人分摊之和等于展示总额。用例见 `simon_ledger_flutter/test/person_transaction_stats_test.dart` 的 `BUG001` 组，分享图与 CSV 见 `simon_ledger_flutter/test/split_outputs_test.dart`。

## BUG002

**状态**：已修复，待复核（2026-12-13，`fix/split`）。

按份数分摊的逐人结果跨端不一致。按 a、b 顺序输入 100.00，份数分别为 2 和 1。修复前 Flutter 的 `splitTransactionMinorUnits` 输出 66.66 和 33.34，Java 的 `SplitRules.resolve` 输出 66.67 和 33.33。

**根因**：Flutter 对非末位逐人向下取整，Java 用 `HALF_UP`；Flutter 还按 UUID 排序，API 按提交顺序分配末位余分；极小总额时 Flutter 静默改均摊，API 则明确拒绝。

**修复**：`splitTransactionMinorUnits` 的 SHARES 分支与 `SplitRules.resolve` 对齐：沿用交易参与人顺序，份额转为精确十进制权重，非末位 `HALF_UP`，末位补余分；结果不大于 0 或份数不大于 0 时抛出与 API 相同的中文错误。API 已保存的 `shareAmount` 优先于比率重算，保证历史份额和同步往返不被改写。

| 场景（总额 100.00） | 修复前 Flutter | 修复后 Flutter / Java |
| --- | --- | --- |
| a=2、b=1 | 66.66 / 33.34 | 66.67 / 33.33 |
| a=1、b=2 | 33.33 / 66.67 | 33.33 / 66.67 |
| 输入 b=1、a=2 | 66.66 / 33.34（按身份） | 33.33 / 66.67（按身份） |
| a=1、b=2、c=3 | 16.66 / 33.33 / 50.01 | 16.67 / 33.33 / 50.00 |
| 0.03，1:1 | 0.01 / 0.02 | 0.02 / 0.01 |

**验收**：以现有 API 这组结果为预期；反向份数 1 和 2 得到 33.33 和 66.67；交换输入顺序后按身份核对一致；三人以上、小数份数、极小总额均覆盖。两端用例分别见 `person_transaction_stats_test.dart` 的 `BUG002` 组和 `simon-ledger-api/src/test/java/com/simon/ledger/common/SplitRulesTests.java`。

## 验证记录

2026-12-13，`fix/split`，本地工作区：

| 命令 | 结果 |
| --- | --- |
| `flutter analyze --no-fatal-infos` | No issues found |
| `flutter test` | 733 通过 |
| `mvn test` | 691 通过，0 失败，18 跳过 |
| `npm run lint` | 通过 |
| `npm test` | 26 通过 |
| `npm run build` | 通过 |

修复前失败输出与逐条结果已写入本轮交接记录。未验证：物理真机界面、真实服务器联调、生产库历史数据、`origin` 远端新提交。

## 后续

- 复核本分支后按 AGENTS.md 合并，再在合并后的 `master` 重跑三端验证。
- 多设备断网重连与冲突验证另行立项，不在本轮范围。

2026-12-14 复核通过，见[验收记录](../../handoff/F001-账本与流水/2026-12-14-T2.2.md)。
