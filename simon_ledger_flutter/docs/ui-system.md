# Simon Ledger 统一 UI 方案

> **历史资料（2026-12-18 起）**：排版、按钮与对齐规则已并入 [design-system.md](design-system.md) v3 作为唯一规范；与 v3 冲突的内容以 v3 为准，本文保留作首版改版记录。

统一文字层级、按钮规格、内容对齐和首屏布局。用项目已有的 Flutter 主题和公共组件承载规范，业务页面按用途选样式。下文的数值是首轮改版建议，需以中文界面的真机对比确认。

## 现状

- 正文已有 15、17 两档。主题中三个标签档都用 600，部分展示标题达到 26–58 / 700。「我的」里普通的「外观设置」「账号与安全」又单独用了 800。建议先收回常用内容的字重覆盖，检查标题、标签、按钮和金额在同屏的优先级。 [主题文字样式](../lib/core/theme/app_theme.dart#L77) · [设置入口](../lib/features/auth/presentation/widgets/account_tab.dart#L118)
- 核心金额已经有层级。记账金额输入按币种情况用 34 或 26，统计主金额用 32 / 600。大号数字仍有价值，调整重点放在它旁边的标签、占位提示和次要金额。 [记账金额输入](../lib/features/transactions/presentation/widgets/bookkeeping_tab.dart#L2013) · [统计卡片](../lib/features/statistics/presentation/widgets/statistics_tab.dart#L903)
- 主题已集中管理按钮样式和页面左右边距 18，已有 `AppContentFrame`、`AppSectionCard`、`AppPageTitle` 等组件。引导页已有三步流程，但外边距、图标区和段间距在页面本地定义，最后一步多出的入口会改变底部布局。 [按钮主题](../lib/core/theme/app_theme.dart#L324) · [内容列](../lib/core/widgets/app_components.dart#L31) · [首启引导](../lib/features/onboarding/presentation/widgets/onboarding_flow.dart#L74)

## 开源和商用参考

### 开源仓库

- **Cashew（Flutter）**的流水行将分类和备注字号分别设为主文字减 2、减 4。主金额使用约 18–19 的粗体，第二币种金额为 12。可借鉴同一行按内容区分样式，让主金额和交易名称优先被看到。 [流水行源码](https://github.com/jameskokoska/Cashew/blob/9cfbe50c16d95429891d44faf5f2c77a3abdb93b/budget/lib/widgets/transactionEntry/transactionEntry.dart#L379-L427) · [金额组件源码](https://github.com/jameskokoska/Cashew/blob/9cfbe50c16d95429891d44faf5f2c77a3abdb93b/budget/lib/widgets/transactionEntry/transactionEntryAmount.dart#L59-L96)
- **Ivy Wallet（Android）**的历史交易卡片给交易标题单独加粗，第二币种和标签用常规字重。这个案例支持把标题与辅助字段分档。Simon Ledger 的具体字重按下表选取。 [交易标题源码](https://github.com/Ivy-Apps/ivy-wallet/blob/eb08c930cba1f988a5a8a7d6b5ff15b913d3168a/temp/legacy-code/src/main/java/com/ivy/legacy/ui/component/transaction/TransactionCard.kt#L165-L177) · [标签源码](https://github.com/Ivy-Apps/ivy-wallet/blob/eb08c930cba1f988a5a8a7d6b5ff15b913d3168a/temp/legacy-code/src/main/java/com/ivy/legacy/ui/component/transaction/TransactionCard.kt#L276-L297)

### 商用移动端产品

- **Copilot Money** 的 iPhone 交易界面把总支出、总收入、净额放在独立的汇总区。流水金额在右侧对齐，月份、日期与单笔交易名称各有清晰层次。Simon Ledger 可用相同的阅读顺序组织统计摘要和流水。 [Copilot Money 官方界面](https://www.copilot.money/dispatch/transaction-summary-improvements)
- **Realbyte Money Manager** 的官方流水示例将交易名称、账户说明与右侧金额分开，账户说明明显次于交易名称。Simon Ledger 可把成员、分类、备注放在同样的辅助层级，使用现有主题的次级文字颜色。 [Money Manager 官方流水示例](https://help.realbyteapps.com/hc/en-us/articles/360046150874-Home-tab)
- **钱迹**的中文主界面将月度收支和结余放在顶部，下面的流水按日期分组。可参考这种组织方式处理中文日期和金额摘要。商用界面仅提供层级参考，本方案的字号取值来自 Simon Ledger 的改版建议。 [钱迹官方用户指南](https://docs.qianjiapp.com/home/index.html)

## 字号、字重与行高

以下为系统默认字号下的 Flutter 逻辑像素。常规正文使用 400，列表主文字和普通操作使用 500，标题和主要操作使用 600。700 用于需要强调的核心金额。中文和数字使用现有字体及回退设置，在真机上检查它们的视觉重量。

| 文字用途 | 字号 / 字重 | 行高倍数 | 使用位置 |
| --- | --- | --- | --- |
| 引导和登录主标题 | 24 / 600 | 1.25 | 首屏唯一标题 |
| 常规页面标题 | 20 / 600 | 1.25 | 页面主标题。紧凑顶栏沿用 17 / 600 |
| 分组和卡片标题 | 16 / 600 | 1.30 | 统计分区、设置分组 |
| 正文及表单 | 15 / 400 | 1.45 | 说明文字。主要输入文字可用 16 / 400 |
| 列表主文字 | 15 / 500 | 1.35 | 账本名称、交易名称、设置项目 |
| 辅助文字 | 13 / 400 | 1.40 | 日期、备注、成员及输入提示。图表刻度可用 12 / 400 |
| 操作文案 | 14 / 500 或 600 | 1.30 | 普通操作用 500，主要操作和危险确认用 600 |
| 流水金额 | 16 / 600 | 1.25 | 与名称同一行，右对齐 |
| 汇总和输入金额 | 30 / 600 或 700 | 1.15 | 统计主金额。首要金额输入可按空间使用 34 或 26 |

金额列使用等宽数字特性及统一右边线。次要字号用在可扫读的辅助内容，金额正负号、币种及表单错误提示应完整可辨。避免通过减小对比度来区分层级，浅色、深色和玻璃背景上的常规文字按 4.5:1 对比度检查。 [Material 3 字体层级与数字](https://m3.material.io/styles/typography/applying-type) · [Apple 可缩放文字](https://developer.apple.com/design/human-interface-guidelines/typography) · [WCAG 文字对比度](https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum.html)

## 页面基线与间距

- 页面内容列复用 `AppContentFrame`。窄屏使用左右各 18 的页面边距，宽屏内容列居中。先采用现有 UI 方向的内容宽度分档，记账和「我的」680，账本、统计和明细 840。引导和独立登录使用 520 的居中列，该值沿用现有引导内容宽度。 [UI 方向](ui-direction.md)
- 标题、工具栏、列表、卡片及整列操作按钮共用页面两条边线。卡片内层沿自己的 16 内距对齐。表单输入、错误提示和主要按钮共享表单的左右边线。首屏标题和插图在内容列内居中，字段文字按阅读方向对齐。
- 组内间距 8，区块间距 16，标题与正文或插图间距按公共组件选用 8、16 或 24。底部操作区以 `SafeArea` 和现有导航占位为基准，键盘出现时让当前字段及主要操作保持可达。

## 按钮用途与规格

这里的高度指默认字号下的视觉最小高度。所有交互按钮的点击区至少 48 × 48，文案变长或系统放大字体时允许按钮增高。同组并排按钮等高，表单主要操作沿内容列边线对齐。

| 用途 | 最小视觉高度 | 圆角 | 样式与例子 |
| --- | --- | --- | --- |
| 主要操作 | 48 | 胶囊 | 实心主色，14 / 600。保存、登录、创建账本 |
| 次要操作 | 44 | 胶囊 | 描边或浅底，14 / 500。取消、返回上一步 |
| 文字操作 | 点击区 48 | 反馈区圆角 12 | 轻量文字，14 / 500。跳过、其他登录方式 |
| 工具栏图标 | 点击区 48 | 反馈区圆角 12 | 图标 20，带可访问名称。统计页的自定义时间 |
| 危险确认 | 48 | 胶囊 | 复用主要操作尺寸和文字层级，使用错误语义色。确认删除、注销 |

禁用、加载、按下和焦点反馈由主题及公共按钮组件提供。加载时保持按钮尺寸稳定。选中状态属于分段选择、导航和筛选组件各自的样式规则。

## 首启引导与登录首屏

两张用户提供的参考图分别对应两种场景。国家医保服务平台用居中的视觉、短标题、短说明和固定位置的进度提示介绍功能。爱山东在真实界面上突出当前控件，提供跳过、下一步和结束动作。Simon Ledger 采用这两种交互原则，使用自己的图标、配色和界面。

1. **首次打开引导。** 复用现有三步，依次说明建立账本、记录流水、需要时同步或共享。各页共用同一块居中视觉区、标题起始位置和底部动作区。视觉可以是项目图标或原创账本示意，每页只讲一个任务。底栏独立于切页内容，预留次要入口的位置，保持进度和主要按钮的基线稳定。小屏先压缩视觉区，给文字和操作留空间。最后一步的主按钮为「创建账本」，次要入口为「先登录同步」，始终可跳过并进入应用。
2. **登录和注册首屏。** 各首屏共用居中内容列。品牌标识、标题和一句说明组成居中的页头，表单区域按自己左右基线排齐，输入和错误提示采用统一文字档，底部保留一个主要动作。键盘弹出、错误显示和大字模式下，表单可在同一页纵向重排。
3. **功能提示。** 首次到达相关界面时，可以在「新建账本」或「添加一笔」附近显示一条就地提示，保留真实按钮可见和可操作。每次只提示一个动作，提供关闭或跳过，记住已处理的提示。作为独立的后续改进评估。 [Apple 首次使用指南](https://developer.apple.com/design/human-interface-guidelines/onboarding)

首启引导和登录各状态共用页面边距和按钮规格。

## 统计页单屏布局

默认字号下把当前日期范围、关键金额、主要图表和分类摘要收在一屏，标题区与卡片共用页面边线。日期向前和向后切换控件统一移除，日期范围以文字显示，入口只保留一个带「自定义时间」说明的图标。取消统计页的滑动翻页。超长分类可在同页展开或进入已有的分类明细，大字模式使用同一页面内的单列纵向布局。

## Flutter 落地方式

| 样式归属 | 页面如何使用 |
| --- | --- |
| `AppTheme` 的 `TextTheme` | 用标题、正文、辅助文字以及现有组件的金额样式表达用途。字号、字重和行高在主题声明一次 |
| `AppTheme` 的按钮主题 | 主要、次要、文字和图标操作分别使用对应 Flutter 按钮，尺寸、圆角、内距及状态从主题继承。危险确认复用主题里的尺寸和错误色 |
| `AppTheme` 和公共布局组件 | 页面边距、内容宽度、卡片内距和标准间距集中定义。页面只选内容列及组件变体，按内容计算的尺寸留在组件内 |
| `AppContentFrame` 和现有公共组件 | 优先扩展公共框架及 `AppSectionCard`、`AppPageTitle`、`AppTransactionTile`，供引导、登录、流水和统计复用 |

集中常量适合间距、圆角和宽度。文字、按钮和交互状态使用 Flutter 主题及组件继承，可同时应用到浅色和深色。页面遇到可复用的尺寸差异时，在主题或公共组件补充有明确用途的规格，再由页面选用。 [Flutter TextTheme](https://api.flutter.dev/flutter/material/TextTheme-class.html) · [Flutter ButtonStyle](https://api.flutter.dev/flutter/material/ButtonStyle-class.html)

## 改版顺序与验收

1. 先统一主题及公共组件，对比「我的」设置行、记账输入与一屏流水。检查辅助内容的字号和字重、卡片及按钮边线，以及金额是否仍然醒目。
2. 接着收敛首启引导、登录和注册的内容列。对比引导每页的标题位置、进度和主按钮。覆盖跳过、最后一页、错误提示、长文案及软键盘。
3. 最后处理统计单屏和单图标日期入口。用同一份数据对比改版前后，检查 360 逻辑像素宽的手机、小屏高度和宽屏。默认字号与系统大字模式都要验证，注意长中文标题、大额负数、多币种以及读屏访问日期图标。保留 Flutter 对系统文字缩放的处理。 [Flutter 文字缩放说明](https://docs.flutter.dev/release/breaking-changes/android-14-nonlinear-text-scaling-migration)
