# Simon Ledger UI 统一改造实施计划

- **所属分支 / Worktree**：`ui`（`.worktrees/ui`）
- **参考文档**：[UI 待办](ui-backlog.md) · [统一 UI 方案](ui-system.md) · [UI 方向文档](ui-direction.md) · [仓库开发流程](../AGENTS.md)
- **当前基线**：已合入最新 `master`（`73382db` 流程规范、`b2083d8` 发布记录、`4b87f79` 性能优化与大字布局修复），零合并冲突。

---

## 1. 背景与已确认需求口径

本轮实施计划严格以 [Simon Ledger 统一 UI 方案](ui-system.md) 为规范基准，并结合以下已与用户确认的 4 项口径落地：

1. **统计页时间筛选单行化（取消左右翻页与横向滚动）**
   - 保留「近7天 / 本月 / 本年 / 全部」快捷筛选；
   - 移除 `< 年月 >` 前后切换翻页控件；
   - 自定义日期收敛为 **1 个日历图标按钮**（点击区 `48 × 48`、图标 `20`，带 `自定义时间` 语义说明），当前日期范围以清晰纯文字展示；
   - **取消筛选栏横向滚动（`SingleChildScrollView(scrollDirection: Axis.horizontal)`）**；默认字号 `360px` 宽度下不溢出一行排开，大字模式下使用 `Wrap` 优雅换行；
   - 统计页现有内容区（总览图表、分类占比、人员分摊与代付结算、明细记录）保持结构清晰并统一左右基线。
2. **首启引导页位置稳定与登录首屏居中统一**
   - 修复 `SimonOnboardingFlow` 最后一页因条件渲染多出「先登录同步」入口，导致 `Expanded` 区域被压缩、中间视觉图标和标题文案上下跳动的问题；
   - 第 1、2、3 页固定保留底部次要操作槽位（即使非末页也保持等高占位与基线稳定），同时统一居中 `520` 内容列与 `AppTheme.pagePadding`（`18`）边距；
   - `AuthPanel` 与 `AuthGatePage` 登录/注册首屏统一为 `520` 居中内容列、居中页头、表单左右基线对齐和主题按钮规格。
3. **就地功能提示（Coachmark）纳入本次实施**
   - 首次到达相关界面时，在「新建账本」和「添加一笔」**真实按钮旁**展示轻提示；
   - 保持真实按钮完全可见与可操作，每次仅提示一条，提供关闭/跳过并按账号作用域持久化记住已处理状态。
4. **继承 Android 性能红线（不回退 `4b87f79` 优化）**
   - 所有新增/改版卡片、浮层和就地提示气泡均**不得引入 `BackdropFilter`、`AppSpecularRimPainter` 扫描着色器或包裹 `viewInsets` 的 `AnimatedPadding`**，实时模糊仅保留在 `AppFloatingTabBar` 与 `AppGlassSidebar`。

---

## 2. 分阶段实施计划

### Phase 1：主题字号字重、页面基线常量与按钮规格统一

#### 目标
先把颜色/文字/按钮/边距规范集中收敛进 `AppTheme` 与公共组件，收回业务页面随意覆盖的 `FontWeight.w800`/`w900` 与局部写死边距，让后续页面直接从主题与公共框架继承。

#### 涉及文件与改造点

1. **[app_theme.dart](../lib/core/theme/app_theme.dart)**
   - **补充布局与间距集中常量**：
     - `contentWidthNarrow = 520`（首启引导、独立登录/居中首屏）
     - `contentWidthCompact = 680`（记账、「我的」）
     - `contentWidthWide = 840`（账本列表、统计、账本详情）
     - `cardPadding = 16`、`spacingSmall = 8`、`spacingMedium = 16`、`spacingLarge = 24`
   - **收敛浅色 & 深色 `textTheme` 层级**（保留 `AppFonts.family`、`AppFonts.fallback` 与 `FontFeature.tabularFigures()`）：
     - 引导/登录主标题：`24 / w600 / height: 1.25`
     - 常规页面标题：`20 / w600 / height: 1.25`（紧凑顶栏 `AppBarTheme.titleTextStyle` 保持 `17 / w600`）
     - 分组与卡片标题：`16 / w600 / height: 1.30`
     - 正文及表单：`15 / w400 / height: 1.45`（主要输入可用 `16 / w400`）
     - 列表主文字：`15 / w500 / height: 1.35`
     - 辅助文字：`13 / w400 / height: 1.40`（图表刻度 `12 / w400`）
     - 操作文案：`14 / w500`（次要/文字操作）或 `14 / w600`（主要/危险确认）
   - **统一按钮主题规格**（保证最小点击区 `48 × 48` 且支持系统字号放大自适应增高）：
     - `FilledButton` / `ElevatedButton`（主要操作）：`minimumSize: Size(0, 48)`、胶囊圆角 `999`、`14 / w600`
     - `OutlinedButton`（次要操作）：`minimumSize: Size(0, 44)`、`tapTargetSize: MaterialTapTargetSize.padded`（保证 ≥ 48 点击区）、胶囊圆角 `999`、`14 / w500`
     - `TextButton`（文字操作）：`minimumSize: Size(48, 48)`、反馈圆角 `12`、`14 / w500`
     - `IconButton`（工具栏图标）：`iconSize: 20`、`constraints: BoxConstraints(minWidth: 48, minHeight: 48)`、反馈圆角 `12`
     - 补充公共 `AppTheme.destructiveFilledButtonStyle(ColorScheme)`（复用主要操作尺寸、胶囊圆角与 `14 / w600`，使用 `colorScheme.error` / `onError`）。
2. **[app_components.dart](../lib/core/widgets/app_components.dart)**
   - 核查 `AppContentFrame`、`AppSectionCard`（内距 `AppTheme.cardPadding = 16`）、`AppPageTitle`、`AppTransactionTile`（名称 `15/w500`、辅助信息 `13/w400`、右侧金额 `16/w600` 且与名称同基准右对齐）。
3. **收回业务页冗余 `w800`/`w900` 覆盖并统一左右 `AppTheme.pagePadding`（`18`）**
   - 清理「我的」设置入口（[account_tab.dart](../lib/features/auth/presentation/widgets/account_tab.dart) `#L127`、`#L164` 等）及二级页面多余 `w800`/`w900`：
     - `lib/features/auth/presentation/screens/account_security_page.dart`
     - `lib/features/auth/presentation/screens/account_deletion_page.dart`
     - `lib/features/conflicts/presentation/screens/conflict_center_page.dart`
     - `lib/features/conflicts/presentation/screens/conflict_detail_page.dart`
     - `lib/features/ledgers/presentation/screens/ledger_members_page.dart`
     - `lib/features/ledgers/presentation/widgets/ledger_invite_widgets.dart`
     - `lib/features/people_pool/presentation/widgets/person_edit_dialog.dart`
     - `lib/features/transactions/presentation/widgets/category_manager_sheet.dart`
     - `lib/features/transactions/presentation/widgets/transaction_detail_sheet.dart`
     - （注：`share_ledger_image_widget.dart` 为离线导出分享图片卡片，视觉语义不同，本轮保留其海报数字权重，不强行降重。）
   - 排查并统一硬编码为 `16` 或 `22` 的页面左右边距到 `AppTheme.pagePadding`（`18`），确保同页标题、筛选栏、列表与底部主按钮共用左右边线。

#### 测试与验证
- 更新并通过：
  - `test/app_theme_test.dart`
  - `test/theme_mode_test.dart`
  - `test/app_components_test.dart`
  - `test/android_performance_guards_test.dart`

---

### Phase 2：首启引导稳定布局与登录/注册首屏统一

#### 目标
消除引导页最后一页的图标和文字垂直跳动；统一首启引导、独立登录页 `AuthGatePage` 和「我的」未登录首屏的 `520` 居中列、标题层级与按钮基线。

#### 涉及文件与改造点

1. **[onboarding_flow.dart](../lib/features/onboarding/presentation/widgets/onboarding_flow.dart)**
   - **统一边距与居中宽度**：外边距由写死的 `22` 改为 `AppTheme.pagePadding`（`18`），内容通过 `AppContentFrame(maxWidth: AppTheme.contentWidthNarrow)`（`520`）居中。
   - **固定底部次要入口槽位（解决末页跳动）**：
     - 将底部「指示点 `_OnboardingDots` → 主按钮 `FilledButton` → 次要文字入口 `TextButton('先登录同步')`」的整体高度固定下来；
     - 非末页使用 `Visibility(visible: isLast, maintainSize: true, maintainAnimation: true, maintainState: true)` 配合 `IgnorePointer` + `AnimatedOpacity` 保留「先登录同步」的 48px 高度槽位，确保第 1、2、3 页的 `Expanded` 高度完全一致，中间图标卡片与标题不会因第 3 页多出按钮而向上位移。
   - **小屏与大字模式自适应**：
     - 在 `_OnboardingStepView` 内使用 `LayoutBuilder`：当可用高度紧凑（如 `360×640` 小屏或系统 `1.5x` 大字模式）时，优先压缩图标容器尺寸（`128 → 88`）和段间距（`30 → 16`），必要时允许中部文字区轻量滚动，防止 Overflow；
     - 右上角「跳过」`TextButton` 继承主题 `48 × 48` 点击区与圆角 `12`；标题使用 `24 / w600 / height: 1.25`。
2. **[auth_gate_page.dart](../lib/features/auth/presentation/screens/auth_gate_page.dart) 与 [account_tab.dart](../lib/features/auth/presentation/widgets/account_tab.dart)（`AuthPanel`）**
   - 两者统一收敛至 `520` 居中列（`AppTheme.contentWidthNarrow`）；
   - 页头（品牌标识、主标题 `24/w600`、简短说明）居中对齐；
   - 表单卡片内部输入框、错误提示、底部主要按钮「登录 / 注册」（`48` 高胶囊 `FilledButton`）共享同一左右边线；
   - 验证软键盘弹出（注意避免回归 `AnimatedPadding(viewInsets)`，使用静态 `Padding` + `MediaQuery.viewInsetsOf(context).bottom`）与报错文字出现时的纵向重排。

#### 测试与验证
- 更新/新增 `test/onboarding_flow_test.dart`：
  - 断言第 1、2、3 页的视觉图标 `Rect.top` 与标题 `Rect.top` 完全相等（误差 `< 0.5`）；
  - 覆盖「跳过」「继续」「创建账本」「先登录同步」、`360×640` 小屏与 `1.5x` 字体缩放无 `FlutterError` 溢出。
- 新增或更新登录首屏 Widget 测试：覆盖 `AuthGatePage` 与未登录 `AccountTab` 的 `520` 居中列、错误提示与键盘底边距行为。

---

### Phase 3：统计页时间筛选单行化与基线对齐

#### 目标
去掉统计页筛选区的前后年月翻页控件和横向 `SingleChildScrollView`，把「近7天 / 本月 / 本年 / 全部」快捷项与 1 个「自定义时间」日历图标按钮整合在同一屏、统一左右基线，并用纯文字清晰表达当前日期范围。

#### 涉及文件与改造点

1. **[statistics_tab.dart](../lib/features/statistics/presentation/widgets/statistics_tab.dart)**
   - **统一基线与宽度**：移除 `_StatsFilterPanel` 上的 `ConstrainedBox(maxWidth: 420)`；筛选区、`_SummaryChartCard`、`_CategoryBreakdownTile` 及区块标题统一使用 `AppTheme.pagePadding`（`18`）并受 `AppContentFrame(maxWidth: AppTheme.contentWidthWide)`（`840`）约束。
   - **取消横向滑动筛选，改为单行稳定排布**：
     - 移除 `ValueKey('statistics-filter-scroll')` 的 `SingleChildScrollView(scrollDirection: Axis.horizontal)`；
     - 将「近7天 / 本月 / 本年 / 全部」4 个紧致可等分/自适应筛选标签与右侧 **1 个自定义时间 `IconButton`**（`Icons.calendar_month_outlined` 或 `Icons.date_range_outlined`，图标 `20`，点击区 `48 × 48`，`tooltip: '自定义时间'` + 明确 `Semantics(label: '自定义时间')`）放入稳定栏位；默认字号 `360px` 宽无横向滚动、无溢出；系统大字模式下使用 `Wrap` 自动折行。
   - **移除前后年月切换，日期范围文字化**：
     - 统计页不再渲染 `TransactionDateControls` 中的 `< 2026年12月 >` 左右翻页按钮；
     - 在筛选区与总览卡内用简洁辅助文字展示当前范围（如 `2026年12月`、`近 7 天`、`2026/11/01 - 2026/11/30`、`全部时间`），并保留重设逻辑。
2. **[transaction_date_controls.dart](../lib/features/statistics/presentation/widgets/transaction_date_controls.dart) 与 [ledger_dashboard_page.dart](../lib/features/ledgers/presentation/screens/ledger_dashboard_page.dart)**
   - 从 `TransactionDateControls` 抽离可复用的日期范围弹窗方法 `showTransactionDateRangePicker(...)`，供统计页单图标按钮和账本详情筛选共用；
   - **保护已有功能**：[ledger_dashboard_page.dart](../lib/features/ledgers/presentation/screens/ledger_dashboard_page.dart#L1914) 筛选抽屉仍可继续按现有契约使用（除非明确一并移除，否则不破坏 `ledger_dashboard_page_test.dart`）。

#### 测试与验证
- 更新 `test/statistics_tab_test.dart`：
  - 断言统计页不存在上月/下月（`<` / `>`）翻页按钮，也不存在时间筛选横向滚动视图；
  - 断言存在单个「自定义时间」图标按钮（点击区 `≥ 48 × 48`），点击后打开日期范围选择器并更新文字范围与图表统计；
  - 验证 `360×640`、`390×844`、`1024×768` 与大字模式（`1.5x`）无溢出、长中文分类及大额负数金额不截断错位。

---

### Phase 4：就地功能提示（新建账本 / 添加一笔）

#### 目标
在首次到达核心空白路径时，在真实按钮旁显示不遮挡、可跳过、低打扰的就地功能提示，同时严格按账号持久化，确保不重复打扰且不引入性能开销。

#### 涉及文件与改造点

1. **新增持久化存储：[lib/core/preferences/feature_tip_preference.dart](../lib/core/preferences/feature_tip_preference.dart)**
   - 参考 `AuthWelcomePreference` / `OnboardingPreference`，通过 `PreferenceScope` 按当前账号 UUID / 游客态做隔离（例如 `feature_tip.<scope>.create_ledger.v1`、`feature_tip.<scope>.add_transaction.v1`）；
   - 提供 `hasSeen(accountUuid, tipId)` 与 `markSeen(accountUuid, tipId)`。
2. **新增轻量提示组件：[lib/core/widgets/app_feature_tip.dart](../lib/core/widgets/app_feature_tip.dart)**
   - 使用 `CompositedTransformTarget` / `OverlayEntry` 在目标按钮上方或下方锚定轻气泡提示（普通 `Container` + 细边框 + 轻阴影，不使用全屏遮罩模糊或 `BackdropFilter`）；
   - 保持真实目标按钮完全可见且可直接点击；气泡内仅放 1 句短说明（如「先建一个账本，记下第一笔开销」）与「知道了」按钮；
   - 用户**点击「知道了」**或**直接点击真实目标按钮**均立即关闭气泡并调用 `markSeen`；宿主 Widget `dispose` 或切走 Tab 时自动清理 `OverlayEntry`，避免悬空。
3. **接入业务入口**
   - **新建账本提示**（[home_page.dart](../lib/features/home/presentation/screens/home_page.dart) / [ledger_list_tab.dart](../lib/features/ledgers/presentation/widgets/ledger_list_tab.dart)）：当且仅当首启引导已完成且当前未弹出引导弹窗、当前停留在账本列表空状态时，锚定在「新建账本」按钮旁提示。
   - **添加一笔提示**（[bookkeeping_tab.dart](../lib/features/transactions/presentation/widgets/bookkeeping_tab.dart)）：当已有账本且记账页/流水为空、当前未显示「新建账本」提示时，锚定在「添加一笔 / 保存」入口旁提示（串行调度，**同一时刻最多展示 1 条**）。

#### 测试与验证
- 新增 `test/feature_tip_preference_test.dart`：验证 `PreferenceScope` 账号 A / 账号 B / 游客读写隔离。
- 新增 `test/app_feature_tip_test.dart`：验证首次展示、点击真实按钮同步触发动作并标记已读、点击「知道了」后再次进入不再弹出、切换 Tab / 卸载 Widget 时 `Overlay` 清理无残留异常。

---

## 3. 总体验收矩阵与合并门禁

完成 4 个 Phase 后，在合并回 `master` 前必须满足全部门禁（按仓库 [AGENTS.md](../AGENTS.md) 执行）：

1. **尺寸与无障碍覆盖**：
   - `360 × 640`（小屏紧凑手机）、`390 × 844`（主流手机）、`1024 × 768`（宽屏双栏/侧栏）；
   - 浅色主题 + 深色主题；
   - 系统文字缩放 `1.0x` 与 `1.5x`（大字模式）；
   - 中文长账本名/长分类名、大额负数、多币种折算展示与主要图标读屏标签。
2. **代码与测试门禁（在 `.worktrees/ui` 同步最新 `master` 后执行）**：
   - `flutter analyze --no-fatal-infos` → 0 issues；
   - `flutter test` → 全量回归与新增测试通过（重点核对 `android_performance_guards_test.dart`、`mobile_scroll_costs_test.dart`、`onboarding_flow_test.dart`、`statistics_tab_test.dart` 等）。
3. **真机对照（可选建议）**：
   - 使用已连接真机 `25098PN5AC` 运行 `flutter build apk --profile` 截图前后对比引导页、登录首屏、统计页与记账就地提示的视觉权重与流畅度。
4. **合并与清理**：
   - 主工作区切回 `master` 并合入 `ui` 分支后，执行 `git worktree remove .worktrees/ui` → `git worktree prune` → `git branch -d ui`。
