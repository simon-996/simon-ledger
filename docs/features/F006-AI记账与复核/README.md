# F006 · AI记账与复核

[任务清单](../../todolists/F006-AI记账与复核/TODO.md) · [交接入口](../../handoff/F006-AI记账与复核/README.md) · [总览](../../README.md)

文字和语音生成待审核草稿，按账号控制授权。

## 验收要点

覆盖无授权、解析失败、语义预填与用户确认入账，防止重复保存。

## 2.4.0 AI 能力与反馈学习

- **入口**：记账页仅保留可拖动吸边双圆胶囊（相机 / 麦克风），相机弹层可选拍照或相册，语音弹层按住说话、松开发送、上滑取消、最长 60 秒；结果仍进入草稿复核，保留待确认角标与安全区/键盘避让（[F008 T018](../../handoff/F008-界面与交互/2026-12-19-T018.md)）。
- **反馈与偏好**：确认草稿时上报 `CONFIRMED`、跳过时上报 `SKIPPED`；`POST /api/ledgers/{ledgerUuid}/ai-bookkeeping/feedback` 校验分类原值/终值与人员别名，确认时按 `账本 + 成员` 沉淀 `PERSON_ALIAS` / `CATEGORY` 偏好（`ai_learning_preference`，每类每成员最多 200 条，单值最长 64），跳过只记计数；客户端上报失败不影响记账。
- **指标与评估**：Redis 日指标 `ai:metrics:{yyyyMMdd}` 汇总解析成功率、确认草稿数、修改数/修改率、平均延迟与 token，`GET /api/admin/ai-usage` 返回并由 Admin 仪表盘展示；校验失败最多受限修复重试 1 次（`SYSTEM_ERROR` 不重试），并发限制使用 Redis Lua；匿名回归集 26 条与基线 fixture 支持离线回放，真实模型评估仅在 `AI_EVAL_REAL=1` 且配置 `DEEPSEEK_API_KEY` 时启用。
- **视觉小票**：`ledger.ai.vision-receipt-enabled` 默认 `false`，关闭时保持腾讯 OCR + 文本语义管道；评估见 [deepseek-flash 小票视觉评估](../../../simon-ledger-api/docs/research/2026-12-18-deepseek-flash-receipt-vision.md)。
- **验收记录**：2026-12-19 版本 `2.4.0+20`，后端 `mvn test` 758 项（19 skipped）、Admin 28 项、Flutter 全量 837 项通过，生产完成 SQL 013 备份迁移与部署，发布 [app-v2.4.0](https://github.com/simon-996/simon-ledger/releases/tag/app-v2.4.0)。详见 [T017 交接](../../handoff/F006-AI记账与复核/2026-12-19-T017.md)。

## 相关资料

[2026-10-05-ai-semantic-prefill-design.md](../../../simon_ledger_flutter/docs/superpowers/specs/2026-10-05-ai-semantic-prefill-design.md) · [2026-10-05-ai-bookkeeping-review.md](../../../simon_ledger_flutter/docs/reviews/2026-10-05-ai-bookkeeping-review.md) · [2026-09-29-ai-bookkeeping-design.md](../../../simon-ledger-admin/docs/superpowers/specs/2026-09-29-ai-bookkeeping-design.md)
