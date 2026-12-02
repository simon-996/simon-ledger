# 小白接手 Flutter Web 首开优化

以下内容可以直接转发。小白在别的机器或使用新的克隆时，先提供包含计划文件的分支。当前交接由本地分支承载。

---

小白，请接手 `simon_ledger_flutter` 的 Web 首开慢和偶发白屏。使用分支 `feat/web-startup-optimization`，先读下面两份文件，再按任务顺序推进。

- [技术方案](superpowers/specs/2026-12-01-web-startup-optimization-design.md)
- [逐步实施计划](superpowers/plans/2026-12-01-web-startup-optimization.md)

线上 Chrome 直连冷开约 3 秒，走代理曾有一次打开超过 32 秒仍在等主包、页面白屏。单独拦 CanvasKit 时，主包正常下载也能复现白屏。前端业务 API 当时还没开始请求。

请先复现基线，然后完成这两项必做改动：

1. 首屏显示「正在打开账本…」，首帧到达后移除。慢网给等待状态，资源或本地初始化失败给重试。点重试保留原路径、查询参数和账本本地数据。
2. 用 `--no-web-resources-cdn` 构建，并让 Nginx 同域压缩交付 CanvasKit。站上的 WASM 副本未压缩是 5.43 MB，切换前要实际验证响应头与传输量。保留邀请深链接和现有缓存校验，缺失静态文件返回 404。

随后按计划测内联启动脚本的收益。主包拆分留在首期验收之后，根据体积报告单独决定。每项验收通过后分别提交，先在本地容器和预发布验证。

做完请回报四样东西：提交号，直连／代理／限速下的冷开和刷新首帧数据，拦主包与引擎后可重试的证据，以及预发布部署和回退结果。预发布权限或测试设备有缺口时，写清已验证部分和剩余项。生产发布由我确认。

---

## 2026-12-01 补充：中文字体缺字修复

阻断 `fonts.gstatic.com` 时，`厦门旅行` / `桂林阳朔` 在全量字体到达前显示方框，且旧实现把全量字体注册进 `NotoSansSC` 同 family，已打开的列表不会自动重排。

已改为：UI 子集首帧前加载；全量字体首帧后注册为独立 `NotoSansSCFull` family，Web 主题把它放在 fallback 首位；字体文件移到 `web/assets/fonts`，只随 Web 构建，Android APK 不包含这两份 OTF；native 的 `fontFamily` 保持 null。最终镜像 `simon-ledger-web:final` 已复测通过“字体到达后不刷新恢复、普通刷新、浏览器回退”；物理真机仍因无设备未完成。

详见 [reviews/2026-12-01-web-font-recovery-verification.md](reviews/2026-12-01-web-font-recovery-verification.md)。

