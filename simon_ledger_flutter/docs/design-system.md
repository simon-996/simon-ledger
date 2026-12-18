# Simon Ledger 设计系统规范 v3（Design System）

> 2026-12-18 定稿，是 Flutter 客户端唯一设计规范。`ui-direction.md`、`ui-system.md` 已并入本文并保留为历史资料；与本文冲突的旧规则一律以本文为准。适用范围：`simon_ledger_flutter/`（管理后台是独立 Tailwind 工程，不在本规范内）。

---

## 0. 设计语言定位：M3 骨架 + 品牌皮肤 + Apple 功能层约束

| 层级 | 规则 | 来源 |
| --- | --- | --- |
| 内容层（卡片、表单、列表、弹层内容） | Material 3 语义与组件：`ColorScheme` 角色、文字层级、48dp 触控、状态反馈；实色或主题面，不使用玻璃 | M3 |
| 功能层（导航、瞬态遮罩） | 只允许悬浮导航与瞬态遮罩使用玻璃；Liquid Glass 不进入内容层，克制使用 | Apple HIG · Liquid Glass |
| 品牌皮肤（白名单例外） | Alpine Indigo 主色、胶囊按钮/输入、28 圆角主卡、顶部白色胶囊控件、淡蓝紫图标托底、`AppLiquidLens` 选中态、Cupertino 转场与 `CupertinoIcons`（仅导航层） | Simon Ledger 品牌 |

**规则**：新增任何偏离 M3 的样式，先在「品牌皮肤白名单」登记用途与范围，再进代码；白名单之外一律回到 Token 与语义组件。

### 0.1 分层架构与性能红线

1. **Token 层**（[app_tokens.dart](../lib/core/theme/app_tokens.dart)）：静态设计常量，不依赖业务状态。
2. **主题适配层**（[app_theme.dart](../lib/core/theme/app_theme.dart) / [app_colors.dart](../lib/core/theme/app_colors.dart)）：浅色/深色 `ThemeData`、`AppColors` 与 `ThemeExtension`。
3. **语义组件层**：`AppButton`/`AppIconButton`（[app_buttons.dart](../lib/core/widgets/app_buttons.dart)）、`AppTextField`/`AppSelectField`/`AppSearchField`（[app_inputs.dart](../lib/core/widgets/app_inputs.dart)）、单选 `AppSelectionChip`/`AppSegmentedControl`（[app_selection.dart](../lib/core/widgets/app_selection.dart)）、货币组件（[currency_widgets.dart](../lib/core/widgets/currency_widgets.dart)）、容器与反馈（[app_components.dart](../lib/core/widgets/app_components.dart)、[app_glass.dart](../lib/core/widgets/app_glass.dart)、[app_floating_tab_bar.dart](../lib/core/widgets/app_floating_tab_bar.dart)）。
4. **业务页面层**（`lib/features/`）：只组合语义组件与 Token，禁止魔法值。
5. **静态守卫**（`test/design_system_guards_test.dart`）：扫描 `lib/features/`，拦截回归。

性能红线：`BackdropFilter` 仅允许 `AppFloatingTabBar`、`AppGlassSidebar`、`AppAiProcessingOverlay`；有效 `sigma ≤ 10`（`AppGlassSurface.maxBlurSigma`）；禁止 `AnimatedPadding(viewInsets)`；禁止在列表/普通表面恢复 `AppSpecularRimPainter`；`shrinkWrap` 仅计算器键盘豁免；玻璃在 `highContrast` 或 Reduce Transparency 下退回不透明实底且不挂 `BackdropFilter`，`disableAnimations` 下动画归零。

---

## 1. Token 规范（`app_tokens.dart`）

### 1.1 间距（`AppSpace`）

唯一刻度：`1(hairline) / 2(xxs) / 4(xs) / 6(xsPlus) / 8(sm) / 10(compactInset) / 12(md) / 14(controlInset) / 16(lg) / 18(page) / 20(lgPlus · modal) / 24(xl) / 32(xxl)`。

| Token | 数值 | 用途 |
| --- | --- | --- |
| `xxs` / `xs` / `xsPlus` | `2 / 4 / 6` | 标签与图标微距 |
| `sm` / `md` / `lg` | `8 / 12 / 16` | 组内、字段、卡片内距（`AppSpace.card`） |
| `page` | `18` | 页面左右统一基线（`AppTheme.pagePadding`） |
| `lgPlus` / `modal` | `20` | 弹层与弹窗左右基线（同一数值两个语义名） |
| `xl` / `xxl` | `24 / 32` | 区块与首屏留白 |

- 预设：`pageHorizontal`/`pageAll`(18)、`card`(16)、`sheet` = `fromLTRB(20, 12, 20, 18)`、`listItem` = `symmetric(horizontal: 14, vertical: 10)`。
- **禁止** `AppSpace.xl - AppSpace.xs` 这类 Token 算术；**禁止** `< 40` 的数字 `SizedBox` 间距（插画/空状态的大留白除外）。

### 1.2 圆角（`AppRadius` & `AppBorderRadius`）

收敛为 6 档：`2(hairline) / 4(xs) / 12(sm) / 20(md) / 28(card) / 999(pill)`。

| Token | 值 | 别名 | 用途 |
| --- | --- | --- | --- |
| `sm` | 12 | `control = 12` | 图标按钮反馈区、轻量 Chip、紧凑提示条 |
| `md` | 20 | — | 输入框、人员/分类选项、列表子卡片 |
| `card` | 28 | `dialog = 28`、`sheet = 28` | 主内容卡片、弹窗、底部弹层顶部圆角 |
| `pill` | 999 | — | 胶囊按钮、搜索框、顶部选择框、底栏外框 |

`control`、`dialog`、`sheet` 保留命名兼容，数值分别与 `sm`、`card`、`card` 一致，不得再引入新档位。

### 1.3 图标、头像与内容列宽

- `AppIconSize`：`xs 16` / `sm 18` / `md 20`（工具栏默认）/ `lg 24` / `xl 40`。
- `AppAvatarSize`：`sm 20` / `md 24` / `lg 36` / `hero 40`。
- `AppLayout`：`narrowWidth 520`（引导/登录）、`compactWidth 680`（记账/我的）、`wideWidth 840`（账本/统计/下钻页）、`minTapTarget 48`、`fieldBadge 32`、`navigationBreakpoint 760`。
- `AppContentFrame` 默认最大宽度 = `AppLayout.wideWidth(840)`；`AppTheme.contentMaxWidth(1240)` 只用于宽屏外层壳（侧栏 + 内容），不得作为内容列宽。

### 1.4 颜色语义与深色适配

- **角色分工**：`primary` 只做交互/选中；`primaryContainer` 选中底；`error` 只表示失败/破坏性操作；`tertiary` 在本项目表示警告/待同步（已登记的 M3 角色映射例外）；`secondaryContainer` 不再当中性表面使用。
- **内容表面**：浅色用 `surface` / `surfaceContainerLow` / `surfaceContainerLowest` / `surfaceContainerHighest`，边界用 `outlineVariant`；深色走 `darkSurface*`；普通卡片与深色 `cardTheme` 必须不透明（alpha = 1），玻璃不得进入内容层；`ColorScheme.secondaryContainer` 浅色映射 `surfaceMuted`、深色映射 `darkSurfaceMuted`，不再承担选中态底色。
- **语义色**：`income`（浅色 `#0B7A5F`，深色 `#34D399`）、`expense`（炭黑）、`settlement`（靛紫）、`success`、`warning`；禁止用支出色/红色表示收入或普通支出。图表固定使用 `chartColors` 8 槽位。
- **对比度**：常规文字 ≥ `4.5:1`（含 `income` 金额与占位文字），大号粗体或图形边界 ≥ `3:1`；`app_theme_test.dart` 守住浅色关键色对。
- **语义 surface 档位（T015 已完成）**：`app_surfaces.dart` 在 `ColorScheme` 上提供统一档位——`surfaceCard`（主卡/弹层）、`surfaceSubtle`（内嵌/列表子块）、`surfaceMuted`（次级控件块）、`surfaceStrong`（强调中性块）、`borderSubtle`（发丝边）、`accentSoft` / `warningSoft` / `dangerSoft`（M3 容器底）、`soft(accent)`（10% 柔和底）、`softStrong(accent)`（16% 强调底）、`borderTint(accent)`（24% 描边）、`borderStrong(accent)`（50% 聚焦描边）、`shadowSoft`、`scrimSubtle`、`surfaceOverlay`、`surfaceFadeStart/Mid/End` 与自定义色 `fadeStart/Mid/End`。`lib/features/` 内（离线分享位图导出白名单除外）已无手调 `withValues(alpha:)` 与 `Color.alphaBlend`，全部改走上述 Token 或 `ColorScheme` 角色；守卫已覆盖，新代码不得再新增。

### 1.5 文字排版（`AppTypography`）

唯一入口是 `Theme.of(context).textTheme` 的 M3 角色（金额等专用语义样式走 `AppTextStyles`）；`context.text.*` 是与主题同值的语义快捷别名，仅设计系统组件内部使用，业务页统一走 `textTheme`，不得覆盖 `fontWeight` / `fontSize`。T014 已清理 `lib/features/` 内全部 `copyWith(fontWeight: ...)`、裸 `TextStyle(` 与局部 `fontSize`（离线分享位图导出 `share_ledger_image_widget.dart` 除外，守卫已覆盖）。

| 用途 | textTheme 角色 | 字号 / 字重 | 行高 |
| --- | --- | --- | --- |
| 页面主标题 | `titleLarge` | 20 / 600 | 1.25 |
| 紧凑顶栏 | `titleMedium`（AppBarTheme 覆盖为 17 / 600） | 17 / 600 | 1.20 |
| 分组/卡片标题 | `titleMedium` | 16 / 600 | 1.30 |
| 列表主文字 | `titleSmall` | 15 / 500 | 1.35 |
| 正文与表单 | `bodyMedium` / `bodyLarge` | 15 / 400 / 16 / 400 | 1.45 / 1.35 |
| 辅助/微标 | `bodySmall` / `labelSmall` | 13 / 400 / 12 / 400 | 1.40 / 1.30 |
| 操作文案 | `labelLarge` / `labelMedium` | 14 / 600 / 14 / 500 | 1.30 |
| 金额 | `context.text.amountInline` / `amountSummary` / `amountHero` / `amountInputLarge` / `amountInputCompact` | 16/600、30/700、48/700、34/700、26/700 | 见代码 |

金额使用等宽数字并统一右边线；正文最小 12，iOS/Android 大字体（1.8x）与 280dp 窄屏必须不溢出（测试见 `dark_theme_layout_test.dart` 等）。

---

## 2. 页面与弹层基线和视觉对齐

1. **一条页面基线**：页面左右内距固定 `AppTheme.pagePadding = 18`，页面内所有标题、工具栏、列表、卡片、整列按钮共用同一左/右边线；卡片内层沿自己的 16 内距对齐。
2. **一条弹层基线**：底部弹层与居中弹窗左右内距固定 `AppSpace.modal = 20`（`AppSpace.sheet` 预设同步）。底部弹层统一由 `showAppSheet` 打开（默认 `isScrollControlled`、`useSafeArea`、`showDragHandle`），标准弹层内容用 `AppSheetScaffold`（默认 `AppSpace.sheet` 内距、底部键盘避让、最高 `0.92` 屏高）；全屏复杂表单（创建/编辑账本、记账/明细/分摊/分类管理）保留自身滚动布局，但仍通过 `showAppSheet` 统一容器参数。弹窗统一通过 `AppAlertDialog` 构建（默认内距 20，禁止直接使用 `AlertDialog`）；简单确认使用 `showAppConfirmDialog(context, title:, message:, confirmLabel:)`，复杂表单/自定义内容继续用 `AppAlertDialog`。
3. **统一内容列宽**：引导/登录 520、记账/我的 680、账本/统计/全部下钻页 840（`AppContentFrame` 默认 840），宽屏留白由 `Center` 居中吸收；外层桌面壳允许 1240。
4. **分组节奏**：组内 8、字段 12、卡片内 16、区块 24、首屏 32；标题与正文/插图间距只选 `AppSpace.sm/lg/xl` 之一；不得用 Token 算术拼出 5/9/11/13/22 这类暗值。
5. **分组表达关系**：相关项用容器或分割线成组；不同组之间用留白分隔；不对每个列表项堆卡片或阴影。
6. **特殊宽度**：仅统计页 `< 380` 宽度允许筛选卡降为 `AppSpace.sm(8)` 页边距，其余页面不得另开窄屏边距。

---

## 3. 语义化组件契约

### 3.1 按钮（`app_buttons.dart`）

| 组件 / 构造 | 最小视觉高度 | 热区 | 圆角 | 文字 | 场景 |
| --- | --- | --- | --- | --- | --- |
| `AppButton.primary` | 48 | ≥48 | 胶囊 | `actionPrimary` 14/600 | 保存、登录、创建、主确认 |
| `AppButton.secondary` | 44 | ≥48 | 胶囊 | `actionSecondary` 14/500 | 取消/次级操作、重试、再记一笔 |
| `AppButton.destructive` | 48 | ≥48 | 胶囊 | `actionPrimary` | 删除、注销等强确认 |
| `AppButton.subtleDestructive` | 44 | ≥48 | 胶囊 | `actionSecondary` | 退出登录、删除入口 |
| `AppButton.text` | 自适应 | ≥48×48 | 12 | `actionSecondary` | 跳过、清除筛选、撤销、弹窗取消 |
| `AppIconButton` | 48 | 48×48 | 12 | — | 工具栏图标，必须带 `tooltip` |

- 业务页禁止直接写 `FilledButton` / `OutlinedButton` / `TextButton` / `ElevatedButton`，统一 `AppButton`；白名单仅限：计算器键盘（`transaction_amount_keypad.dart`）、日期控件切换（`transaction_date_control.dart`）、输入框内嵌 trailing 微型动作（如 `account_tab.dart` 邀请码粘贴）。T013 的两个自定义选择项已迁为 `AppSelectionChip`，对应白名单已删除。
- 弹窗操作：取消/次要 = `AppButton.text`，主确认 = `AppButton.primary`，删除/注销 = `AppButton.destructive`；同一弹窗内不得混用原生按钮与 `AppButton`。
- `loading` 时保持宽高稳定并支持 `loadingLabel`；`expand: true` 撑满容器并沿页面/表单边线对齐。

### 3.2 输入与选择（`app_inputs.dart`）

- `AppTextField`（T014 已完成统一入口）：业务页统一使用，支持 `fieldKey`（透传底层 `TextField`/`TextFormField` 以兼容既有测试探针）、`controller`/`initialValue`、`label`/`hint`、`prefixText`/`suffixText`、`prefixIcon`、`suffixIcon`、`helperText`/`errorText` 与 `helperMaxLines`/`errorMaxLines`、`maxLength`、`validator`（存在时内部用 `TextFormField`）、`autofillHints`、密码显隐（48dp 切换）；业务页禁止直接写裸 `TextField` / `TextFormField`（守卫已覆盖）。
- `AppSelectField` / `AppSearchField`：48dp 白色胶囊（`surfaceContainerLowest` + 发丝边 + 32dp 淡蓝紫图标托底）；顶部三页统一；搜索清除只回调一次；`trailing` 内嵌动作（如邀请码「粘贴」）。
- 统计筛选卡：28 圆角白卡，底部保留 `AppSpace.lg`，时间标签与筛选行距 `AppSpace.md`。
- **单选用一套组件（T013 已完成）**：`lib/core/widgets/app_selection.dart` 提供 `AppSelectionChip`、`AppSegmentedControl<T>` 与 `AppSelectionOption<T>`；选中态为 `surfaceContainerLowest` 上叠加 accent 10% 浅底 + accent 0.55 描边，未选为 `surfaceContainerLow` + `outlineVariant` 0.72；外框 ≥48dp，窄屏长标签可 `labelWrap` 换行。业务页禁止再使用 `SegmentedButton` / `ChoiceChip` / `FilterChip` 或直接引用 `AppSelectionStyles`（守卫已覆盖）。
- **交易语义强调（T016）**：`transactionAccentTheme(context, transactionType)` 统一快速记账与编辑明细的主色强调；同一交易类型下类型/分类/支付方式/人员选择控件与主操作按钮使用同一语义 accent（浅色支出炭黑、收入绿、结清靛紫；深色支出回落主色）。

### 3.3 卡片与容器

- 主卡片统一 `AppSectionCard`：28 圆角、不透明主题面、`cardBorder` 0.8 描边、轻阴影；支持 `color`/`borderColor` 表达 error 等语义，内层使用圆角裁剪的透明 `Material` 承载 `ListTile`/`InkWell` 水波。**内边距必须放在裁剪 `Material` 内部**（T016）：裁剪范围须等于整张卡片而非卡片内边距盒子，否则靠近四角的输入框描边、按钮与标题会被内圆角裁切。
- 扁平 20 圆角 `Container` 仅用于卡片内部子块/选项，不得与 `AppSectionCard` 在同一列表里做同级主卡；「我的」外观/账户安全、云备份主卡、账号安全与注销/转让警告卡已在 T013 统一为 `AppSectionCard`。
- 阴影只用于 `AppSectionCard` 与悬浮层（底栏/侧栏/弹层），列表项与子块不加阴影。

### 3.4 货币、通知与 AI 遮罩

- 货币：`AppCurrencyBadge`（标准/紧凑/完整三态，紧凑态不隐藏国旗）、`AppCurrencySwitcher`（≤1 只读；2–3 行内平铺；>3 触发底部面板/居中弹窗）。
- 通知 `AppNotice`：所有模式自动消失（3s 带操作 / 1.4s 成功 / 1.8s 信息 / 3.2s 错误），支持上滑与关闭按钮提前关闭。
- `AppAiProcessingOverlay`：单层固定 `sigma 10` 毛玻璃 + 呼吸光晕（2600ms，仅 Scale/Fade）+ 居中状态文案；`AbsorbPointer` 拦截误触；`disableAnimations` 时静态渲染。

### 3.5 Apple 功能层（Liquid Glass）约束

- 玻璃只允许出现在 `AppFloatingTabBar`、`AppGlassSidebar`、`AppAiProcessingOverlay`；内容卡片、表单、普通弹窗与提示一律实色表面。
- `AppGlassSurface` 默认 `enableBlur: false`、`blurSigma = 10`；开启时 `sigma` 上限 10 且仅当前路由；提供 `AppGlassVariant.regular`（遮罩默认）与 `AppGlassVariant.clear`（底栏/侧栏轻胶囊，更低着染层），底栏与侧栏使用 `clear` 档；`highContrast` 退回 0.96 不透明实底，`AppGlassAccessibility(reduceTransparency: true)` 退回 alpha 1.0 实底且不挂 `BackdropFilter`（Flutter 未暴露系统 Reduce Transparency 开关，宿主可通过该 InheritedWidget 桥接 `UIAccessibility.isReduceTransparencyEnabled`）；`AppAiProcessingOverlay` 同步遵守 `highContrast`/Reduce Transparency；`disableAnimations` 时长归零但保留当前路由的静态遮罩层。
- **iOS 26 原生玻璃评估（T015）**：`UIGlassEffect` / SwiftUI `.glassEffect` 目前只能经 platform view 嵌入，与 Flutter 现有胶囊导航、滚动联动和 120Hz 预算冲突，且无法在 Android/Web 复用；继续保留 `BackdropFilter(sigma ≤ 10)` + `AppLiquidLens` 的跨端实现，以 `AppGlassVariant.clear` 对齐轻量观感。后续若 Flutter SDK 暴露官方原生 glass 适配层，再评估通过条件分支只替换功能层组件，内容层与布局不变。
- 底栏沿用 iOS 26 风格悬浮胶囊 + `AppLiquidLens` 选中态；Cupertino 转场只做页面切换，不把 Cupertino 控件扩散进内容层。

---

## 4. 可访问性与守卫

- 热区 ≥48dp（仅 `AppButton.secondary`/`subtleDestructive` 允许 44 视觉高度并由 `MaterialTapTargetSize.padded` 补足）。
- 常规文字对比度 ≥4.5:1；关键浅色对由 `test/app_theme_test.dart` 断言（含 `income`）。
- 文字缩放 1.8x、280dp 窄屏、深色主题均有布局测试；`disableAnimations`/`highContrast` 走降级路径。
- `test/design_system_guards_test.dart` 必须拦住：数字 `EdgeInsets`/`BorderRadius`/`fontSize`、`*Button.styleFrom`、`FontWeight.w800/w900`、新增 `BackdropFilter`；以及 v3 新增规则：`lib/features` 内的原生文字/描边/填充按钮（白名单除外）、`< 40` 的数字 `SizedBox`、Token 算术、`lib/core` 中新增裸半径、业务层 `SegmentedButton`/`ChoiceChip`/`FilterChip`/`AppSelectionStyles`、直接 `showModalBottomSheet`、裸 `TextField`/`TextFormField`、业务层 `fontWeight` 覆盖与裸 `TextStyle(`（分享导出位图白名单除外）。
- 每次 UI 改动：先跑 `flutter analyze --no-fatal-infos`，再跑 `flutter test`；涉及视觉的条目在 TODO 记验收证据。