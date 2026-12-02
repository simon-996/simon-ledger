# Simon Ledger 设计系统落地与体验优化实施计划

- **所属分支 / Worktree**：`ui`（基于最新 `master` `355a096` 重建）
- **核心规范**：[Simon Ledger 设计系统规范](design-system.md) · [UI 方向文档](ui-direction.md) · [流程规范](../AGENTS.md)

---

## 1. 目标与已确认需求口径

本轮改造在上一版 UI 统一成果的基础上，彻底解决业务层魔法值散落问题，并修复真实使用中的交互缺陷：

1. **独立设计 Token 层**：新建 [app_tokens.dart](../lib/core/theme/app_tokens.dart)，沉淀间距、圆角、图标/头像尺寸、内容宽度和 16 档语义化文字 Token（`context.text.*`），[app_theme.dart](../lib/core/theme/app_theme.dart) 仅做主题组装。
2. **语义化按钮与输入组件层 + 全量业务迁移**：新建 [app_buttons.dart](../lib/core/widgets/app_buttons.dart) 与 [app_inputs.dart](../lib/core/widgets/app_inputs.dart)，全量替换 `lib/features/` 内的 19 处局部 `Button.styleFrom`、15 处非海报裸 `fontSize:`、115 处 `BorderRadius.circular`、257 处裸 `EdgeInsets.*`，仅将离线导出长图 [share_ledger_image_widget.dart](../lib/features/ledgers/presentation/widgets/share_ledger_image_widget.dart) 保留为显式白名单。
3. **修复记账成功提示不自动消失**：排查确认 [app_components.dart](../lib/core/widgets/app_components.dart) 中 `AppNotice.show()` 在 `accessibleNavigation == true` 时跳过了 `_dismissTimer`，导致带「撤销」的记账成功提示永不收起；统一修复为 **所有模式下均自动关闭，默认改为 3 秒**，保留「撤销」按钮并增加 **上滑手势收起**。
4. **三端货币显示与选择统一优化**：在 [currency_widgets.dart](../lib/core/widgets/currency_widgets.dart) 抽离公共 `AppCurrencyBadge` 与 `AppCurrencySwitcher`（**国旗 + 符号/代码**，`<= 3` 币种行内平铺、窄屏降级国旗+代码不隐藏国旗，`> 3` 币种收进带搜索选择面板），同步覆盖 **账本详情/结算页、统计页、记账页** 三处。
5. **收口上一轮 Review 发现的 3 个体验细节**：
   - `AppFeatureTip`：跨页面/弹窗遮挡自动隐藏、360px 窄屏左偏按钮锚点气泡防左裁切、首启引导关闭后立即重检触发；
   - 统计页自定义日期图标：`timeFilter == TimeFilter.custom` 时显示激活高亮态；
   - `AuthGatePage`：消除独立登录页底部多余的底栏占位与重复顶部说明卡。
6. **AI 读取/识别改为全弹窗模糊 + 呼吸律动 + 居中文字**：新增 `AppAiProcessingOverlay` 替换小票识别等 AI 等待时的条形进度条，统一接管小票识别、语音转写与文本解析等待态（综合 Apple Intelligence / Notion AI / ChatGPT 呼吸聚焦体验与 Flutter Impeller 静态模糊性能原则），保留实时录音音量条与草稿复核进度条。
7. **测试与静态守卫**：补全设计层/组件层/`AppNotice`/`AppAiProcessingOverlay`/三端货币/`AppFeatureTip` 单元测试，并新增 `test/design_system_guards_test.dart` 防止后续新增魔法值。

---

## 2. 分阶段实施拆解

### Phase 1：建立独立设计 Token 层

#### 涉及文件
1. **新增 [lib/core/theme/app_tokens.dart](../lib/core/theme/app_tokens.dart)**
   - 定义 `AppSpace`（常量 + `EdgeInsets` 预设 `pageHorizontal`、`pageAll`、`card`、`sheet`、`listItem`）；
   - 定义 `AppRadius` 与 `AppBorderRadius`（`sm` / `control` / `md` / `card` / `sheet` / `sheetTop` / `pill`）；
   - 定义 `AppIconSize`（`xs` / `sm` / `md` / `lg` / `xl`）、`AppAvatarSize`（`sm` / `md` / `lg` / `hero`）与 `AppLayout`（`narrowWidth` / `compactWidth` / `wideWidth` / `minTapTarget`）；
   - 定义 `AppTextStyles` 与 `BuildContext` 扩展 `extension AppTypographyContext on BuildContext { AppTextStyles get text => ...; }`，将 `TextTheme` 与金额/标题/微字样式统一映射到语义 Token，自动应用 `AppFonts` 与 `tabularFigures`。
2. **更新 [lib/core/theme/app_theme.dart](../lib/core/theme/app_theme.dart)**
   - 主题内部全部改用 `AppSpace` / `AppRadius` / `AppIconSize` / `AppLayout`；
   - 原有 `AppTheme.pagePadding`、`AppTheme.radiusSmall` 等常量保留为向 `AppSpace`/`AppRadius` 的转发别名，保证增量迁移过程中零编译断档。

#### 验证
- 新增 `test/app_tokens_test.dart` 验证所有 Token 数值与 `context.text.*` 在浅深色下的颜色、字号、字重与 `tabularFigures`。
- 重跑 `test/app_theme_test.dart`、`test/theme_mode_test.dart`。

---

### Phase 2：建设语义化按钮与输入组件层，并全量清理业务页魔法值

#### 涉及文件
1. **新增 [lib/core/widgets/app_buttons.dart](../lib/core/widgets/app_buttons.dart)**
   - 实现 `AppButton.primary`、`AppButton.secondary`、`AppButton.destructive`、`AppButton.subtleDestructive`、`AppButton.text`（统一点击热区、圆角、按压反馈 `AppPressable`、`loading` 尺寸稳定、文字样式）；
   - 实现 `AppIconButton`（`48×48` 最小热区、`AppIconSize.md`、强制 `tooltip`、`AppBorderRadius.sm`、`selected` 激活态高亮）。
2. **新增 [lib/core/widgets/app_inputs.dart](../lib/core/widgets/app_inputs.dart)**
   - 实现 `AppTextField`（统一密码切换键与边框样式）与 `AppSearchField`（统一搜索框表面、边框、清空按钮与内距）。
3. **分批全量迁移 `lib/features/`（消除所有非白名单魔法值）**
   - **批次 A（引导与账户模块）**：
     - `lib/features/onboarding/presentation/widgets/onboarding_flow.dart`
     - `lib/features/auth/presentation/screens/auth_gate_page.dart`（传入紧凑底部间距参数 `reserveBottomBarSpace: false`，避免独立登录页底部留出无底栏的 96px 空白，并精简重复头卡）
     - `lib/features/auth/presentation/widgets/account_tab.dart`（替换退出登录局部 `OutlinedButton.styleFrom` 为 `AppButton.subtleDestructive`，统一头像大小 `AppAvatarSize`、间距 `AppSpace`、圆角 `AppBorderRadius`）
     - `lib/features/auth/presentation/screens/account_security_page.dart`、`account_deletion_page.dart`、`appearance_settings_page.dart`
   - **批次 B（记账与分类模块）**：
     - `lib/features/transactions/presentation/widgets/bookkeeping_tab.dart`（`save-and-next` 改为 `AppButton.secondary`，金额输入字号收敛为 `context.text.amountInputLarge/Compact`，清理全部裸边距和圆角）
     - `lib/features/transactions/presentation/widgets/transaction_form_components.dart`、`edit_transaction_sheet.dart`、`transaction_detail_sheet.dart`、`ai_draft_summary.dart`、`ai_bookkeeping_flow.dart`、`ai_draft_review.dart`、`category_manager_sheet.dart`
   - **批次 C（账本与成员模块）**：
     - `lib/features/ledgers/presentation/widgets/ledger_invite_widgets.dart`（修复 `:176` `minimumSize: Size.fromHeight(44)` 破坏 48 规范的问题，全面改用 `AppButton.primary`/`secondary`）
     - `lib/features/ledgers/presentation/screens/ledger_dashboard_page.dart`、`ledger_members_page.dart`
     - `lib/features/ledgers/presentation/widgets/ledger_list_tab.dart`、`create_ledger_sheet.dart`
     - （`share_ledger_image_widget.dart` 为离线图片海报渲染，显式保留在守卫白名单内，不纳入业务 UI 改动。）
   - **批次 D（统计、冲突、人员、首页与核心组件）**：
     - `lib/features/statistics/presentation/widgets/statistics_tab.dart`、`transaction_date_controls.dart`
     - `lib/features/conflicts/presentation/screens/conflict_center_page.dart`、`conflict_detail_page.dart`、`widgets/conflict_entry_widgets.dart`
     - `lib/features/people_pool/presentation/widgets/person_edit_dialog.dart`
     - `lib/features/home/presentation/screens/home_page.dart`
     - `lib/core/widgets/app_components.dart`、`app_feature_tip.dart`

#### 验证
- 新增 `test/app_buttons_inputs_test.dart` 验证 6 类按钮尺寸/点击区/圆角/`loading` 防抖动/`AppIconButton.selected` 视觉切换、`AppTextField` 密码显隐与 `AppSearchField` 清空行为。

---

### Phase 3：修复记账成功提示自动消失 + 收口上轮 Review 边界问题

#### 涉及文件与具体修复
1. **修复 `AppNotice` 不自动消失（[app_components.dart](../lib/core/widgets/app_components.dart) & [bookkeeping_tab.dart](../lib/features/transactions/presentation/widgets/bookkeeping_tab.dart)）**
   - 在 `AppNotice.show()` 中**删除** `if (!(hasAction && MediaQuery.maybeOf(context)?.accessibleNavigation == true))` 的跳过逻辑，保证无论设备是否开启无障碍导航/辅助服务，`_dismissTimer` 必然按时启动；
   - 将 `_durationFor(type, hasAction: true)` 与 `BookkeepingTab._showSavedNotice` 统一为 **`Duration(seconds: 3)`**；
   - 为 `_AppNoticeOverlay` 包裹 `Dismissible(key: ValueKey(...), direction: DismissDirection.up, onDismissed: (_) => onClose(), ...)`，支持上滑提前关闭；
   - 保护 `dismiss()` 幂等性：先清 `_dismissTimer` 再安全移除 `OverlayEntry`（判 `mounted`），防止连续点击关闭/撤销或定时同时触发报错。
2. **修复 `AppFeatureTip` 三处边界坑（[app_feature_tip.dart](../lib/core/widgets/app_feature_tip.dart) & [onboarding_preference.dart](../lib/core/preferences/onboarding_preference.dart)）**
   - **路由遮挡自动隐藏**：在 `_AppFeatureTipState` 中订阅当前 `ModalRoute` 或监听 `TickerMode` / `ModalRoute.isCurrentOf(context)`；当弹窗打开或 push 到二级页面使当前路由不再位于栈顶时自动隐藏 `OverlayEntry`，回到栈顶且仍满足条件时恢复；
   - **窄屏防裁切定位**：改用目标 `RenderBox.localToGlobal` 计算锚点水平范围，将气泡左边距严格夹紧在 `[AppSpace.page, screenWidth - AppSpace.page - bubbleWidth]` 内（保留箭头/偏移与目标按钮对齐），彻底解决 `360px` 窄屏下「保存记账」按钮偏左导致气泡被左侧屏幕裁切的问题；
   - **引导页结束后立即可见**：在 `OnboardingPreference` 提供全局变更通知（如 `static final ValueNotifier<int> version = ValueNotifier(0)`，`markCompleted()` 时自增）；`AppFeatureTip` 在 `requireOnboardingCompleted == true` 时监听该通知，首启引导一关闭当前页气泡即刻重检弹出，无需切换 Tab。
3. **补齐统计页自定义日期图标高亮（[statistics_tab.dart](../lib/features/statistics/presentation/widgets/statistics_tab.dart)）**
   - 将 `ValueKey('statistics-custom-date')` 切换为 `AppIconButton(selected: timeFilter == TimeFilter.custom, tooltip: '自定义时间', ...)`，选中自定义日期后图标呈主色 + 浅主色背景，视觉状态与快捷 Chip 一致。
4. **AI 识别全弹窗模糊与呼吸律动加载（[app_ai_processing_overlay.dart](../lib/core/widgets/app_ai_processing_overlay.dart) & [ai_bookkeeping_flow.dart](../lib/features/transactions/presentation/widgets/ai_bookkeeping_flow.dart)）**
   - **新增公共组件 `AppAiProcessingOverlay`**：
     - 接收 `visible`、`title`、`subtitle`（以及可选的顶部裁切圆角）；仅在 `visible == true` 时挂载 `BackdropFilter`；
     - 静态固定 `ImageFilter.blur(sigmaX: 10, sigmaY: 10)` + `RepaintBoundary` + 半透明表面底色；
     - Alpine Indigo 低饱和径向光晕，仅用 `ScaleTransition` + `FadeTransition`（2600ms 周期、`Curves.easeInOutSine`）实现呼吸律动，遵循 Impeller 合成层性能原则；
     - `MediaQuery.disableAnimationsOf(context)` 开启时自动降级为静态渲染；`AbsorbPointer` 拦截加载期误触，`Semantics(liveRegion: true)` 播报状态。
   - **接入 `_AiBookkeepingSheet`（`ai_bookkeeping_flow.dart`）**：
     - 在弹窗根节点使用 `Stack` 叠加 `AppAiProcessingOverlay`，统一接管三种异步读取状态（`visible: _busy || _voiceBusy || _receiptBusy`）：
       - `_receiptBusy`：移除原 `LinearProgressIndicator(key: ValueKey('ai-receipt-busy'))` 与零散提示行，居中显示「正在识别小票」/「提取金额、分类与成员，图片不会保存」；
       - `_voiceBusy`：居中显示「正在转写语音」/「转写完成后自动整理为可编辑文字」；
       - `_busy`：居中显示「AI 正在整理草稿」/「按当前账本币种与成员拆分流水」。
     - **显式保留**：实时录音音量条（`ai-recording-level`）以及草稿逐笔复核进度条（`ai_draft_review.dart`、`ai_draft_summary.dart`）。

#### 验证
- 新增 `test/app_notice_test.dart`：
  - `MediaQuery(accessibleNavigation: true)` 下调用带「撤销」的 `AppNotice.show`，断言 **3 秒后自动消失**；
  - 断言 3 秒内点击「撤销」立即关闭并执行回调、3 秒内上滑通知提前关闭、连续弹出多个通知无 Timer 泄漏或异常。
- 新增 `test/app_ai_processing_overlay_test.dart`：
  - 断言 `visible == false` 时不渲染 `BackdropFilter`，`visible == true` 时显示居中主副文案且 `AbsorbPointer` 阻断底层点击；
  - 断言 `disableAnimations: true` 时静态降级且 `dispose` 无活跃动画泄漏；
  - 更新 `test/ai_bookkeeping_flow_test.dart` 验证小票识别、语音转写与文本解析时显示全弹窗模糊呼吸遮罩与对应居中文案，且不再出现条形进度条。
- 更新 `test/app_feature_tip_test.dart`：
  - 断言 push 新路由 / 弹出 ModalBottomSheet 时气泡自动隐藏；
  - 断言 `360×640` 屏宽且锚点按钮位于左侧半区时，气泡整体落在 `[18, 342]` 安全区内部无负坐标溢出；
  - 断言 `OnboardingPreference.markCompleted()` 后同页 `AppFeatureTip` 自动弹出。

---

### Phase 4：三端货币显示与切换统一优化（账本详情/结算 + 统计 + 记账）

#### 涉及文件与具体改动
1. **升级 [lib/core/widgets/currency_widgets.dart](../lib/core/widgets/currency_widgets.dart)**
   - 新增 **`AppCurrencyBadge`**：
     - 枚举 `AppCurrencyBadgeMode { compact, standard, detailed }`：
       - `compact`：`CurrencyFlag` + `CNY`
       - `standard`：`CurrencyFlag` + `¥ CNY`（默认）
       - `detailed`：`CurrencyFlag` + `¥ CNY · 人民币`
   - 新增 **`AppCurrencySwitcher`**：
     - `currencies.length <= 1`：返回 `SizedBox.shrink()`（单币种只通过所在区域的 `AppCurrencyBadge` 只读展示）；
     - `2 <= currencies.length <= 3`：行内等分布局，选项统一使用 `AppLiquidLens` + `AppCurrencyBadge(mode: standard)`；当单项可用宽度低于阈值时自动降级为 `AppCurrencyBadge(mode: compact)`（保留国旗，不隐藏国旗也不折成错位两行）；
     - `currencies.length > 3`：统一收敛为带下拉图标的 `AppButton.secondary` 触发器，展示当前已选币种的 `AppCurrencyBadge`，点击打开现有 `_CurrencySearchSheet`（手机底部面板 / 宽屏居中弹窗）。
2. **接入账本详情/结算页（[ledger_dashboard_page.dart](../lib/features/ledgers/presentation/screens/ledger_dashboard_page.dart)）**
   - 顶部总览卡标题由裸文字 `'$summaryLabel ($_displayCurrency)'` 改为 `summaryLabel` 搭配 `AppCurrencyBadge(code: _displayCurrency, mode: AppCurrencyBadgeMode.standard)`；
   - 多币种 `SegmentedButton<String>` 替换为 `AppCurrencySwitcher`（并作为总览与「代付结算」金额折算的统一币种上下文，超过 3 币种不挤压卡片）；
   - 检查「代付结算」区（`AppSettlementTile`）头部：明确展示当前结算显示币种徽标，并在异币种账本提示结算已按当前选定币种折算。
3. **接入统计页（[statistics_tab.dart](../lib/features/statistics/presentation/widgets/statistics_tab.dart)）**
   - 总览卡副标题 `$rangeLabel · 统计币种 $scope` 中的币种展示改为带 `AppCurrencyBadge` 的紧凑横排；
   - `_SummaryChartCard` 内的多币种 `SegmentedButton<String>` 替换为 `AppCurrencySwitcher`。
4. **接入记账页（[transaction_form_components.dart](../lib/features/transactions/presentation/widgets/transaction_form_components.dart)）**
   - 重构 `CurrencySelector`，内部统一委托给 `AppCurrencyBadge`（1 币种）和 `AppCurrencySwitcher`（`2~3` 行内显示国旗+符号/代码，`>3` 收拢为带搜索选择面板）；
   - 确保窄屏 `360px` 和 `1.5x` 大字模式下不截断且始终保留国旗辨识度。

#### 验证
- 新增 `test/currency_widgets_test.dart`：覆盖 1/2/3/4+ 币种展示模式、360px 紧凑降级仍保留 `CurrencyFlag`、>3 币种搜索面板选择与回传。
- 更新 `test/ledger_dashboard_page_test.dart`、`test/statistics_tab_test.dart`、`test/transaction_form_components_test.dart`、`test/bookkeeping_tab_test.dart`。

---

### Phase 5：静态架构守卫、全量回归与合并门禁

1. **新增静态守卫测试 [test/design_system_guards_test.dart](../test/design_system_guards_test.dart)**
   - 扫描 `lib/features/**/*.dart`（显式白名单仅允许 `share_ledger_image_widget.dart`）：
     - 禁止新增裸 `fontSize:`；
     - 禁止 `FontWeight.w800` / `FontWeight.w900`；
     - 禁止裸 `BorderRadius.circular(`（仅允许通过 `AppBorderRadius` / `AppRadius` 常量）；
     - 禁止在业务层直接写 `FilledButton.styleFrom` / `OutlinedButton.styleFrom` / `TextButton.styleFrom` / `ElevatedButton.styleFrom`；
     - 禁止散落硬编码 `EdgeInsets.`（需通过 `AppSpace` 常量或预设）。
2. **全量验证矩阵**
   - 屏幕尺寸：`360×640`、`390×844`、`1024×768`；
   - 主题与缩放：浅色 + 深色 + 系统字号 `1.0x` / `1.5x`；
   - 性能守卫：`test/android_performance_guards_test.dart` 与 `test/mobile_scroll_costs_test.dart` 必须 100% 通过（同时核验 `AppAiProcessingOverlay` 仅在瞬态加载 `visible == true` 时挂载 `BackdropFilter` 且 `sigma <= 10`）；
   - 门禁命令：
     ```powershell
     flutter analyze --no-fatal-infos
     flutter test
     ```
3. **同步、合回与清理（按 `AGENTS.md`）**
   - Worktree 内 `git merge master` 复跑全部验证；
   - 主工作区合回 `master` 并清理 `.worktrees/ui` 与 `ui` 分支。
