# Simon Ledger 体验打磨与未登录功能一致性实施计划（第三阶段）

- **所属分支 / Worktree**：`feat/ui-polish`（基于 `master` `35e16b5`）
- **依据规范**：[设计系统规范](design-system.md) · [第二阶段实施计划](ui-design-system-plan.md) · [仓库开发流程](../AGENTS.md)

---

## 1. 背景与核心目标

1. **产品边界统一：登录与未登录的界限仅体现在「多端同步账本」**
   - 凡是不涉及多端账本同步的本机与通用功能（包含 **外观设置 / 系统深色主题切换**、本机个人资料、记账、本机账本管理、统计图表、对账导出等），**未登录用户与已登录用户必须享有完全一致的功能与入口**。
   - **现状根因定位**：
     - [ThemeModeController](../lib/core/preferences/theme_mode_preference.dart) 与 [AppearanceSettingsPage](../lib/features/auth/presentation/screens/appearance_settings_page.dart) 完全基于本机 `SharedPreferences`，不依赖任何登录态或 Token；
     - 但 [AccountTab](../lib/features/auth/presentation/widgets/account_tab.dart) 目前只在 `_SignedInPanel` 里渲染 `_AppearanceSettingsCard`（`ValueKey('account-appearance-entry')`），未登录态直接返回 `AuthPanel`，导致未登录用户完全找不到外观/深色模式设置入口。
2. **第二阶段代码 Review 发现的 3 项细节打磨**
   - AI 全弹窗加载遮罩动画改为 Flutter 合成层专用的 `FadeTransition` + `ScaleTransition` 并隔离 `RepaintBoundary`；
   - `AppButton.secondary` 与 `AppButton.subtleDestructive` 补足无障碍 `≥ 48px` 点击热区；
   - `AppCurrencySwitcher` 行内切换器与多币种触发器支持大字模式自适应增高，避免 `1.5x`~`2.0x` 下贴边裁切。

---

## 2. 模块一：未登录与已登录功能一致性改造

### 2.1 `AccountTab` 信息架构重构（[account_tab.dart](../lib/features/auth/presentation/widgets/account_tab.dart)）

将「我的」页面明确拆为 **通用本机能力区** 与 **多端同步边界区** 两部分，保证登录前后通用功能与入口位置一致：

1. **通用本机能力区（未登录 & 已登录完全一致）**
   - `_UnifiedProfileCard`：本机头像与昵称查看/编辑；登录后同步展示账号标识。
   - `_AppearanceSettingsCard`（`ValueKey('account-appearance-entry')`）：外观设置入口，跳转 `AppearanceSettingsPage`（跟随系统 / 浅色 / 深色）。切换登录态或退出登录后，本机主题设置继续生效不丢失。
2. **多端同步边界区（唯一体现登录差异的区域）**
   - **未登录态**：在通用本机能力区下方紧接「多端同步」说明与登录/注册表单（`AuthPanel`），说明登录后开启多端同步与共享账本，不遮挡上方的资料与外观设置。
   - **已登录态**：同一位置展示 `_SyncCenterCard`（多端同步中心），以及强依赖账号同步的 `_JoinInviteCard`（加入共享账本）、`_CloudImportCard`（本机账本导入多端）、`_AccountSecurityCard`（账号与安全）、`_AccountActionsSection`（退出登录）。
3. **保持独立邀请登录页纯净（[auth_gate_page.dart](../lib/features/auth/presentation/screens/auth_gate_page.dart)）**
   - 邀请链接跳转的 `AuthGatePage` 仅用于快捷登录加入账本，**不渲染外观设置卡片**（通过拆分纯登录表单区或在 `AuthPanel` 控制参数实现），确保 [auth_entry_layout_test.dart](../test/auth_entry_layout_test.dart) 的 `520` 居中列及简洁页头契约不受影响。

### 2.2 外观设置页宽屏对齐（[appearance_settings_page.dart](../lib/features/auth/presentation/screens/appearance_settings_page.dart)）

- 使用 `AppContentFrame(maxWidth: AppLayout.compactWidth)`（`680`）包裹列表，使宽屏下左右基线与「我的」Tab 一致。

### 2.3 全仓登录边界排查清单（实施时逐项确认）

| 模块 | 本机通用能力（未登录可用） | 仅登录可用边界（多端同步） |
| --- | --- | --- |
| 记账（`BookkeepingTab`） | 记账、算式键盘、多币种、分类管理、草稿与撤销、AI 禁用说明 | 云端自动上传同步 |
| 账本（`LedgerListTab` / `CreateLedgerSheet` / `LedgerDashboardPage`） | 新建/编辑/删除本机账本、筛选、人员结余、代付结算、对账长图/CSV 导出 | 开启多端同步、手动/自动同步、邀请成员、成员角色管理 |
| 统计（`StatisticsTab`） | 全部时间筛选、自定义日期、图表、分类明细、人员分摊与结算 | — |
| 我的（`AccountTab`） | 本机资料卡片、**外观设置（浅色/深色/跟随系统）** | 多端同步中心、加入共享账本、导入多端账本、账号安全、退出登录 |

*(实施时如发现其它非同步功能被登录态隐藏或禁用，一并解除限制。)*

---

## 3. 模块二：第二阶段 Review 3 项细节打磨

### 3.1 AI 模糊呼吸遮罩合成层优化（[app_ai_processing_overlay.dart](../lib/core/widgets/app_ai_processing_overlay.dart)）

- 将原先 `AnimatedBuilder` + `Opacity` + `Transform.scale` 改为 Flutter 合成层专用的 **`FadeTransition` + `ScaleTransition`**（`Tween(begin: 0.45, end: 0.90)` 与 `Tween(begin: 0.94, end: 1.08)`），避免 `Opacity` 在每帧产生额外离屏 `saveLayer`；
- 将呼吸光晕独立包进 `RepaintBoundary`，并与静态毛玻璃底膜清晰分层；
- 为 `_BreathingMark` 外圈叠加轻微呼吸缩放（`0.98 ↔ 1.03`），并在 `MediaQuery.disableAnimationsOf(context)` 为 `true` 时保持静止降级。

### 3.2 次要按钮补足 48px 无障碍点击热区（[app_buttons.dart](../lib/core/widgets/app_buttons.dart)）

- `AppButton.secondary` 与 `AppButton.subtleDestructive` 保持 `minimumSize: const Size(0, 44)` 的视觉紧凑高度，将 `tapTargetSize` 由 `MaterialTapTargetSize.shrinkWrap` 改为 **`MaterialTapTargetSize.padded`**，保证点击热区满足 `≥ 48px` 设计系统规范；
- 核查使用到 `AppButton.secondary` 的紧凑横排场景（如 `bookkeeping_tab.dart` 的「保存再记一笔」旁排），确认改为 `padded` 后在 `360px` 窄屏与大字模式下零溢出、不挤压底栏留白。

### 3.3 货币行内切换器大字模式自适应高度（[currency_widgets.dart](../lib/core/widgets/currency_widgets.dart)）

- 将 `AppCurrencySwitcher` 行内 `Row` 外层的固定 `SizedBox(height: AppLayout.minTapTarget)` 改为 **`ConstrainedBox(constraints: const BoxConstraints(minHeight: AppLayout.minTapTarget))`**；
- 同步将 `_CurrencyTrigger` 内部的 `SizedBox(height: AppLayout.minTapTarget)` 改为 `ConstrainedBox(constraints: const BoxConstraints(minHeight: AppLayout.minTapTarget))`，确保在系统大字 `1.5x` ~ `2.0x` 下随文字自然增高不贴边裁切。

---

## 4. 测试覆盖与合并门禁

### 4.1 新增与更新测试用例

1. **新增 `test/guest_account_parity_test.dart`（+ 更新 `test/theme_mode_test.dart`）**：
   - 未登录态进入 `AccountTab`，断言可直接找到 `ValueKey('account-appearance-entry')`；
   - 未登录态点击「外观设置」进入 `AppearanceSettingsPage` 并切换为深色/浅色，断言 `themeModeProvider` 状态与 `SharedPreferences` 持久化生效；
   - 登录后及退出登录后，主题设置保持不变且 `AccountTab` 的本地资料卡与外观设置卡位置/可用性保持一致；
   - 断言独立 `AuthGatePage` 不渲染多余的外观设置入口（保持 `auth_entry_layout_test.dart` 兼容）。
2. **更新 `test/app_buttons_inputs_test.dart`**：
   - 断言 `AppButton.secondary` 与 `AppButton.subtleDestructive` 的点击热区高度 `>= 48`。
3. **更新 `test/app_ai_processing_overlay_test.dart`**：
   - 验证使用 `FadeTransition` + `ScaleTransition`、减弱动效下动画静止、`visible == false` 不挂载 `BackdropFilter`。
4. **更新 `test/currency_widgets_test.dart`**：
   - 验证 `TextScaler.linear(1.8)` 大字模式下，2 / 3 / 4 币种切换器高度自然扩展且零溢出。
5. **全量守卫与回归**：
   - 覆盖 `test/design_system_guards_test.dart`、`test/android_performance_guards_test.dart`、`test/mobile_scroll_costs_test.dart`、`test/home_page_test.dart` 等全部测试。

### 4.2 合并与清理门禁（严格遵循 [AGENTS.md](../AGENTS.md)）

1. 在 `.worktrees/ui-polish` 同步最新 `master`（`git merge master`）；
2. 运行全量检查：
   ```powershell
   flutter analyze --no-fatal-infos
   flutter test
   ```
3. 全部通过后切回主工作区 `master` 合入 `feat/ui-polish`，立即移除 `.worktrees/ui-polish` 并清理分支。

---

## 5. 核验状态（2026-12-04，`simon/ui2`）

| 项 | 状态 | 证据 |
| --- | --- | --- |
| 未登录与已登录本机能力一致 | 已完成 | `test/guest_account_parity_test.dart`、`test/auth_entry_layout_test.dart`、`test/auth_welcome_preference_test.dart` 通过 |
| AI 遮罩合成层动画与静态 sigma | 已完成 | `test/app_ai_processing_overlay_test.dart`、`test/design_system_guards_test.dart`「AI overlay keeps a static sigma」通过 |
| `AppButton.secondary` / `subtleDestructive` 48dp 热区 | 已完成 | `test/app_buttons_inputs_test.dart` 的 secondary / subtle destructive 用例通过 |
| 货币切换器 1.5x–2.0x 大字自适应 | 已完成 | `test/currency_widgets_test.dart` 的「large text keeps inline and collapsed switchers unclipped」与 280dp × 1.8x 触发器用例通过 |
| 浅深/1.8x/280dp 端侧组合验收 | 待卡 09 | widget 组合已覆盖；Android/Web 真机与 Chrome 交互记录尚待执行，不以测试替代真机结论 |

> 本轮只勾选有可复现测试或运行记录支撑的项目；未跑过的设备项保持「待卡 09」，不做推定完成。
