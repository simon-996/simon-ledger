# F002 · 账户与离线隔离

[任务清单](../../todolists/F002-账户与离线隔离/TODO.md) · [交接入口](../../handoff/F002-账户与离线隔离/README.md) · [总览](../../README.md)

区分游客、本地账号与云端身份，按归属隔离缓存。

## 验收要点

切换两个账号后分别离线打开，验证账本互不可见，游客数据按归属处理。

## 相关资料

[2026-09-22-account-scoped-offline-ledgers-design.md](../../../simon_ledger_flutter/docs/superpowers/specs/2026-09-22-account-scoped-offline-ledgers-design.md) · [2026-09-30-local-self-cloud-identity-design.md](../../../simon_ledger_flutter/docs/superpowers/specs/2026-09-30-local-self-cloud-identity-design.md)

本机事务存储和账本备份恢复。[规则与验收](../../handoff/F002-账户与离线隔离/2026-12-14-T004.md)
