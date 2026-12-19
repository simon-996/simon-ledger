# F006 · AI记账与复核

[功能说明](../../features/F006-AI记账与复核/README.md) · [交接入口](../../handoff/F006-AI记账与复核/README.md) · [总览](../../README.md)

## 接手时核对

补齐真实供应商和真机录音的独立验证。

- [x] T017 · AI 记账 P0/P1/P2 与 2.4.0 发布（已完成）。P0 Redis 日指标 + Admin AI 成功率/修改率/延迟/Token 指标卡 + 26 条匿名回归集与基线 fixture；P1 校验失败最多 1 次修复重试、Redis Lua 并发限制、模型升级回归流程；P2 `POST /api/ledgers/{ledgerUuid}/ai-bookkeeping/feedback` 反馈与 SQL 013 `ai_learning_preference` 分类/人员别名偏好沉淀；评估 `deepseek-flash` 视觉小票并保留默认关闭开关 `ledger.ai.vision-receipt-enabled`。验收：`mvn -B -ntp test` 758 项（19 skipped）、Admin lint/28 项/build、Flutter 全量 837 项与 `flutter analyze` 通过；生产备份后执行 SQL 013，手动 delivery #50495228238 部署成功，线上版本 `2.4.0+20`；正式签名 APK 发布 [app-v2.4.0](https://github.com/simon-996/simon-ledger/releases/tag/app-v2.4.0)。[交接记录](../../handoff/F006-AI记账与复核/2026-12-19-T017.md)

现有材料见对应功能说明。此处为资料迁移后的复核入口，未据此认定新任务已验收。
