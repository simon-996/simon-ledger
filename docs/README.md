# Simon Ledger · 文档导航

本仓库以 master 为交付基线。Flutter 客户端、API 和管理后台按功能共同维护。旧资料可能使用拆仓前的版本号与发布流程，发布前核对[单仓交付说明](deployment.md)。

## 功能目录

| 功能 | 说明 | 待办 | 交接 |
| --- | --- | --- |
| F001-账本与流水 | [规则](features/F001-账本与流水/README.md) | [任务](todolists/F001-账本与流水/TODO.md) | [记录](handoff/F001-账本与流水/README.md) |
| F002-账户与离线隔离 | [规则](features/F002-账户与离线隔离/README.md) | [任务](todolists/F002-账户与离线隔离/TODO.md) | [记录](handoff/F002-账户与离线隔离/README.md) |
| F003-多人同步与冲突 | [规则](features/F003-多人同步与冲突/README.md) | [任务](todolists/F003-多人同步与冲突/TODO.md) | [记录](handoff/F003-多人同步与冲突/README.md) |
| F004-邀请与成员 | [规则](features/F004-邀请与成员/README.md) | [任务](todolists/F004-邀请与成员/TODO.md) | [记录](handoff/F004-邀请与成员/README.md) |
| F005-多币种与汇率 | [规则](features/F005-多币种与汇率/README.md) | [任务](todolists/F005-多币种与汇率/TODO.md) | [记录](handoff/F005-多币种与汇率/README.md) |
| F006-AI记账与复核 | [规则](features/F006-AI记账与复核/README.md) | [任务](todolists/F006-AI记账与复核/TODO.md) | [记录](handoff/F006-AI记账与复核/README.md) |
| F007-账号管理与后台 | [规则](features/F007-账号管理与后台/README.md) | [任务](todolists/F007-账号管理与后台/TODO.md) | [记录](handoff/F007-账号管理与后台/README.md) |
| F008-界面与交互 | [规则](features/F008-界面与交互/README.md) | [任务](todolists/F008-界面与交互/TODO.md) | [记录](handoff/F008-界面与交互/README.md) |
| F009-Web启动与字体 | [规则](features/F009-Web启动与字体/README.md) | [任务](todolists/F009-Web启动与字体/TODO.md) | [记录](handoff/F009-Web启动与字体/README.md) |
| F010-单仓发布与回滚 | [规则](features/F010-单仓发布与回滚/README.md) | [任务](todolists/F010-单仓发布与回滚/TODO.md) | [记录](handoff/F010-单仓发布与回滚/README.md) |
| F011-文档治理 | [规则](features/F011-文档治理/README.md) | [任务](todolists/F011-文档治理/TODO.md) | [记录](handoff/F011-文档治理/README.md) |

## 三个目录如何分工

同一功能在三个目录使用相同的 `F编号-功能名` 文件夹。编号永久保留。业务名调整时同时改三个目录和引用。每个项目独立编号。

| 目录 | 维护内容 | 何时更新 |
| --- | --- | --- |
| [features](features/README.md) | 用户、入口、行为、边界、依赖、实现与验收要点。复杂设计可另建 design.md 或 acceptance.md。 | 规则确认或行为改变时 |
| [todolists](todolists/README.md) | 每个功能的 TODO.md 维护任务编号、状态、前置条件、负责人和验收证据。缺陷按需写入 BUGS.md。 | 拆分、领取、阻塞、返工和验收时 |
| [handoff](handoff/README.md) | 功能 README.md 写接手要点与索引。每次交接追加 YYYY-MM-DD-任务编号.md，同日多次加序号。 | 换人、暂停、验收或合入时 |

## 从需求到交接

1. 接手先看全局交接，核对当前分支、基线、工作树、未提交文件与上次验证。按任务编号读主责功能和相应的设计。
2. 新功能使用下一个空闲编号，从[模板](templates/README.md)建立三份文件，更新本页与三个总索引。保留既有任务编号。新增任务可用 `T001`，缺陷可用 `BUG001`，编号在项目内唯一。跨端、跨功能任务只有一个主责位置，其他位置链接它。
3. 任务状态依次为待开始、开发中、待验收、已验收、已合入、已完成。阻塞和待返工需写明原因和恢复条件。用 `[ ]` 表示待开始、`[~]` 表示进行中、`[!]` 表示阻塞、`[x]` 表示按项目要求已完成。只有完成才勾选，正文写明具体验收环境。
4. 收尾时核对功能说明、主责任务和交接，按实际变化更新。记录复验命令、结果、失败和未验证项。提交、合入、推送、上线分别确认。总索引链接到原始记录，避免多份进度互相覆盖。
5. 历史记录按当时基线解读。避免写入密钥、个人数据或真实环境凭据。新旧目录迁移时保留旧路径导航，检查相对链接与原有任务是否遗漏。

## 其他资料

[操作指南](guides/README.md) · [协作流程](workflow/README.md) · [调研记录](research/README.md) · [历史归档](archive/README.md) · [界面验收](screenshots/README.md)

## 项目原有入口

[产品功能说明](../simon_ledger_flutter/docs/product-features.md) · [Flutter](../simon_ledger_flutter/README.md) · [API](../simon-ledger-api/README.md) · [管理后台](../simon-ledger-admin/README.md) · [部署](deployment.md) · [仓库规范](../AGENTS.md)
