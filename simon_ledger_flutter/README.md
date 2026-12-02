# Simon Ledger Flutter

Simon Ledger 的多端客户端，支持 Android、iOS 和 Web。应用定位是本地优先的多人账本：用户可以不登录直接记账，也可以登录后把账本同步到云端并邀请其他成员协作。

## 核心能力

- 本地账本：未登录时也能创建账本、维护参与人、记录收入和支出。
- 云端协作：登录后使用远端 API，同步账本、参与人和流水。
- 离线优先：写操作先落本地缓存，网络恢复后由同步协调器自动上传。
- 多人分摊：账本成员和账本参与人分离，支持未注册人员作为分摊对象。
- 代付结算：支出可选择共同钱包或指定参与人垫付，并在统计中计算应收应付。
- 统计分析：支持账本、分类、人员结余和展示币种切换。
- 分享邀请：已同步账本可生成邀请码/邀请链接，支持 Web 路由、移动端深链和剪贴板识别。
- 图片分享：可生成账本概览图或长图，移动端保存到相册，Web 下载 PNG。

## 技术栈

- Flutter 3 / Dart 3.11
- Riverpod：状态管理和依赖注入
- shared_preferences：跨端本地缓存
- Dio：HTTP 客户端
- fl_chart：统计图表
- screenshot：分享图片生成
- connectivity_plus / app_links：网络恢复和邀请链接接入

## 目录结构

```text
lib/
  app.dart                         # MaterialApp、路由、全局同步触发
  main.dart                        # 初始化本地数据库并启动 ProviderScope
  core/
    common/                        # 平台能力适配：相册、图片保存等
    config/                        # 头像等统一配置
    database/                      # shared_preferences 本地数据层
    di/                            # Riverpod 依赖注入
    models/                        # Ledger、Person、TransactionRecord 等
    network/                       # Dio、Token、API 响应和错误处理
    preferences/                   # 本地偏好和资料缓存
    repositories/                  # 本地/远端仓库实现
    services/                      # 同步、导入、邀请链接、资料同步
  features/
    auth/                          # 我的、登录注册、同步中心
    home/                          # 四个主 Tab 容器
    ledgers/                       # 账本列表、详情、邀请、分享图
    onboarding/                    # 首次使用引导
    people_pool/                   # 参与人编辑
    statistics/                    # 统计页
    transactions/                  # 记账、编辑流水、流水详情
```

## 数据与同步原则

本地数据存储在 `shared_preferences` 中：

```text
local_store.people.v1
local_store.ledgers.v1
local_store.transactions.v1
```

Repository 会根据 token 自动切换：

- 无有效 token：使用 `LocalLedgerRepository`、`LocalPersonRepository`、`LocalTransactionRepository`。
- 有有效 token：使用 `Remote*Repository`，但仍优先写本地缓存，再尝试同步云端。

本地临时 UUID 与远端 UUID 的映射统一由 `SyncIdentityResolver` 维护。不要在业务代码里自行猜测或拼接远端 UUID。

## API 地址

默认 API：

```text
https://ledger-api.simon996.com
```

构建时可覆盖：

```bash
flutter build web --dart-define=API_BASE_URL=https://example.com
```

## 本地开发

```bash
flutter pub get
flutter analyze
flutter test
flutter run
```

Web 调试：

```bash
flutter run -d chrome --dart-define=API_BASE_URL=http://localhost:18080
```

## 构建

```bash
flutter build apk --debug
flutter build web --release --no-web-resources-cdn
flutter build ios --no-codesign
```

Android 正式发布需要将 `android/key.properties.example` 复制为被 Git 忽略的 `android/key.properties`，填写现有发布密钥路径及密码。release 构建缺少完整签名配置会明确失败；debug 构建继续使用调试签名。App Links 的发布证书指纹须与该密钥一致。不要把密钥或真实密码提交到 Git。

当前 Flutter SDK 的 iOS 最低目标版本为 15.0。可用 `flutter build ios --simulator --no-codesign` 验证模拟器构建；真机录音权限、音频格式、深链与系统键盘仍需在设备上验收。

部署多币种手动汇率版本前，先部署已执行 `008_add_currency_rates_to_cny.sql` 的新版 API。流水保留原币金额，修改基础币种及手动汇率会重算历史统计；缺失汇率需在账本编辑页补充。

Web 构建产物需要通过 HTTP 服务或 nginx 部署，不能直接双击 `build/web/index.html`。

Web 使用 `--no-web-resources-cdn` 把 CanvasKit 和主包放在同一域名下交付。`Dockerfile` 会同时复制仓库内的 `nginx.conf`，由它负责 gzip（含 `application/wasm`）、启动文件 `no-cache` 重验证、缺失资源返回 404，以及 `/invite/<code>` 等客户端路由回退到 `index.html`。部署时不要替换这份 nginx 配置，也不要把构建改回默认的 gstatic CanvasKit。

## 文档

- [产品功能说明](docs/product-features.md)
- [项目接手说明](docs/project-handoff.md)
- [UI 方向](docs/ui-direction.md)
- [账本邀请功能](docs/ledger-invite-feature.md)
- [邀请链接部署](docs/invite-link-deployment.md)
- [图片头像选项待做项](docs/custom-avatar-image-todo.md)

## Git

- Remote: `git@github.com:simon-996/simon_ledger_flutter.git`
- Default branch: `master`
- Commit message style: `feat: ...`、`fix: ...`、`docs: ...`

提交前请检查工作区，避免误提交本地配置、构建产物或他人未提交修改。
