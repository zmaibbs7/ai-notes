# Paseo

> 状态：骨架已建立，待实测补充。

## 基本信息（公开资料）

- **定位**：开源、可自托管（Self-hosted）的 Agent 开发环境，采用本地 Daemon + 多端 Client 架构。
- **支持对象**：Claude Code、Codex、GitHub Copilot、OpenCode 等（支持 Agent Client Protocol）。

## 核心机制

- **Daemon + Client 架构**：本地（或个人服务器/VPS）Daemon 以原生子进程运行编码 Agent，桌面端、Web、移动端和 CLI 连接至同一 Daemon。
- **并行 Worktree**：为并发 Agent 任务隔离独立 Git Worktree。
- **本地配置保留**：直接复用宿主机现有的认证、环境变量、MCP Servers 与自定义 Skills。

## 安装与使用

- 待补充。

## 实测记录

- 待补充。

## 与其他工具的对比 / 机制关联

- Daemon 托管子进程与 ACP 接入方式可关联至 [Harness](../../harness/README.md)。
- 多端远程触发与并行任务管理可关联至 [工作流](../../workflows/README.md)。
