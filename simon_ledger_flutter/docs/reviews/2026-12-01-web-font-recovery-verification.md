# Web 中文字体缺字修复与最终镜像验收（2026-12-01）

> 范围：只改 Web 字体链路；保留 Brotli、缓存版本化和代理相关改动；不发布生产；不拆主包。

## 1. 复现

测试浏览器：headless Chrome 158，1280×900；网络层阻断 `fonts.gstatic.com`；用 CDP Fetch 把全量字体 `NotoSansSC-Regular.otf` 暂停在请求阶段，先渲染账本列表，再放行字体。

复现账本名：`厦门旅行`、`桂林阳朔`。修复前证据：

- `D:/workplace/projects/simon-ledger/.tmp/web-startup/font-repro-next-before.png`
- `D:/workplace/projects/simon-ledger/.tmp/web-startup/font-repro-next-after.png`

结果：全量字体放行并加载完成后，列表仍然是 `☒林☒☒`、`☒门旅行`，必须刷新才会恢复。

根因：全量字库与 UI 子集使用同一个 `NotoSansSC` family，首帧后通过 `FontLoader('NotoSansSC')` 追加字体面；CanvasKit 已经完成的段落布局不会因为同 family 的迟到字体面重新排版，所以已打开的列表一直保留方框。

## 2. 修复

- 字体文件从 Flutter 全局 `assets/fonts` 移到 `web/assets/fonts`，只随 Web 构建复制；`pubspec.yaml` 不再声明 `fonts` / 字体 asset，Android 包不携带这两份 OTF。
- `lib/core/common/web_font_loader_web.dart`：首帧前用同域 `/assets/fonts/NotoSansSC-UI.otf` 加载 UI 子集；首帧后加载 `/assets/fonts/NotoSansSC-Regular.otf`，注册为独立 family `NotoSansSCFull`，并暴露 `window.ledgerWebFontsState` 供验收观察。
- `lib/core/theme/app_fonts.dart`：Web 的 `fontFamily` 为 `NotoSansSC`，`fontFamilyFallback` 第一项为 `NotoSansSCFull`；native 的 `fontFamily` 为 `null`，fallback 保持原平台列表。
- 全量字库到达后，Flutter 的 `systemFonts` 变更会触发已有段落重新布局；列表不需要 reload 即可重绘。
- Docker/Nginx 的预压缩路径同步改为 `assets/fonts/...`；`/assets/fonts/` 返回 `font/otf`，7 天缓存。

修复后同一测试：放行全量字体后，当前已打开的列表直接变成 `桂林阳朔`、`厦门旅行`，页面未刷新。

- `D:/workplace/projects/simon-ledger/.tmp/web-startup/font-repro-final-before.png`
- `D:/workplace/projects/simon-ledger/.tmp/web-startup/font-repro-final-after.png`
- `D:/workplace/projects/simon-ledger/.tmp/web-startup/font-repro-final.json`

## 3. 基于当前 master 解决 Nginx 冲突

分支原基线是 `14ee4b3`，当前 `master` 是 `c9896ad`。合并后唯一的文本冲突是 `nginx.conf`：

- 保留 `master` 的四个入口 exact location：`/index.html`、`/flutter_bootstrap.js`、`/main.dart.js`、`/flutter_service_worker.js`，全部 `no-cache, no-store, must-revalidate`。
- 保留分支的 `etag`、gzip、ngx_brotli、静态预压缩、CanvasKit `no-cache`、`/assets/` 分档缓存和缺失静态文件 404。
- `/manifest.json` 使用 exact `no-cache`；客户端路由继续回退 `index.html`。
- 合并提交：`5498bcf Merge branch 'master' into feat/web-startup-optimization`。

最终镜像内 `nginx -t` 通过。关键响应头：

| 请求 | 状态 | 关键头 |
| --- | --- | --- |
| `/` | 200 | `Cache-Control: no-cache, no-store, must-revalidate` |
| `/main.dart.js`（br） | 200 | `application/javascript`，`Content-Encoding: br`，`Content-Length: 1,147,501`，no-store |
| `/assets/fonts/NotoSansSC-UI.otf`（br） | 200 | `font/otf`，`Content-Encoding: br`，`Content-Length: 235,072`，7 天缓存 |
| `/assets/fonts/NotoSansSC-Regular.otf`（br） | 200 | `font/otf`，`Content-Encoding: br`，`Content-Length: 2,070,222`，7 天缓存 |
| `/invite/TESTCODE` | 200 | 回退应用壳，no-store |
| `/assets/fonts/missing.otf` | 404 | 不回退应用壳 |

## 4. 最终镜像验收

最终镜像：`simon-ledger-web:final`

- 镜像 ID：`f350ce857ce1`
- Repo digest：`sha256:f350ce857ce159543d7f574dd5c967caccf70ed4f6a2a311c5cd1e7bc55c1d1b`
- `build-version.txt`：`3159fe3731c11fe7`
- 大小：157 MB

浏览器验收均阻断 `fonts.gstatic.com`，并确认 `window.ledgerWebFontsState === 'full-ready'`：

| 用例 | 结果 | 截图 |
| --- | --- | --- |
| 已打开列表等待全量字体 | 字体到达后不刷新，两个账本名恢复 | `font-repro-final-before.png` / `font-repro-final-after.png` |
| 普通刷新 | 刷新后字体 `full-ready`，账本列表两个名称正常 | `.tmp/web-startup/acceptance-final-refresh.png` |
| 浏览器回退 | 账本详情返回列表，两个名称正常 | `.tmp/web-startup/acceptance-final-back.png` |
| 深链接回退 | `/invite/TESTCODE` 返回应用壳，入口 no-store | 见第 3 节响应头 |

## 5. Android 包与设备

- 修复后重新打包：`build/app/outputs/flutter-apk/app-release.apk`，70,891,683 B（约 67.6 MB）。
- APK 内没有 `NotoSansSC-UI.otf` / `NotoSansSC-Regular.otf`，只有 Material Icons；确认字体改动没有打进 Android。
- 正式签名 SHA-256：`01:C5:65:67:0C:D3:09:FA:59:A5:F5:75:41:63:96:4F:3A:08:E1:E6:1C:45:E4:6D:A5:44:CE:96:1D:F4:19:08`。
- 已安装到 `emulator-5554`（Android 16 / API 36）并成功进入 onboarding，中文显示正常：`.tmp/web-startup/android-final-2.png`。
- **物理 Android 真机仍不可用**：`adb devices -l` 只有 `emulator-5554`，Windows PnP 也未发现物理设备。因此“手机真机”项只能以模拟器完成，不能冒充真机验收。

## 6. 校验与边界

- `flutter analyze`：No issues found。
- `flutter test`：585 项原有测试通过；新增 2 项 Web/原生字体隔离测试通过（合计 587）。
- `flutter build web --release --no-web-resources-cdn`：成功。
- `flutter build apk --release`：成功。
- 未执行任何生产部署、数据库变更或生产 Nginx 操作；生产发布继续保持暂停。
