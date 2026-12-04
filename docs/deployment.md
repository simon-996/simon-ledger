# Simon Ledger 生产发布

[Ledger delivery](https://github.com/simon-996/simon-ledger/actions/workflows/delivery.yml) 在 PR 上验证受影响的服务。启用生产发布后，推送或合并到 master 会构建变更对应的镜像，再依次发布 API、Admin、Flutter Web。每个镜像以提交 SHA 标记，镜像压缩包通过 SSH 交付并在服务器校验 SHA-256。

## 常规发布和回滚

- 自动发布使用服务器记录的上一次完整部署提交作为比较起点。中途失败或连续推送合并排队时，下一次仍包含这期间的改动。
- 涉及 API SQL 文件的发布，先在服务器确认备份和目标库结构，按 [API 迁移指南](../simon-ledger-api/README.md)执行尚未应用的脚本。然后从 master 手动启动 deploy，选择 all 并勾选 migration_ready。
- 手动重试单个服务时选择 deploy 和相应服务。三个服务全部重跑时选择 all。只有完整发布或自动发布会更新共同基线。
- 回滚时从 master 手动启动 rollback 并选择 api、admin 或 web。服务器会尝试恢复留存容器及其原运行参数，健康检查失败会恢复当前容器。回滚后若需暂缓自动应用 master 上的版本，先暂停自动部署。数据库结构需另行核对。
- 要暂停自动部署，把仓库变量 PRODUCTION_ENABLED 设为 false。手动 probe 可检查当前三个服务的本机健康状态。

## 生产接入

GitHub production Environment 仅允许 master，保存 PROD_SSH_KEY 和 PROD_KNOWN_HOSTS。PROD_SSH_KEY 对应服务器专用的 ledger-ci 用户。其 SSH 公钥使用 restrict 和固定命令，通过 sudo 执行 root 所有的 /usr/local/sbin/simon-ledger-production。sudo 仅允许此无参数命令，并仅额外传递 SSH_ORIGINAL_COMMAND。该脚本来自 [production.sh](../scripts/release/production.sh)，例行升级由服务器管理员审阅并安装。

服务器在 /apps/simon_ledger/production-ci 保存 revision、api-config-path 和发布锁，目录由 root 持有，权限为 700。初次配置 revision 时使用已核对的 master 基线。api-config-path 指向应用 UID 10001 可读的外置生产 YAML。API 启动时只读挂载该文件，并从现有 /apps/simon_ledger/secrets/api.env 加载业务配置。API、Web、Admin 的宿主机端口依次为 18080、18081、18082。

启用前先用 GitHub Actions 的 probe 验证 SSH 和三个服务。手动保留机器上现有的业务密钥、数据库连接、反代和备份。工作流的发布检查覆盖本机 API 健康接口、Admin 首页和 Flutter Web 版本及 App Links 文件。API 健康接口只检查应用存活，涉及数据库或 Redis 的变更仍需另行验收。

## APK 下载发布

用现有 Android 正式签名在本机生成 APK。准备好 Android SDK Build-Tools 和登录过的 GitHub CLI 后，运行以下命令。COMMIT 填该 APK 的源码提交。

~~~powershell
pwsh -File scripts/release/publish-apk.ps1 -Apk C:\path\SimonLedger.apk -Commit COMMIT
~~~

脚本检查应用包名、版本名、构建号及 App Links 的签名证书，经 GitHub CLI 创建 app-vX.Y.Z 草稿，附上 APK 和 SHA-256 文件。加 -ValidateOnly 可只做本地验证。确认后在 [GitHub Releases](https://github.com/simon-996/simon-ledger/releases) 发布草稿。
