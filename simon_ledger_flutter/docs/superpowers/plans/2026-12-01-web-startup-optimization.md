# Flutter Web 首开与白屏优化 Implementation Plan

> 按顺序完成复选框。使用 Superpowers 的 executing-plans 执行本计划，每个可独立验收的改动单独提交。

**目标**　遇到启动资源慢或失败时给出可重试的页面，并降低外部引擎网络波动对冷启动的影响。

**架构**　HTML 在 Flutter 之前提供提示，自定义 bootstrap 报告启动阶段，第一帧接管界面。同域 Nginx 提供压缩后的 release 文件，静态资源和前端路由使用不同的回退规则。

**技术栈**　Flutter 3.47.5 与 Dart 3.13.4 为本机核对版本，HTML/CSS/JavaScript、Nginx、Docker、Chrome DevTools。开工时记录实际工具版本。

**方案**　[Flutter Web 首开与白屏优化方案](../specs/2026-12-01-web-startup-optimization-design.md)

## 全局约束

- 在 `feat/web-startup-optimization` 上工作。保持现有 Dart 启动顺序、本地数据、登录、同步和产品路由。样例命令针对 PowerShell，从 Flutter 仓库根目录执行。
- 8 秒从启动 HTML 执行时起算。超时后启动继续，迟到的首帧可以正常接管。重试保留完整地址和本地数据。
- 首期继续现有 Flutter release 编译路径。优先使用仓库现有默认 API 配置或沿用同一预发布 API。验收用游客或测试账号。
- 候选版先在本地容器和预发布验证。生产发布单独由负责人执行或授权。

## 文件分工

| 文件 | 任务 | 游客首屏涉及的职责 |
| --- | --- | --- |
| `web/index.html` | 1、3 | 可见提示、计时和错误处理、加载生成的 bootstrap |
| `web/flutter_bootstrap.js` | 1、3 | Flutter 模板标记、加载入口、引擎和应用启动阶段 |
| `lib/main.dart`、`lib/core/common/web_startup_reporter.dart`、`lib/core/common/web_startup_reporter_web.dart` | 1 | 以条件导出报告同一类本地存储错误，保留各平台初始化顺序 |
| `nginx.conf` | 2 | WASM 类型、压缩和缓存，静态文件 404，深链接回退 |
| `README.md` | 2 | 统一 release 构建和容器验证命令 |
| `Dockerfile` | 2 | 用已有镜像流程打包；仅在所采用的压缩方式确实要求时修改 |
| `docs/reviews/2026-12-01-web-startup-verification.md` | 4 | 保存校验结果、环境、网络样本和上线回退信息 |

## 重点覆盖

- 主包或引擎被拦截时，HTML 还可见，重试保留当前路径和查询参数。见任务 1。
- 超时后资源恢复时，迟到的首帧会移除提示。应用挂载后的异常不会重新显示启动提示。见任务 1。
- Web 本地存储初始化抛错时有可见错误，Dart 仍保留异常栈。见任务 1。
- 同域引擎存在时返回压缩的 WASM，缺失时返回 404。邀请页和站点关联文件仍可访问。见任务 2。
- 更新前缓存与新镜像同时存在时，入口可重新校验，刷新后能到达新版本首屏。见任务 4。

## 任务 0　记录基线

- [ ] 运行以下命令，确保当前为目标分支，确认只有预期改动。用提交 SHA 标记基线构建。

~~~powershell
git branch --show-current
git status --short --branch
git log -1 --oneline
flutter --version
flutter pub get
flutter test --no-pub
~~~

- [ ] 用下列命令构建基线并启动本地容器。没有 Docker 时可以用 Python HTTP 服务验证任务 1 的浏览器行为。Nginx 响应头和缓存必须在容器或预发布验证。

~~~powershell
flutter build web --release --no-pub
docker build -t simon-ledger-web:startup-baseline .
docker run --detach --rm --name ledger-web-startup-baseline --publish 127.0.0.1:18765:80 simon-ledger-web:startup-baseline
# HTML 行为验证的备选方式，单独开终端执行
python -m http.server 18765 --bind 127.0.0.1 --directory build/web
~~~

- [ ] 在 Chrome DevTools 记录 `http://127.0.0.1:18765/` 的资源瀑布。保留导航开始、主包请求开始与结束、引擎来源与字节数。用 Performance 录制首个应用画面，或用 CDP 的 `Page.addScriptToEvaluateOnNewDocument` 在导航前监听 `flutter-first-frame` 并记录 `performance.now()`。待发布记录用相同首帧口径；DOM 挂载和 `DOMContentLoaded` 只作为辅助指标。
- [ ] 在 DevTools 的 Network request blocking 中分别启用 `*main.dart.js*` 和 `*canvaskit.wasm*`，每次只拦一个并关闭缓存。确认基线没有可见的等待或重试提示。记录控制台首条启动异常。完成后清除阻断规则。

## 任务 1　Web 启动状态与重试

**输入**　Flutter 构建模板、`flutter-first-frame` 事件、`dbService.init()` 的成功或异常。

**接口**　`window.ledgerWebStartup.advance(phase)` 和 `window.ledgerWebStartup.fail(phase)`。固定阶段为 `bootstrap`、`engine`、`app`、`storage`。Dart 对外函数为 `void reportStartupStorageFailure()`。

- [ ] 先记录以下用例在基线的结果，至少两项资源阻断用例应失败。使用新无痕会话，邀请页测试可用 `/invite/ABCD1234?from=startup-check`，只验证路由，无需兑换邀请码。
- [ ] 改 `web/index.html`。将 `#ledger-startup`、状态文本、按钮与最小样式放在 HTML 中。监听首帧后移除提示并清理计时器及监听器。统一调用 `advance`、`fail`，记录 `performance.mark('ledger:startup:<phase>')`、`ledger:startup:first-frame` 和 `ledger:startup:failed:<phase>`。超时提示和失败提示共用同一按钮。重试调用 `window.location.reload()`，一次点击触发一次导航。
- [ ] 添加 `web/flutter_bootstrap.js`，保留 `{{flutter_js}}`、`{{flutter_build_config}}` 和当前 SDK 生成的旧 Service Worker 清理行为。用 `onEntrypointLoaded` 串接 `initializeEngine()`、`runApp()`，把各阶段异常交给 `fail`。入口脚本下载或执行失败也要可见。核对生成 loader 对引擎预取 Promise 与入口脚本错误的处理，使用限于启动期、匹配到启动资源的 `error` 或 `unhandledrejection` 监听兜底。首帧后的错误保持现有行为。
- [ ] 在 `lib/main.dart` 给 `dbService.init()` 增加仅包住这一条 await 的异常处理。调用 `reportStartupStorageFailure()` 后 `rethrow`。条件导出默认空实现，Web 实现使用 `dart:js_interop` 调用 `window.ledgerWebStartup.fail('storage')`，在普通 Flutter 测试宿主没有该对象时安全返回。保留 `runApp` 在初始化成功之后的顺序。报告函数不能覆盖原异常或清除浏览器存储。
- [ ] 重新构建 release 并检查下表。网络测试使用普通 HTTP 服务或重建镜像。存储故障用 CDP 的 `Page.addScriptToEvaluateOnNewDocument` 在一个独立浏览器会话中临时让 `Storage.prototype.setItem` 抛出异常，未初始化的游客首次启动会写入本地存储；若本机实现走读取入口，则在确认调用栈后改拦相应 Storage 方法。删除故障注入再点重试。

| 浏览器用例 | 通过条件 |
| --- | --- |
| 正常打开 `/` | 在首帧前显示「正在打开账本…」，首帧后 HTML 提示消失 |
| 分别拦截 bootstrap、主包和 WASM | 每次都显示「暂时无法打开奖本」及「重试」，控制台或性能标记可定位阶段 |
| 限速至 8 秒后资源才完成 | 先看到「加载时间较长」，随后无需刷新进入应用 |
| 在邀请页触发故障后撤销拦截 | 键盘激活「重试」后仍为原路径与查询参数，能渲染邀请页 |
| 注入本地存储异常 | 显示失败提示且保留原异常，撤销注入后重试可进入应用 |
| 首帧后从控制台触发普通错误 | 不重新出现启动提示 |

- [ ] 运行 `dart format` 格式化本任务涉及的 Dart 文件，运行 `flutter analyze --no-fatal-infos`、`flutter test --no-pub` 和 `flutter build web --release --no-pub`。确认构建产物无未替换的模板标记。仅暂存本任务涉及的文件，提交 `fix(web): show loading and recovery during startup`。

## 任务 2　同域交付、压缩、缓存与路由

**输入**　现有 `Dockerfile`、`nginx.conf` 与任务 1 的构建。

**接口**　同域 `/canvaskit/...`、`/assets/...` 和 Flutter 入口。路径回退适用于前端页面。

- [ ] 先对基线容器做一组 GET 检查。记录 WASM 的 HTTP 状态、`Content-Type`、`Content-Encoding`、`Cache-Control`、`Vary` 以及缺失 WASM 的返回值。
- [ ] 在 `README.md` 将规范构建命令更新为 `flutter build web --release --no-pub --no-web-resources-cdn`，写明先执行 `flutter pub get`，保留现有 `API_BASE_URL` 用法。检查产物加载配置和浏览器请求，确认 CanvasKit 走同域。保留字体回退机制，在 Network 中实查是否仍有外部字体，以及阻断时中文首页是否清晰。
- [ ] 更新 `nginx.conf`。给 JS 和 WASM 启用 gzip 并输出 `Vary: Accept-Encoding`，外层代理可继续提供 Brotli。明确 `.wasm` 类型为 `application/wasm`。针对无指纹的 HTML、启动文件和引擎统一使用 `Cache-Control: no-cache`，消除互相叠加的长缓存指令。`/assets/`、`/canvaskit/` 和 JS、WASM 等静态文件的缺失请求使用真实 404。保留普通应用路由的 `index.html` 回退，以及两条 `/.well-known/` 精确匹配。复核外层代理没有把静态资源 404 改成 HTML 200。
- [ ] 用标准命令构建候选镜像。实际验证代理下的响应头前，以容器直连响应作为配置自测结果。

~~~powershell
flutter build web --release --no-pub --no-web-resources-cdn
docker build -t simon-ledger-web:startup-candidate .
docker run --detach --rm --name ledger-web-startup-candidate --publish 127.0.0.1:18766:80 simon-ledger-web:startup-candidate
docker exec ledger-web-startup-candidate nginx -t

curl.exe -sS --max-time 20 -D - -o NUL -H 'Accept-Encoding: gzip' -w 'bytes=%{size_download}\n' http://127.0.0.1:18766/canvaskit/chromium/canvaskit.wasm
curl.exe -sS --max-time 20 -D - -o NUL -H 'Accept-Encoding: identity' -w 'bytes=%{size_download}\n' http://127.0.0.1:18766/canvaskit/chromium/canvaskit.wasm
curl.exe -sS -D - -o NUL -H 'Accept-Encoding: gzip' http://127.0.0.1:18766/main.dart.js
curl.exe -sS -D - -o NUL http://127.0.0.1:18766/canvaskit/__missing__.wasm
curl.exe -sS -D - -o NUL http://127.0.0.1:18766/assets/__missing__.woff2
curl.exe -sS -D - -o NUL 'http://127.0.0.1:18766/invite/ABCD1234?from=startup-check'
curl.exe -sS -D - -o NUL http://127.0.0.1:18766/account
~~~

- [ ] 确认压缩 WASM 返回 200、`application/wasm`、`Content-Encoding: gzip` 和 `Vary: Accept-Encoding`，传输字节显著小于 identity。两条缺失资源返回 404，邀请页和账号页返回 HTML 200，已有站点关联文件语义保持。对 `/`、`/flutter_bootstrap.js`、`/main.dart.js` 另做 GET，核实缓存头。使用响应 `ETag` 发 `If-None-Match`，验证版本未变时可复用缓存。下列命令以主包为例，预期第二次 GET 返回 304。

~~~powershell
$url = 'http://127.0.0.1:18766/main.dart.js'
$etag = curl.exe -sS -D - -o NUL -H 'Accept-Encoding: gzip' $url | Where-Object { $_ -match '^ETag:' } | Select-Object -First 1
if (-not $etag) { throw 'Missing ETag' }
$etag = ($etag -replace '^ETag:\s*', '').Trim()
curl.exe -sS -D - -o NUL -H 'Accept-Encoding: gzip' -H "If-None-Match: $etag" $url
~~~
- [ ] 在浏览器打开候选版，验证两条原启动态故障用例和邀请页。确认构建没有引入第三方 CanvasKit 依赖。只提交本任务文件，提交 `perf(web): serve compressed startup assets from the app origin`。

## 任务 3　测量内联启动脚本

任务 2 验收后执行。独立比较，便于保留有效改动。

- [ ] 记录候选版 5 次冷开中 bootstrap 至主包启动的网络间隔，保存 HAR 或 CDP 摘要。
- [ ] 将 `web/index.html` 中的外链 bootstrap 改为 Flutter 的内联模板 `{{flutter_bootstrap_js}}`。状态组件初始化在前，内联前后继续用任务 1 的接口。检查已有 CSP 是否允许内联脚本，发现 CSP 限制时沿用站点已有 nonce 或 hash 机制。没有对应机制时保留外链，并在验证记录写明结果。
- [ ] 用任务 2 的命令重新构建、打包并测 5 次冷开。确认不再发外链 bootstrap 请求，主包和引擎故障、慢网恢复与深链接仍通过。对比主包请求开始时间和首帧中位数；若有首帧回退，恢复任务 2 的外链方案并记录实测差异。保留内联时提交 `perf(web): inline the Flutter startup loader`。
- [ ] 首期验收后才分析业务拆包。若首帧仍由主包拖慢，再用构建体积和 DevTools 确定图表、导出或其他非首屏模块中哪个值得按需加载，单独立项。收集报告即可完成本步骤。

## 任务 4　预发布验收与回退

- [ ] 运行 `flutter analyze --no-fatal-infos`、`flutter test --no-pub`、`flutter build web --release --no-pub --no-web-resources-cdn` 和 `git diff --check`，记录实际结果。使用获准的预发布入口验证外层代理响应头。预发布地址或权限缺失时，提交本地证据并明确列出待验项。
- [ ] 同一环境分别在直连、本机代理和慢网限速下测试基线与候选版，每组至少 5 次冷开和 5 次普通刷新。冷开用独立会话或清除 HTTP 缓存，热测保留缓存。慢网用同一配置，建议下行 1 Mbps、往返 150 ms。记录文档首字节、主包和引擎传输量、首帧中位数、最慢一次、失败次数及截图或 HAR。用 Chromium 和一个实际支持的移动浏览器各检查根路径、邀请深链接和重试。移动实机不可用时注明。
- [ ] 对照设计的数值门槛。直连首帧中位数不回退，压缩的 Chromium WASM 传输量不超过同环境 CDN 样本的 1.2 倍。同样报告代理和限速差值。浏览器拦截主包与引擎时应有错误提示，解除后从原路径可重试。没有达到门槛则保留结果，在发布前定位回退原因。
- [ ] 用同一个预发布地址从基线镜像切到候选镜像，保留浏览器缓存后普通刷新。确认返回候选版本 HTML 与启动文件、资源清单可加载、渲染首帧可见。模拟同一地址切回基线，确认还能启动。记录上一版和候选镜像 tag 或 digest，按同一镜像单元回退。
- [ ] 保存验证记录 `docs/reviews/2026-12-01-web-startup-verification.md`。格式为环境与 SHA、基线和候选数据、上述复现结果、响应头、上线与回退证据、待项。清理本任务启动的两个本地容器 `docker stop ledger-web-startup-baseline ledger-web-startup-candidate`。提交 `docs(web): record startup verification`。给负责人回报测试结果与提交号。
