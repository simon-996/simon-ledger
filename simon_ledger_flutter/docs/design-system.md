# Simon Ledger 设计系统规范（Design System）

> 本文档定义 Simon Ledger Flutter 客户端的**独立设计 Token、语义化组件规范、三端货币组件规范、提示反馈规范及自动化架构守卫**。所有 `lib/features/` 业务页面必须从设计系统取用样式与组件，**禁止散落魔法值**。

---

## 1. 分层架构与性能红线

### 分层依赖方向

1. **Token 层**（[app_tokens.dart](../lib/core/theme/app_tokens.dart)）：纯静态设计常量，不依赖业务状态与功能模块（间距、圆角、图标尺寸、头像尺寸、内容列宽、字体排版 Token）。
2. **主题适配层**（[app_theme.dart](../lib/core/theme/app_theme.dart) / [app_colors.dart](../lib/core/theme/app_colors.dart)）：消费 Token 层，组装浅色/深色 `ThemeData`、`AppColors` 与 `ThemeExtension`。
3. **语义化组件层**：
   - 按钮：[app_buttons.dart](../lib/core/widgets/app_buttons.dart)（`AppButton`、`AppIconButton`）
   - 输入：[app_inputs.dart](../lib/core/widgets/app_inputs.dart)（`AppTextField`、`AppSelectField`、`AppSearchField`）
   - 货币：[currency_widgets.dart](../lib/core/widgets/currency_widgets.dart)（`AppCurrencyBadge`、`AppCurrencySwitcher`）
   - 通用容器与反馈：[app_components.dart](../lib/core/widgets/app_components.dart)、[app_feature_tip.dart](../lib/core/widgets/app_feature_tip.dart)、[app_ai_processing_overlay.dart](../lib/core/widgets/app_ai_processing_overlay.dart)、[app_glass.dart](../lib/core/widgets/app_glass.dart)、[app_floating_tab_bar.dart](../lib/core/widgets/app_floating_tab_bar.dart)
4. **业务页面层**（`lib/features/`）：仅组合语义化组件与 Token，禁止手写 `fontSize:`、`EdgeInsets.*`、`BorderRadius.circular(<数字>)`、`*Button.styleFrom(...)` 或 `FontWeight.w800/w900`。
5. **静态架构守卫**（`test/design_system_guards_test.dart`）：CI/测试阶段静态扫描 `lib/features/`，拦截任何新增魔法值回归。

### 性能红线（继承 `4b87f79`）

- 实时 `BackdropFilter` **仅允许**用于 `AppFloatingTabBar`、`AppGlassSidebar` 以及 **瞬态非滚动的 AI 弹窗加载遮罩（`AppAiProcessingOverlay`）**，禁止引入常规滚动卡片、普通弹窗或提示气泡。
- 禁止使用包裹 `MediaQuery.viewInsetsOf(context)` 的 `AnimatedPadding`，统一用静态 `Padding` 配合 `MediaQuery.viewInsetsOf(context).bottom`。
- 禁止在列表卡片与普通表面恢复 `AppSpecularRimPainter` 扫描着色器。
- 记账页顶部的账本选择使用 `AppSelectField` 白色胶囊，金额面板保持不透明主题表面，不再叠加半透明底或背景模糊；交易类型选项改用实色浅底加清晰描边表达选中态。

### 1.1 六组统一规则

1. **基底**：浅色与深色 `Scaffold` 的主题底色都不透明；页面自带 `AppBackdrop` 时由它的不透明底层隔离下层路由，页面内部只对 Ink、`surfaceTintColor`、图表背景等确实需要透出的位置使用透明合成。
2. **卡片**：业务页面禁用 `AppSpecularRimPainter`；`AppSectionCard` 默认使用不透明主题面，显式传色时必须 alpha = 1。强调卡分别使用不透明的 `primaryContainer` / `errorContainer` / `tertiaryContainer`，普通卡保持默认面。
3. **实时模糊**：仅限 `AppFloatingTabBar`、`AppGlassSidebar`、`AppAiProcessingOverlay` 等核心允许面；`AppGlassSurface` 默认 `enableBlur: false`，开启时有效 sigma 上限为 10，普通卡、列表、弹窗与提示不得开启。
4. **表单选中态**：`_TransactionTypeButton`、付款方式、分类快捷项、币种选项与统计时间筛选统一使用实色浅底（对应 accent 以 0.10 预合成到不透明 `surfaceContainerLowest`）加 accent 0.55 描边（选中 1.2dp）；未选为 `surfaceContainerLow` 加 `outlineVariant` 0.72 细边，不再使用透明水晶透镜。统计页顶部收支选择复用 `TransactionTypeSelector` 并传入胶囊圆角与 `usePrimaryAccent`，选中态统一使用主色。
5. **热区**：一般交互最小 48dp；44dp 只是 `AppButton.secondary` / `subtleDestructive` 的视觉高度基准，由 `MaterialTapTargetSize.padded` 补足 48dp。唯一 `shrinkWrap` 豁免是计算器键盘 `transaction_amount_keypad.dart`。
6. **搜索与次要按钮**：`AppSearchField` 与 `AppSelectField` 共用白色胶囊外壳：48dp 高度、`AppBorderRadius.pill`、`surfaceContainerLowest` 实底、`outlineVariant` 0.72 发丝边，左侧使用 32dp 淡蓝紫圆角图标托底（`AppLayout.fieldBadge`），搜索聚焦与选择高亮分别切换主色/错误色描边；搜索清除只回调一次 `onChanged('')`，可选 `suffixText` 展示结果计数；`AppButton.secondary` 与浅深 `outlinedButtonTheme` 共用 `surface.withValues(alpha: 0.52)` + `cardBorder` + 胶囊规格，禁用前景使用 `onSurfaceVariant`，加载 spinner 与同状态文字同色。

---

## 2. 独立设计 Token 规范（`app_tokens.dart`）

### 2.1 间距（`AppSpace`）与常用边距预设

| Token | 数值 | 常见用途 |
| --- | --- | --- |
| `AppSpace.xxs` | `2` | 极紧凑微调（如副标题与标签间微距） |
| `AppSpace.xs` | `4` | 标签内部、图标与文字微间距 |
| `AppSpace.sm` | `8` | 同组控件间距、表单项紧邻间距 |
| `AppSpace.md` | `12` | 表单字段纵向间距、行内元素间距 |
| `AppSpace.lg` | `16` | 卡片内距（`cardPadding`）、模块间标准距离 |
| `AppSpace.page` | `18` | 页面左右统一安全基准线（`pagePadding`） |
| `AppSpace.xl` | `24` | 区块大间距、弹窗顶部/底部大留白 |
| `AppSpace.xxl` | `32` | 首屏视觉区留白 |

**常用 `EdgeInsets` 预设**（避免业务页手写 `EdgeInsets.fromLTRB/symmetric/all`）：
- `AppSpace.pageHorizontal`：`EdgeInsets.symmetric(horizontal: 18)`
- `AppSpace.pageAll`：`EdgeInsets.all(18)`
- `AppSpace.card`：`EdgeInsets.all(16)`
- `AppSpace.sheet`：`EdgeInsets.fromLTRB(18, 12, 18, 18)`
- `AppSpace.listItem`：`EdgeInsets.symmetric(horizontal: 14, vertical: 10)`

### 2.2 圆角（`AppRadius` & `AppBorderRadius`）

| Token | 数值 | `BorderRadius` 预设 | 用途 |
| --- | --- | --- | --- |
| `AppRadius.sm` | `12` | `AppBorderRadius.sm` | 小反馈区、图标按钮、轻量 Chip、选择器选项 |
| `AppRadius.control` | `14` | `AppBorderRadius.control` | 紧凑提示条、小图标容器、统计指标块 |
| `AppRadius.md` | `20` | `AppBorderRadius.md` | 输入框、人员/分类选项、列表子卡片 |
| `AppRadius.card` | `28` | `AppBorderRadius.card` | 主内容卡片（`AppSectionCard`）、记账金额面板 |
| `AppRadius.dialog` | `30` | `AppBorderRadius.dialog` | 居中弹窗（`DialogTheme`、账本信息弹窗） |
| `AppRadius.sheet` | `34` | `AppBorderRadius.sheet` / `sheetTop` | 底部面板顶部圆角、大容器 |
| `AppRadius.pill` | `999` | `AppBorderRadius.pill` | 胶囊按钮、胶囊标签、搜索条、顶部选择框、底栏外框 |

**容器圆角分工**

| 容器 | 圆角 | 说明 |
| --- | --- | --- |
| 主卡片 | `28` | `AppSectionCard`、记账金额面板、账本选择卡 |
| 子卡片与普通输入框 | `20` | 表单输入、人员/分类选项、列表子卡片 |
| 紧凑指标块与紧凑提示条 | `14` | 统计指标块、紧凑提示条 |
| 搜索框与顶部选择框 | 胶囊 `999` | `AppSearchField`、`AppSelectField`、统计时间筛选胶囊 |
| 居中弹窗 | `30` | `DialogTheme` 与 `_LedgerInfoDialog` |
| 底部弹层 | 顶部 `34` | `BottomSheetTheme` |

### 2.3 图标尺寸、头像尺寸与内容列宽

- **图标尺寸 `AppIconSize`**：`xs(16)` / `sm(18)` / `md(20)`（工具栏按钮默认）/ `lg(24)` / `xl(40)`（空状态/大视觉图标）。
- **头像尺寸 `AppAvatarSize`**：收敛业务页分散的 Emoji `fontSize: 21/24/36/40` 裸写，统一使用 `sm(20)` / `md(24)` / `lg(36)` / `hero(40)`。
- **内容列宽 `AppLayout`**：`narrowWidth(520)`（引导与登录首屏）、`compactWidth(680)`（记账与「我的」）、`wideWidth(840)`（账本列表、统计、账本详情）、`minTapTarget(48)`、`fieldBadge(32)`（顶部选择框/搜索框左侧图标托底）。

### 2.4 颜色语义与深色适配

- **主题面**：浅色使用 `surface` / `surfaceContainerLow` / `surfaceContainerHighest`，深色使用 `darkSurface` / `darkSurfaceMuted` / `darkSurfaceStrong`；边界使用 `outline` / `outlineVariant`，禁用态文字使用 `onSurfaceVariant` 或 `disabledContent`。
- **Scrim**：模态遮罩统一从 `colorScheme.scrim` 派生；引导页使用 `scrim.withValues(alpha: 0.12)`，不写死黑色。
- **语义色**：`error` 只表示失败与破坏性操作；`tertiary` 表示警告/待同步；`success` 与 `successContainer`/`onSuccessContainer` 表示成功；收入 `income`、支出 `expense`、结清 `settlement` 各自成对提供前景与容器色。
- **角色徽标**：群主 `tertiaryContainer/onTertiaryContainer`，管理员 `primaryContainer/onPrimaryContainer`，可记账 `successContainer/onSuccessContainer`，仅查看 `surfaceContainerHighest/onSurfaceVariant`。
- **深色字体**：`AppFonts.family` 与 `AppFonts.fallback` 必须覆盖正文、分段按钮、文字按钮与 Chip 的 `labelStyle` / `secondaryLabelStyle`，避免深色端回落到系统默认字体。

### 2.5 文字排版（`AppTypography` / `context.text`）

通过 `BuildContext` 扩展 `context.text.<token>`（基于当前主题浅深色与 `tabularFigures` 派生），业务页**禁止再写裸 `TextStyle(fontSize: ...)` 或直接叠 `FontWeight.w800/w900`**：

| Token（`context.text.*`） | 字号 / 字重 | 行高 | 数字特性 | 用途 |
| --- | --- | --- | --- | --- |
| `onboardingTitle` | `24 / w600` | `1.25` | 常规 | 引导与登录/注册首屏主标题 |
| `pageTitle` | `20 / w600` | `1.25` | 等宽数字 | 常规页面主标题 |
| `appBarTitle` | `17 / w600` | `1.20` | 等宽数字 | 紧凑顶栏标题 |
| `cardTitle` | `16 / w600` | `1.30` | 等宽数字 | 分组标题、卡片标题 |
| `listTitle` | `15 / w500` | `1.35` | 等宽数字 | 账本名称、交易名称、设置条目 |
| `body` | `15 / w400` | `1.45` | 等宽数字 | 说明正文、表单辅助说明 |
| `input` | `16 / w400` | `1.35` | 等宽数字 | 表单输入框主文本 |
| `caption` | `13 / w400` | `1.40` | 等宽数字 | 日期、备注、成员、提示文本 |
| `micro` | `12 / w400` | `1.30` | 等宽数字 | 图表刻度、同步状态微标 |
| `actionPrimary` | `14 / w600` | `1.30` | 常规 | 主要操作、危险确认按钮文案 |
| `actionSecondary` | `14 / w500` | `1.30` | 常规 | 次要操作、文字按钮文案 |
| `amountInline` | `16 / w600` | `1.25` | 等宽数字 | 流水行右侧金额、结算行金额 |
| `amountSummary` | `30 / w700` | `1.15` | 等宽数字 | 统计卡片总览大金额 |
| `amountHero` | `48 / w700` | `1.02` | 等宽数字 | 账本详情首屏主结余大金额 |
| `amountInputLarge` | `34 / w700` | `1.10` | 等宽数字 | 单币种主记账金额输入 |
| `amountInputCompact` | `26 / w700` | `1.10` | 等宽数字 | 多币种紧凑态主记账金额输入 |

---

## 3. 语义化按钮与输入组件规范

### 3.1 按钮组件（`lib/core/widgets/app_buttons.dart`）

统一提供 `AppButton` 命名构造与 `AppIconButton`，全部内置 `AppPressable` 按压反馈与等高稳定 `loading` 占位，业务页面禁止再手写 `FilledButton.styleFrom` / `OutlinedButton.styleFrom` / `TextButton.styleFrom`：

| 组件 / 构造 | 最小视觉高度 | 点击热区 | 圆角 | 文字层级 | 外观与适用场景 |
| --- | --- | --- | --- | --- | --- |
| `AppButton.primary` | `48` | `≥ 48` | 胶囊 `999` | `actionPrimary` (`14/600`) | 实心主色；保存、登录、创建账本、主保存动作 |
| `AppButton.secondary` | `44` | `≥ 48` | 胶囊 `999` | `actionSecondary` (`14/500`) | 浅表面底 + `cardBorder` 细边；取消、次级操作、再记一笔 |
| `AppButton.destructive` | `48` | `≥ 48` | 胶囊 `999` | `actionPrimary` (`14/600`) | 实心错误色；确认删除、确认注销等强确认 |
| `AppButton.subtleDestructive` | `44` | `≥ 48` | 胶囊 `999` | `actionSecondary` (`14/500`) | 浅错误容器底（0.10）+ 错误色文字、无红色边框；退出登录、删除入口 |
| `AppButton.text` | 自适应 | `≥ 48 × 48` | `12` | `actionSecondary` (`14/500`) | 无底色轻量操作；跳过、清除筛选、撤销、切换方式 |
| `AppIconButton` | `48` | `48 × 48` | `12` | — | 工具栏图标（图标 `AppIconSize.md = 20`），强制要求 `tooltip`，支持 `selected` 激活态（主色图标 + 浅主色容器底） |

**补充规则**：
- `loading == true` 时按钮禁止点击，并以居中 18px `CircularProgressIndicator` 或紧凑加载态保持原按钮宽高不跳动。
- `loadingLabel` 可在加载期间替换文案（如「保存记账」→「保存中」），按钮宽度仍由容器约束保持稳定。
- `expand == true` 时撑满容器宽度，默认沿页面左右基线对齐。
- 原生 `OutlinedButton` 与 `AppButton.secondary` 共用同一套主题规格：浅表面底、`cardBorder` 细边、胶囊圆角、44dp 视觉高度与 48dp 点击热区。

### 3.2 输入组件（`lib/core/widgets/app_inputs.dart`）

- **`AppTextField`**：统一表单输入封装，内置标准圆角（`AppRadius.md` 边界或主题 `InputDecorationTheme`）、可选前置图标与颜色、`helperText`、`maxLength` / `maxLengthEnforcement`、`autocorrect` / `enableSuggestions`，以及带 `passwordToggleKey` 的密码显隐切换。禁用时输入框与密码按钮同时失效。
- **`AppSelectField`**：统一顶部账本选择控件（`AppBorderRadius.pill` 全胶囊、48dp、`surfaceContainerLowest` 白底、发丝边、32dp 淡蓝紫圆角图标托底、名称、可选胶囊 meta 与下拉箭头），支持 `highlighted` 错误描边、`mutedLabel` 占位态与 `leadingIconColor` 图标语义色；记账页账本选择仅展示账本名，无币种/同步 meta，左侧图标按同步状态着色（绿=已同步、黄=待同步、灰=离线/本机）。窄宽度自动隐藏 meta，避免挤压名称。
- **`AppSearchField`**：与 `AppSelectField` 共用同一白色胶囊外壳（`AppBorderRadius.pill` 全胶囊、`surfaceContainerLowest` 白底、发丝边、焦点描边、48dp、32dp 淡蓝紫圆角图标托底），支持自定义 `leadingIcon`、`showClear`、`textCapitalization`、`keyboardType`、输入非空时展示 `AppIconSize.sm` 一键清除按钮，以及内嵌右侧 `trailing` 动作区和发丝分隔线（邀请码输入框右侧内嵌「粘贴」按钮）；可选 `suffixText` 在清除按钮左侧显示结果计数；复用在账本列表搜索、详情搜索、账本选择面板、币种搜索面板、创建账本搜索与加入账本邀请码输入。
- **统计筛选卡**：统计页顶部筛选组收进 28 圆角白卡（`surfaceContainerLowest` + `outlineVariant` 0.55 发丝边），页背景保持不变；卡内账本选择、收支选择、时间胶囊保持 48dp 热区与统一胶囊语汇；底部统一保留 `AppSpace.lg` 内边距，时间范围标签与上方筛选行间距 `AppSpace.md`，避免贴近左下圆角。

---

## 4. 三端货币显示与选择规范（`currency_widgets.dart`）

账本详情/结算（`LedgerDashboardPage`）、统计（`StatisticsTab`）与记账（`BookkeepingTab`）统一采用以下组件：

1. **`AppCurrencyBadge`**：
   - **标准态**：`CurrencyFlag` + `¥ CNY` / `US$ USD`（符号为空时仅显示代码）；
   - **紧凑态**（窄屏受限时自动降级，**绝不隐藏国旗图标**）：`CurrencyFlag` + `CNY`；
   - **完整态**（单币种只读详情或选择列表）：`CurrencyFlag` + `¥ CNY · 人民币`。
2. **`AppCurrencySwitcher`**：
   - `currencies.length <= 1`：不显示切换器，总览卡/输入区仅以 `AppCurrencyBadge` 只读展示当前币种；
   - `2 <= currencies.length <= 3`：行内等宽/自适应平铺选项（选中态使用不透明浅底 + 主色描边，未选使用普通主题面 + 弱边界），每项显示 **国旗 + 符号/代码**；若宽度极其紧凑，降级为 **国旗 + 代码**；
   - `currencies.length > 3`：收拢为单个交互触发器（展示当前币种 `AppCurrencyBadge` + 下拉箭头，触发器同样使用实底 + 主色描边，点击热区 `≥ 48`），点击后在手机端打开带搜索的底部选择面板、宽屏打开居中弹窗；选择面板当前项复用同一实底/描边口径，防止横向溢出或挤压金额区。

---

## 5. 顶部通知规范（`AppNotice`）

- **全模式必须自动消失**：删除「开启无障碍导航时跳过自动关闭定时器」的异常分支，确保安卓开启无障碍服务或自动填充服务时同样定时收起。
- **统一默认时长**：
  - 带操作按钮的通知（例如记账成功「撤销」）：**3 秒**（`Duration(seconds: 3)`）；
  - 纯成功提示：`1.4 秒`；
  - 信息提示：`1.8 秒`；
  - 错误提示：`3.2 秒`。
- **手动提前关闭**：支持 **向上滑动收起**（`DismissDirection.up`）以及点击右侧关闭图标提前收起，并安全取消定时器与 `OverlayEntry`。


---

## 6. AI 识别全弹窗模糊与呼吸律动规范（`AppAiProcessingOverlay`）

### 6.1 产品与开源参考依据

- **Apple Intelligence / Notion AI / ChatGPT**：AI 异步解析、识别、转写期间，去掉给人机械催促感的细长进度条，改用 **全弹窗背景虚化 + 低频柔和呼吸光晕 + 居中短状态文案**，弱化等待焦虑并把视觉焦点收束到当前处理态。
- **Flutter Impeller GPU 性能约束**：
  - 严禁每帧修改 `ImageFilter.blur` 的 `sigma`（每帧重建模糊管线与纹理代价极高）；
  - 严禁在 `AnimatedBuilder` 中动画 `BoxShadow.blurRadius`（触发持续重绘）；
  - 统一采用 **单层固定 `sigma` 毛玻璃 + `RepaintBoundary` 隔离 + 合成层动画（`ScaleTransition` / `FadeTransition`）**，保证在 120Hz Android 真机上零卡顿掉帧。

### 6.2 三层视觉结构

1. **静态毛玻璃层**
   - 用 `ClipRRect(borderRadius: AppBorderRadius.sheetTop)` 裁切覆盖整个 AI 弹窗，外包 `RepaintBoundary`；
   - 内部为单层固定 `ImageFilter.blur(sigmaX: 10, sigmaY: 10)` + 主题半透明遮罩（浅色 `colorScheme.surface.withValues(alpha: 0.68)`、深色 `colorScheme.surface.withValues(alpha: 0.74)`），确保中间文字对比度 `≥ 4.5:1`。
2. **呼吸律动光晕层**
   - 配色严格复用 **Alpine Indigo** 语义色（`colorScheme.primary` + `AppColors.of(context).info` + `AppColors.of(context).settlement` 低饱和径向渐变 `RadialGradient`），不做高饱和霓虹彩虹；
   - 使用单个 `AnimationController(duration: Duration(milliseconds: 2600))..repeat(reverse: true)` 搭配 `Curves.easeInOutSine`，仅驱动 **`ScaleTransition(scale: 0.94 ↔ 1.08)` 与 `FadeTransition(opacity: 0.45 ↔ 0.90)`**。
3. **居中状态文字与防护**
   - 中间布局：`Icons.auto_awesome_rounded`（配两层柔和呼吸圆环）→ `AppSpace.lg` → 主文案（`context.text.cardTitle`，居中对齐）→ `AppSpace.xs` → 一行简短副文案（`context.text.caption`，次级文字色，居中对齐）；
   - 遮罩激活时包裹 `AbsorbPointer` 拦截误触，并声明 `Semantics(liveRegion: true)`。

### 6.3 减弱动效与适用边界

- **减弱动效降级**：当 `MediaQuery.disableAnimationsOf(context)` 为 `true` 时，停止循环动画，渲染静态毛玻璃与固定透明度的居中状态文字。
- **适用边界**：
  - **替换**：小票 OCR 识别（`_receiptBusy`）、语音转写（`_voiceBusy`）、AI 文本生成草稿（`_busy`）；
  - **显式保留（不替换）**：实时录音音量指示条（`ai-recording-level`）以及多笔草稿逐笔复核步骤进度条（`第 x/y 笔`）。
