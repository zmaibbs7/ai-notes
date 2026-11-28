# Orca 文档大纲

> 说明：面向日常快速了解、查阅用法与常用命令的 Orca 使用文档大纲（计划用于完善同目录 [orca.md](orca.md)）。当前环境未安装 `orca`，正式成稿时将区分公开资料与后续本地实测核验项。

---

## 1. 标题与状态声明
- 标明文档当前状态与信息来源边界（公开资料整理 / 本地实测状态）。

## 2. 基本信息
- **定位**：由 Stably AI 开源（MIT）的 Agent 开发环境（ADE），面向多 AI 编码 Agent 并行开发、审查与调度。
- **官网 / 仓库 / 文档**：`onorca.dev` / `github.com/stablyai/orca` / `orca.dev/docs`。
- **层级模型**：`Repository（仓库）` → `Worktree / Task（隔离工作区）` → `Terminal / Split（终端窗格）` & `Preview / Diff（预览与审查面板）`。
- **支持对象（BYO 订阅）**：Claude Code、Codex、OpenCode、Cursor CLI、Grok、Pi、Antigravity 等终端编码 Agent。

## 3. 核心机制
- **自动 Git Worktree 隔离**：每个任务自动创建独立分支与 Worktree，支持通过 `orca.yaml` 共享依赖并自动执行初始化脚本。
- **桌面端一体化工作台**：多终端分屏、内置行级 AI Diff 批注审查、内嵌 Chromium 预览与 Design Mode（点选页面元素抓取 DOM/CSS/截图并直接发送给 Agent）。
- **多 Agent 编排与自动化**：单 Prompt 多 Agent 并行对比、Coordinator 协调模式拆分任务、定时/触发式 Automations，以及支持 `--json` 输出的 `orca` CLI 供 Agent 自调用。
- **Issue 与跨端协作**：对接 GitHub PR/Issue 与 Linear；支持远程 SSH Worktree 及 iOS/Android 伴随 App 接收阻塞提醒与远程回复。

## 4. 安装与初始化
1. **安装桌面端与升级**
   - macOS（Homebrew Cask）：`brew install --cask stablyai/orca/orca` / `brew upgrade --cask stablyai/orca/orca`
   - Windows / Linux 安装方式及应用内自动更新说明。
2. **启用 `orca` CLI 与 Agent Skill**
   - 桌面端注册/启用 `orca` 命令行工具。
   - 为编码 Agent 安装官方 CLI Skill：`npx skills add https://github.com/stablyai/orca --skill orca-cli`。
3. **仓库级初始化（`orca.yaml`）**
   - 在项目根目录配置 `setup` / `archive` Hook 及首次运行时的信任确认说明。

## 5. 快捷键速查（Keybindings）
- **新手必记核心快捷键**（命令面板 `Cmd/Ctrl+K`、新建 Worktree、新建/拆分终端、切换焦点、打开 Diff 审查、查看快捷键列表）。
- **终端与分屏操作**（拆分、切换焦点、全屏聚焦、关闭）。
- **Worktree 与导航操作**（切换仓库/Worktree、快速跳转、官方 `orca-navigation-shortcuts` 快捷键包）。
- **审查与预览操作**（Diff 视图、Design Mode 开关、提交/PR 快捷操作）。

## 6. 常规 CLI 命令速查
> 大多数控制命令支持 `--json` 输出，便于脚本封装与 Agent 间编排。
1. **Worktree 生命周期管理**：`orca worktree list / create / remove` 及 `--setup run|skip` 等常用参数。
2. **终端与 Agent 控制**：`orca terminal send`、`orca terminal wait`、读取输出及 Agent Handoff 用法。
3. **文件与 Diff 查看**：`orca file diff` 等工作区变更检查命令。
4. **自动化任务（Automations）**：`orca automations create` 等定时或预设任务命令。

## 7. 典型日常用法与实用技巧
1. **标准多 Agent 并行工作流**：选定仓库 → 新建隔离 Worktree（或关联 GitHub/Linear Issue）→ 启动 Agent → 并行切换任务 → 行级 Diff 批注反馈 → 合并与归档清理。
2. **可视化前端调试（内置浏览器 + Design Mode）**：在 Worktree 内启动开发服务、打开内置预览，使用 Design Mode 点选元素直接将上下文喂给 Agent。
3. **多 Agent 协作与 Coordinator 模式**：单 Prompt 广播对比多 Agent 实现，或主 Agent 调用 `orca` CLI 拉起子 Worktree Worker。
4. **常用配置参考（`orca.yaml` 模板）**：`scripts.setup` / `scripts.archive` 示例，以及 `ORCA_ROOT_PATH`、`ORCA_WORKTREE_PATH` 等内置环境变量说明。
5. **移动端与远程 SSH 工作流**：通过 iOS/Android App 处理阻塞提醒；重负载场景使用远程 SSH Worktree。

## 8. 实测记录
- 预留模块，并列出本地安装后的待核验清单（`orca --help` 参数校验、默认快捷键核对、资源占用与多 Agent 兼容性、本地 MCP/Skills/环境变量继承情况）。

## 9. 机制关联
- 关联同仓库 [Harness](../../harness/README.md) 与 [工作流](../../workflows/README.md) 文档。
