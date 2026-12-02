# Web 首开与白屏优化验证记录（2026-12-01）

## 结论

- 两项必做改动已完成并分别提交：`3b76e91` 启动页加载/失败/重试，`4e0f7d1` CanvasKit 同域压缩交付。内联 bootstrap 实测慢 44 ms，已恢复外链，未提交。
- 启动页在 bootstrap、主包、引擎和本地存储失败时都有可见提示与重试；主包或引擎拦截解除后可从原路径重试，邀请深链接参数保持不变。
- 同域 gzip 的 Chromium WASM 传输 2,063,526 B，是同环境 gstatic CDN 样本 1,556,768 B 的 1.33 倍，超过设计 1.2 倍门槛；按要求保留结果、不回退外部 CDN，是否接受由负责人决定。
- 直连冷开交替对照候选 1,616 ms、基线 1,868.5 ms（候选快 13.5%）；但合并全部样本候选比基线慢 2.8%，处于噪声范围，不能作为稳定收益。代理冷开慢 282 ms，1 Mbps 冷开慢 5.56 s，均来自 WASM 体积差。
- 服务器隔离预发布容器通过冷开、刷新、主包/引擎拦截重试和响应头验证；生产 18081 未改动，预发布容器、镜像和上传包已清理。本地同地址从基线切候选再切回基线可正常启动。
- 字体仍从 gstatic 加载；阻断字体时中文标签不可见，属既有依赖，本次未改。

## 环境与提交

- 工作树：`D:\workplace\projects\simon-ledger\simon_ledger_flutter\.worktrees\web-startup-optimization`
- 分支：`feat/web-startup-optimization`，基线 `3bda54e`
- 提交：`3b76e916579745d60e8232f6310655e7d1cca718`、`4e0f7d13420caef1bf76358ddaeb614b8018bc44`
- Flutter 3.47.5 / Dart 3.13.4；Chrome 158.0.8127.38（headless=new，SwiftShader）；Node v22.23.2；Docker 29.5.3
- 测量脚本与原始 JSON/截图：`D:\workplace\projects\simon-ledger\.tmp\web-startup\`（未入库）
- 首帧口径：导航前注入监听，记录 `performance.now()` 下的 `flutter-first-frame`；冷开每次使用全新 Chrome profile，刷新保留缓存后 `Page.reload`。

## 基线

| 场景 | 样本（ms） | 中位 | 最慢 |
| --- | --- | --- | --- |
| 直连冷开，未压缩 JS | 1183, 1333, 1446, 1747, 1896 | 1446 | 1896 |
| 直连刷新 | 419, 440, 465, 470, 662 | 465 | 662 |
| 代理冷开 | 1855, 2209, 2400, 2520, 3622 | 2400 | 3622 |
| 生产口径直连冷开（JS gzip） | 1358, 1395, 1575, 1947, 1981 | 1575 | 1981 |
| 生产口径直连刷新 | 377, 419, 457, 471, 591 | 457 | 591 |
| 生产口径代理冷开 | 1864, 1941, 1975, 2310, 3175 | 1975 | 3175 |
| 生产口径代理刷新 | 349, 217, 197, 241, 391 | 241 | 391 |
| 生产口径 1 Mbps/150 ms 冷开 | 25524, 25555, 25577, 25669, 25685 | 25577 | 25685 |
| 生产口径 1 Mbps/150 ms 刷新 | 540, 449, 431, 464, 367 | 449 | 540 |

基线产物 `main.dart.js` 4,839,861 B；本地 `canvaskit/chromium/canvaskit.wasm` 5,428,806 B 未使用，实际走 gstatic CDN 的 1,556,768 B brotli 副本。

基线容器响应头：`flutter_bootstrap.js`、`main.dart.js` 均为 `Cache-Control: max-age=2592000, public`；缺失 WASM 返回 200 + `text/html`；`/` 无 `Vary`、未压缩。线上只读检查：根 HTML `no-cache`，WASM `application/wasm` 5,428,806 B 无 `Content-Encoding`，`main.dart.js` 约 1.53 MB gzip 但同时返回 `max-age=2592000`、`public`、`no-cache` 三条冲突缓存指令。

基线资源阻断：阻断 `flutter_bootstrap.js`、`main.dart.js`、`canvaskit.wasm` 均超过 12 s 无首帧，页面全空、无提示；WASM 阻断控制台为 `Uncaught (in promise) TypeError: Failed to fetch`。

## 任务 1：启动页加载状态与失败重试

| 用例 | 结果 |
| --- | --- |
| 正常打开 `/` | 首帧前 227 ms 出现「正在打开账本…」，首帧 1,481 ms 后移除，随后无启动层 |
| 阻断 `flutter_bootstrap.js` | `failed:bootstrap`，「暂时无法打开账本」+ 重试 |
| 阻断 `main.dart.js` | `failed:bootstrap`，同样失败提示；入口是否已开始由 `script[src*=main.dart.js]` 区分 |
| 阻断 `canvaskit.wasm` | `failed:engine`，失败提示；不再误标为 bootstrap |
| 阻断 gstatic 字体 | 首帧 880 ms，无失败提示；但中文标签不可见，说明没有本地中文字体回退 |
| 1 Mbps/150 ms | 8.3 s 切「加载时间较长」并显示重试；54.7 s 迟到首帧自动接管，无需刷新 |
| 邀请页阻断主包后解除 | 键盘激活重试，路径和 query 保持 `/invite/ABCD1234?from=startup-check`，首帧 864 ms |
| 注入 `Storage.prototype.setItem` 抛错 | 1,839 ms 显示失败提示，标记 `failed:storage`，控制台保留原始异常栈；撤销注入后重试首帧 315 ms |
| 注入的本地存储恢复后再重试 | 正常进入应用，未清除本地数据 |
| 首帧后从控制台抛普通错误 | 不重新显示启动提示 |

任务 1 提交 `fix(web): show loading and recovery during startup`，6 个文件、397 行新增、8 行删除。

## 任务 2：CanvasKit 同域压缩、缓存与路由

候选镜像 `simon-ledger-web:startup-candidate` digest `sha256:4c3ac423595165ff6bb0d6290a5f893e2c8c434be050a53910d7024ac875d0c5`，本地容器 18766；预发布服务器镜像 digest `sha256:3f5353441bbdd546aeec4f45bb63e151c800f8aaf3b8e182a33450a869b98812`。

| 路径 | 状态 | 关键头 |
| --- | --- | --- |
| `/` | 200 | `no-cache`，gzip，`Vary: Accept-Encoding` |
| `/flutter_bootstrap.js` | 200 | `no-cache`，gzip，`Vary` |
| `/main.dart.js` | 200 | `no-cache`，gzip，`Vary` |
| `/canvaskit/chromium/canvaskit.wasm` | 200 | `application/wasm`，`no-cache`，gzip，`Vary` |
| `/canvaskit/__missing__.wasm` | 404 | 不再回退 HTML |
| `/assets/__missing__.woff2` | 404 | — |
| `/invite/ABCD1234?from=startup-check` | 200 | `text/html`，深链接回退 |
| `/account` | 200 | `text/html` |
| `/.well-known/assetlinks.json` | 200 | `no-cache` 语义保持 |
| `/assets/fonts/…`、`/icons/…` | 200 | 7 天缓存 |

`ETag` 条件请求：`main.dart.js` 与 `canvaskit.wasm` 第二次 GET 均返回 304；浏览器刷新时两者 `transferSize` 为 208–300 B，`encodedBodySize` 为缓存体大小。

传输量：

| 资源 | 基线 | 候选 | 对比 |
| --- | --- | --- | --- |
| `main.dart.js` | 1,358,040 B gzip（生产口径） | 1,358,014 B gzip | 基本一致 |
| Chromium WASM | 1,556,768 B brotli（gstatic CDN） | 2,063,526 B gzip（同域） | 1.33 倍，超过 1.2 倍门槛 |
| Chromium WASM identity | 5,428,806 B | 5,428,806 B | 未压缩仅作核对 |

离线压缩实测：gzip 9 为 2,080,477 B，brotli 9 为 1,774,419 B（1.14 倍），brotli 11 为 1,540,529 B（约等于 CDN 样本）。官方 nginx 镜像与线上外层 OpenResty 都无 brotli 模块，只有 `gzip_static`，因此本次无法在 nginx 侧直接补 brotli。

首帧对比（候选容器与基线生产口径容器，单位 ms）：

| 场景 | 基线中位/最慢 | 候选中位/最慢 | 差值 |
| --- | --- | --- | --- |
| 直连冷开首组 5 次 | 1709 / 1842 | 1767 / 2466 | +58 ms（+3.4%） |
| 直连冷开补测 7 次 | — | 1618 / 1809 | — |
| 直连冷开交替 6 组 | 1868.5 / 1966 | 1616 / 2069 | -252.5 ms（-13.5%） |
| 直连刷新 5 次 | 457 / 591 | 479 / 976 | +22 ms；主包与 WASM 走 304 |
| 代理冷开 5 次 | 1975 / 3175 | 2257 / 2460 | +282 ms（+14.3%），最慢值反而更低 |
| 代理刷新 5 次 | 241 / 391 | 222 / 295 | -19 ms |
| 1 Mbps 冷开 5 次 | 25577 / 25685 | 31140 / 31425 | +5,563 ms（+21.7%） |
| 1 Mbps 刷新 5 次 | 449 / 540 | 797 / 1072 | +348 ms，候选需 304 重新验证 |

直连冷开合并全部样本（候选 12 次中位 1,688.5，基线 10 次中位 1,642）候选慢 2.8%。交替对照是唯一同时段控制，结果显示候选更快；但单组与合并结果不一致，说明机器漂移明显，不能承诺直连稳定收益。代理与限速的回退由同域 WASM 比 CDN brotli 多约 0.5 MB 直接导致。

候选浏览器打开 `useLocalCanvasKit=true`，WASM 请求指向 `http://127.0.0.1:18766/canvaskit/chromium/canvaskit.wasm`，未再请求 gstatic 引擎；中文在字体正常加载时显示正常。

任务 2 提交 `perf(web): serve compressed startup assets from the app origin`（`nginx.conf`、`README.md`）。

## 任务 3：内联启动脚本实测

外链版 5 次冷开记录 bootstrap 发起/结束、主包发起与 prologue 间隔，gap 中位 443 ms，`mainStart` 中位 177 ms，首帧中位 902 ms。

将 `web/index.html` 改为内联 `{{flutter_bootstrap_js}}` 后，5 次冷开首帧 1324, 946, 986, 893, 879，中位 946 ms；主包 `mainStart` 中位 189 ms。5 组交替对比外链 902 ms、内联 946 ms，内联慢约 44 ms。

按计划恢复任务 2 外链方案，`git checkout -- web/index.html`，内联改动未提交；临时容器 18769 已删除。

## 体积报告与拆分决定

Web 不支持 `flutter build web --analyze-size`，`main.dart.js.map` 也没有 `sourcesContent`，因此没有逐模块的编译体积。使用 `--source-maps` 构建后，按 source map 中实际参与编译的 Dart 源文件，按包/功能目录汇总源码字节（未含 Flutter SDK，Flutter framework 路径在本机不可解析）。这不是编译体积，只用于判断模块相对量级。

编译产物：`main.dart.js` 4,840,020 B raw；gzip 9 为 1,348,170 B，brotli 11 为 1,020,688 B。构建目录 49.92 MB / 312 个文件，包含全部 CanvasKit 变体（chromium WASM 5,428,806 B、canvaskit WASM 7,284,602 B、skwasm 等），运行时只请求 chromium 变体。

可解析源码 3.95 MB（772 个文件）：

| 模块 | 源码 | 占比 |
| --- | --- | --- |
| `app/core` | 476.1 KB | 12.1% |
| `pkg:fl_chart` | 401.8 KB | 10.2% |
| `pkg:intl` | 364.8 KB | 9.2% |
| `app/features/transactions` | 331.7 KB | 8.4% |
| `pkg:jovial_svg` | 325.0 KB | 8.2% |
| `app/features/ledgers` | 280.5 KB | 7.1% |
| `pkg:riverpod` | 279.2 KB | 7.1% |
| `pkg:vector_math` | 235.8 KB | 6.0% |
| `pkg:characters` | 169.8 KB | 4.3% |
| `app/features/auth` | 98.9 KB | 2.5% |
| `app/features/statistics` | 68.8 KB | 1.7% |

应用自身源码约 1.36 MB（34%），包源码约 2.58 MB（66%）。`fl_chart` 只在 `statistics_tab.dart` 使用；`country_flags`/`jovial_svg` 位于 `core/widgets/currency_widgets.dart`，接近首屏，不能简单延后。

决定：本次不拆分主包。理由是非首屏候选只有图表；`app/core`、交易、账本、登录都参与首屏；没有可信的编译体积；限速回退主要来自 WASM 2.06 MB，拆图表无法解决；Flutter Web 的 deferred import 会新增异步 JS 请求，且与 `--web-content-hash` 不兼容。若后续首帧仍由主包拖慢，另立“图表按需加载”实验，用同一首帧口径验证。

## 预发布验证与回退

服务器 `ali` 没有独立预发布站点，生产由 1Panel OpenResty 反代到 18081。为不改生产，采用隔离容器：打包 `D:\workplace\projects\simon-ledger\.tmp\web-prerelease.tar.gz`（16,465,629 B）上传到 `ali:/tmp`，构建 `simon-ledger-web:pr-4e0f7d1`，运行 `simon-ledger-web-prerelease` 于 `127.0.0.1:18083:80`，`nginx -t` 通过；SSH 隧道 18771→18083 做浏览器验收。

预发布响应头与本地候选一致：根 gzip + `no-cache` 10,596 B；WASM `application/wasm`、`no-cache`、`Vary`，gzip 传输 2,062,566 B；`main.dart.js` gzip 1,357,272 B；缺失 WASM 404；`/invite/...` 200 HTML。

| 预发布浏览器用例 | 结果 |
| --- | --- |
| 冷开 5 次 | 8078, 8180, 8352, 8591, 8243；中位 8243，最慢 8591 |
| 普通刷新 5 次 | 508, 294, 397, 687, 381；中位 397，最慢 687 |
| 正常首帧提示 | 205–228 ms 出现「正在打开账本…」，首帧后移除；一次样本 8 s 切「加载时间较长」后 8.35 s 首帧 |
| 阻断主包后解除 | 显示「暂时无法打开账本」，键盘重试保留 `/invite/ABCD1234?from=startup-check`，首帧 10,638.5 ms |
| 阻断 WASM 后解除 | 显示失败提示，重试后首帧 10,726.1 ms |
| 邀请深链接 | 重试后仍渲染邀请页并显示应用内「读取邀请失败」（测试码不兑换，属预期） |
| 窄视口 390×844 | 首帧 8,473 ms，引导页布局正常；仅 Chromium 视口模拟 |

预发布绝对时间包含公网 SSH 隧道和服务器带宽，不能与本地容器数字直接比较；它只证明真实镜像、真实 nginx 配置和启动交互可用。

回退：

- 本地同地址 18770 保留浏览器缓存切换：基线首载 `startupApi=false`、`useLocalCanvasKit=false`、首帧 1,055 ms；切候选普通刷新 `startupApi=true` 但 `useLocalCanvasKit=false`、WASM 仍走 gstatic、首帧 313 ms；强制刷新后 `useLocalCanvasKit=true`、主包/WASM 本地 gzip、首帧 674 ms；切回基线普通刷新 `startupApi=false`、首帧 326 ms，可正常启动。
- 服务器预发布删除后，生产 18081 前后均为 200（HTML 1,652 B）；生产容器 `simon_ledger-web` 未重建、未改配置。
- 清理完成：服务器容器 `simon-ledger-web-prerelease`、镜像 `simon-ledger-web:pr-4e0f7d1`、`/tmp/prerelease` 与上传 tar 已删除；本地 `ledger-web-startup-{baseline,candidate,baseline-gzip,task1}` 已停止；SSH 隧道已关闭。

## 最终校验

- `flutter analyze --no-fatal-infos`：No issues found。
- `flutter test --no-pub --concurrency=2`：560 项通过，exit 0。
- `flutter build web --release --no-pub --no-web-resources-cdn`：成功（78.7 s）；随后为体积报告执行一次 `--source-maps` 构建，产物 `index.html` 10,596 B、`main.dart.js` 4,840,020 B。
- `git diff --check`：无空白错误（提交前执行）。
- 任务 1、2 的 `pubspec.lock` 与桌面 generated plugin registrant 变化已还原，未纳入提交。

## 待验与发布前注意

1. **WASM 体积门槛未达**：同域 gzip 2.06 MB 是 CDN 样本的 1.33 倍，1 Mbps 冷开慢 5.56 s。可选：接受该差距；或在发布前给 nginx/外层补 brotli 模块并预压缩；或回退外部 CDN。生产发布前需负责人决定。
2. **旧缓存切换**：基线给启动文件 30 天缓存，保留缓存普通刷新时仍会用旧 bootstrap/主包，只有强刷才到候选。上线需要统一清缓存/要求强刷一次，或后续给启动文件加版本参数；否则会出现新旧混合。
3. **外层代理未验候选穿透**：没有独立预发布域名，无法在不改生产 OpenResty 的前提下验证外层对候选 `Content-Encoding`、`Vary`、404 的透传。线上基线头已知根 `no-cache`、WASM 无压缩、主包 gzip 但缓存指令冲突。
4. **字体依赖**：候选仍请求 gstatic 中文字体；阻断字体时中文标签不可见，说明无本地回退。此为既有行为，建议另立字体本地化事项。
5. **移动实机未测**：只有 Chromium 390×844 视口模拟，没有实际支持的移动浏览器/真机。
6. **直连收益不确定**：交替对照较快，合并样本略慢，不能作为发布收益承诺。
7. **生产发布未执行**：等负责人确认发布时间与方式。

## 复现命令

~~~powershell
flutter analyze --no-fatal-infos
flutter test --no-pub --concurrency=2
flutter build web --release --no-pub --no-web-resources-cdn
node D:\workplace\projects\simon-ledger\.tmp\web-startup\cdp-run.mjs --url http://127.0.0.1:18766/ --mode cold --runs 5 --out candidate.json
node D:\workplace\projects\simon-ledger\.tmp\web-startup\scenario.mjs retry-block http://127.0.0.1:18766/invite/ABCD1234?from=startup-check retry.json
~~~

Chrome 调试端口避开 Windows 动态端口排除段 9814–9913。

## 第二轮（2026-12-01）：Brotli、启动版本化、OpenResty 全链路与字体同域

本轮不发布生产，保留启动提示与失败重试；内联保持现状，主包未拆分。当前候选镜像 `simon-ledger-web:startup-next` digest `sha256:bc3f4d2eabefa7df955001464a2fb695477bbb15b1d9f9ecd8911462af5085e1`，本地容器 `ledger-web-startup-next`（`127.0.0.1:18772:80`），构建版本 `d8c3cdf604c528a6`。

### 压缩字节

镜像在 `web-assets` 阶段预生成 `.br`，`nginx.conf` 开启 `brotli_static` 与 `brotli`，运行时由内层 nginx 直接返回预压缩文件。实测（`Content-Encoding: br`，均带 `Vary: Accept-Encoding`）：

| 资源 | identity | gzip | br | br 相对 gzip |
| --- | ---: | ---: | ---: | ---: |
| `canvaskit/chromium/canvaskit.wasm` | 5,428,806 | 2,062,566 | 1,540,246 | -522,320（-25.3%） |
| `main.dart.js` | 4,843,044 | 1,357,890 | 1,020,516 | -337,374（-24.8%） |
| `flutter_bootstrap.js` | 14,759 | 5,711 | 4,951 | -760 |
| `assets/fonts/NotoSansSC-UI.otf` | 319,728 | 319,728 | 235,072 | -84,656 |
| `assets/fonts/NotoSansSC-Regular.otf`（首帧后懒加载） | 2,995,252 | 2,995,252 | 2,070,222 | -925,030 |

WASM 的 1,540,246 B 是旧 gzip 同域方案 2,062,566 B 的 0.747 倍，也是 CDN brotli 样本 1,556,768 B 的约 0.99 倍。启动关键路径（WASM + 主包 + UI 字体 + bootstrap）由旧 gzip 候选的 3,425,317 B 降到 2,800,785 B，减少 624,532 B（-18.2%）；旧候选没有本地字体，新候选把 235,072 B 的 UI 字体计入后仍低于旧总量。

### 1 Mbps 冷开对照

同一台机器、Chrome headless=new、`1 Mbps / 150 ms`、每次全新 profile，5 次：

| 候选 | 样本（ms） | 中位 | 最慢 | 失败 |
| --- | --- | ---: | ---: | ---: |
| 旧 gzip 候选 | 30,609 / 30,723 / 30,788 / 31,056 / 35,121 | 30,788 | 35,121 | 0 |
| 本轮 Brotli + 字体懒加载 | 25,513 / 25,537 / 25,627 / 25,638 / 25,657 | 25,627 | 25,657 | 0 |

中位减少 5,161 ms（-16.8%）；本轮 5 次全部落在 25.5–25.7 s，旧候选有一次 35.1 s 的抖动。刷新 5 次：旧 731/750/814/831/954，中位 814；本轮 725/726/762/879/940，中位 762（-52 ms）。

作为参考，直连冷开 5 次本轮 1,000/1,161/1,191/2,146/2,217，中位 1,191；旧 gzip 候选 896/925/953/1,253/1,311，中位 953。本轮首帧会等待 235 KB 的 UI 字体，旧候选首帧先到、gstatic 字体稍后才到，因此这组不是“中文就绪”的同口径，不能单独作为回退依据。

### 旧 30 天缓存、普通刷新与回退

基线镜像 `simon-ledger-web:startup-baseline` 给 `main.dart.js` / `flutter_bootstrap.js` 30 天缓存，给 CDN WASM 1 年缓存。保留同一 Chrome profile：

| 步骤 | 首帧 | 结果 |
| --- | ---: | --- |
| 基线首载 | 1,102 ms | 主包 4,840,214 B，`max-age=2592000`；bootstrap 13,442 B；WASM 1,556,768 B br |
| 切本轮镜像，普通刷新 | 686 ms | `flutter_bootstrap.js?v=d8c3cdf604c528a6`、`main.dart.js?v=d8c3cdf604c528a6`、WASM 均从本轮同域取；主包 br 1,020,821 B，WASM br 1,540,546 B，全部 `no-cache` |
| 本轮镜像强刷 | 402 ms | 同一版本继续命中 |
| 切回基线，普通刷新 | 450 ms | bootstrap / main / WASM 全部 `fromDiskCache=true`、传输 0 B，页面正常 |

说明版本参数能让旧 30 天缓存的主包让位给新 URL；回退旧镜像时旧缓存仍可直接复用。本轮没有把 `main.dart.js` 改成一年 immutable，仍保留 `no-cache` 以便回退和排障。

### OpenResty 全链路

在服务器新增隔离入口 `/opt/1panel/apps/openresty/openresty/conf/conf.d/ledger-next.conf`：只监听 `127.0.0.1:18083`，反代到候选容器 `127.0.0.1:18084`，生产 18081 未改动。`nginx -t` 通过并 reload。经真实 OpenResty 验证：

| 用例 | 结果 |
| --- | --- |
| WASM `Accept-Encoding: br` | 200，`application/wasm`，`Content-Length: 1,540,246`，`Content-Encoding: br`，`Vary: Accept-Encoding`，`no-cache`，`X-Proxy-Chain: openresty-next` |
| 主包 `Accept-Encoding: br` | 200，`application/javascript`，`Content-Length: 1,020,516`，`br`，`Vary`，`no-cache` |
| UI 字体 `Accept-Encoding: br` | 200，`font/otf`，`Content-Length: 235,072`，`br`，`Vary`，`public, max-age=604800` |
| 缺失静态资源 | 404 / 153 B，不回退 HTML |
| `/invite/abc` 深链接 | 200 / 10,615 B，回退应用壳 |
| 生产 18081 | 200 / 1,652 B，前后未变 |

浏览器经 SSH 隧道访问 `127.0.0.1:18083`（真实 OpenResty → 候选 nginx），禁用 `fonts.gstatic.com` 后用 headed Chrome 截图：中文标题、说明、跳过和继续全部可见，网络中没有 gstatic 请求；首帧 6,525 ms（包含公网隧道和服务器带宽，不作为本地性能数字）。截图 `openresty-lazy-block-headed2-run1-cold.png`。

### 字体同域与懒加载

`FontManifest.json` 只登记 `assets/fonts/NotoSansSC-UI.otf`（319,728 B，源码字符 + ASCII/标点子集，br 235,072 B），首帧只等待这份 UI 字体；全量 `NotoSansSC-Regular.otf`（2,995,252 B，br 2,070,222 B）作为普通 asset 打包，首帧后通过 `FontLoader('NotoSansSC')` 注册。正常冷开和阻断 gstatic 的冷开均为 0 个 gstatic 请求；`next-smoke4.json` 与 `fontlazy-block-headed.json` 记录一致。阻断 gstatic 的 headed Chrome 截图为 `fontlazy-block-headed-run1-cold.png`。

> 2026-12-01 后续修复：本节的同 family 懒加载只能覆盖首帧之后的新文本；已打开列表不会因迟到的同 family 字体面自动重排。现已改为独立 family `NotoSansSCFull`，并把字体文件移到 `web/assets/fonts` 只在 Web 打包。复现、修复和最终镜像验收见 [web-font-recovery-verification.md](2026-12-01-web-font-recovery-verification.md)。

代价与边界：全量字库仍在首帧后下载 2.07 MB；1 Mbps 下首帧不等待它，但用户如果在这 2 MB 完成前输入子集外汉字，可能短暂缺字。首帧中文就绪依赖 235 KB UI 字体，这是直连首帧比旧候选多约 0.24 s 的主要原因。若要求任意中文输入都即时可用，需要把全量字库改为按需分包或使用更小的常用字子集，本轮未做。

### 校验

- `flutter analyze`：No issues found（工具顺带改动的 `pubspec.lock` 与桌面 generated plugin 文件已还原，未提交）。
- `flutter test --no-pub`：560 项通过，exit 0。
- `flutter build web --release --no-pub --no-web-resources-cdn`：成功。
- `git diff --check`：无空白错误。
- 本轮代码未发布生产；18083/18084 隔离验证入口在截图后已移除，`/tmp/startup-next.tar` 已删除，生产 18081 未重建（清理后仍为 200 / 1,652 B）。
