# F008 · 界面与交互

[任务清单](../../todolists/F008-界面与交互/TODO.md) · [交接入口](../../handoff/F008-界面与交互/README.md) · [总览](../../README.md)

维护客户端视觉规范、头像方案与记账交互。

## 验收要点

对照近期翻页修正验证斜向滚动、分页动画结束后的纵向滚动和组件对齐。

## 相关资料

[design-system.md](../../../simon_ledger_flutter/docs/design-system.md) · [ui-backlog.md](../../../simon_ledger_flutter/docs/ui-backlog.md) · [custom-avatar-image-todo.md](../../../simon_ledger_flutter/docs/custom-avatar-image-todo.md) · [2026-10-05-scroll-interactions-review.md](../../../simon_ledger_flutter/docs/reviews/2026-10-05-scroll-interactions-review.md)

分摊录入与编辑预览。[规则与验收](../../handoff/F008-界面与交互/2026-12-14-T005.md)

## 2.2.1 记账与列表

- 记账页只保留一个全宽「保存记账」。冷启动时保持文案和位置稳定。新增成功后清空金额并聚焦，点输入区域外收起键盘。保存失败保留内容，撤销可恢复原记录。
- 支出和收入分类每行四个，末行居中。新增、改名、排序立即保存，删除确认一次即生效。关闭面板不撤销改动，历史流水保留原分类。删除最后一个分类后再添加，不重新导入旧偏好。
- 「我的」在待核对数大于零时显示「待核对 N 条」。账本卡片让币种、汇率、同步状态使用整行宽度，空间不足时允许换行。
- 结清按[账本规则](../F001-账本与流水/README.md)预填应还额。[T006 验收记录](../../handoff/F008-界面与交互/2026-12-14-T006.md)。
