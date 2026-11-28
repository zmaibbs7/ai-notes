# Orca

> 状态：骨架已建立，待实测补充。

## 基本信息（公开资料）

- **定位**：由 Stably AI 开源的 Agent 开发环境（ADE），面向多编码 Agent 并行开发与审查。
- **支持对象**：Claude Code、Codex、Grok 等现有 CLI 编码工具（BYO 订阅）。

## 核心机制

- **自动 Worktree 隔离**：根据任务自动创建独立 Git Worktree 与分支，避免多 Agent 同目录写冲突。
- **Coordinator 编排层**：支持由协调 Agent 拆分任务并在多个隔离 Worktree 中拉起子 Worker。
- **Human-in-the-Loop 与审查**：支持桌面/移动端（iOS/Android）阻塞提醒、实时预览及并排 Diff 审查。

## 安装与使用

- 待补充。

## 实测记录

- 待补充。

## 与其他工具的对比 / 机制关联

- 基于 Git Worktree 的并行任务拆分模式可关联至 [工作流](../../workflows/README.md)。
