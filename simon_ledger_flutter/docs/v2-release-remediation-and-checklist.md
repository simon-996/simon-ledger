# Simon Ledger v2.0 上线前收尾修复与发布实操手册（小白可直接照做版）

> **给接手同学的话**：  
> 目前 Simon Ledger v2.0（Milestone 1–3 全部功能代码 + 模拟器冒烟）已经开发完毕。这份文档是**上线前的最后 6 件事（任务 `R1` → `R6`）**，已把**改哪个文件、第几行、贴什么代码、跑什么命令、怎么看结果**全部写清楚。你只需要从 `R1` 开始，**严格按顺序做完一项打一个勾**，全部打完即可放心发布上线。

---

## 一、最后收尾清单总览

| 任务 | 性质 | 所在仓库 | 一句话说明 | 状态 |
|---|---|---|---|---|
| **R1** | 必改代码（高优 Bug） | `simon-ledger-api` | 禁止只读角色 `viewer` 越权修改账本共享分类，并把权限校验提前到版本冲突校验前 | `[x]` |
| **R2** | 必补配置模板 | `simon-ledger-api` | 在 `application-prod.yml.example` 补齐 `trusted-proxies` 说明，防止线上 Docker+Nginx 全站共用限流桶 | `[x]` |
| **R3** | 发版前必改 | `simon_ledger_flutter` | 递增 `pubspec.yaml` 版本号（如 `2.0.9+11` → `2.1.0+12`）并重跑全量校验 | `[x]` |
| **R4** | 发版前必做 | 三个仓库 | 分别把本地尚未推送的提交 `git push` 到 `origin/master` | `[x]` |
| **R5** | 发版前必测 | 物理 Android 真机 + 后台 | 插上真实手机安装全量包，临时借用服务器 AI Key（仅内存注入）跑完真机与 AI 实测并重打最终包 | `[x]` R5.1–R5.7 已通过，UI 回归与正式全量 APK 验证完成 |
| **R6** | 正式上线 SOP | 数据库 → API → Admin → Web → APK | 按不可颠倒的顺序执行 SQL（**含 `010` 和 `011`**）、部署服务并验收 | `[ ]` 生产服务和正式 APK 云端读写已验收，待真机 App Links 自动唤起通过 |

### 执行记录（2026-12-01）

- `R1`：提交 `1d5173d`；`mvn test` 通过 680 项，失败 0、错误 0、跳过 18。
- `R2`：提交 `4bf1b6b`。
- `R3`：提交 `7287f1f`；`flutter analyze` 无问题，`flutter test` 585 项通过，`flutter build web --release` 成功。
- `R4`：三个仓库均已推送，`git status -sb` 均显示 `## master...origin/master`。
- `R5` 准备：`flutter build apk --release` 成功，产物 `simon_ledger_flutter/build/app/outputs/flutter-apk/app-release.apk`（约 67.5 MB）；正式签名 SHA-256 与 `web/.well-known/assetlinks.json` 一致。
- `R5` 阻塞：`adb devices -l` 仅有 `emulator-5554`，Windows 也未发现物理 Android 设备；本机未配置 AI 供应商密钥。真机与 AI 打卡表仍未执行。
- `R6` 未开始：按手册顺序等待 `R5` 完成，未操作生产数据库与服务。
- 2026-12-01 Web 字体修复（不发布生产）：阻断 `gstatic` 时 `厦门旅行` / `桂林阳朔` 缺字已复现；改为同域 UI 子集 + 独立 family 全量回退后，已打开列表在字体就绪后无需刷新恢复。最终镜像 `simon-ledger-web:final` 已复测普通刷新和浏览器回退；物理真机仍无设备。详见 `docs/reviews/2026-12-01-web-font-recovery-verification.md`。生产未部署。
- 分支收拢（2026-12-01）：`feat/web-startup-optimization`（Web 启动加载、Brotli 预压缩、`NotoSansSCFull` 缺字修复与原生端 OTF 字体隔离）已收拢合并回 `master` 并清理临时 worktree；之前 17:24 构建的 67.5 MB 旧 APK 已过期，`R5` / `R6` 均须基于最新 `master` 重新构建全量 APK。

- `R5` 物理真机执行（2026-12-02）：设备 Xiaomi 17 Pro（`25098PN5AC`），Android 17 / API 37，serial `a46f435c`，主屏 1220×2656、density 520；使用 `flutter build apk --release` 全量通用包，未拆 ABI。
- `R5.1` / `R5.2`：正常字体与系统字体 `1.15` 下账本详情、统计页币种按钮均完整显示 `CNY / JPY / HKD`；深色 + `1.15` 巡检账本列表、详情、统计、记账，无裁切、无白底白字。修复 `SegmentedButton` 币种 label 为纯 `Text(currency)`，并清理两处多余括号。
- `R5.3`–`R5.6`：JPY 账本参考汇率、HKD 加入、EXACT 600/400 非均摊；飞行模式记账后联网自动同步、另一设备可见；viewer 无编辑入口且 `POST /transactions` 返回 403、移除成员旧邀请失效、群主转让后原群主退出；双端离线修改同笔流水触发 409，冲突中心选择多端版本后列表与统计刷新。以上均通过。
- `R5.7`（2026-12-02 续测）：文字长句「昨晚打车35元，我付的，和R5乙均摊」成功生成草稿；语音 PCM16 22050 重采样后真机转写成功；后台白名单、用量、全局熔断均通过。OCR 凭据问题已解除：现有 ASR 子账号开通 OCR 后，API 直调泰语小票成功。新增「小众语言」开关：默认只走中英文 OCR，勾选后才传 `ConfigID=MulOCR`（100+ 语种），旁边感叹号弹窗说明语种并提示会增加耗时；OCR 请求超时单独放宽到 90 秒。DeepSeek 关闭 thinking（`reasoning.effort=none`）、`max_output_tokens=2400`、`temperature=0`。API 实测：文字 `1.53s`；中文小票默认 `1.46s`；泰语小票勾选后 `2.41s`（优化前同一张 `28.7s`），金额 450 / THB / 餐饮，泰文与日期 `02/12/2026` 完整。Flutter 全量 `605` 项、API 全量 `684` 项（18 跳过）通过，`flutter analyze` 无问题；代码已合并回两仓 `master`。
- `R5.7` 真机通过（2026-12-02 最新 `master`）：重新构建 arm64 测试包 `build/app/outputs/flutter-apk/app-release.apk`（71,055,711 B，构建时间 `2026-12-02 14:14:19`，内置本地 API `http://127.0.0.1:18080`），`adb install -r` 覆盖安装到 `a46f435c` 并启动。默认未勾选「小众语言」时选中文小票，真机返回 `JPY 46` / 餐饮 / 备注「晚餐小票，牛肉面38.00与可乐8.00，合计46.00」；勾选「小众语言」后选泰语小票，真机返回 `THB 450.00` / 餐饮 / 泰文备注「泰国餐厅用餐，含虾炒饭、冬阴功汤和矿泉水」，数秒内出草稿，无 30 秒超时。感叹号信息弹窗列出 100+ 语种并提示会增加耗时；`am force-stop` 后重启 App，复选框仍保持勾选。`R5.7` 打勾，真机截图存于 `android-verification/07`–`11`。
- `R5.7` 包不用于发布：`build/app/outputs/flutter-apk/app-release.apk` 的历史正式包（70,891,643 B）构建于本次代码变更之前，**已过期**；R5.7 当时同路径为 71,055,711 B 的本地 API 测试包。随后已基于 UI 修复后的 `master` 重建正式包，见下方 R5 最终记录。
- `R5` 代码清理：移除 `AiTranscriptionService` 的 `/tmp` 诊断写入和 `AUDIO_DEBUG` 打印，移除录音临时 `AudioInterruptionMode.none`。
- `R5` 历史正式包（已过期，仅记录）：`build/app/outputs/flutter-apk/app-release.apk`，70,891,643 B（67.6 MiB），构建时间 2026-12-02 08:30:44，SHA-256 `E447F36C58FDBD9C2C3276F669B8CB038F5217423E9042B72DDA8BA411BB3261`；`apksigner` 证书 SHA-256 `01:C5:65:67:0C:D3:09:FA:59:A5:F5:75:41:63:96:4F:3A:08:E1:E6:1C:45:E4:6D:A5:44:CE:96:1D:F4:19:08`，与 `assetlinks.json` 一致；三 ABI 的 `libapp.so` 均只含生产 `https://ledger-api.simon996.com`，`http://127.0.0.1:18080` 出现 0 次。


### R5 最终记录（2026-12-02）

- UI 合并记录为 `35e16b5` 和 `67531bc`。最终巡检发现深色操作图标对比不足、窄屏记账币种按钮溢出，修复 `49e6df8` 经独立 worktree 验证后合并为 `8d0cbe0`。`flutter analyze --no-fatal-infos` 无问题，`flutter test` 659 项通过。
- Flutter `master` `8d0cbe0` 执行 `flutter build apk --release`，未传 `API_BASE_URL`，未拆 ABI。包名 `com.simon.ledger`，版本 `2.1.0+12`，71,055,711 B，文件 SHA-256 `D33C0982B3F7B7DB6317264DCEBA62F63AD9D2B141F716A65088980A019AB75D`。 发布文件保存在工作区 `release/SimonLedger-2.1.0+12-release.apk`，旁有 `.sha256` 校验文件。
- `apksigner verify --verbose --print-certs` 通过，证书 SHA-256 `01:C5:65:67:0C:D3:09:FA:59:A5:F5:75:41:63:96:4F:3A:08:E1:E6:1C:45:E4:6D:A5:44:CE:96:1D:F4:19:08` 与 `web/.well-known/assetlinks.json` 一致。`libapp.so` 的 arm64-v8a / armeabi-v7a / x86_64 各含 1 次 `https://ledger-api.simon996.com`、0 次 `http://127.0.0.1:18080`。
- 设备 Xiaomi 17 Pro（`a46f435c`），深色、字体 `1.15`，用 `wm size 1040x2264` 在 520 dpi 下模拟 320 dp 窄屏。正式包离线复测记账、账本列表、详情、统计、待核对与退出登录弹窗。币种选择器完整显示 CNY / JPY / HKD / THB，窄屏记账币种按钮无溢出，深色操作图标可读。AI 复选框与信息弹窗用同一源码树的 arm64 测试包和本机授权桩验证，覆盖原始宽度与 320 dp，弹窗正文和关闭按钮完整，复选框可切换。沿用已记录的 R5.7 OCR 服务实测。 证据为工作区 `android-verification/19`–`35`，其中 `24`–`28` 来自本机联调包。
- 已装回正式包、退出临时账号、停止本机授权桩、移除 USB 转发，并恢复屏幕尺寸、字体、深色、息屏/常亮及飞行模式。本轮视觉验证未使用 AI Key。正式包线上联调留在 R6。

### R6 生产执行记录（2026-12-02）

- `[x]` 数据库备份。生产服务器 `/apps/simon_ledger/backups/simon_ledger-pre-r6-20261202-184904.sql.gz`，12 张表，48,253 B，权限 `600`。`gzip -t`、SQL 完成标记及同目录 `.sha256` 校验通过。
- `[x]` `008`–`011` 校验。`currency_rates_to_cny`、`date_precision`（默认 `TIME`）、`split_mode`（默认 `EQUAL`）、`custom_categories` 已存在，`008` 的其他字段也匹配，无需补跑。
- `[x]` API `0acb561`。`mvn -B -ntp clean package` 通过，684 项中 18 项跳过。首次部署缺少外置生产 YAML，脚本已回滚。服务器按应用 UID 只读挂载与旧配置一致的生产 YAML 后，镜像 `simon_ledger-api:20261202193903-1601667` 通过 `/api/health`、MySQL `SELECT 1` 和 Redis `PING`。已核对可信代理覆盖 Docker 网桥以及 OpenResty 配置的 `X-Real-IP $remote_addr`。
- `[x]` Admin `babd8db`。lint、26 项测试、build 通过。公网首页、JS、CSS 各与本次产物逐文件 SHA-256 一致，保留已有容器。生产登录后验证用户三态筛选、加入账本数、授权与撤销确认弹窗、用量卡片及审计动作和 IP。两类确认弹窗均已取消。
- `[x]` Web。使用 Flutter 构建产物和仓库 `Dockerfile`、`nginx.conf` 部署为 `simon_ledger-web:deploy-20261202205120-1603788`。公网发布版本 `1cf8afd0fb24cc2f`，入口 `no-store`、JS 与 OTF Brotli、OTF 类型及 `assetlinks.json` 直出与指纹匹配均通过。
- 2026-12-02 真机暂未连接。2026-12-03 补测结果见下方。

### R6 正式 APK 真机线上补测（2026-12-03）

- `[x]` 已安装产物。对 `adb -s a46f435c shell pm path` 返回的 APK 执行 `sha256sum`，与正式发布文件一致。设备为 Xiaomi 17 Pro，Android 17，App 版本为 `2.1.0+12`。
- `[x]` 生产云端读写。通过正式 APK 注册并登录专用测试账号，创建多端测试账本 `r6smoke1203`。新增 CNY 1.00 餐饮支出后，生产库读到 1 条活跃流水。App 删除并刷新同步后，生产库读到 0 条活跃流水和 1 条软删除流水。截图在工作区 `android-verification/37`–`38`。
- `[x]` 邀请确认页。给测试账本生成一条仅查看、限用一次的有效邀请。临时在 Android 打开支持的链接设置中选中生产域名后，从手机 Edge 点击链接，按浏览器提示打开正式 APK，显示该测试账本的加入确认页。已撤销邀请，生产库确认没有活跃邀请、没有加入。截图在工作区 `android-verification/41`–`43`。
- `[ ]` App Links 自动验收。公网 `assetlinks.json` 直接返回 200，证书匹配，Google Digital Asset Links 返回 `linked=true`。真机通过移动数据和已保存的 Wi‑Fi 分别运行 `pm verify-app-links --re-verify`，`pm get-app-links` 均返回设备验证器错误 `1024`。默认设置下从 Edge 点击有效链接进入 Web，见 `android-verification/40`。保留此项待通过后再分发 APK。
- 手机已退出测试账号，恢复链接选择、Wi‑Fi、输入法和息屏设置。已停止本机链接测试页并移除 USB 转发。

---

## 第 0 步：动手前检查（1 分钟）

本工作区有 **3 个独立的 Git 仓库**，切记不要在根目录跑 `git`，每次都要进入对应仓库目录操作：

- `simon-ledger-api`（Java 后端 API）
- `simon_ledger_flutter`（Flutter 客户端与文档）
- `simon-ledger-admin`（React 运营管理后台）

打开终端，先确认三个仓库当前都是干净的：

```bash
git -C simon-ledger-api status -sb
git -C simon_ledger_flutter status -sb
git -C simon-ledger-admin status -sb
```

期望结果：每个仓库都显示 `## master...origin/master [ahead ...]`，下面**没有任何修改或未跟踪文件**。

---

## 任务 R1（必做）：修复 `viewer` 只读成员可越权改共享分类的 Bug

### 1. 为什么要修
在之前的修补中，为了允许 `editor`（可记账成员）修改账本自定义分类，代码只判断了「不是管理员且不是仅改分类」，漏掉了判断「当前成员是否有编辑权限」。这会导致 **`viewer`（仅查看权限的成员）** 也能调用更新账本接口篡改共享分类；同时权限检查写在了版本检查后面，导致无权用户传旧版本号时会先拿到 `409 冲突` 而不是 `403 无权限`。

### 2. 修改后端代码
打开文件：`simon-ledger-api/src/main/java/com/simon/ledger/service/impl/LedgerServiceImpl.java`

找到 `update(String ledgerUuid, LedgerUpdateReq req)` 方法（大约在第 **145–165 行**）：

**原代码（要替换掉的部分）：**

```java
        Long userId = StpUtil.getLoginIdAsLong();
        Ledger ledger = requireLedgerForMutation(ledgerUuid);
        LedgerMember member = requireActiveMemberForUpdate(ledger.getId(), userId);
        boolean canManage = LedgerRoles.canManageLedger(member.getRole());
        if (ledger.getDeletedAt() != null || !ledger.getVersion().equals(req.getVersion())) {
            throw ledgerConflict(ledger, member.getRole(), req.getVersion());
        }

        String name = req.getName().trim();
        String currencyCode = CurrencyRates.code(req.getBaseCurrencyCode());
        Map<String, BigDecimal> previousRates = CurrencyRates.effective(ledger);
        var rates = req.getCurrencyRatesToCny() == null
                ? CurrencyRates.merge(previousRates, null, currencyCode, req.getExchangeRateToCny())
                : CurrencyRates.merge(Map.of(), req.getCurrencyRatesToCny(), currencyCode, req.getExchangeRateToCny());
        if (!canManage && !isCategoriesOnlyUpdate(ledger, req, name, currencyCode, previousRates, rates)) {
            throw new BusinessException(ErrorCode.FORBIDDEN);
        }
```

**直接替换为下面这段代码：**

```java
        Long userId = StpUtil.getLoginIdAsLong();
        Ledger ledger = requireLedgerForMutation(ledgerUuid);
        LedgerMember member = requireActiveMemberForUpdate(ledger.getId(), userId);
        boolean canManage = LedgerRoles.canManageLedger(member.getRole());
        boolean canEditCategories = LedgerRoles.canCreateTransaction(member.getRole());
        if (!canManage && !canEditCategories) {
            throw new BusinessException(ErrorCode.FORBIDDEN);
        }

        String name = req.getName().trim();
        String currencyCode = CurrencyRates.code(req.getBaseCurrencyCode());
        Map<String, BigDecimal> previousRates = CurrencyRates.effective(ledger);
        var rates = req.getCurrencyRatesToCny() == null
                ? CurrencyRates.merge(previousRates, null, currencyCode, req.getExchangeRateToCny())
                : CurrencyRates.merge(Map.of(), req.getCurrencyRatesToCny(), currencyCode, req.getExchangeRateToCny());
        if (ledger.getDeletedAt() == null
                && !canManage
                && !isCategoriesOnlyUpdate(ledger, req, name, currencyCode, previousRates, rates)) {
            throw new BusinessException(ErrorCode.FORBIDDEN);
        }
        if (ledger.getDeletedAt() != null || !ledger.getVersion().equals(req.getVersion())) {
            throw ledgerConflict(ledger, member.getRole(), req.getVersion());
        }
```

### 3. 补充自动化单元测试
打开文件：`simon-ledger-api/src/test/java/com/simon/ledger/service/impl/LedgerServiceConcurrencyTests.java`

找到测试方法 `editorCannotRenameOrChangeCurrency()`（大约在第 **156–169 行**），在它后面直接粘贴下面 **3 个测试方法**：

```java
    @Test
    void viewerCannotUpdateSharedCategories() {
        Ledger ledger = ledger(2, null);
        LedgerMember viewer = member("viewer", 5, null);
        stubLedgerAndMember(ledger, viewer);

        LedgerUpdateReq req = new LedgerUpdateReq();
        req.setVersion(2);
        req.setName("Old ledger");
        req.setBaseCurrencyCode("CNY");
        req.setExchangeRateToCny(BigDecimal.ONE);
        req.setCustomCategories(java.util.Map.of("expense", List.of("门票")));

        BusinessException error = assertThrows(BusinessException.class,
                () -> loggedIn(() -> service.update("ledger-uuid", req)));

        assertEquals(ErrorCode.FORBIDDEN, error.getErrorCode());
        verify(ledgerMapper, never()).update(any(), any());
    }

    @Test
    void viewerWithStaleVersionGetsForbiddenNotConflict() {
        Ledger ledger = ledger(2, null);
        LedgerMember viewer = member("viewer", 5, null);
        stubLedgerAndMember(ledger, viewer);
        LedgerUpdateReq req = updateReq(1);
        req.setCustomCategories(java.util.Map.of("expense", List.of("门票")));

        BusinessException error = assertThrows(BusinessException.class,
                () -> loggedIn(() -> service.update("ledger-uuid", req)));

        assertEquals(ErrorCode.FORBIDDEN, error.getErrorCode());
        verify(ledgerMapper, never()).update(any(), any());
    }

    @Test
    void editorRenamingWithStaleVersionGetsForbiddenNotConflict() {
        Ledger ledger = ledger(2, null);
        LedgerMember editor = member("editor", 5, null);
        stubLedgerAndMember(ledger, editor);
        LedgerUpdateReq req = updateReq(1);
        req.setCustomCategories(java.util.Map.of("expense", List.of("门票")));

        BusinessException error = assertThrows(BusinessException.class,
                () -> loggedIn(() -> service.update("ledger-uuid", req)));

        assertEquals(ErrorCode.FORBIDDEN, error.getErrorCode());
        verify(ledgerMapper, never()).update(any(), any());
    }
```

### 4. 运行验证并提交
在 `simon-ledger-api` 目录下执行：

```bash
cd simon-ledger-api
mvn test
```

**验收标准**：看到 `Failures: 0, Errors: 0` 且 `BUILD SUCCESS`（原本 677 项通过，加上这 3 项共 680 项通过；18 项 `AdminAccountDeletionMySqlIntegrationTests` 因本机无临时测试 MySQL 自动跳过属于正常现象）。

确认无误后在 `simon-ledger-api` 提交（**先不急着 push，等 R2 改完一起或各自提交**）：

```bash
git add src/main/java/com/simon/ledger/service/impl/LedgerServiceImpl.java src/test/java/com/simon/ledger/service/impl/LedgerServiceConcurrencyTests.java
git commit -m "fix(ledger): forbid viewers from updating shared categories"
```

---

## 任务 R2（必做）：补齐生产配置模板的 `trusted-proxies` 说明

### 1. 为什么要做
后端新增了 `ClientIpResolver`，只有请求来自 `ledger.auth.trusted-proxies` 列表时才会读取 Nginx 转发的真实用户 IP，否则只取直连 TCP IP。  
如果线上 API 跑在 **Docker 容器**里，由宿主机 Nginx 反代，容器看到的直连 IP 是 Docker 网桥（如 `172.17.0.1`），而默认值只包含本机回环 `127.0.0.1/32,::1/128`。如果不配这项，**全站所有用户的登录/注册都会共用代理那一个 IP 的限流配额（每分钟全站只能注册 5 次）**，审计日志里也会全记录网桥 IP。

### 2. 修改配置模板
打开文件：`simon-ledger-api/src/main/resources/application-prod.yml.example`

找到第 **34 行** `ledger:`，在它下面、`ai:` 上面增加 `auth:` 配置段（注意 YAML 缩进是 **2 个空格**）：

```yaml
ledger:
  auth:
    # 仅当直连来源属于下列可信代理时才采信 X-Real-IP / X-Forwarded-For。
    # 若 API 运行在 Docker 容器中并由宿主机 Nginx 反代，请务必填入 Nginx / Docker 网桥网段（如 172.16.0.0/12），
    # 否则所有用户会共用代理 IP 的限流配额。也可通过环境变量 LEDGER_AUTH_TRUSTED_PROXIES 注入。
    trusted-proxies: ${LEDGER_AUTH_TRUSTED_PROXIES:127.0.0.1/32,::1/128}
  ai:
```

> **同时记住上线配 Nginx 时**：反代后端 API 的 `location` 里必须加上以下两行，防止外部伪造头：
> ```nginx
> proxy_set_header X-Real-IP $remote_addr;
> proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
> ```

### 3. 验证与提交
```bash
cd simon-ledger-api
mvn test
git add src/main/resources/application-prod.yml.example
git commit -m "docs(api): document trusted proxies in prod config example"
```

---

## 任务 R3（发版前必做）：递增 Flutter 客户端版本号

### 1. 为什么要改
当前 `simon_ledger_flutter/pubspec.yaml` 里的版本号还是 `2.0.9+11`。如果之前给手机装过 `+11` 的安装包，发新版 APK 时必须让 `+` 后面的数字严格变大，手机才能顺利覆盖安装，也方便亲友反馈问题时核对版本。

### 2. 修改版本号
打开文件：`simon_ledger_flutter/pubspec.yaml`

把第 **19 行**：

```yaml
version: 2.0.9+11
```

改成：

```yaml
version: 2.1.0+12
```

### 3. 全量验证并提交
在 `simon_ledger_flutter` 目录下依次执行（确保全部通过）：

```bash
cd simon_ledger_flutter
flutter analyze --no-fatal-infos
flutter test
flutter build web --release
```

确认无误后提交：

```bash
git add pubspec.yaml
git commit -m "chore(release): bump app version to 2.1.0+12"
```

*(如果前面文档也有更新或后续在 R5 更新了真机冒烟记录，记得一并用 `docs:` 提交)*

---

## 任务 R4（发版前必做）：把三个仓库的提交全部推送到 GitHub

目前三个仓库的新改动都在本机 `master`，还没有推送到 `origin/master`。按下面顺序逐个检查并推送：

```bash
# 1. 后端 API
cd simon-ledger-api
git status -sb
git log origin/master..HEAD --oneline
git push origin master

# 2. Flutter 客户端
cd ../simon_ledger_flutter
git status -sb
git log origin/master..HEAD --oneline
git push origin master

# 3. 管理后台
cd ../simon-ledger-admin
git status -sb
git log origin/master..HEAD --oneline
git push origin master
```

**验收标准**：三个仓库 `git status -sb` 均显示 `## master...origin/master`（不再提示 `ahead`）。

---

## 任务 R5（发版前必做）：物理 Android 真机 + AI 实测补齐

模拟器已经跑通了核心记账/结清/分享链路，但上线前必须在 **1 台真实的 Android 手机** 上跑完以下补测项。

> **⚠️ 安全与打包铁律（做 R5 前先读两遍）**
> 1. **密钥绝不落盘、绝不打印**：从服务器临时借用的 AI 密钥（`DEEPSEEK_API_KEY`、`TENCENT_ASR_SECRET_ID`、`TENCENT_ASR_SECRET_KEY`，以及可选的 `TENCENT_OCR_SECRET_ID` / `TENCENT_OCR_SECRET_KEY`）**只能注入当前终端进程内存**，严禁写入任何文件（含 `application-dev.yml`、脚本、文档、截图）、严禁在终端或聊天回复里打印明文、严禁提交 Git；R5 测完立即停服务并关闭该终端。
> 2. **统一全量通用 APK 打包**：发版与测试均直接使用 `flutter build apk --release` 打全量通用包，**不要加 `--split-per-abi`**。

### 1. 准备真机、临时内存注入 AI Key 与安装测试包

#### 1.1 连接物理真机并建立 USB 端口转发
1. 手机开启「开发者选项 → USB 调试」，用数据线连电脑，在手机上点「允许 USB 调试」。终端执行：
   ```bash
   adb devices -l
   ```
   确认列表里出现了真实手机的 `<真机序列号>`（不能只有 `emulator-5554`）。
2. 建立 USB 反向端口转发，让真机通过数据线直接访问电脑上的 `127.0.0.1:18080`（无需折腾局域网防火墙）：
   ```bash
   adb -s <真机序列号> reverse tcp:18080 tcp:18080
   ```

#### 1.2 临时从服务器读取 AI Key 到当前终端内存，启动本机 API 与后台
1. 确认本机 MySQL（已执行到 `011`）和 Redis 已正常启动。
2. 在一个**专用的独立终端窗口**里，通过 SSH 从生产服务器运行中的 API 容器（或生产环境配置）把 AI 环境变量直接读取到当前会话内存中，**只做布尔值非空检查，绝不打印密钥明文**：
   - PowerShell 示例（根据服务器实际容器名替换 `<容器名>`，或从对应环境变量读取）：
     ```powershell
     $env:DEEPSEEK_API_KEY = (ssh root@simon996.com "docker exec <容器名> printenv DEEPSEEK_API_KEY").Trim()
     $env:TENCENT_ASR_SECRET_ID = (ssh root@simon996.com "docker exec <容器名> printenv TENCENT_ASR_SECRET_ID").Trim()
     $env:TENCENT_ASR_SECRET_KEY = (ssh root@simon996.com "docker exec <容器名> printenv TENCENT_ASR_SECRET_KEY").Trim()
     # 若服务器单独配了 OCR 密钥，也一并读取（未单独配置时后端会自动复用 ASR 密钥）：
     $env:TENCENT_OCR_SECRET_ID = (ssh root@simon996.com "docker exec <容器名> printenv TENCENT_OCR_SECRET_ID 2>/dev/null || true").Trim()
     $env:TENCENT_OCR_SECRET_KEY = (ssh root@simon996.com "docker exec <容器名> printenv TENCENT_OCR_SECRET_KEY 2>/dev/null || true").Trim()

     # 只校验是否非空，严禁 echo/Write-Output 打印明文
     "DEEPSEEK=$([bool]$env:DEEPSEEK_API_KEY) ASR_ID=$([bool]$env:TENCENT_ASR_SECRET_ID) ASR_KEY=$([bool]$env:TENCENT_ASR_SECRET_KEY)"
     ```
   - bash 示例（如在 Git Bash / WSL 中操作）：
     ```bash
     export DEEPSEEK_API_KEY="$(ssh root@simon996.com "docker exec <容器名> printenv DEEPSEEK_API_KEY" | tr -d '\r\n')"
     export TENCENT_ASR_SECRET_ID="$(ssh root@simon996.com "docker exec <容器名> printenv TENCENT_ASR_SECRET_ID" | tr -d '\r\n')"
     export TENCENT_ASR_SECRET_KEY="$(ssh root@simon996.com "docker exec <容器名> printenv TENCENT_ASR_SECRET_KEY" | tr -d '\r\n')"
     export TENCENT_OCR_SECRET_ID="$(ssh root@simon996.com "docker exec <容器名> printenv TENCENT_OCR_SECRET_ID 2>/dev/null || true" | tr -d '\r\n')"
     export TENCENT_OCR_SECRET_KEY="$(ssh root@simon996.com "docker exec <容器名> printenv TENCENT_OCR_SECRET_KEY 2>/dev/null || true" | tr -d '\r\n')"

     test -n "$DEEPSEEK_API_KEY" && test -n "$TENCENT_ASR_SECRET_ID" && test -n "$TENCENT_ASR_SECRET_KEY" && echo "AI keys loaded in memory"
     ```
3. 在**同一个终端窗口**内启动本机后端 API，并确认健康：
   ```bash
   cd simon-ledger-api
   mvn spring-boot:run
   ```
   另开一个普通终端验证本机 API 已启动：
   ```bash
   curl -sS http://127.0.0.1:18080/api/health
   ```
4. 如需在后台给测试账号开 AI 白名单、看今日用量与测全局熔断，另开终端启动本机管理后台（默认连本机或配置 `VITE_API_BASE_URL=http://127.0.0.1:18080`）：
   ```bash
   cd simon-ledger-admin
   npm run dev
   ```

#### 1.3 构建「R5 真机连本机测试用」全量 APK 并安装
1. 确认 `simon_ledger_flutter/android/key.properties` 文件存在且配置了正式签名密钥（缺失时 release 构建会主动报错阻断）。
2. 构建**全量通用 APK**（不加 `--split-per-abi`）并装到真机：
   ```bash
   cd simon_ledger_flutter
   flutter build apk --release --dart-define=API_BASE_URL=http://127.0.0.1:18080
   adb -s <真机序列号> install -r build/app/outputs/flutter-apk/app-release.apk
   ```
   > ⚠️ **重要提醒**：这个包打了 `--dart-define=API_BASE_URL=http://127.0.0.1:18080`，**仅用于本机联调 R5 验收，绝对不能对外分发！** R5 测完后必须在第 3 步重新构建不带该参数的最终正式全量包。

### 2. 真机 + AI 逐项打卡清单

| 编号 | 测试项目 | 操作与期望结果 | 完成打勾 |
|---|---|---|---|
| **R5.1** | 真机屏幕与性能 | 滑动记账/统计/账本列表玻璃模糊流畅不掉帧；底部手势条不遮挡底栏和「退出登录」；手机系统字体调大一档无文字裁切溢出 | `[x]` 2026-12-02：Xiaomi 17 Pro 正常字体与 `1.15` 大字体均通过；标题、币种按钮、底栏完整 |
| **R5.2** | 深色模式逐页巡检 | 我的 → 外观设置 → 切换「深色」，巡检引导页、记账、账本列表、详情、统计、冲突中心、各类弹窗，无白底白字或黑底黑字，状态栏图标清晰 | `[x]` 2026-12-02：深色 + `1.15` 字体巡检账本列表、详情、统计、记账通过 |
| **R5.3** | 多币种 + 参考汇率 + 非均摊 | 新建「日本行」主币种选 `JPY`，点「获取参考汇率」成功填充；再添加 `HKD`；记一笔「按金额」或「按份数」分摊，保存后总支出/结算分毫不差 | `[x]` 2026-12-02：JPY 账本、HKD 加入、EXACT 600/400 与多人分摊均通过 |
| **R5.4** | 断网记账 → 联网自动同步 | 打开飞行模式记 1 笔支出（立即成功并显示待同步），关闭飞行模式后自动同步上云，另一台设备刷新可见 | `[x]` 2026-12-02：飞行模式保存、待同步、联网自动同步、另一设备可见 |
| **R5.5** | 成员治理与退群/踢人 | 群主移除一名成员后，该成员手里原有的旧邀请链接立刻失效；测试群主转让后原群主可正常退出账本；验证 `viewer` 成员既看不到编辑按钮、强行调接口也会报 403 | `[x]` 2026-12-02：viewer 无编辑入口且 API 403；移除成员旧邀请失效；转让群主后原群主退出成功 |
| **R5.6** | 冲突解决中心 | 两台设备断网同时修改同一笔流水，先后联网触发 409 冲突，进冲突中心选「使用云端」或「保留本机」，列表与统计立即刷新正确 | `[x]` 2026-12-02：双端离线修改 11/12，恢复联网后 409、冲突中心选择多端版本、列表与统计刷新通过 |
| **R5.7** | AI 文字 + 语音 + 小票 OCR（临时借用服务器密钥 + 本机后台开白名单） | 后台给测试号开 AI 白名单后：输入 `昨天打车两百五，吃饭180，我付的` 准确识别 `250` 和 `180`；按住录音说完转写成功；拍一张小票/选相册账单图 OCR 成功进草稿队列；默认中英文，勾选「小众语言」后识别泰语等小票；在管理后台看到今日用量上升，打开「全局熔断开关」后 App 提示维护中、关闭后恢复 | `[x]` 2026-12-02 最新 `master` 真机通过：默认中文小票 `JPY 46` / 餐饮；勾选小众语言后泰语小票 `THB 450` / 餐饮；信息弹窗、跨重启持久化正常；文字/语音/白名单/用量/熔断通过 |

### 3. R5 收尾清理、重打最终正式全量 APK 并更新文档（进入 R6 前必做！）

1. **清理临时密钥与进程**：
   - 在运行本机 `simon-ledger-api` 的终端按 `Ctrl+C` 停止后端，并**直接关闭那个加载了临时 AI Key 环境变量的终端窗口**，确保内存中无密钥残留；
   - 分别检查三个仓库 `git status -sb`，确认没有任何密钥文件或临时配置落盘。
2. **移除 USB 端口转发**：
   ```bash
   adb -s <真机序列号> reverse --remove-all
   ```
3. **重新构建最终对外发布的正式全量通用 APK**（**不带** `--dart-define=API_BASE_URL`，**不拆 ABI**，默认指向 `https://ledger-api.simon996.com`）：
   ```bash
   cd simon_ledger_flutter
   flutter build apk --release
   ```
   确认 `simon_ledger_flutter/build/app/outputs/flutter-apk/app-release.apk` 已重新生成且签名 SHA-256 与 `web/.well-known/assetlinks.json` 一致。
4. **更新并提交验证文档**：把真机型号、系统版本和 `R5.1`–`R5.7` 实测结果更新到：
   - 根目录 `android-verification/README.md`
   - `simon_ledger_flutter/docs/b2-smoke-evidence.md`
   - 本手册顶部状态栏与执行记录

   然后在 `simon_ledger_flutter` 提交并推送文档更新（`docs: update physical android verification results`），确认三仓干净后再进入 `R6`。

---

## 任务 R6（正式上线 SOP）：严格按顺序部署，绝对不能颠倒

> ⚠️ **发版顺序铁律**：`1. 数据库 SQL → 2. 后端 API → 3. 管理后台 → 4. Flutter Web → 5. 分发 Android APK`  
> 新版代码依赖新数据库列，如果先发后端再改表，接口会直接报错！

### 步骤 1：数据库备份与 SQL 迁移（极易踩坑！）

1. **先做完整备份**（哪怕只改两个字段也必须先备份）：
   ```bash
   mysqldump -h <数据库地址> -u <用户名> -p --single-transaction simon_ledger > simon_ledger_backup_$(date +%F_%H%M).sql
   ```
2. **登录 MySQL 检查当前表结构到底执行到了哪一版**：
   ```sql
   USE simon_ledger;
   SHOW COLUMNS FROM ledger;
   SHOW COLUMNS FROM ledger_transaction;
   ```
3. **对照下表，缺哪个字段就按编号从低到高补跑哪份 SQL**（都在 `simon-ledger-api/sql/` 目录）：

   | SQL 文件名 | 判断是否已执行（看 `SHOW COLUMNS` 结果） | 特殊注意事项 |
   |---|---|---|
   | `008_add_currency_rates_to_cny.sql` | `ledger` 表是否有 `currency_rates_to_cny` 列 | 无，没有就执行 |
   | `009_add_transaction_date_precision.sql` | `ledger_transaction` 表是否有 `date_precision` 列 | **执行前先在只读查询中跑一遍 `sql/audit_bookkeeping_legacy_rows.sql`**，确认历史脏数据情况后再执行 `009` |
   | `010_add_transaction_split_mode.sql` | `ledger_transaction` 表是否有 `split_mode` 列 | **重要！很多人容易只执行 `011` 漏掉 `010`，务必核对 `split_mode` 列是否存在！** |
   | `011_add_ledger_categories.sql` | `ledger` 表是否有 `custom_categories` 列 | 没有就执行 |

4. 再执行一次 `SHOW COLUMNS FROM ledger;` 和 `SHOW COLUMNS FROM ledger_transaction;`，确认上述 4 个字段全部存在。

---

### 步骤 2：部署后端 `simon-ledger-api`

1. 核对生产 `application-prod.yml` 与容器环境变量：
   - `LEDGER_AUTH_TRUSTED_PROXIES`：如 API 在 Docker 中且由宿主机 Nginx 转发，务必加上 Nginx / Docker 网桥网段（例如 `127.0.0.1/32,::1/128,172.16.0.0/12`）。
   - `DEEPSEEK_API_KEY`、`TENCENT_ASR_SECRET_ID`、`TENCENT_ASR_SECRET_KEY`（如 OCR 用独立密钥则加 `TENCENT_OCR_SECRET_ID`、`TENCENT_OCR_SECRET_KEY`）。
   - 核对生产入口 Nginx 对 API 的反代配置包含 `proxy_set_header X-Real-IP $remote_addr;`。
2. 构建并部署后端镜像/Jar（使用 `--spring.profiles.active=prod` 启动）。
3. **上线后立即验收**：
   ```bash
   curl -sS https://ledger-api.simon996.com/api/health
   ```
   确认返回正常，MySQL、Redis 及健康状态均无报错。

---

### 步骤 3：部署管理后台 `simon-ledger-admin`

1. 先本地跑一遍门禁检查：
   ```bash
   cd simon-ledger-admin
   npm run lint && npm test && npm run build
   ```
2. 确认无误后使用根目录脚本部署（注意查看脚本开头变量是否符合当前服务器配置）：
   ```bash
   bash deploy_admin.sh
   ```
3. 浏览器打开管理后台登录验证：
   - 用户列表可按「全部 / 已授权 AI / 未授权」筛选；
   - 授权/撤销 AI 弹出二次确认框；
   - `joinedCount` 显示准确；
   - 仪表盘可见「AI 服务用量与熔断」卡片，审计日志中文动作与 IP 显示正常。

---

### 步骤 4：部署 Flutter Web

1. 在 `simon_ledger_flutter` 构建发布包，并**必须使用仓库内 `Dockerfile` 和 `nginx.conf` 构建 Docker 镜像**（`Dockerfile` 会自动执行 `__WEB_BUILD_ID__` 占位符替换以及 `.br` 预压缩；**绝不能把裸 `build/web` 直接拷进旧版 Nginx 容器**）：
   ```bash
   cd simon_ledger_flutter
   flutter build web --release
   docker build -t simon-ledger-web:release .
   ```
2. 部署容器后，**务必用下面几条 `curl` 命令验收关键配置**：
   ```bash
   # 1. 验证核心入口文件禁止缓存（响应头必须看到 Cache-Control: no-cache, no-store, must-revalidate）
   curl -I https://ledger.simon996.com/flutter_bootstrap.js
   curl -I https://ledger.simon996.com/index.html

   # 2. 验证 Brotli 预压缩与字体响应类型（响应头应包含 Content-Encoding: br，字体 Content-Type 为 font/otf）
   curl -I -H "Accept-Encoding: br" https://ledger.simon996.com/main.dart.js
   curl -I -H "Accept-Encoding: br" https://ledger.simon996.com/assets/fonts/NotoSansSC-Regular.otf

   # 3. 验证 Android App Links 文件直出 200 JSON（绝不能返回 301/302 或 404）
   curl -i https://ledger.simon996.com/.well-known/assetlinks.json
   ```
   核对 `assetlinks.json` 里的 `sha256_cert_fingerprints` 与正式 APK 签名证书指纹一致（可用 `keytool -list -v -keystore <你的keystore文件>` 核对）。

---

### 步骤 5：分发 Android 正式 APK

1. 使用任务 `R5` 第 3 步重新构建好的**最终正式全量通用 APK**（`simon_ledger_flutter/build/app/outputs/flutter-apk/app-release.apk`，**不带** `--dart-define=API_BASE_URL`，**不加** `--split-per-abi`），先通过 `adb -s <真机序列号> install -r simon_ledger_flutter/build/app/outputs/flutter-apk/app-release.apk` 覆盖掉真机上 R5 连本机测试的包。
2. 装到手机上做最后 2 分钟联网回归：
   - 打开 App 查看「我的」或关于信息确认版本号为 `2.1.0+12`；
   - 在微信或浏览器里点击一条 `https://ledger.simon996.com/invite/{code}` 邀请链接，验证能直接唤起 Simon Ledger App 打开邀请确认页；
   - 用正式账号登录、新建一条云端测试流水并删除，确认线上 API 读写无报错，确认无误后再把该全量 APK 发给亲友。

---

## 应急止血与回滚备忘

- **如果发现有人异常狂刷 AI 额度**：立刻登录管理后台 → 打开「AI 服务熔断开关」，1 秒内全局暂停 AI 接口，不影响正常手工记账。
- **如果用户反馈 Web 打开还是旧页面**：先跑 `curl -I https://ledger.simon996.com/flutter_bootstrap.js` 检查最外层域名 Nginx（如果有再套一层反代）是否覆盖加了缓存头。
- **如果新版 API 出现严重线上故障**：可以直接切回上一版后端镜像；本次新增的 `010`（`split_mode` 默认 `'EQUAL'`）和 `011`（`custom_categories` 可空 `NULL`）均为向后兼容列，老版 API 仍能正常运行（但已写入非均摊或共享分类的新数据需等修复版重新上线后生效）。
