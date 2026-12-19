# F008 · 界面与交互

[功能说明](../../features/F008-界面与交互/README.md) · [交接入口](../../handoff/F008-界面与交互/README.md) · [总览](../../README.md)

## 接手时核对

复查手势改动 3a20c88、a09f624。历史 UI 和图片头像需求需逐项核对现状。

现有材料见对应功能说明。此处为资料迁移后的复核入口，未据此认定新任务已验收。

- [x] T005 · 分摊录入与编辑预览。自动化验收通过，提交 786f211。[验收记录](../../handoff/F008-界面与交互/2026-12-14-T005.md)

- [x] T006 · 记账交互、共同钱包和 2.2.1 发布。8371883 已合入，6320d85 已部署 API 和 Web，正式签名 APK 已发布。[交接记录](../../handoff/F008-界面与交互/2026-12-14-T006.md)

- [x] T007 · 两个入口一次结清、共同钱包文字和账号上方空卡片。7afe50b 已合入，265869f 已部署 Web 并发布 2.2.2+15 正式签名 APK。[交接记录](../../handoff/F008-界面与交互/2026-12-14-T007.md)

- [x] T009 · 顶部选择框与搜索框样式统一。`AppSelectField` 与 `AppSearchField` 共用胶囊实底外壳，统计收支选择与时间筛选同步统一；Flutter 全量 804 项测试通过。[交接记录](../../handoff/F008-界面与交互/2026-12-16-T009.md)

- [x] T010 · 顶部控件设计语言升级与 2.3.1 发布。保留页面背景，三页顶部控件统一白色胶囊 + 淡蓝紫图标托底，统计筛选收进 28 圆角白卡并统一主色选中态；版本 `2.3.1+17`，Flutter 全量 804 项测试通过；已合入推送 `123cf82`、Web 上线并发布 [GitHub Release app-v2.3.1](https://github.com/simon-996/simon-ledger/releases/tag/app-v2.3.1)（SHA-256 `51815a8d...cec23`）。[交接记录](../../handoff/F008-界面与交互/2026-12-16-T010.md)

- [x] T011 · 我的/记账/统计页面细节统一与 2.3.2 上线。我的页面透明资料头部、去除右侧箭头、头像与卡片对齐，同步中心/加入账本图标左对齐，邀请码粘贴按钮内嵌输入框；统计筛选卡底部留白增大；记账顶部仅显示账本名并按同步状态显示绿/黄/灰图标。版本 `2.3.2+18`，Flutter 全量 806 项测试通过；已合入推送 `f0ee271`、完成 Web 上线（delivery #49850893382）并发布 [GitHub Release app-v2.3.2](https://github.com/simon-996/simon-ledger/releases/tag/app-v2.3.2)（SHA-256 `3c86059e...afda4b`）。[交接记录](../../handoff/F008-界面与交互/2026-12-17-T011.md)

## 2026-12-18 · T012 全局 UI 设计语言收口

范围：`simon_ledger_flutter/` 客户端；`simon-ledger-admin/` 后台不在本次内。分支 `feat/ui-unify`，工作树 `.worktrees/ui-unify`。唯一规范：[design-system.md](../../../simon_ledger_flutter/docs/design-system.md) v3。

- [x] `T012-01` 整合唯一设计规范。已把 `ui-direction.md`、`ui-system.md` 与 `design-system.md` 合并为 v3（M3 骨架 + 品牌皮肤白名单 + Apple 功能层约束、Token/对齐/组件/无障碍/守卫），旧两文顶部标注合并声明，F008 功能说明 2.3.3 同步。证据：`simon_ledger_flutter/docs/design-system.md` v3、`docs/features/F008-界面与交互/README.md` 2.3.3。
- [x] `T012-02` Token 与主题收口。`income` 浅色改 `#0B7A5F`（白底 5.3:1、surfaceLow 5.11:1，`app_theme_test` 对比度门槛提到 4.5）；`AppSpace` 新增 `xsPlus=6`、`lgPlus=modal=20`，`sheet` 预设改为 `(20,12,20,18)`；业务页 103 处 Token 算术清零、392 处 `<40` 数字 `SizedBox` 全部换成 Token；`AppRadius` 收敛为 `2/4/12/20/28/999`（`control`=12、`dialog`=`sheet`=28）。证据：`app_tokens_test.dart`、`app_theme_test.dart` 共 21 项通过，`flutter analyze` 无告警。
- [x] `T012-03` 页面与弹层基线收口。`AppContentFrame` 默认最大宽度改 `wideWidth 840`；修复 `LedgerDashboardPage` 同页 18/16 混用（5 处水平内距改 `AppTheme.pagePadding`，仅宽屏外壳保留 1240）；新增 `AppAlertDialog` 弹窗外壳（标题/内容/操作内距统一 20），16 个文件 24 处 `AlertDialog` 全部迁移；`create_ledger_sheet`、`edit_transaction_sheet`、`transaction_detail_sheet`、`bookkeeping_ledger_picker_sheet`、`category_manager_sheet` 底部弹层外壳水平内距统一 `AppSpace.modal 20`。证据：`flutter analyze --no-fatal-infos` 无问题；`app_theme/dashboard/create_ledger/edit_transaction/category_manager/dark_theme/app_components/account_security/home_page/ai_bookkeeping_flow/ledger_members` 共 119 项测试通过。
  - 验收：下钻页与主 Tab 宽屏列宽一致；盘点页所有横线与 18 基线对齐。
- [x] `T012-04` 按钮组件收口。55 处业务页原生按钮完成迁移（`account_tab` 同步/打开邀请码/导入、`create_ledger_sheet` 参考汇率/添加币种、AI 流程弹窗与内联操作、`person_edit_dialog`/`account_profile_dialog` 等），弹窗统一 `AppButton.text` 取消 + `AppButton.primary/destructive` 确认；`AppButton` 新增 `buttonKey` 透传给底层 Material 按钮以保留既有测试 key；仅保留 6 处白名单（计算器键盘 2、日期切换 1、邀请码输入 trailing 1、T013 待迁币种项/分摊模式项 2），`bookkeeping_tab` 的局部 ButtonTheme 覆盖保留以维持记账主题色。证据：`flutter analyze --no-fatal-infos` 无问题；`app_buttons_inputs/account_security/auth_entry_layout/account_sync_center/ledger_dashboard/create_ledger/edit_transaction/ai_bookkeeping_flow/ai_draft_review_*/ai_draft_overview/ai_person_resolution/home_page/ledger_invite_widgets/ledger_members/dark_theme_layout` 共 168 项测试通过。
  - 验收：除白名单外业务页 0 原生文字/描边/填充按钮；`flutter test` 全绿。
- [x] `T012-05` 守卫升级与全量验收。`design_system_guards_test.dart` 新增 4 类 v3 守卫（原生按钮白名单外全禁、`< 40` 数字 SizedBox（含 `SizedBox.square`）、AppSpace 算术、`lib/core` 裸半径）及对应扫描器夹具；守卫落地时补抓并修复 11 处残留小尺寸 SizedBox（进度指示器 16–22、分隔占位 1、头像 30 等改 Token）及 core 中 18/22/999 等裸半径（统一 `AppRadius.md/pill`）；对比度断言已在 `app_theme_test.dart`。证据：`design_system_guards_test.dart` 21 项通过；`flutter analyze --no-fatal-infos` 无问题；`flutter test --no-pub` 全量 812 项通过；功能说明与交接记录同步。
  - 验收：全量测试通过；守卫测试在注入违例时能报错。
- [x] `T013` 单选与卡片收口（已完成）。新增 `AppSelectionChip` / `AppSegmentedControl` / `AppSelectionOption`（`app_selection.dart`），选中态 accent 10% 浅底 + 0.55 描边、未选 `surfaceContainerLow` + `outlineVariant`，外框 ≥48dp 且长标签可换行；记账类型/支付方式/分类、统计筛选与结算、账户登录注册、账本筛选/邀请/币种/分摊、AI 审核选择、日期快捷、人员头像与汇率方向等全部选择控件统一迁入，业务层不再出现 `SegmentedButton` / `ChoiceChip` / `FilterChip` / `AppSelectionStyles`；删除 `create_ledger`、`ai_draft_review` 原生按钮白名单。`AppSectionCard` 增加圆角裁剪内层 `Material` 与 `color`/`borderColor`，统一「我的」外观/账户安全、云备份主卡、账号安全/注销警告摘要卡。证据：`design_system_guards_test.dart` 新增单选守卫；全量/定向测试与 `flutter analyze --no-fatal-infos` 通过，详见 [T013 交接](../../handoff/F008-界面与交互/2026-12-18-T013.md)。
- [x] `T014` 排版与弹层封装（已完成）。业务页除离线分享位图导出外已无 `copyWith(fontWeight:)`、裸 `TextStyle(` 与局部 `fontSize`，昵称等标题走 `AppTextStyles` 语义样式；`AppTextField` 扩展 `fieldKey`/`initialValue`/`validator`/前后缀/图标/多行 helper/error/autofill 并支持 `TextFormField` 分支，全部业务输入（密码、分摊、汇率、记账、AI、账本/人员编辑等）迁入且保留原字段 key；新增 `showAppSheet` 与 `AppSheetScaffold`，业务层 `showModalBottomSheet` 清零，标准弹层接入统一内距/圆角/键盘避让，全屏复杂表单仍走统一容器参数；新增 `showAppConfirmDialog`，成员移除/转让、明细删除、同步当前账号等简单确认迁入；`design_system_guards_test.dart` 新增弹层、输入、排版三类守卫。证据：`flutter analyze --no-fatal-infos` 无问题；`flutter test` 全量 816 项通过，详见 [T014 交接](../../handoff/F008-界面与交互/2026-12-18-T014.md)。
- [x] `T015` 色彩分档与玻璃升级（已完成）。新增 `app_surfaces.dart` 语义表面/描边/柔和底/渐变档位并导出至主题；业务层（除离线分享导出位图）清零手调 `.withValues(alpha:)` 与 `Color.alphaBlend`（117 处迁入语义 Token/ColorScheme 角色）；修正浅色/深色 `secondaryContainer` 为 muted surface，`cardTheme` 浅/深色均改为不透明；`AppGlassSurface` 新增 `AppGlassVariant.clear`（底栏/侧栏启用）、`AppGlassAccessibility` Reduce Transparency 覆盖与高对比/减透明实底降级，`sigma` 上限收敛至 `maxBlurSigma=10`，`AppAiProcessingOverlay` 同步遵守降级；文档记录 iOS 26 原生玻璃评估结论（暂不引入 platform view）。证据：新增 `app_surfaces_glass_test.dart` 与表面 Token 守卫；`flutter analyze --no-fatal-infos` 无问题；`flutter test` 全量 823 项通过，详见 [T015 交接](../../handoff/F008-界面与交互/2026-12-18-T015.md)。
- [x] `T016` Android 模拟器走查修复（已完成）。在 `LAPTOP-SIMON` 的 `simontalk-test-2`（Android 16，1080×2400@420dpi）安装 debug APK 逐屏截图核验：修复 `AppSectionCard` 内层 `Material` 裁剪内边距盒子导致四角内容被裁切的问题（我的登录/注册输入框、外观设置标题、备份与恢复卡片、记账支付方式/币种、统计卡片）；抽取 `transactionAccentTheme` 让快速记账与编辑明细共用交易语义强调色，修复编辑明细同屏支付方式/人员选择为蓝色而类型/分类为炭黑的不一致；新增卡片裁剪边界与编辑明细强调色回归测试。证据：`flutter analyze --no-fatal-infos` 无问题；`flutter test` 全量 824 项通过；版本 `2.3.3+19` 已推送 `f3aaf44`，Ledger delivery #50262894865 成功，线上 `version.json` 返回 `2.3.3` / build `19`，已发布 [GitHub Release app-v2.3.3](https://github.com/simon-996/simon-ledger/releases/tag/app-v2.3.3)（SHA-256 `b6cc060b...520147`），详见 [T016 交接](../../handoff/F008-界面与交互/2026-12-18-T016.md)。
- [x] `T018` 记账页 AI 吸边胶囊入口（已完成）。移除记账页顶部 AI 按钮，新增仅记账页显示的可拖动吸边双圆胶囊，相机弹层支持拍照/相册，语音弹层支持按住说话、松开发送、上滑取消与 60 秒上限，仍进入草稿复核；草稿确认/跳过反馈 best-effort 上报并串行化队列移除。证据：`flutter analyze --no-fatal-infos --no-pub` 无问题；`flutter test --no-pub` 全量 **837 项通过**（胶囊 11、书页 tab 30、AI 流程 38、守卫 26）；版本 `2.4.0+20` 已上线并发布 [app-v2.4.0](https://github.com/simon-996/simon-ledger/releases/tag/app-v2.4.0)。详见 [T018 交接](../../handoff/F008-界面与交互/2026-12-19-T018.md)。
