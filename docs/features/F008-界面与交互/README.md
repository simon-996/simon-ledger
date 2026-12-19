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

## 2.2.2 一次结清

- 进入结清时默认选中第一位还款人，点击实际债主后显示只读全额。共同钱包独占一行，名称完整显示。若该还款人没有欠款，显示「已结清」并禁用确认。加载中、数据错误或汇率缺失时单独提示。
- 账本详情点「已结清」后核对双方、币种及金额，确认一次只写入一笔还款。两处均按[账本规则](../F001-账本与流水/README.md)核对金额。
- 「我的」没有待导入内容时，账号与安全上方不再预留空卡片。[T007 验收记录](../../handoff/F008-界面与交互/2026-12-14-T007.md)

## 2.3.1 顶部控件设计语言

- 保留现有页面背景。记账、账本、统计顶部选择框与搜索框统一为 48dp 白色胶囊：左侧淡蓝紫圆角图标托底，冷蓝灰发丝边，主色聚焦描边；账本选择的币种/同步 meta 以低饱和胶囊标签展示。
- 统计页顶部筛选组收进 28 圆角白卡，账本选择、收支选择、时间胶囊与重置/自定义时间保持 48dp 热区；收支与时间选中态统一使用主色，窄屏自动换行且不横向溢出。[T010 验收记录](../../handoff/F008-界面与交互/2026-12-16-T010.md)

## 2.3.2 我的/记账/统计细节统一

- 「我的」账户资料头改为纯透明、去掉右侧箭头，头像左缘与下方卡片左缘对齐；同步中心状态图标位于标题左侧，加入账本标题左侧增加账本图标并与上方图标对齐；邀请码输入框右侧内嵌「粘贴」按钮，下方「打开」按钮保留搜索图标。
- 统计页筛选白卡底部保留 `AppSpace.lg` 内边距，时间范围文字与筛选行间距 `AppSpace.md`，不贴近左下圆角。
- 记账页顶部账本选择只显示账本名，去掉 `CNY · 多端同步/本机账本` meta；左侧账本图标按同步状态着色：绿色=已同步、黄色=待同步、灰色=离线/本机。已完成 Web 上线（`2.3.2+18`）并发布 [GitHub Release app-v2.3.2](https://github.com/simon-996/simon-ledger/releases/tag/app-v2.3.2)。[T011 验收记录](../../handoff/F008-界面与交互/2026-12-17-T011.md)

## 2.3.3 统一设计语言（v3）

- 唯一规范为 [design-system.md](../../../simon_ledger_flutter/docs/design-system.md) v3：**M3 内容层骨架 + 品牌皮肤白名单 + Apple HIG 功能层玻璃约束**；`ui-direction.md`、`ui-system.md` 已并入并标为历史资料。
- 内容层（卡片、表单、列表、弹层）只用实色主题面与 M3 语义；玻璃仅保留在悬浮底栏、侧栏与 AI 瞬态遮罩三处，不进入内容层。
- 对齐基线：页面左右 `18`（`AppTheme.pagePadding`），弹层/弹窗左右 `20`（`AppSpace.modal`）；内容列宽统一为窄 520 / 紧凑 680 / 宽 840，`AppContentFrame` 默认 840。
- Token 收敛：间距 `2/4/6/8/10/12/14/16/18/20/24/32`，圆角 `2/4/12/20/28/999`；业务页禁止 Token 算术、`<40` 数字 `SizedBox` 与原生文字/描边/填充按钮（白名单除外）。
- 组件收口：弹窗统一 `AppAlertDialog`（默认 20 内距），按钮统一 `AppButton`（仅保留计算器键盘、日期切换、邀请码输入 trailing、T013 待迁的两个自定义选择项共 6 处白名单），`AppButton.buttonKey` 透传底层按钮 key。
- 可访问性：常规文字对比度 ≥4.5:1（收入绿改为 `#0B7A5F`），热区 ≥48dp，玻璃在高对比/减弱动效下自动降级。守卫见 `test/design_system_guards_test.dart`；任务拆分与验收证据见 [F008 待办](../../todolists/F008-界面与交互/TODO.md)。
- 定向统一（T013）：单选控件统一为 `AppSelectionChip`/`AppSegmentedControl`（≥48dp、长标签可换行）；主卡片统一 `AppSectionCard`，覆盖「我的」外观/安全、备份主卡及注销/安全警告摘要卡。[T013 交接](../../handoff/F008-界面与交互/2026-12-18-T013.md)
- 定向统一（T014）：业务页排版统一走主题 `textTheme`/`AppTextStyles`，禁止局部 `fontWeight`/裸 `TextStyle`；输入统一 `AppTextField`；弹层统一 `showAppSheet` + `AppSheetScaffold`，简单确认统一 `showAppConfirmDialog`，由静态守卫守住。[T014 交接](../../handoff/F008-界面与交互/2026-12-18-T014.md)
- 定向统一（T015）：`app_surfaces.dart` 提供语义 surface/描边/饱和底档位，业务层清零手调 `withValues(alpha:)`/`Color.alphaBlend`；深浅色卡片不透明、`secondaryContainer` 校正为 muted 角色；玻璃层补 `clear` 档与 Reduce Transparency/高对比实底降级，并记录 iOS 26 原生玻璃评估。[T015 交接](../../handoff/F008-界面与交互/2026-12-18-T015.md)
- 模拟器走查修复（T016）：`AppSectionCard` 把内边距移入裁剪 `Material`，修复 Android 真机式渲染下四角内容被裁切（我的登录/注册输入框、外观/备份标题与按钮、记账支付方式/币种、统计卡片）；提取 `transactionAccentTheme` 供快速记账与编辑明细共用，编辑明细的支付方式、人员选择与保存按钮同步交易类型语义色，消除同屏蓝/炭黑混用。版本 `2.3.3+19` 已完成 Web 上线并发布 [GitHub Release app-v2.3.3](https://github.com/simon-996/simon-ledger/releases/tag/app-v2.3.3)（SHA-256 `b6cc060b...520147`）。[T016 交接](../../handoff/F008-界面与交互/2026-12-18-T016.md)

## 2.4.0 记账页 AI 吸边胶囊

- 移除记账页顶部 AI 按钮，改为仅记账页显示的可拖动吸边双圆胶囊（相机 / 麦克风）；拖动按实际渲染位置约束并吸边，保留安全区与键盘避让，以及原有待确认角标与提示。
- 相机圆打开底部弹层选择「拍照 / 相册」，图片压缩后进入草稿复核；麦克风圆打开大圆语音弹层，按住说话、松开发送、上滑取消，60 秒自动结束发送，失败/空音频保留可重试状态。
- 草稿确认/跳过分别上报反馈，上报失败不阻塞保存或移除草稿；队列移除与待保存编辑串行化，避免草稿被并发写回。实现见 `ai_assistant_capsule.dart`、`ai_assistant_camera_sheet.dart`、`ai_assistant_voice_sheet.dart`，测试 `ai_assistant_capsule_test.dart`（11 项）与 `bookkeeping_tab_test.dart`（30 项）。[T018 验收记录](../../handoff/F008-界面与交互/2026-12-19-T018.md)
