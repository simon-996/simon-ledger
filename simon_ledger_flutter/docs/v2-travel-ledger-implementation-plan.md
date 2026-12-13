# Simon Ledger v2.0「短期旅行多人账本」实施计划与新人开发手册

> **写给接手开发的同学**：  
> 本文档是一份**可直接照单施工的落地手册**。即使你第一次接触这个项目，只要按顺序读完「当前实施进度总览」和「第 0 章：10 分钟上手与开发铁律」，再逐条领取未完成的任务卡，就能明确知道：**改哪些文件 → 具体怎么写 → 怎么跑测试 → 达到什么标准才算做好**。

---

## 当前实施进度总览（截至 2026-12-01）

- **已完成并合入 `master`**：
  - `T1.1`（`simon_ledger_flutter` 提交 `4f177a2`）：手机端删/退账本入口与去双 Toast、修改资料保留 `remoteVersion`、未登录点邀请链接登录后自动返回、冲突解决后刷新相关 Provider、删除流水等待结果并提示反馈（注：`create_ledger_sheet.dart` 编辑模式底部的额外危险删除入口未加，可在后续按需补充）。
  - `T1.2`（`simon_ledger_flutter` 提交 `4f177a2`）：人员统计与余额 UUID 归一化防分裂；分享长图补齐币种切换、筛选/汇率说明、代付结算清单及多页续页精简抬头。
  - `T1.4`（`simon-ledger-api` 提交 `c96efb9` + `simon_ledger_flutter` 提交 `4f177a2`）：境外时区 UTC+14 实时记账、过期/禁用邀请脱敏、退群成员改资料防污染旧账本、500 异常堆栈日志、Redis 登录/注册/后台登录限流、幂等表每日定时清理、客户端邀请幂等键去时间戳（注：`IdempotencyServiceImpl` 同 Key 请求体 SHA-256 摘要校验未纳入本批，可按需补强）。
  - `T1.3`（`simon-ledger-api` 提交 `0c57712` + `simon_ledger_flutter` 提交 `f567e3e`）：拼音/同音字/1 编辑距离人名匹配、中文口语金额与日期、多币种与自定义币种、共享日期/付款人上下文、AI 分区编辑不再静默卡死、自定义分类即时回传与 blocker 中文映射。
  - `T1.5`（`simon_ledger_flutter` 提交 `25a609c`）：登录用户新建账本默认「云端同步 + 本机缓存」，关闭开关可建纯本机账本；本地优先落盘后立即刷新列表，并后台调用 `syncCoordinator.syncLedger` 上传，断网保持「待同步」。
  - `T1.6`（`simon_ledger_flutter` 提交 `3eed480`）：落地「方案 A · 冷静靛蓝」全部 Token 与深色底稿，`AppLiquidLens` 透明水晶透镜覆盖底栏、侧栏、收支/付款/币种/分类选中态；`AppSectionCard` 改为 0.74→0.54 白玻璃并支持高对比模式；`Scaffold extendBody` 与四主 Tab 底部留白统一；宽屏隐藏 FAB、账本列表改为双列并内嵌「新建账本」；AI 摘要与问题卡卡片化；偏好 Key 按账号 UUID 隔离；全局术语统一为「个人垫付 / 参与人 / 本机账本 / 均摊 / 待核对 / 多端同步」。
  - `T1.7`（`simon_ledger_flutter` 提交 `496800b`）：记账页取消自动聚焦、金额/币种 70/30 布局、付款人前置、单人账本折叠、保存渐隐、撤销回填；账本详情实时账本、顶栏「记一笔」与分享菜单；统计两行筛选、月度柱状图、结清视角、汇率更新入口；冲突相同业务字段静默采用、批量以多端为准、待同步总数含个人资料与排队冲突、退出登录未同步警告、隐藏空云导入卡、取消切前台读剪贴板。
  - `T2.1`（`simon-ledger-api` 提交 `53573c8` + `simon_ledger_flutter` 提交 `e566dbc`）：新增 `type=2` 结清契约与守恒校验；结清流水从总支出/收入/分类/趋势中严格隔离；个人余额与按代付明细同步冲抵；新增 UUID 决定性「最少转账」算法与默认切换胶囊；账本详情/统计/分享长图统一口径，支持一键「已结清」预填结清。
  - `T1.8`（`simon-ledger-api` 提交 `30417e5` + `simon-ledger-admin` 提交 `08ffa06`）：AI 授权二次确认与处理中状态、移动端授权区换行布局；`joinedCount` 只统计非群主且有效活跃账本，审计日志补 IP；中文动作映射、删除页复制 UUID 与禁用原因提示、错误重试、骨架屏动画、warning 黄色标签与对比度提升。
  - `T2.2`（`simon-ledger-api` 提交 `9d47a34` + `simon_ledger_flutter` 提交 `a3edc1b`）：新增均摊/按金额/按份数三种分摊模式，`split_mode` 与参与人 `share_amount/share_ratio` 全链路持久化，统计与详情统一按分摊计划计算并兼容末位补余分。
  - `T2.2` 回归补丁（`fix/split`，待复核）：按原币份额换算展示币，修复切换币种后按金额分摊退回均摊（`BUG001`）；Flutter 按份数分摊改用与 `SplitRules.resolve` 相同的参与人顺序、精确十进制与 `HALF_UP` 余分规则（`BUG002`）。验证记录见[交接记录](../../docs/handoff/F001-账本与流水/2026-12-13-T2.2.md)。
  - `T2.3`（`simon-ledger-api` 提交 `dd31ad5` + `simon_ledger_flutter` 提交 `47782ed`）：开放 16 种常用币种，新增 Redis 缓存的参考汇率接口（6 小时新鲜期、30 天陈旧兜底、断网 503 降级），支持安全删除无流水引用的冗余币种与前端参考汇率一键填充。
  - `T2.4`（`simon-ledger-api` 提交 `4c4f329` + `simon_ledger_flutter` 提交 `d769e51`）：邀请页支持认领账本已有手动参与人，新增成员管理页（角色修改/移除/群主转让）、邀请角色选择与撤销链接，踢人后自动禁用有效邀请，云端参与人移除前增加二次确认。
  - `T2.5`（`simon-ledger-api` 提交 `61243e5` + `simon_ledger_flutter` 提交 `9c4354a` + `simon-ledger-admin` 提交 `7ea2da8`）：App 内支持改密与带影响预览、接手人选择和密码二次验身的云端账号注销；后台新增 AI 今日用量/Top 10/白名单统计、全局熔断开关、AI 授权筛选与 DeepSeek/腾讯 ASR 密钥健康检查。
  - `T3.1`（`simon-ledger-api` 提交 `8656a4d` + `simon_ledger_flutter` 提交 `1e9889e`）：AI 失败自动退还文字/语音额度并展示今日剩余；录音改为 AAC 压缩上传，支持失败保留原录音与「重试转写」、实时音量条和 50 秒提醒；草稿支持「一键确认全部已就绪」按 `operationId` 幂等批量入账；`PERSON_NOT_FOUND` 可在 AI 复核内新建参与人并加入账本。
  - `T3.2`（`simon-ledger-api` 提交 `6327d75` + `simon_ledger_flutter` 提交 `13f511c`）：新增小票图片解析接口，使用腾讯 OCR 提取文字后复用现有 v2 语义管道；图片只在请求内存中处理、3 MB 以上返回 413、日志不记录图片或 OCR 原文；客户端支持拍照/相册选图并在上传前压缩至长边 1280px、体积 1 MB 内，解析结果进入既有复核队列。
  - `T3.3`（`simon_ledger_flutter` 提交 `f2e0fcc`）：新增内置计算器金额键盘与实时算式预览，支持四则运算、括号、全角符号和「保存再记一笔」；账本详情新增 UTF-8 BOM CSV 导出（Web 浏览器下载 / 移动端系统分享），列结构与分摊额按界面口径生成；长图生成后新增「发给好友（系统分享）」与「保存到相册」，邀请弹窗新增「系统分享邀请链接」。
  - `T3.4`（`simon-ledger-api` 提交 `02e28ac` + `simon_ledger_flutter` 提交 `30ff8d0`）：账本新增共享 `customCategories` JSON 列与乐观锁同步，客户端支持自定义分类新增、重命名、删除、拖拽排序，删除不改写历史流水，并把旧账号级分类一次性迁移进账本；正式启用深色模式，新增深色玻璃/卡片/输入/弹窗/底部弹窗主题与 `AppColors.dark`，支持「跟随系统 / 浅色 / 深色」三档外观偏好（我的 → 外观设置），并修正支出白字被误用为主色导致的白底保存按钮。
  - 发版验收修补（`simon-ledger-api` 提交 `0b6ba9c`、`05a3eff`、`2478031`、`d8b4d8f` + `simon_ledger_flutter` 提交 `c1d27f6`、`663c54f`、`85806d8`）：模拟器替代冒烟发现并修复编辑者修改共享分类 403、结清流水误用账号 UUID 导致 400、结清弹窗控制器提前释放；同时完成可信代理 IP 解析、API 启动构造器、Nginx 入口文件禁止缓存和业务异常消息日志。
  - 附录 B.2 模拟器替代冒烟记录：`docs/b2-smoke-evidence.md`（核心共享记账、邀请认领、统计、结算、结清、CSV、长图、共享分类与深色主题已通过；物理真机与 AI 能力仍待补测）。
  - Android App Links：`web/.well-known/assetlinks.json` 已提交（`simon_ledger_flutter` 提交 `9044267`）。
- **待继续完成（按顺序）**：
  - Milestone 1 剩余：无
  - Milestone 2：无
  - Milestone 3：无（仅剩可选待办 [图片头像选项待做项](custom-avatar-image-todo.md)）
  - **上线前最终收尾（`R1`–`R6`）**：请直接按 **[v2.0 上线前收尾修复与发布实操手册](v2-release-remediation-and-checklist.md)** 逐项执行（包含：`R1` 修复 `viewer` 越权改共享分类 Bug、`R2` 补齐 `application-prod.yml.example` 的 `trusted-proxies` 说明、`R3` 递增版本号、`R4` 三仓 `git push`、`R5` 物理 Android 真机与 AI 实测、`R6` 数据库 `008–011` 检查迁移与全链路发布 SOP）。
- **上线前额外修补项（审查新增，发版前务必完成）**：
  1. ✅ `simon_ledger_flutter/nginx.conf`：已把 `index.html`、`flutter_bootstrap.js`、`main.dart.js`、`flutter_service_worker.js` 调整为 `Cache-Control: no-cache, no-store, must-revalidate`（提交 `85806d8`）。
  2. ✅ `simon-ledger-api`：新增 `ClientIpResolver`，只有 TCP 对端命中 `ledger.auth.trusted-proxies` 时才采信 `X-Real-IP` / `X-Forwarded-For`，限流与后台审计统一使用（提交 `05a3eff`）。
  3. ⏳ 清理 `simon-ledger-admin` 下未跟踪的 `admin.tar.gz` 与旧 worktree `.worktrees/ai-bookkeeping`；物理 Android 真机补跑附录 B.2 并更新根目录 `android-verification/README.md`。

---

## 第 0 章：10 分钟上手指南与开发铁律

### 0.1 产品定位一句话
**Simon Ledger 是面向亲友结伴出游的「短期旅行多人账本」**：
- 支持**没网也能记**（本地优先缓存），有网自动同步，多人共享记账、多币种按最新汇率重算、自动算清“谁给谁转多少钱”。
- **已拍板的核心策略（开发时必须遵守，不要擅自加戏）**：
  1. **登录后新建账本默认开启「云端同步 + 本机缓存」**，仅保留一个低调的「仅保存本机」开关。
  2. **聚焦短期旅行，坚定做减法**：**不做**周期记账（房租/订阅）、**不做**月度预算、**不做**跨账本全局统计、**不做**按笔锁定历史汇率（继续保持“改汇率后整本旅行账按最新汇率重算”）。
  3. **分发方式**：以 Web + Android APK 亲友分发为主，优先补齐「App 内自助注销 + 修改密码」，短信/邮件找回密码延后。
  4. **全局配色**：采用已定稿的 **「方案 A · 冷静靛蓝（Alpine Indigo）」**，先完整落浅色主题并预留深色模式 Token。
  5. **AI 记账**：保持后台白名单控成本，先修体验缺陷 + 后台用量风控，下阶段加「小票/账单截图 OCR」。

---

### 0.2 三个仓库速查表（环境、启动、测试命令）

本项目由 **3 个独立的 Git 仓库**组成，位于同一工作目录 `simon-ledger/` 下：

| 仓库目录 | 职责 | 技术栈 | 本地启动命令 | 提交前必跑检验命令 |
|---|---|---|---|---|
| `simon_ledger_flutter` | 多端 App（Android / iOS / Web） | Flutter 3 / Dart 3.11 / Riverpod 3 / Dio / fl_chart | `flutter run -d chrome` 或连接模拟器 `flutter run` | `flutter analyze --no-fatal-infos`<br>`flutter test`<br>`flutter build web` |
| `simon-ledger-api` | 后端 REST API | Java 21 / Spring Boot 3.5 / MyBatis-Plus / MySQL 8 / Redis / Sa-Token | 准备 `application-dev.yml` 后 `mvn spring-boot:run` | `mvn test` |
| `simon-ledger-admin` | 运营管理后台 Web | React 19 / TypeScript / Vite 6 / Tailwind 3 / TanStack Query | `npm install && npm run dev`（默认 `http://127.0.0.1:5174`） | `npm run lint`<br>`npm test`<br>`npm run build` |

> **Flutter 代码生成提醒**：如果修改了带 `@riverpod` 注解的 Provider 文件（如 `ledger_provider.dart`、`person_provider.dart`、`transaction_provider.dart`），必须运行一次：
> ```bash
> dart run build_runner build --delete-conflicting-outputs
> ```

---

### 0.3 必须遵守的 6 条「防踩坑铁律」

1. **绝不静默改写或截断用户的历史数据**：新增数据库列必须给合理默认值（如 `date_precision` 默认 `TIME`），老数据双读兼容。
2. **金额计算禁止裸浮点**：
   - Flutter 端金额拆分、汇率换算一律复用 `lib/core/models/money.dart` 的 `BigInt` / `moneyMinorUnits()`，禁止自己写 `amount / n` 后直接累加。
   - Java 后端一律用 `BigDecimal` + `RoundingMode.HALF_UP`。
3. **写操作永远本地优先**：客户端新增/修改/删除数据时，必须先落本地缓存立刻给用户反馈，再走异步同步；不能因为断网把用户卡死在 Loading 弹窗里。
4. **本地 UUID 与云端 UUID 映射禁止手拼**：所有本地临时 ID 与远端 ID 的转换必须统一走 `lib/core/services/sync_identity_resolver.dart` 和 `person.remoteSyncUuid`。
5. **改数据库必须按编号新增 SQL 文件**：当前最新是 `sql/009_add_transaction_date_precision.sql`，后续依次建 `010_*.sql`、`011_*.sql`。**每份新 SQL 必须同时验证“从 001 全新建库”和“从 009 升级老库”两条路径无报错**。
6. **Git 提交规范**：三个仓库分别提交，不要混在同一个脚本里强推；提交信息用 Conventional Commits（如 `fix(ledger): add delete menu item on mobile`、`feat(settlement): add settlement transaction type`）。提交前先跑 `git status --short` 确认没有误带临时文件。

---

### 0.4 全端统一产品词表（写 UI 文案时直接照抄）

开发任何新页面或修改旧文案时，**严禁自创近义词**，严禁把英文代码字段名（如 `currencyCode`、`paymentMode`）直接拼进提示语：

| 业务概念 | 唯一标准中文文案 | 禁止再出现的旧写法 |
|---|---|---|
| 指定人先付钱 | **个人垫付**（副标：`由 小明 垫付`） | ~~某人代付~~ / ~~垫付人~~ / ~~X 代付~~ |
| 共同出资 | **共同钱包** | ~~共同支出~~ |
| 交易类型 | **支出** / **收入** / **结清** | — |
| 选参与人标题 | 记账表单用 **谁承担**（支出）/ **谁收款**（收入）/ **还给谁**（结清）；列表和设置统一用 **参与人** | ~~使用人员~~ / ~~承担人员~~ |
| 仅本机账本 | **本机账本** | ~~本地保存~~ / ~~仅本地账本~~ |
| 均分方式 | **均摊** / **按金额** / **按比例** | ~~均分~~ / ~~等额分摊~~ |
| 金额符号与引号 | 负号统一用 Unicode `−`（U+2212）；中文引号统一用 `「」` | 混用 ASCII `-` 与 `“”` |

---

### 0.5 全局定稿配色：「方案 A · 冷静靛蓝（Alpine Indigo）」

> 核心原则：**彻底解耦「交互主色（按钮/选中）」与「支出金额（墨炭黑）」**，所有正文与背景对比度严格满足 WCAG AA ≥ 4.5:1。

| Token 名称 | Light Mode（本阶段正式上线） | Dark Mode（预留常量，阶段三启用） | 使用场景 |
|---|---|---|---|
| `primary` | `#2F54EB` | `#6C8CFF` | 主按钮、选中态、链接、高亮边框 |
| `onPrimary` | `#FFFFFF` | `#0E1117` | 主色按钮上的文字与图标 |
| `primaryContainer` | `#EEF2FF` | `#1E2B58` | 选中胶囊/标签浅底 |
| `onPrimaryContainer` | `#1D39A8` | `#C7D6FF` | 选中浅底上的文字 |
| `expense` | `#181B24` | `#F3F5F9` | **所有支出金额**（沉稳墨炭黑，不再用蓝色） |
| `income` | `#0E8A6D` | `#34D399` | **所有收入金额 / 收入浅底 `#ECFDF5`** |
| `settlement` | `#5B4BE0` | `#9D92FF` | **结清/还款记录与结算按钮 / 浅底 `#F3F1FF`** |
| `success` | `#15803D` | `#4ADE80` | 已同步、共享成员标识 / 浅底 `#ECFDF3` |
| `warning` | `#B45309` | `#FBBF24` | 待同步、弱网警告 / 浅底 `#FEF3C7` |
| `error` | `#DC2626` | `#F87171` | 删除、校验失败、同步错误 / 浅底 `#FEE2E2` |
| `background` | `#F4F5F8` | `#0E1117` | 页面环境底色 |
| `surface` | `#FFFFFF` | `#161B24` | 主卡片表面（白玻璃 `alpha: 0.90`） |
| `surfaceMuted` | `#F1F3F8` | `#1E2532` | 次级未选中胶囊、指标小灰盒 |
| `border` | `#E5E8F0` | `#262F40` | 卡片极细描边、分割线 |
| `content` | `#181B24` | `#F3F5F9` | 一级标题与正文 |
| `secondary` | `#5C6475` | `#9CA3B5` | 二级副文、时间、次要标签（对比度 5.9:1） |
| `disabledContent` | `#8C95A6` | `#647084` | 仅用于禁用态与占位符 |

**8 色低饱和图表色组（`AppPalette.chartColors`）**：
`#2F54EB`、`#0E8A6D`、`#D97706`、`#7C3AED`、`#DB2777`、`#0891B2`、`#64748B`、`#9A6B46`

---

## 第一阶段（Milestone 1）：P0 止血、方案 A 换肤与核心体验修复

> **目标**：把当前所有阻断核心路径的 P0 Bug 清零，落地全新「方案 A」视觉系统，解决记账/统计/分享/AI v2/管理后台最痛的体验问题。  
> **建议顺序**：可由 1–2 名同学按 `T1.1 → T1.8` 顺序推进（后端可并行做 `T1.3 API部分 + T1.4 + T1.8 API部分`）。

---

### 任务 T1.1：修复手机端无法删/退账本 + 4 处客户端 P0 断层（已完成，已合入 master：`4f177a2`）

- **涉及仓库**：`simon_ledger_flutter`
- **为什么做**：目前代码里藏着 5 个会直接卡死用户的严重缺陷，必须第一时间修掉。
- **修改清单与手把手步骤**：
  1. **补齐手机端删除/退出账本入口**：
     - 打开 `lib/features/ledgers/presentation/widgets/ledger_list_tab.dart`（约 L657、L881-932）。
     - 在 `enum _LedgerAction` 中新增 `delete`。
     - 在 `_LedgerCard` 构造函数增加 `required VoidCallback onDelete` 和 `required bool canDelete`（传入 `ledger.canRemoveFromList`）。
     - 在 `PopupMenuButton` 的 `itemBuilder` 末尾（仅当 `canDelete` 为 true 时）添加红色菜单项：如果 `_isLeaveLedgerAction(ledger)` 为 true 显示「退出账本」，否则显示「删除账本」。点击后走现有的确认弹窗 `_confirmDelete(ledger)`，确认后调用 `widget.onDelete(ledger)`。
     - **顺手修双 Toast**：`home_page.dart`（L551）与 `ledger_list_tab.dart`（L333）删除成功后各弹了一次 `AppNotice.success`，保留 `home_page.dart` 里那一次，删掉 `ledger_list_tab.dart` 重复的那一次。
     - 同样在 `create_ledger_sheet.dart` 编辑模式下底部补充一个低调危险按钮（“删除账本/退出账本”），方便用户在设置里找到。
  2. **修复修改昵称/头像第 2 次必触发 409 冲突**：
     - 打开 `lib/features/auth/presentation/widgets/account_tab.dart`（L1235-1238）和 `lib/core/services/profile_sync_service.dart`（L58-63）。
     - 在 `ProfileSyncService.saveProfile(LocalProfile profile)` 中，读取原有 `previous` 后，改为基于 `previous.copyWith(nickname: profile.nickname, avatarIcon: profile.avatarIcon, ...)` 更新，**严禁把 `previous.remoteVersion` 覆盖成默认的 `1`**。
     - 同时在 `_ProfileDialog._submit()` 里改为返回 `widget.initialProfile.copyWith(nickname: nickname, avatarIcon: _avatarIcon)` 双重保险。
  3. **修复未登录点邀请链接去登录后回不来的死循环**：
     - 打开 `lib/features/ledgers/presentation/widgets/ledger_invite_widgets.dart`（L625-628）。
     - 不要把完整 `HomePage`（`/account`）推到路由栈顶；改为推入一个带 `AppBar` 返回按钮的轻量登录页（或给 `_AuthPanel` 增加 `onSignedIn` 回调，登录成功后自动 `Navigator.of(context).pop(true)` 返回邀请页并自动刷新成员/加入态）。
  4. **修复冲突解决后页面数据不刷新**：
     - 打开 `lib/features/conflicts/presentation/screens/conflict_detail_page.dart`（L276-279）。
     - 在 `_invalidateConflictState()` 中，补齐失效以下 Provider：`ledgerProvider`、`ledgerStatsProvider`、`personProvider`、`cachedPeopleProvider`、`transactionProvider`（对应 `ledgerUuid`）、`localProfileProvider`、`currentUserProvider`。
  5. **修复删除流水失败被吞错且无反馈**：
     - 打开 `lib/features/transactions/presentation/widgets/transaction_detail_sheet.dart`（L176、L198-215）。
     - 把删除逻辑改为：点击确认删除后，在 Sheet 内按钮进入 Loading 状态，**先 `await` 完成删除再 `Navigator.pop(context)`**；如果报错直接在弹窗顶部用 `AppNotice.error` 提示；删除成功后通过父页面 `context` 弹出带「撤销」的成功提示。
- **怎么测试**：
  - **单测/Widget 测试**（`flutter test`）：
    - 在 `test/ledger_list_tab_test.dart` 增加窄屏（width=390）测试：打开账本卡片「···」菜单能找到「删除账本」（owner）或「退出账本」（editor），点击确认后触发 `onDelete` 且只弹 1 次成功提示。
    - 在 `test/profile_sync_service_test.dart` 新增用例：首次同步后 `remoteVersion=2`，再次调用 `saveProfile` 提交到接口的 `version` 必须为 `2` 而非 `1`。
    - 在 `test/conflict_provider_refresh_test.dart` 补验：选择「使用云端版本」后 `ledgerProvider` 与 `transactionProvider` 自动重新读取最新值。
  - **手工自测**：用手机/模拟器（390px 宽）验证能删除本机账本；登录状态下连续修改 3 次昵称，不能出现 409 冲突提示；断网/模拟 500 时删除流水能看到明确错误提示。
- **怎么样才算做好（DoD）**：
  - [x] 窄屏（<760px）所有账本均可通过卡片菜单删除或退出，且无双 Toast。（注：`create_ledger_sheet.dart` 编辑模式底部额外入口未加，仅保留列表卡片菜单入口）
  - [x] 连续修改资料 3 次零 409 冲突。
  - [x] 未登录打开邀请链接 → 点登录 → 登录成功后自动回到邀请确认页并可一键加入。
  - [x] 冲突解决返回后，账本列表、流水明细、统计页立即展示最新结果无需重启 App。
  - [x] `flutter analyze --no-fatal-infos` 0 issues，`flutter test` 全通过。

---

### 任务 T1.2：修复人员余额 UUID 分裂 + 分享长图补齐“谁付给谁”结算清单（已完成，已合入 master：`4f177a2`）

- **涉及仓库**：`simon_ledger_flutter`
- **为什么做**：当前两个致命数据体验问题——①本地和云端 UUID 混用时同一个人的余额会裂成两张卡片；②分享弹窗写着“包含人员结算”，但导出的长图压根没画“谁给谁转多少钱”，群聊发图毫无对账价值。
- **修改清单与手把手步骤**：
  1. **归一化人员统计 UUID**：
     - 打开 `lib/core/models/person_transaction_stats.dart`（L26-97）。
     - 定义辅助函数 `String canon(String id) => canonicalPersonUuidOf?.call(id) ?? id;`。
     - 在 `splitMoneyMinorUnits` 和 `calculatePersonTransactionStats` 入口，先将 `transaction.personUuids` 去重并映射为 `canon(id)`，也将 `payerPersonUuid` 映射为 `canon(payerPersonUuid)`。
     - 所有对 `personBalances[...]`、`netSettlementMap`、以及 `personUuid == payerPersonUuid` 的比较，全部使用归一化后的 canonical key。
     - 同步检查调用方（`ledger_dashboard_page.dart:576`、`statistics_tab.dart:586`、`share_ledger_image_widget.dart:188`）：读取某人余额时一律用 `personBalances[person.remoteSyncUuid] ?? personBalances[person.uuid] ?? 0.0`。
  2. **改造分享长图组件**：
     - 打开 `lib/features/ledgers/presentation/widgets/share_ledger_image_widget.dart` 与 `lib/features/ledgers/presentation/screens/ledger_dashboard_page.dart`（L176-250）。
     - 为 `ShareLedgerImageWidget` 增加入参：
       - `String displayCurrency = 'CNY'`（默认 CNY，透传用户在详情页切换的 `_displayCurrency`，同时在分享底部弹窗提供一个轻量的币种切换胶囊 `人民币 CNY | 主币种 XXX`）。
       - `String? filterSummary`（当用户带筛选导出时，在长图顶部显示如 `筛选范围：2026/11/01–11/06 · 仅支出`）。
       - `String? rateSummary`（多币种账本显示当前换算汇率，如 `汇率参考：100 JPY ≈ 4.72 CNY`）。
     - 在长图「人员结余」卡片下方，**正式渲染「代付结算（谁付给谁）」区块**：遍历 `stats.settlements`，清晰列出每条 `小明 → 小红  ¥500.00`；若无待结算则不渲染该块。
     - **分页瘦身**：当 `pageIndex != null && pageIndex! > 1` 时，第 2 页起只渲染简洁续页抬头（`账本名 · 流水明细（第 2/3 页）`）+ 流水列表，不再每页重复画一遍总览大卡和人员卡片。
- **怎么测试**：
  - **单测**：在 `test/person_transaction_stats_test.dart` 新增用例——流水 1 用本地 ID `local-p1`，流水 2 用远端 ID `remote-p1`（`canonicalPersonUuidOf` 均映射到 `remote-p1`），断言 `personBalances` 只有 1 条合并后的结果，且自己给自己垫付不会生成自转结算。
  - **Widget 测试**：在 `test/share_ledger_image_widget_test.dart` 断言：①存在垫付数据时，长图 Widget 树中包含 `代付结算` 及 `A → B` 金额文本；②传入 `displayCurrency: 'JPY'` 时标题显示 `结余 (JPY)` 而非 `CNY`；③`pageIndex: 2` 不重复渲染总览大卡。
  - **手工自测**：造 3 人含代付的 25 条外币流水，导出“概览+流水”，去相册肉眼检查 2 张长图是否清晰美观、结算金额是否与页面完全一致。
- **怎么样才算做好（DoD）**：
  - [x] 本地/远端 UUID 混用场景下，余额与结算 100% 合并准确、无 `0.00` 幽灵卡片。
  - [x] 分享长图完整包含「结余概览 + 人员结余 + 代付结算（A→B）+ 汇率/筛选说明 + 流水明细」。
  - [x] 导出支持 CNY（默认）和账本主币种切换；多页长图仅第 1 页含总览。

---

### 任务 T1.3：修复 AI v2 四大核心缺陷（拼音匹配、口语金额、多币种、前端分区卡死）（已完成，已合入 master：`0c57712` / `f567e3e`）

- **涉及仓库**：`simon-ledger-api` + `simon_ledger_flutter`
- **为什么做**：目前后端默认下发 `draftSchemaVersion = 2`，但 v2 丢掉了 v1 的拼音人名匹配（导致语音错别字全挂）、把“两百五”算成 `205`、不支持多币种/自定义币种，且前端分区编辑点确认会静默卡死。
- **后端修改步骤（`simon-ledger-api`）**：
  1. **接回拼音与模糊人名匹配**：
     - 打开 `src/main/java/com/simon/ledger/service/impl/AiSemanticRules.java`（L38-43）。
     - 注入已有的 `AiPersonMatcher`，在 `match(String name, AiParsingContext context)` 中：优先走“我”→`self()` 与精确匹配；若未精确命中，调用 `AiPersonMatcher` 做拼音同音字/去空格/1 编辑距离匹配，并返回候选列表（命中 1 个高置信度按 `approximate` 提醒用户确认，命中多个则供用户下拉选择，不再直接 `PERSON_NOT_FOUND`）。
     - 同步调整 `AiSemanticDraftValidator.java`（L298）：当命中拼音同音匹配时，不强制要求 `source.contains(exactPersonName)`，而是验证原文包含模型提取出的 `rawName`。
  2. **修复中文口语数词解析**：
     - 打开 `src/main/java/com/simon/ledger/service/impl/AiAmountExpressionParser.java`（L38-85）。
     - 修复「高位单位后紧跟单个非零数字」的口语省略规则（如 `两百五` = `200 + 5 * (100/10) = 250`、`一千二` = `1200`、`三万五` = `35000`）；注意区分带「零」的写法（`两百零五` 必须仍为 `205`、`一千零二` 仍为 `1002`！）。
     - 补充口语小数写法：`三块五` / `3块5` / `50块半` / `1.5k` / `2千5`。
  3. **修复 AI 多币种与自定义币种崩溃**：
     - 打开 `AiParsingContext.java`（L27-28）、`AiParsingContextFactory.java`（L39）、`AiDraftValidator.java`（L69）、`AiSemanticDraftValidator.java`（L36-44、L112-119）。
     - `supportedCurrencies` 改为从 `ledger.currencyRatesToCny` 的所有 key 构建（不再写死 `CNY + baseCurrency`）。
     - 删除对 `java.util.Currency.getInstance(...)` 的强依赖，改用项目统一正则（与 `CurrencyRates.java` 一致的 3–16 位字母数字币种码），防止 `USDT` 等合法自定义币种直接 400。
     - 扩展口语币种别名映射：支持 `$`/`刀`/`美刀` → `USD`、`€`/`欧` → `EUR`、`£`/`镑` → `GBP`、`¥`/`日元`/`円`（结合账本上下文）等。
  4. **扩展中文常见日期 & 放宽多笔共享上下文**：
     - 在 `AiSemanticRules.resolveDay()`（L45-61）补齐：`大前天`、`这周一..日`/`本周一..日`、`礼拜一..日`、`M月D日`/`M月D号`（自动补齐参考年份，跨年合理回推）、`D号`。
     - 在 `AiSemanticDraftValidator.java`（L66-72、L156、L401）：允许整句开头共享的日期/付款人（如“昨天打车30，吃饭50”或“张三付了午饭80和奶茶20”）作为后续子句的上下文证据，不再因为严格非重叠切片导致第 2 笔被误判无证据。
     - 在 `AiParsingContextFactory.java`（L65）：请求未传分类列表时，v2 回退到 `AiCategoryContext.defaults()` 而非 `List.of()`。
- **前端修改步骤（`simon_ledger_flutter`）**：
  1. **修复分区编辑点「确认记账」静默卡死**：
     - 打开 `lib/features/transactions/presentation/widgets/ai_draft_review.dart`（L240-254、L537-591）。
     - 在 `_confirm()` 中，检查所有 `_blockingFields` 与表单错误；若命中某个当前被隐藏的区块（`!_showSection(targetSection)`），先 `setState(() => _expandedAll = true)`（或切换当前显示区块到该错误区块），在 `WidgetsBinding.instance.addPostFrameCallback` 中再执行 `revealTransactionField(...)`，并弹一条明确 `AppNotice.info` 告诉用户缺什么。
  2. **修复 AI 中新建自定义分类后返回摘要页误报阻断**：
     - 在 `AiDraftReview` 构造参数增加 `ValueChanged<TransactionCategories>? onCategoriesChanged`（或从共享 Riverpod Provider 读取分类）。新建分类后立即同步更新 `AiBookkeepingFlow` 的 `_expenseCategories` / `_incomeCategories`。
  3. **细节顺手修**：
     - `ai_draft_summary.dart`（L173）和 `ai_draft_review.dart`（L669）：进度条 `value` 改为 `(confirmedCount / totalCount).clamp(0.0, 1.0)`。
     - `ai_draft_summary.dart`（L258）：备注为空时仍显示一行轻量入口 `备注 · 添加备注 >`，点击直接进备注编辑。
     - `bookkeeping_tab.dart`（L631）、`ai_draft_summary.dart`（L149）、`ai_draft_review.dart`（L426）：建立 `Map<String, String>` 把所有 blocker key（`currencyCode`→`币种`、`paymentMode`→`付款方式`、`happenedAt`→`日期` 等）翻译为中文，严禁拼接原始英文 key。
- **怎么测试**：
  - **后端单测**（`mvn test`）：
    - 在 `AiAmountExpressionParserTests.java` 补充测试表格（详见附录 A：`两百五->250`、`两百零五->205`、`一千二->1200`、`一千零二->1002`、`三块五->3.5`）。
    - 在 `AiSemanticRulesTests.java` 补充拼音同音匹配（账本有“张伟”，输入“张威”命中候选）、`这周三`/`3月5号` 日期解析测试。
    - 在 `AiSemanticDraftValidatorTests.java` 补充多笔共享上下文（“昨天打车30，吃饭50”）与 `USDT` 多币种账本解析测试。
  - **前端 Widget 测试**（`flutter test`）：
    - 在 `test/ai_draft_review_regression_test.dart` 新增：从摘要页只点进「日期」分区，此时「付款方式」缺失，点「确认记账」必须自动展开付款方式区并提示，不能静默无响应；在 AI 中新增分类「奶茶」返回摘要页后草稿状态必须为 `可确认`。
- **怎么样才算做好（DoD）**：
  - [x] 上述所有后端与前端新增单测全绿，`mvn test` 与 `flutter test` 全通过。
  - [x] 语音/文字输入含人名同音错字、“两百五”、“昨天打车30，吃饭50”、以及多币种账本外币消费均能正确产出可复核草稿。
  - [x] AI 分区编辑任何场景下点「确认记账」都不会静默卡死，且界面零英文内部字段名泄露。

---

### 任务 T1.4：后端境外旅行时区修复 + 安全漏洞止血 + 500 堆栈日志修复（已完成，已合入 master：`c96efb9` / `4f177a2`）

- **涉及仓库**：`simon-ledger-api` + `simon_ledger_flutter`（1 处幂等键）
- **为什么做**：日韩澳新（UTC+9 ~ UTC+13）是中国游客最热门目的地，现在后端按 `Asia/Shanghai` (UTC+8) 校验未来时间，导致在东京实时记账直接报 400！另外补齐 3 个线上安全与排障隐患。
- **修改清单与手把手步骤**：
  1. **修复境外旅行实时记账被拒**：
     - 打开 `simon-ledger-api/src/main/java/com/simon/ledger/service/impl/TransactionServiceImpl.java`（L601-605）。
     - 方案（向后兼容老客户端）：保留 `happenedAt` 字段；校验上限改为 `Instant.now().plus(Duration.ofHours(14))` 对应的本地时间边界（或者请求可选传 `clientTimezoneOffsetMinutes`，后端将客户端时间准确换算为 UTC 后与 `Instant.now().plusMinutes(5)` 比较；未传时区字段的老客户端按 UTC+14 最大合法时区容错，防止误杀任何地球上的实时消费，同时仍拦截明显的“明天/下个月”错误未来日期）。
  2. **过期/禁用邀请脱敏**：
     - 打开 `InviteServiceImpl.java`（L126-133、L539-567）。
     - 在 `GET /api/invites/{code}` 中，如果邀请已过期（`expired`）或已禁用（`disabled`）或达到次数上限（`exhausted`），仅返回 `{code, status, expiresAt}`，将 `ledgerName`、`members`、`ledgerCurrencyRatesToCny` 全部置空/不返回，防止未登录接口泄露隐私。
  3. **阻止退群/被踢成员改资料污染旧账本**：
     - 打开 `AuthServiceImpl.java`（L206-276）。
     - `discoverActiveLinkedLedgerIds()` 查询条件必须 `JOIN ledger_member lm ON lm.ledger_id = lp.ledger_id AND lm.user_id = lp.linked_user_id AND lm.deleted_at IS NULL AND lm.status = 1`，只更新自己当前仍为有效成员的账本。
  4. **补齐 500 异常堆栈日志**：
     - 打开 `RestExceptionHandler.java`（L93-95），将 `log.error("system exception correlationId={}", correlationId);` 改为 `log.error("system exception correlationId={}", correlationId, e);`。
  5. **基础接口防爆破 + 幂等表健壮性**：
     - 用 Redis 滑动窗口给 `POST /api/auth/login`、`POST /api/auth/register`、`POST /api/admin/auth/login` 增加按 IP/账号维度的限流（例如每分钟 10 次，超限返回明确 429/业务错误）。
     - 在 `IdempotencyServiceImpl.java` 增加每日 `@Scheduled` 定时任务清理 `expires_at < NOW()` 的过期记录；校验 `ensureSameRequest` 时比对请求体 SHA-256 摘要（或先记录摘要列），防止同 Key 不同参数误回放。
     - 打开 `simon_ledger_flutter/lib/core/repositories/invite_repository.dart`（L157、L172）：移除幂等键里的 `DateTime.now().microsecondsSinceEpoch`，改由调用方一次用户点击生成稳定 `operationId` 传入。
- **怎么测试**：
  - 在 `TransactionServiceConcurrencyTests` / `ReviewInputRegressionTests` 补充用例：模拟东京时间（比服务器快 1 小时）创建流水返回 200；模拟 2 天后未来日期仍返回 400。
  - 在 `InviteJoinContractTests` 补充用例：过期/禁用邀请码调用 `GET /api/invites/{code}`，断言响应中 `members` 为空、`ledgerName` 为空。
  - 在 `AuthServiceConcurrencyTests` 补充用例：用户退出账本后调用 `PUT /api/auth/me`，断言旧账本的 `ledger_person` 与 `ledger_change_log` 均未被修改。
  - 跑 `mvn test` 全通过。
- **怎么样才算做好（DoD）**：
  - [x] 东九区~东十四区实时记账全部成功，真实未来日期（如后天）仍被正确拦截。
  - [x] 失效邀请码零成员隐私泄露；退群成员更新资料零跨账本写入。
  - [x] 模拟未捕获异常时服务端日志完整打印 stack trace。
  - [ ] 后续可选加固：`IdempotencyServiceImpl` 同 Key 请求体 SHA-256 摘要校验，以及 `AuthRateLimiter` 配合入口 Nginx 防止伪造 `X-Forwarded-For` 首值绕过限流。

---

### 任务 T1.5：登录后新建账本默认「云端同步 + 本机缓存」

- **涉及仓库**：`simon_ledger_flutter`
- **为什么做**：目前登录用户建完账本默认落成“本机账本”，菜单里找不到“分享邀请”，极大困惑新手。
- **修改清单与手把手步骤**：
  1. **UI 开关（`lib/features/ledgers/presentation/widgets/create_ledger_sheet.dart`）**：
     - 仅在「新建账本（`existingLedger == null`）且当前已登录」时，在表单中展示一个紧凑开关行（默认 `true`）：
       - 标题：`同步到云端`
       - 副标：开启时 `可多端同步并邀请同行伙伴`；关闭时 `仅保存在当前设备，不上传云端`
     - 将 `bool syncToCloud` 加入 `CreateLedgerResult`。
  2. **仓库写入逻辑（`lib/core/repositories/ledger_repository.dart` L350-406 & `home_page.dart` L428-446）**：
     - 当已登录且 `result.syncToCloud == true` 时：
       - **第一步（本地优先落盘）**：读取当前 `accountUuid`，把 `ledger` 和初始 `people` 直接以 `localAccountUuid = accountUuid`、`cloudPolicy = LedgerCloudPolicy.uploadRequested`、`pendingSync = true` 写入本地数据库，立刻关闭弹窗刷新列表。
       - **第二步（立刻后台尝试上传）**：触发 `syncCoordinator.syncLedger(ledger.uuid)`（复用现有 `_createLedgerWithPeopleRemote`）。联网时 1 秒内升级为 `cloudManaged` 并写入 `syncedRemoteUuid`，卡片立刻可点「分享邀请」；断网时保持「待同步」，联网后自动上传。
     - 当 `result.syncToCloud == false`（或未登录）时：保持原有 `localOnly` 纯本机行为不变。
- **怎么测试**：
  - 在 `test/create_ledger_sheet_test.dart` 验证：已登录新建默认勾选 `syncToCloud = true`；未登录不显示该开关。
  - 在 `test/sync_coordinator_test.dart` / `test/ledger_list_tab_test.dart` 验证：已登录联网建账后，卡片菜单立即可见「分享邀请」；断网建账后，本地立刻可见、显示「待同步」、联网后自动变成「已同步」。
- **怎么样才算做好（DoD）**：
  - [x] 已登录新建账本 1 步完成即可分享邀请，无需再去点同步图标或经历“同步到当前账号”二次弹窗。
  - [x] 关闭开关时仍能建纯本机账本；离线建云端账本不阻塞且断网恢复后自动上传。

---

### 任务 T1.6：全局升级「真·iOS 26 Liquid Glass（透明水晶透镜）」+「方案 A · 冷静靛蓝」配色与术语大一统

- **涉及仓库**：`simon_ledger_flutter`
- **为什么做**：**注意：本任务不是放弃 Liquid Glass，而是把现有偏实心白塑料、选中一坨蓝底的半成品，真正升级为高通透的 iOS 26 液态水晶玻璃**，同时落地已拍板的「方案 A · 冷静靛蓝」配色体系，解耦交互主色与深炭黑支出，并为深色模式留好 Token 底座。
- **修改清单与手把手步骤**：
  1. **更新色板与主题 Token（`app_colors.dart` / `app_theme.dart`）**：
     - 打开 `lib/core/theme/app_colors.dart`：按第 `0.5` 节精确替换 `AppPalette` 所有色值；在 `AppColors` `ThemeExtension` 中新增 `settlement`、`onSettlement`、`settlementContainer`、`surfaceMuted`、`cardBorder` 字段；同时在 `AppColors` 中预定义 `AppColors.dark` 常量（暂不在 `app.dart` 开启，供阶段三直接启用）。
     - 打开 `lib/core/theme/app_theme.dart`：更新 `lightTheme` 的 `ColorScheme` 与卡片/输入框/胶囊主题；把散落的 `Colors.white` 替换为 `colorScheme.surface` 或 `AppColors`。
  2. **重构全局三层 iOS 26 液态玻璃组件（`app_glass.dart` + `app_floating_tab_bar.dart` + `app_components.dart`）**：
     - **Layer 0 · 氛围光影底层（`AppBackdrop`）**：保持纯净冷灰白 `#F3F5FA`，将环境光晕（靛蓝 `#2F54EB` 0.16–0.22 / 冰青 `#38BDF8` 0.14–0.18 / 冷紫 `#818CF8` 0.14–0.18 / 极浅翠 `#0E8A6D` 0.12）适度增强，让上层玻璃面真正透出流动光感而非死灰。
     - **Layer 1 · 悬浮控制玻璃（`AppGlassSurface`）**：
       - 把当前过实的 `0.78 → 0.52` 白底降为高通透 **`0.56 → 0.34`** + `BackdropFilter(blurSigma: 24–28)`；
       - 用自定义 `CustomPainter`（`_SpecularRimPainter`）替换原本只在顶部画 1px 直线的高光，绘制 **360° 45°斜向镜面高光双描边**（左上角 `Colors.white 0.96` 强高光 → 过渡 `0.18` → 右下角 `0.62` 微反光 + 极细暗影内衬 `black 0.06`），呈现真实水晶厚度；
       - **关键前提**：`lib/features/home/presentation/screens/home_page.dart`（L181）给 `Scaffold` 开启 **`extendBody: true`**，让页面列表与卡片真正滚动穿透到悬浮底栏背后，四个主 Tab 底部留白统一设为 `AppFloatingTabBar.occupiedHeight(context) + 16`（同步修复 `account_tab.dart:65` 退出按钮被底栏遮挡）。
     - **Layer 2 · 全局「透明水晶透镜」选中态（新增公共组件 `AppLiquidLens`）**：
       - **彻底废弃当前选中态刷一坨实心浅蓝（`primary.withValues(alpha: 0.24 → 0.10)`）的做法！**
       - `AppLiquidLens` 外观规范：中心高通透径向微亮白（`RadialGradient(center: Alignment(-0.4, -0.7), colors: [white 0.80, white 0.20, white 0.44])`）+ **1.2px 全周纯白镜面亮边** + 右下角极轻靛蓝折射微光（`#2F54EB 0.12`）+ 柔和浮起阴影；**仅内部图标与文字切换为交互主色 `#2F54EB`**。
       - **全 App 统一复用 `AppLiquidLens`**：
         1. 首页 `AppFloatingTabBar` 选中胶囊（`barWidth` 放宽至 `math.min(312.0, constraints.maxWidth - 24)`、字号提到 `11.5`，跟随 `PageController` 连续滑动并在拖动瞬间带轻微弹性拉伸形变，预留 `badgeCount` 红点槽位）；
         2. 宽屏 `AppGlassSidebar` 选中项；
         3. 记账页 `支出 | 收入 | 结清` 分段开关、`共同钱包 | 个人垫付` 开关、选中分类胶囊、币种胶囊；
         4. 统计页 `近7天 | 本月 | 本年 | 全部` 筛选条、顶部玻璃搜索栏与圆形玻璃操作按钮。
     - **Layer 3 · 通透内容玻璃卡片（`AppSectionCard`）**：
       - 卡片白底调整为 **`0.74 → 0.54`** + 45° 镜面高光细边 + 柔和阴影，保证墨炭黑支出金额 `#181B24` 在卡片上仍有 >12:1 极高可读性；
       - **性能与无障碍红线**：仅对固定浮层、首屏主卡和弹窗开启 `BackdropFilter`，长列表滚动项（多本账本/长流水）只用半透明渐变 + 镜面高光双描边防止低端安卓发热掉帧；检测到系统 `MediaQuery.highContrastOf(context)` 或无障碍降透需求时自动提高卡片不透明度到 `0.94`。
     - **双轨光学折射增强（可选进阶，不阻塞首轮）**：新增约 50 行自研 GLSL `shaders/liquid_glass_lens.frag`（仅用于 TabBar 选中透镜边缘微折射），运行时判断 `ui.ImageFilter.isShaderFilterSupported` 在 iOS / Vulkan Impeller 安卓自动开启；Web / 老旧安卓自动无缝回退到上述 `BackdropFilter + _SpecularRimPainter`，零第三方实验重包依赖。
  3. **修复其余视觉布局硬伤**：
     - **宽屏 FAB 遮挡与双列布局**：在 `home_page.dart`（L172、L267）宽屏（`wide == true`）时隐藏右下角浮动 FAB，改为在 `LedgerListTab` 搜索栏右侧并排放一个 `FilledButton.icon('新建账本')`；宽屏（`maxWidth >= 900`）账本卡片使用 2 列布局；给 `LedgerDashboardPage`、`ConflictCenterPage`、`ConflictDetailPage` 的 body 套 `Center(child: ConstrainedBox(constraints: BoxConstraints(maxWidth: AppTheme.contentMaxWidth), ...))`。
     - **AI 视觉统一与误导图标清理**：把 `ai_bookkeeping_flow.dart`、`ai_draft_summary.dart`、`ai_draft_review.dart` 的裸 Material `Card` 统一替换为 `AppSectionCard`；在 `bookkeeping_tab.dart:571` 关闭不可拖拽弹窗的 `showDragHandle: false`（右上角保留关闭按钮）；删除 `bookkeeping_tab.dart:852` 分类区无意义的 `trending_down` 图标；统一统计页「记录」与「平均」两张 KPI 瓷砖为相同浅底样式，并删掉总支出金额下方重复的一行 `CNY`。
     - **无障碍对比度 & 触控热区**：把 `account_tab.dart`（L307、L370、L935）中 `0.52-0.58` 低透明度灰字改为 `colorScheme.onSurfaceVariant`（对比度 5.9:1）；将 `transaction_form_components.dart` 分类芯片与 `ai_draft_summary.dart` 可点击标题的最小高度调整至 `>= 44dp`；统一页面水平边距为 `AppTheme.pagePadding`（消除 16/18 混用）。
  4. **全局术语词表替换 + 偏好隔离**：
     - 全仓全局搜索替换：`某人代付`→`个人垫付`、`使用人员`→`参与人`、`本地保存`→`本机账本`、`等额分摊`/`均分`→`均摊`。
     - 将 `bookkeeping_preference.dart`、`last_selected_ledger_preference.dart`、`transaction_category_preference.dart` 的存储 key 改为按 `LocalDataScope`（当前账号 UUID 或 `guest`）隔离，杜绝切账号串数据。
  5. **同步更新设计规范文档**：把 `docs/ui-direction.md` 中的颜色规则更新为「方案 A · 冷静靛蓝」并补齐「三层液态玻璃 + `AppLiquidLens` 透明水晶透镜」视觉规范。
- **怎么测试**：
  - 跑 `flutter test test/app_theme_test.dart test/app_floating_tab_bar_test.dart test/ui_populated_layout_test.dart test/ui_shell_ux_test.dart` 并按新色值更新相关断言。
  - **真机/模拟器肉眼走查 6 张图**：分别截图检查（1）记账页支出/收入态（确认支出数字为墨炭黑 `#181B24`、主按钮为冷静靛蓝 `#2F54EB`、分段开关与分类选中为透明高光水晶透镜）；（2）滑动内容真正穿透悬浮玻璃底栏产生模糊效果，选中 Tab 仅文字图标变靛蓝 + 周围透明水晶亮边，无实心浅蓝糊底；（3）账本列表横屏/宽屏无 FAB 遮挡；（4）统计页卡片对称整齐；（5）我的页面滚到底部「退出登录」完全露出不被底栏盖住；（6）开启手机系统字体放大 1.3x 检查无文字溢出 `RenderFlex overflow`。
- **怎么样才算做好（DoD）**：
  - [x] 全局交互主色统一为 `#2F54EB`，所有支出金额统一为 `#181B24`，收入为 `#0E8A6D`，与按钮彻底区分。
  - [x] 首页 TabBar 与全局分段/筛选选中态全部切换为「透明水晶透镜 + 仅文字图标变色」，`extendBody: true` 下内容穿透底栏可见真实磨砂模糊，Android / Web 均无闪烁卡顿。
  - [x] `docs/ui-direction.md` 与主题测试同步更新完毕，`flutter analyze`、`flutter test` 全通过，1.3x 大字号及横屏宽屏零溢出、零遮挡。
  - [x] 全端中文术语完全符合第 `0.4` 节词表。

---

### 任务 T1.7：记账首屏、账本详情、统计页、冲突/同步中心高频 UX 重构

- **涉及仓库**：`simon_ledger_flutter`
- **为什么做**：解决审查中发现的最高频日常操作阻力，让用户“打开记一笔”和“看统计对账”真正顺滑。
- **修改清单与手把手步骤**：
  1. **记账页（`bookkeeping_tab.dart` & `transaction_form_components.dart`）**：
     - **停止冷启动自动弹键盘**：移除 `initState` 和 `didUpdateWidget` 中自动调用的 `_focusAmountOnEntry()`；仅在用户主动点击金额区时拉起键盘。
     - **金额 70% + 币种 30%（单币种金额 100%）**：改造 `_BookkeepingAmountPanel`，如果当前账本只有 1 个可选币种，金额独占整行并放大字号至 `34–38px`；多币种时金额 `Expanded(flex: 7)` + 右侧带浅底与 `▾` 箭头的币种胶囊。
     - **把「谁付款」放到「个人垫付」正下方**：调整 `bookkeeping_tab.dart`（L955-1089）与 `edit_transaction_sheet.dart`（L486-610）顺序：开关下方立即展开「谁付款」单选网格（默认优先选中当前用户“我”），再下方才是「谁承担」和分摊预览。
     - **单人账本默认折叠分摊区**：当 `activePersonIds.length == 1` 时，默认折叠为单行提示卡 `由 我 承担 · 单人账本`（可点开查看）；金额为空时不渲染占空间的 `总额 — / 每人 —`。
     - **修复首次选账本误清输入**：`_switchSelectedLedger` 仅在 `_selectedLedgerUuid != null && _hasUnsavedEntry` 时弹清空确认框；从 `null` 初次选账本时保留用户已填的金额和备注。
     - **保存区渐隐过渡 + 最近记录直达详情 + 撤销回填**：底部保存胶囊外层增加顶部向上透明渐变遮罩消除文字硬裁切；点击「最近记录」单条打开 `showTransactionDetailSheet`；点击 6 秒撤销 Toast 删除记录后把刚填的金额/分类/备注/人员写回表单控制器。
  2. **账本详情页（`ledger_dashboard_page.dart`）**：
     - 将页面内使用的 `widget.ledger` 改为通过 `ref.watch(ledgerProvider)` 实时查找最新 `Ledger`（fallback 到 `widget.ledger`），保证后台同步后名称/汇率立刻更新。
     - 新增快捷「+ 记一笔」悬浮小按钮或顶栏入口（跳回 Tab 0 并自动选中当前账本）。
     - 在「人员结余」区标题旁加浅色提示 `点击头像可筛选流水`，并在筛选抽屉 `_TransactionFilterSheet` 里同步支持按人员勾选。
     - 顶栏分享图标点击后提供清晰菜单：「邀请同行伙伴」（仅云端账本）、「生成对账长图」。
  3. **统计页（`statistics_tab.dart`）**：
     - 把固定在顶部的 5 行 `_StatsFilterPanel` 移入 `CustomScrollView`，压缩为紧凑 **2 行吸顶条**（第 1 行：`[账本选择 ▾]` + `[支出 | 收入 | 结余]`；第 2 行：`[< 2026年11月 >]` + `[月/年/全部/自定义 ▾]`），释放 40% 屏幕给图表。
     - 新增 **「结余」视角**（同时展示总收入、总支出、净结余与每日对比）。
     - 趋势折线图补齐简洁 Y 轴刻度（0 / 中值 / 最大值）与点击提示；选择 `本年` 或 `全部` 时按**月度**聚合柱状/折线图（不再画 366 天锯齿线）。
     - 缺汇率拦截页补充 **「去账本设置补充汇率」** 按钮直接打开编辑页。
  4. **冲突中心、同步中心与剪贴板克制**：
     - `conflict_coordinator.dart`：检测到业务字段 100% 相同仅 `version` 不同时，自动静默采纳云端版本，不打扰用户。
     - `conflict_detail_page.dart`：删除冲突主按钮文案改为「继续删除」；修复成员状态 `int` 转中文（`1`→`正常`，`2`→`已禁用`）；列表页增加「全部以云端为准」批量操作按钮。
     - `sync_overview_service.dart` & `sync_coordinator.dart`：把 `LocalProfile.pendingSync` 与 `queuedLocal` 冲突计入待同步总数并一起触发重试。
     - `account_tab.dart`：退出登录前检查 `syncOverview.pendingCount > 0`，若有未同步记录在确认框醒目提示；无本机可导入账本时自动隐藏 `_CloudImportCard`；手动点「打开」邀请码时统一走 `InviteLinks.codeFromText(...)`。
     - `app.dart`（L63、L79、L110-139）：移除 `AppLifecycleState.resumed` 时无条件读取系统剪贴板的逻辑，避免 iOS/Android 反复弹隐私提醒（保留邀请页内一键「粘贴识别」按钮）。
- **怎么测试**：
  - 跑并更新 `test/bookkeeping_tab_test.dart`、`test/bookkeeping_interactions_test.dart`、`test/statistics_tab_test.dart`、`test/ledger_dashboard_page_test.dart`、`test/account_sync_center_content_test.dart`。
  - 真机走查：打开 App 首屏不弹键盘；单人账本一屏直接看到金额+分类+日期+备注；切换到多人账本选「个人垫付」立即看到「谁付款」在最上面；统计页一屏完整看到总支出+趋势图+分类占比。
- **怎么样才算做好（DoD）**：
  - [x] 上述所有交互变更均有对应 Widget 测试覆盖且全部通过。
  - [x] 从后台切回 App 不再触发系统“Simon Ledger 粘贴自…”弹窗。
  - [x] 统计页顶部筛选区高度控制在 ≤ 110dp，首屏可见主图表。

---

### 任务 T1.8：管理后台轻量止血（防误触 + 口径修复 + 审计中文语义化）

- **涉及仓库**：`simon-ledger-admin` + `simon-ledger-api`
- **为什么做**：避免管理员操作时误点「删除账号」或误开付费 AI 额度，修正明显展示错误。
- **修改清单与手把手步骤**：
  1. **修复 `UsersPage.tsx`（L74-131）高危防呆与布局**：
     - 点「授权 AI 记账」/「撤销 AI 记账授权」前弹出二次确认对话框（说明每日额度与生效范围）；请求期间按钮文字变为「处理中…」；成功后展示绿色 Toast。
     - 桌面端把 `<GrantControl>` 和 `<Link>删除账号</Link>` 放进 `flex items-center justify-end gap-3` 容器（拉开安全间距，绝不 0px 紧贴）。
     - 移动端容器加 `flex-wrap`，并把错误 `<p role="alert">` 移到按钮行下方独立占一行。
     - AI 状态用 `StatusPill` 展示（`已授权` 绿标 / `未授权` 灰标），不再埋在 12px 灰字里。
  2. **修复后端 `joinedCount` 口径 & 补齐审计 IP（`simon-ledger-api`）**：
     - 打开 `AdminServiceImpl.java`（L266-271）：`joinedCount` 改为仅统计 `lm.role != 'owner' AND lm.deleted_at IS NULL AND lm.status = 1 AND l.deleted_at IS NULL`（真正“加入他人的活跃账本数”）；`ledgerCount` 同样排除已软删除账本。
     - 在 `AdminAuditLogResp.java` 补充 `ipAddress` 字段并映射 `admin_operation_log.ip_address`。
  3. **修复后台体验与对比度细节（`simon-ledger-admin`）**：
     - `AuditPage.tsx` & `DashboardPage.tsx`：建中文动作映射表（`login`→`管理员登录`、`logout`→`管理员退出`、`ai_bookkeeping_grant`→`授予 AI 记账权限`、`ai_bookkeeping_revoke`→`撤销 AI 记账权限`、`delete_account`→`永久删除云端账号`），去掉无意义的恒定 `记录` 灰色标签，展示 `ipAddress`。
     - `AccountDeletionPage.tsx`：目标 UUID 旁加「复制 UUID」按钮；禁用态提交按钮下方一行文字明确提示当前还差哪一项未完成（如“还有 1 本共享账本未选择接手人”或“请输入完整目标 UUID”）。
     - `AsyncState.tsx`：给 `ErrorState` 增加可选 `onRetry?: () => void` 渲染「重试」按钮；骨架屏加上 `animate-pulse`；删除未使用的死文件 `src/components/EmptyState.tsx`。
     - `DashboardPage.tsx` & `SystemPage.tsx`：修复 `'warning'` 状态正确映射为黄色 `warning` 标签而非红色 `异常`；全局把 `text-slate-400` 提亮/加深至 `text-slate-500` 以通过 WCAG AA 对比度。
- **怎么测试**：
  - `simon-ledger-api` 跑 `mvn test`（补充验证 `joinedCount` 不包含自有账本的测试）。
  - `simon-ledger-admin` 跑 `npm run lint && npm test && npm run build`（同步更新 `UsersPage.test.tsx` 验证点击授权先出确认框、确认后才发请求）。
- **怎么样才算做好（DoD）**：
  - [x] 三个命令 `lint / test / build` 全部通过，浏览器 375px 手机宽度与 1440px 桌面宽度下 `UsersPage` 均无重叠破版。
  - [x] 拥有 1 本 solo 账本的用户在后台正确显示 `拥有 1 · 加入 0`。

---

## 第二阶段（Milestone 2）：短期旅行 5 大多人闭环与基础安全

> **目标**：把 Simon Ledger 从“能记多人账”升级为“旅行结伴出游无可替代的完整分账工具”。  
> **涉及跨端契约变更**：每项均按 **SQL 迁移 → 后端 API → Flutter 客户端** 顺序推进。

---

### 任务 T2.1：新增「结清 / 还款（Settlement）」交易类型 + 默认「全局最少转账」

- **涉及仓库**：`simon-ledger-api` + `simon_ledger_flutter`
- **为什么做**：解决“线下微信还钱后在 App 里消不掉欠款、强记支出又污染旅行总消费”的头号痛点；同时把 3–6 人旅行时的复杂交叉欠款压成最少转账笔数。
- **数据模型与契约设计**：
  - **无需改表结构**（`ledger_transaction.type` 为 `TINYINT`），约定新枚举值：
    - `0` = 支出（Expense）
    - `1` = 收入（Income）
    - **`2` = 结清 / 还款（Settlement）**
  - **`type = 2` 严格校验规则（前后端一致）**：
    - `payerPersonUuid` **必填**（谁还钱，from）；
    - `personUuids` **必须且仅有 1 人**（还给谁，to），且 `personUuids[0] != payerPersonUuid`（不能自己还给自己）；
    - `category` 自动固定为 `"结清"`（后端允许 `"结清"`，前端隐藏分类选择器）；
    - **统计隔离红线**：计算账本「总支出」「总收入」「分类统计」「每日消费趋势」时，**严格过滤排除 `type == 2`**！
    - **对余额与结算的影响**：`from`（付款人）净余额 `+amount`，`to`（收款人）净余额 `-amount`；同时在“按原代付明细”模式中冲抵 `from -> to` 的欠款。
- **「全局最少转账」核心算法（实习生直接照写）**：
  1. 对账本内所有流水（含 `type == 0` 垫付、`type == 2` 结清）按归一化 `canonicalPersonUuid` 计算每个人的**待结算净额 `net[p]`（单位：分）**：
     - 垫付支出：付款人 `+totalCents`，每个承担人 `-shareCents[p]`（注：共同钱包支出不产生人际欠款，不计入 `net`）；
     - 结清记录：还款人 `from` `+cents`，收款人 `to` `-cents`。
  2. 分成两组：债权人列表 `creditors`（`net > 0`，应收钱）和债务人列表 `debtors`（`net < 0`，应付钱，取绝对值）。
  3. 两组分别按金额**从大到小**排序（金额相等按 UUID 排序保证结果 100% 确定性）。
  4. 双指针贪心匹配：每次取最大债务人 `d` 和最大债权人 `c`，转账 `x = min(d.owe, c.recv)`，生成一条 `PersonSettlement(from: d.id, to: c.id, amount: x / 100.0)`，两者各自减去 `x`，归零者指针后移，直到全部清零。
  5. **守恒校验**：所有人的 `net` 总和永远等于 `0`，算法必然终止且转账笔数 ≤ `参与人数 - 1`。
- **UI 实现步骤（`simon_ledger_flutter`）**：
  1. 记账页类型分段控件改为 3 段：`支出 | 收入 | 结清`。选「结清」时，隐藏分类和共同钱包，直接显示两个清晰的人选区：**谁还钱（付款人）→ 还给谁（收款人）** + 金额 + 币种 + 日期 + 备注，主题强调色切换为方案 A 结清紫靛 `#5B4BE0`。
  2. 在账本详情页、统计页和分享长图的「代付结算」卡片顶部增加轻量切换胶囊：`最少转账（默认） | 按代付明细`。
  3. 在每条 `AppSettlementTile` 右侧增加紫色胶囊按钮 **「已结清」**（仅对有记账权限成员可见）：点击直接弹出预填好的结清确认窗（预填 `from`、`to`、精确金额与当前币种，允许改部分还款金额，例如先还一半），点确认即生成 `type = 2` 流水。
  4. 流水列表中 `type = 2` 用 `#5B4BE0` 紫靛色标识 `小明 结清给 你`，金额显示 `¥500.00`（不带消费负号）。
  5. 同步检查 `conflict_snapshot_codec.dart` 与 `conflict_detail_page.dart`，确保 `type == 2` 在冲突对比页正确显示为「结清」。
- **怎么测试**：
  - **算法单测**（前后端各写一套，对照附录 A 用例表）：
    - 链式 3 人：`A 垫 B 100`，`B 垫 C 100` → 最少转账模式输出 `1` 条 `C -> A 100`；原代付模式输出 `2` 条 `B -> A 100`、`C -> B 100`。
    - 记一笔 `type = 2 (C -> A 100)` 后：两种模式待结算列表均变空 `[]`，且**账本总支出与分类统计数字丝毫未变**！
    - 部分还款：记 `type = 2 (C -> A 40)` 后，剩余 `C -> A 60`。
    - 环状 3 人：`A->B 100, B->C 100, C->A 100` → 互相抵消输出 `[]`。
  - **API 契约测试**：`type = 2` 缺少付款人、收款人超过 1 个、付款人等于收款人时均返回 400。
- **怎么样才算做好（DoD）**：
  - [x] 结清记录完全不污染总支出、总收入、人均支出和分类图表。
  - [x] 点结算卡片「已结清」1 键完成还款，待结算金额实时归零或扣减。
  - [x] 分享长图与统计页结算口径完全一致，支持最少转账与按代付明细切换。

---

### 任务 T2.2：启用「非均摊分摊」（按金额 / 按比例 / 按份数）

- **涉及仓库**：`simon-ledger-api`（新增 `sql/010_add_transaction_split_mode.sql`）+ `simon_ledger_flutter`
- **为什么做**：旅行买手信、各自点单、房间升级差价等场景必须支持按实际金额或份数分摊，盘活数据库已有 `share_amount`、`share_ratio` 字段。
- **SQL 迁移（`sql/010_add_transaction_split_mode.sql`）**：
  ```sql
  USE simon_ledger;

  -- 老数据全部默认 EQUAL（均摊），不改写历史记录
  ALTER TABLE ledger_transaction
      ADD COLUMN split_mode VARCHAR(16) NOT NULL DEFAULT 'EQUAL' AFTER payer_person_id;
  ```
- **API 契约设计（完全向后兼容老客户端）**：
  - `TransactionCreateReq` / `TransactionUpdateReq` / `TransactionResp` 新增：
    - `splitMode`: `'EQUAL'`（默认） | `'EXACT'`（按金额） | `'SHARES'`（按份数/比例）
    - `personShares`: 可选数组 `[{ "personUuid": "...", "shareAmount": "350.00", "shareRatio": "2.000000" }]`
  - **服务端守恒校验（铁律）**：
    - `splitMode == EQUAL`：行为与现行完全一致，`share_amount` 可留空或写计算值。
    - `splitMode == EXACT`：每个参与人必须有 `shareAmount > 0`（最多 2 位小数），且 **`SUM(shareAmount) == transaction.amount`**（差 1 分钱都返回 400 `"分摊金额之和必须等于总金额"`）。
    - `splitMode == SHARES`：每个参与人必须有 `shareRatio > 0`（如 2 份 vs 1 份），后端按比例用 `BigDecimal` 计算各人 `share_amount`（余分按确定性规则补齐确保总额守恒）并落库。
- **Flutter 实现步骤**：
  1. `TransactionRecord` 新增 `String splitMode = 'EQUAL'`、`Map<String, double>? personShareAmounts`、`Map<String, double>? personShareRatios`（兼容旧 JSON 缺失字段默认 `EQUAL`）。
  2. `person_transaction_stats.dart`：分摊计算函数优先使用 `personShareAmounts`（`EXACT`），其次按 `personShareRatios` 精确分分摊（`SHARES`），最后走原有 `EQUAL`。
  3. 记账页 & 编辑页的「谁承担」区右上角新增轻量分段标签：`均摊`（默认） | `按金额` | `按份数`。
     - 选「按金额」时，每个已勾选参与人右侧展开小金额输入框，底部实时展示 `已分配 ¥500.00 / 总额 ¥600.00（还差 ¥100.00）`；若总金额未填，还支持“填完各人金额自动汇总为总金额”！
     - 选「按份数」时，每人右侧显示 `- [ 1 ] +` 步进器（比如大人 2 份、小孩 1 份），实时预览每人应付金额。
  4. 同步更新 `transaction_detail_sheet.dart`（显示每人精确分摊额）、`conflict_snapshot_codec.dart`、`ai_draft_review.dart`（修正之前误导用户的提示文案）。
- **怎么测试**：
  - 后端跑 `001..010` 全新建库和 `009->010` 升级测试；单测覆盖 `EXACT` 总额不守恒返回 400、`SHARES` 1:2 分 100.00 元精确得出 `33.33` 和 `66.67`（和为 100.00）。
  - Flutter 单测覆盖 `EXACT` / `SHARES` 余额与结算计算、旧缓存 JSON 反序列化兼容、编辑非均摊流水后再切回均摊。
- **怎么样才算做好（DoD）**：
  - [x] 均摊场景操作步骤零增加（依然一键保存）；非均摊「按金额」「按份数」总额严格守恒到分。
  - [x] 历史所有旧流水与旧冲突快照读取正常无崩溃。

---

### 任务 T2.3：开放全部 16 种币种 + 一键拉取参考汇率 + 删除冗余币种

- **涉及仓库**：`simon-ledger-api` + `simon_ledger_flutter`
- **为什么做**：跨国旅行账本需要自由使用多国货币（如 HKD+MOP+CNY、EUR+GBP+CHF），且手动查百度换汇率很麻烦。
- **后端实现步骤（`simon-ledger-api`）**：
  1. **新增参考汇率缓存接口**：`GET /api/currency-rates/reference`（需登录）
     - 返回 16 种常用货币对 CNY 的参考汇率：`{ "updatedAt": "2026-11-29T12:00:00Z", "source": "open.er-api.com", "ratesToCny": { "CNY": "1", "USD": "7.24", "JPY": "0.0472", ... } }`。
     - 后端请求免费公开免密汇率接口（如 `open.er-api.com/v6/latest/CNY` 取倒数，或可配置数据源 URL），结果写入 Redis 缓存 **6 小时**；上游超时或不可用时优先返回最近一次缓存值并标记 `stale: true`，绝不拖慢接口。
  2. **支持删除冗余币种**：
     - 修改 `CurrencyRates.java`（L28-43）与 `LedgerServiceImpl.java`（L152）：当编辑账本显式移除某个非 `CNY`、非 `baseCurrencyCode` 的币种时，先查 `ledger_transaction` 是否存在该币种的活跃流水；**若无活跃流水引用则允许删除**，若有则返回明确提示 `"该币种已有流水记录，无法移除"`。
- **Flutter 实现步骤（`simon_ledger_flutter`）**：
  1. 打开 `lib/features/ledgers/presentation/widgets/create_ledger_sheet.dart`（L1318-1349）：把硬编码的 5 种货币下拉框替换为基于 `currency_widgets.dart` 全部 **16 种币种**的可搜索选择器，并允许在账本中「添加更多常用币种」（如日本行顺便加 HKD 转机消费）。
  2. 在汇率输入框旁增加 **「获取参考汇率」** 按钮：点击调用 `/api/currency-rates/reference` 自动填入当前汇率并显示小字 `参考牌价 · 可手动修改`；离线时置灰提示“联网后可获取参考汇率”。
  3. 打开 `lib/core/models/money.dart`（L72-78）：`supportedCurrenciesForLedger(ledger)` 改为返回 `ledger.effectiveCurrencyRatesToCny.keys`（CNY 与主币种排最前），彻底激活记账页的多币种切换和 `_CurrencySearchSheet`。
  4. 账本卡片、账本详情和分享长图保持**默认展示 CNY**，并允许在详情/统计/分享中一键切换到账本主币种（或其他已配置币种）。对 `JPY`、`KRW`、`TWD` 等支持整洁展示（不破坏分精度计算）。
- **怎么测试**：
  - 后端单测模拟汇率源正常响应、缓存命中、上游超时降级；单测覆盖删除无引用币种成功、删除有流水币种返回 400。
  - Flutter 测试覆盖创建含 `CNY + JPY + HKD` 三币种账本，在记账页顺利录入 3 种货币流水，汇总换算精确到分。
- **怎么样才算做好（DoD）**：
  - [x] 16 种内置货币全部可选可用，单本账本可同时记多国货币。
  - [x] 「获取参考汇率」响应快（Redis 缓存命中 <50ms）、断网优雅降级、支持手动改写。
  - [x] 误添且无流水的币种可干净删除。

---

### 任务 T2.4：邀请加入「认领已有手动参与人」+ 账本成员权限管理 UI

- **涉及仓库**：`simon-ledger-api` + `simon_ledger_flutter`
- **为什么做**：彻底解决旅行前离线建人、旅行中拉真人进群出现“两个小明”的难题，并把后端已写好的 4 级权限与群主转交开放给用户。
- **后端实现步骤（`simon-ledger-api`）**：
  1. **认领已有手动参与人**：
     - 扩展 `GET /api/invites/{code}`：当请求带有效登录态且邀请有效时，额外返回 `claimablePeople: [{ uuid, name, avatar }]`（该账本下 `linked_user_id IS NULL AND deleted_at IS NULL` 的未绑定手动参与人）。
     - 扩展 `POST /api/invites/{code}/join`：接收可选请求体 `{ "claimPersonUuid": "..." }`。
       - 若未传或传空：沿用现行逻辑，新建或复用 `linked_user_id == currentUserId` 的参与人。
       - 若传了 `claimPersonUuid`：在 `ledger` 行锁内校验该 `ledger_person` 属于该账本、未删除且 `linked_user_id IS NULL`，原子设置 `linked_user_id = currentUserId`、同步最新头像/昵称（可保留原昵称或更新）并写 `ledger_change_log`；若刚巧已被别人抢先认领则返回 409 冲突提示。
  2. **补齐 3 个缺失的权限治理接口**：
     - `DELETE /api/ledgers/{uuid}/invites/{inviteUuid}`：允许 owner/admin **直接撤销**当前邀请码，不再强制生成新码。
     - `POST /api/ledgers/{uuid}/transfer-ownership`（请求体 `{ "targetMemberUuid": "...", "version": N }`）：仅 owner 可调用，将目标活跃成员升为 `owner`，原 owner 降为 `admin`，递增版本号并写 `ledger_change_log`（同时顺手补齐 `AdminAccountDeletionExecutor` 中转交群主漏写成员变更日志的小缺陷）。
     - 修改 `MemberServiceImpl.remove()`：移除成员时**同步禁用该账本当前有效邀请码**（`disableUsableInvites`），堵住被踢成员拿旧链接立刻重进的漏洞。
- **Flutter 实现步骤（`simon_ledger_flutter`）**：
  1. **改造邀请加入确认页（`ledger_invite_widgets.dart`）**：
     - 若后端返回 `claimablePeople` 非空，在加入按钮上方展示卡片 **「账本中已有以下手动参与人，你是哪一位？」**：提供单选芯片（`我是 小明` / `我是 小红` / `作为新成员加入`），带入 `claimPersonUuid` 提交加入。
  2. **新建「成员与权限」页面（`lib/features/ledgers/presentation/screens/ledger_members_page.dart`）**：
     - 入口：账本详情页顶栏入口 + 账本卡片「···」菜单（云端账本可见）。
     - 展示所有共享成员（头像、昵称、角色标签 `群主 / 管理员 / 可记账 / 仅查看`）：
       - 群主/管理员可点击下级成员修改角色、移除成员（弹明确提示“移除后当前邀请链接将自动失效，历史流水保留”）；
       - 群主可点击「转让群主」给其他活跃成员（强确认弹窗）。
     - 同步改造 `LedgerInviteShareSheet`：生成/重新生成邀请时允许选择加入角色（`可记账 editor` 默认 / `仅查看 viewer`），并增加「撤销当前链接」按钮。
  3. **云端参与人防误删**：在 `create_ledger_sheet.dart` 编辑云端账本时，若用户取消勾选已有参与人，点保存前弹窗确认：“移除参与人『X』后不能再选其分摊，但历史流水仍会保留其名称，确认移除？”。
- **怎么测试**：
  - 后端集成测试覆盖：认领成功合并历史流水、并发双人抢认领同一手动人 1 成功 1 报 409、踢人后旧邀请码失效无法再 join、群主转让后原群主可正常调用 `/leave` 退出账本。
  - Flutter Widget 测试覆盖加入页认领选择器渲染与传参、成员管理页按不同角色正确显示/隐藏操作按钮。
- **怎么样才算做好（DoD）**：
  - [x] 离线先建「小明」记机票 → 发链接邀请小明并认领「小明」→ 账本里只有 1 个「小明」且机票与后续消费合并计算。
  - [x] 邀请支持选 `editor`/`viewer`，支持直接撤销链接；踢人后旧链接立刻作废；群主可平稳转让并退出。

---

### 任务 T2.5：App 内自助注销账号与修改密码 + 后台 AI 用量风控看板

- **涉及仓库**：`simon-ledger-api` + `simon_ledger_flutter` + `simon-ledger-admin`
- **为什么做**：补齐账号基础安全闭环，并为白名单开放的付费 DeepSeek/腾讯 ASR 装上刹车与仪表盘。
- **修改清单与手把手步骤**：
  1. **App 自助修改密码 & 自助注销（API + Flutter）**：
     - API `AuthController.java` 新增：
       - `PUT /api/auth/password`（请求 `{ "oldPassword", "newPassword" }`）：校验原密码（BCrypt）、新密码长度 ≥ 8 且不能与原密码相同、更新 `password_hash` 并递增 `version`。
       - `GET /api/auth/me/deletion-preview` 与 `DELETE /api/auth/me`：直接复用已久经考验的 `AdminAccountDeletionService` 与 `AdminAccountDeletionExecutor`（带 `fingerprint` 并发校验、共享账本指定接手人、独享账本清理、历史流水匿名化为“已注销用户”），额外要求输入当前登录密码二次验身。
     - Flutter `account_tab.dart`：在已登录页面新增「账号与安全」入口 → 二级页含「修改密码」和危险区「注销云端账号」（展示待删除/待转交账本预览、选接手人、输密码确认、注销后自动清 token 退回游客态）。
  2. **后台 AI 用量风控与熔断（API + Admin）**：
     - API `AiUsageLimiter.java` & `AdminController.java` 新增：
       - `GET /api/admin/ai-usage`：读取今日 Redis 计数，返回今日全局解析/转写已用次数与上限、AI 白名单用户总数、Top 10 活跃调用用户及当日用量。
       - `PUT /api/admin/ai-config/kill-switch`（`{ "enabled": true/false }`）：写入 Redis 全局熔断标志（并记入 `admin_operation_log`），熔断开启时 `AiBookkeepingAccess` 立即拒绝所有 AI 请求并返回“AI 记账临时维护中”。
       - `AdminServiceImpl.systemHealth()` 补充检测 DeepSeek 与腾讯 ASR 密钥是否配置完整（不暴露密钥值）。
       - `GET /api/admin/users` 新增可选筛选参数 `aiEnabled=true|false`。
     - Admin `UsersPage.tsx` 加「全部用户 / 已授权 AI / 未授权」筛选胶囊；`DashboardPage.tsx`（或 `SystemPage.tsx`）新增一张简洁的 **「AI 服务用量与熔断」** 卡片，展示今日全局进度条与带二次确认的一键熔断开关。
- **怎么测试**：
  - API 单测覆盖：改密原密码错误 400、成功改密后新密码可登录；自助注销共享账本必须选接手人、注销后原 token 立刻 401；熔断开关开启后所有 AI 请求被拦截、关闭后恢复。
  - Admin 跑 `npm run lint && npm test && npm run build`，Flutter 跑 `flutter test`。
- **怎么样才算做好（DoD）**：
  - [x] 用户可在 App 内独立完成改密和带影响预览的账号注销，共享旅行账本不会因某人注销丢失历史记录。
  - [x] 管理员可在后台一键筛选全部 AI 白名单用户、查看今日全局用量，并在异常刷量时 1 秒全局熔断。

---

## 第三阶段（Milestone 3）：旅行效率工具、AI OCR 与深色模式

> **目标**：打造“拍小票即分摊、算账不用切计算器、一键发微信群、夜间不刺眼”的旗舰级体验。

---

### 任务 T3.1：AI 记账消费级升级（失败不扣额、展示剩余额度、录音压缩重试、批量确认、就地加人）

- **涉及仓库**：`simon-ledger-api` + `simon_ledger_flutter`
- **实现要点**：
  1. **API**：`AiUsageLimiter` 增加 `refund()`（DeepSeek/腾讯 ASR 超时、5xx 或 schema 校验异常时自动退还本次额度，不坑用户）；`AiCapabilityResp` 新增 `remainingParse`、`remainingTranscribe`、`dailyLimit` 字段；`AiTranscriptionService` 新增支持 `audio/mp4`（AAC）或 `audio/ogg`（Opus，腾讯 ASR `SentenceRecognition` 原生支持 `m4a`/`mp3`/`aac`/`ogg-opus`！），将 60s 录音体积从 1.92MB 压至 ~150KB。
  2. **Flutter**：
     - AI 面板顶部展示 `今日剩余：文字 28/30 · 语音 30/30`；
     - 录音转写失败时**保留音频缓存**，提供「重试转写」按钮（仅在成功或用户关闭/重新录音时才清零内存）；增加实时音量波动条与 50 秒倒计时提醒；
     - 批量草稿顶部新增 **「一键确认全部已就绪（N 笔）」** 按钮，逐笔按 `operationId` 幂等保存并弹出汇总 Toast（`已记入 N 笔`）；
     - 草稿出现 `PERSON_NOT_FOUND` 时，在 `AiPersonResolution` 下拉末尾提供 **「+ 新建参与人『张三』并加入账本」** 按钮，免去退出 AI 流去编辑账本的痛苦。
- **验收标准（DoD）**：
  - [x] 模拟上游 500 超时后，用户今日剩余次数不减少；语音转写失败后点「重试转写」能用原录音成功转写。
  - [x] 一次口述 3 笔消费，点「一键确认全部已就绪」1 秒内全部入账，无重复写入。

---

### 任务 T3.2：AI「小票 / 账单截图 OCR 记账」（复用现有草稿队列）

- **涉及仓库**：`simon-ledger-api` + `simon_ledger_flutter`
- **实现要点**：
  1. **依赖与隐私红线**：图片仅在请求内存中转交多模态视觉模型（或 OCR 引擎提取纯文本再喂给现有 DeepSeek Semantic v2 管道），**不落盘、不存对象存储**；客户端上传前压缩至长边 ≤ 1280px、体积 ≤ 1MB。
  2. **API**：新增 `POST /api/ledgers/{uuid}/ai-bookkeeping/parse-image`（复用 `AiBookkeepingAccess` 白名单、独立日限额与全局熔断开关），直接产出与现有 v2 **完全一致的 `AiDraftResp` JSON 结构**。
  3. **Flutter**：在 `AiBookkeepingFlow` 输入区新增「拍照 / 相册选图」按钮（引入 `image_picker` + 客户端压缩），解析完的草稿无缝进入现有 `AiDraftOverview` / `AiDraftSummary` / `AiDraftReview` 复核队列，用户确认分摊人与垫付人后落账。
- **验收标准（DoD）**：
  - [x] 拍摄日本便利店小票或上传微信支付账单截图，能准确识别总额、币种（如 JPY）、商户/分类、时间，并进入待复核草稿（永不静默直接入账）。
  - [x] 服务端日志不记录图片 Base64 内容，图片超 3MB 提前 413 拒绝。

---

### 任务 T3.3：旅行高效工具：内置计算器键盘 + CSV 导出 + OS 原生分享面板

- **涉及仓库**：`simon_ledger_flutter`
- **实现要点**：
  1. **内置计算器键盘**：封装 `BookkeepingAmountKeypad`（支持 `0-9`、`.`、`+`、`−`、`×`、`÷`、退格、清空、`=`、`保存`、`保存再记一笔`），在金额区上方实时显示算式预览（如 `38 + 15 + 12 = 65.00`）；输入纯数字时直接保存，输入算式时按 `=` 或点保存自动求值；桌面/Web 仍兼容实体键盘输入。
  2. **CSV 导出**：在账本详情页「分享/导出」菜单新增「导出 CSV 表格」（UTF-8 带 BOM 防 Excel 中文乱码），包含列：`发生日期, 类型, 分类, 原始金额, 币种, 换算人民币, 付款方式, 垫付人, 分摊方式, 参与人与各自分摊额, 备注, 添加人`；Web 端直接触发浏览器下载，移动端生成临时文件调起系统分享。
  3. **接入 OS 原生分享（`share_plus`）**：
     - 分享长图生成后支持直接 **「发给好友（系统分享）」** 和 **「保存到相册」** 两个动作，省去进相册找图；
     - 邀请弹窗增加 **「系统分享邀请链接」** 按钮。
- **验收标准（DoD）**：
  - [x] 记账时输入 `120+45.5*2` 能精确算出 `211.00` 并保存；无除零崩溃、结果 ≤ 0 有友好提示。
  - [x] 导出的 CSV 用 Windows Excel / macOS Numbers 打开中文零乱码，金额与界面完全对得上。

---

### 任务 T3.4：自定义分类管理与云端同步 + 深色模式（Dark Mode）正式上线

- **涉及仓库**：`simon-ledger-api`（可选 `sql/011_add_ledger_categories.sql`）+ `simon_ledger_flutter`
- **实现要点**：
  1. **自定义分类完整化**：
     - 支持对自定义分类**重命名、删除、拖拽排序**（删除已用过的分类不影响历史流水显示）。
     - 在 `ledger` 表增加可空 JSON 列 `custom_categories`（或账号级配置），让共享旅行账本里大家新增的特色分类（如「门票」「伴手礼」「滑雪」）自动同步给同行的所有人。
  2. **正式开启深色模式（Dark Mode）**：
     - 在 `lib/core/theme/app_theme.dart` 基于 T1.6 已预留的 `AppColors.dark` 构建 `AppTheme.darkTheme`（含 `SystemUiOverlayStyle.light`、深色玻璃模糊表面 `rgba(22, 27, 36, 0.86)` 与柔和细边 `#262F40`）。
     - 在 `app.dart` 接入 `darkTheme: AppTheme.darkTheme` 与 `themeMode`（支持「跟随系统 / 浅色 / 深色」三档偏好保存在本地，入口放在「我的 → 外观设置」）。
- **验收标准（DoD）**：
  - [x] 深色模式下逐页巡检（引导页、记账页、AI 复核、账本列表、详情页、统计图表、冲突中心、我的、各类底部弹窗与对话框），无刺眼纯白块、无黑底黑字、状态栏图标清晰可读。

---

## 附录 A：核心算法与边界测试用例矩阵（写单测直接对照）

实习生在写单元测试时，**必须把下表每一行都写成自动化用例**：

### A.1 AI 中文口语金额解析（`AiAmountExpressionParserTests.java`）

| 输入原文 | 期望输出 `BigDecimal` | 说明 |
|---|---|---|
| `"两百五"` | `250` | 口语省略「十」 |
| `"两百零五"` | `205` | 显式带「零」，绝不能当成 250 |
| `"一千二"` | `1200` | 口语省略「百」 |
| `"一千零二"` | `1002` | 显式带「零」 |
| `"三万五"` | `35000` | 口语省略「千」 |
| `"三块五"` / `"3块5"` | `3.5` | 口语元角表达 |
| `"五十块半"` | `50.5` | 口语「半」 |
| `"1,234.50"` | `1234.50` | 千分位逗号 |
| `"0"` / `"-10"` / `"一百二百"` | 抛 `IllegalArgumentException` | 非法金额必须拦截 |

### A.2 结算「全局最少转账」与「结清记录」（`person_transaction_stats_test.dart`）

| 场景输入（单位：CNY） | 最少转账模式期望输出 | 原代付明细模式期望输出 | 总支出期望 |
|---|---|---|---|
| A 垫付 100 给 [B]；B 垫付 100 给 [C] | `[C → A: 100.00]`（1 笔） | `[B → A: 100.00, C → B: 100.00]`（2 笔） | `200.00` |
| 上述基础上新增 `type=2 结清`：`C 付给 A 100.00` | `[]`（已全部结清） | `[]`（已全部结清） | **`200.00`（不变！）** |
| 上述基础上改为部分结清：`C 付给 A 40.00` | `[C → A: 60.00]` | 总额净欠 60.00 | **`200.00`（不变！）** |
| A 垫付 100 给 [A, B, C]（均摊） | `[B → A: 33.33, C → A: 33.33]`（余 1 分落确定人） | 同左 | `100.00` |
| A 垫付 600 给 [A:350, B:150, C:100]（`EXACT`） | `[B → A: 150.00, C → A: 100.00]` | 同左 | `600.00` |
| 共同钱包支出 300 给 [A, B, C] | `[]`（共同钱包不产生人际债） | `[]` | `300.00` |
| 流水 1 用 `local-A`，流水 2 用 `remote-A`（同归 `remote-A`） | 合并为同一人，无自转记录 | 同左 | 准确无重复 |

---

## 附录 B：跨仓库上线顺序与端到端手工验收脚本

### B.1 生产/测试环境发布顺序（绝对不能颠倒！）
0. **第 0 步（发版前检查）**：确认 `simon_ledger_flutter/nginx.conf` 对 `index.html`、`flutter_bootstrap.js`、`main.dart.js`、`flutter_service_worker.js` 配置为 `no-cache`；确认生产入口 Nginx 正确覆盖真实客户端 IP 请求头以支撑 `AuthRateLimiter`；清理 `simon-ledger-admin` 残留临时包与旧 worktree；完成物理 Android 真机冒烟测试。
1. **第 1 步（数据库）**：备份目标库 → 按序执行新增 SQL（如 `010_add_transaction_split_mode.sql`）→ 确认表结构正常。
2. **第 2 步（后端 API）**：部署 `simon-ledger-api` → 访问 `GET /api/health` 确认 MySQL、Redis 及新增接口健康。
3. **第 3 步（管理后台）**：部署 `simon-ledger-admin` → 登录验证看板、用户 AI 筛选/授权二次确认、审计中文展示。
4. **第 4 步（客户端）**：构建并发布 Flutter Web（`flutter build web`）与 Android APK（`flutter build apk --release`）。

### B.2 端到端「3 人日本旅行」完整手工冒烟脚本（每次大版本发版前必跑一遍）
> 准备两台设备（或手机 + 浏览器）：账号 A（你）和账号 B（小明）。

1. **建账与多币种**：账号 A 登录后新建账本「东京 5 日游」，确认默认开启「同步到云端」，基础币种选 `JPY`，点「获取参考汇率」自动填入再手动微调，添加手动参与人「小明」「小红」→ 保存成功，卡片直接显示「已同步」。
2. **出发前记账（含非均摊）**：
   - 记 1 笔「共同钱包」支出 `¥3000 CNY`（酒店，3 人均摊）；
   - 记 1 笔「个人垫付（你垫付）」支出 `6000 JPY`（药妆，`按金额` 分摊：你 3500、小明 1500、小红 1000）；
   - 确认支出金额全为**墨炭黑 `#181B24`**，按钮为**冷静靛蓝 `#2F54EB`**。
3. **邀请与认领合并**：
   - 在账本菜单点「分享邀请」选角色 `可记账`，复制链接发给账号 B；
   - 账号 B 未登录状态下打开链接 → 点登录 → 登录成功后自动回到邀请页 → 看到「你是账本里的哪一位？」→ 选 **「我是 小明」** → 加入成功；
   - 验证账本里只有 **1 个「小明」**，且前期药妆分摊自动挂在账号 B 名下。
4. **离线记账 + AI 记账 + 境外时区**：
   - 账号 B 断网记 1 笔「小明垫付」支出 `3000 JPY`（拉面，3 人均摊）→ 立刻落本地显示「待同步」→ 联网自动同步成功；
   - 账号 A（有白名单）用 AI 输入 `昨天打车两百五，吃饭180，我付的`，核验草稿金额准确识别 `250` 和 `180`、日期准确，点「一键确认」入账。
5. **统计、最少转账、结清与分享长图**：
   - 打开统计页，核验顶部 2 行紧凑筛选、首屏可见趋势图、切换「结余」视图正常；
   - 打开账本详情页，查看「代付结算（最少转账）」，核验金额精确到分；
   - 导出「概览 + 流水」长图，核验长图包含 **谁付给谁的结算清单**、汇率说明与清晰分页；
   - 点一条结算卡片上的 **「已结清」**，核验该条欠款消失，同时 **旅行总支出数字纹丝不动**。
6. **治理与收尾**：
   - 手机窄屏下点某测试账本卡片「···」菜单，能正常删除/退出账本；
   - 账号 A 连续修改 2 次昵称无 409 冲突；
   - 管理员登录后台，验证 AI 授权弹出确认框、今日用量可见、`joinedCount` 数字准确。
