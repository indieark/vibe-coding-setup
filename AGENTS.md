# Vibe Coding Setup 协作入口

项目定位、快速开始和当前能力见 [README.md](./README.md)，详细流程从 [docs/README.md](./docs/README.md) 进入，实施计划从 [plans/README.md](./plans/README.md) 进入。

## 单一信息源

- 应用 key、安装策略、版本门禁和 fallback 文件名：`manifest/apps.json`。
- 安装行为：`bootstrap.ps1` 与 `modules/common.psm1`。
- 文档和凭据边界：`.agent/rules/`。
- `.ai_memory/` 只做接手上下文，不替代用户文档和规则。

## 安全边界

- 这是 Windows PowerShell 安装器；修改脚本时使用 PowerShell 语义，不用 Bash 猜测注册表、权限或路径行为。
- 不把 PAT、token 或私库凭据写入脚本、日志、示例和产物。
- 保留 `Tracked / Orphan / Foreign` 三态去重和默认备份行为；不得把安全预览改成默认覆盖。
- 工作树可能有未提交计划；修改前先看 `git status --short`，只处理当前任务文件。

## 验证

优先用 README 中的 `-DryRun` 路径验证，不启动外部 UI、不改系统状态。涉及安装、Skill 或 fallback 行为时，再按 [docs/operations.md](./docs/operations.md) 选择最小定向检查。
