# 多 Agent 编码管理工具（Multi-Agent Managers）

记录面向 Claude Code、Codex、OpenCode 等终端编码 Agent 的多实例调度与管理环境（Agent Multiplexer / ADE），重点关注并行隔离、状态感知、人工介入与横向对比。

> 注：本目录内容遵循 [Agent 与工作流](../../README.md) 的记录原则，区分**实测结果**、**公开资料**与**推测**。

## 工具列表

| 工具 | 形态定位 | 核心特点（公开资料） | 笔记 |
| :--- | :--- | :--- | :--- |
| **herdr** | 终端运行时 / 多路复用器（Rust） | Agent 状态感知（working/blocked/idle/done）、持久化会话、Socket API | [herdr.md](herdr.md) |
| **Orca** | Agent 开发环境（ADE） | 自动 Git Worktree 隔离、Coordinator 编排、桌面/移动端通知与 Diff 审查 | [orca.md](orca.md) |
| **Paseo** | Self-hosted Daemon + Client | 本地 Daemon 托管子进程、ACP 多工具接入、并行 Worktree、跨端控制 | [paseo.md](paseo.md) |

## 横向对比维度（待实测补充）

- **架构形态**：Terminal Multiplexer vs 桌面端 ADE vs Daemon + 多端 Client
- **隔离机制**：Git Worktree 自动化程度与冲突处理
- **状态与交互**：阻塞/权限审批识别、Human-in-the-Loop 通知方式
- **Agent 间协作**：是否支持主 Agent 编程式拉起/监控子 Agent
- **本地环境兼容性**：既有 MCP、Skills、环境变量与认证状态的保留情况
