# herdr

> 状态：已完成使用教程与速查整理（基于本地 `herdr 0.9.5` 实测命令与公开资料），深度实战对比待补充。

## 基本信息

- **定位**：基于 Rust 的开源终端运行时与多路复用器（Terminal Multiplexer），专为多 AI 编码 Agent 并发工作流设计。
- **官网 / 仓库**：[herdr.dev](https://herdr.dev) / [herdrdev/herdr](https://github.com/herdrdev/herdr)
- **层级模型**：`Session（会话）` → `Workspace / Worktree（工作区）` → `Tab（标签页）` → `Pane（窗格）`
- **支持对象**：Claude Code、Codex、Gemini、OpenCode、Cursor、Copilot、Antigravity CLI（`agy`）、Pi、Kimi、Kiro、Grok、Qwen 等主流终端编码 Agent。

## 核心机制

- **Agent 状态感知**：自动识别 Pane 内运行的编码 Agent，并在侧边栏实时展示 `working`（运行中）、`blocked`（等待人工审批/输入）、`idle`（空闲）、`done`（已完成）、`unknown` 等状态；支持桌面/终端/应用内 Toast 与声音提醒。
- **持久化会话与恢复**：后台 Server 持有终端会话，断连、关闭终端窗口或 SSH 掉线后 Agent 仍持续运行；重启 Server 后还支持将受支持的 Agent 恢复到其原生对话会话（`resume_agents_on_restore = true`）。
- **内置 Git Worktree 管理**：支持直接通过快捷键或 CLI 创建、打开、清理独立 Git Worktree 工作区，方便多 Agent 并行开发互不冲突。
- **远程 SSH 与多机管理**：支持直接通过 `--remote` 连接远端 Herdr Server，或通过 `herdr machine` 保存并跨机执行命令。
- **Agent 间自动化**：提供 JSON 输出的 CLI 原语与 Socket API（每个受管 Pane 自动注入 `HERDR_ENV=1`、`HERDR_WORKSPACE_ID`、`HERDR_TAB_ID`、`HERDR_PANE_ID`），主 Agent 可编程式分屏、启动子 Agent、发送 Prompt 并等待其状态变化。

---

## 安装与初始化

### 1. 安装

```bash
# macOS / Linux（官方脚本）
curl -fsSL https://herdr.dev/install.sh | sh

# macOS（Homebrew）
brew install herdr

# mise
mise use -g herdr
```

### 2. 初始化配置与补全

```bash
# 生成默认配置文件
mkdir -p ~/.config/herdr
herdr --default-config > ~/.config/herdr/config.toml

# 校验配置文件是否有语法或配置错误
herdr config check

# 生成 zsh 自动补全（可重定向到 fpath 目录或 eval）
herdr completion zsh
```

### 3. 安装 Agent 官方集成（推荐）

Herdr 默认可以通过终端输出启发式检测 Agent，但安装官方集成（Hooks / Plugins）后，**状态上报（working/blocked/done）与会话恢复会更准确**：

```bash
# 查看各 Agent 集成状态（claude、codex、opencode、cursor、antigravity-cli 等）
herdr integration status

# 安装指定 Agent 的集成（示例）
herdr integration install claude
herdr integration install codex
```

---

## 快捷键速查（Keybindings）

Herdr 采用类似 `tmux` 的 **前缀键（Prefix）** 机制，默认前缀键为 **`Ctrl+b`**。  
操作方式：**先按 `Ctrl+b`，松开后再按功能键**。

> **最实用的发现技巧**：在 Herdr 内随时按 **`Ctrl+b` 再按 `?`**，可弹出**可实时搜索的快捷键面板**。

### 新手必记 6 个核心快捷键

| 功能 | 快捷键（默认 `prefix = Ctrl+b`） | 说明 |
| :--- | :--- | :--- |
| **查看所有快捷键** | `prefix + ?` | 打开可搜索的实时快捷键列表 |
| **左右 / 上下分屏** | `prefix + v` / `prefix + -` | 右侧新建 Pane / 下方新建 Pane |
| **在 Pane 间移动** | `prefix + h / j / k / l` | Vim 风格切换焦点窗格 |
| **新建 Tab** | `prefix + c` | 在当前 Workspace 新建标签页 |
| **切换 Workspace** | `prefix + w` | 打开 Workspace 选择器 |
| **脱离会话（Detach）** | `prefix + q` | 退出前端界面，后台 Agent 继续运行 |

### Pane（窗格）操作

| 功能 | 快捷键 | 说明 |
| :--- | :--- | :--- |
| 左右分屏（垂直分割） | `prefix + v` | 在右侧拆分新窗格 |
| 上下分屏（水平分割） | `prefix + -`（minus） | 在下方拆分新窗格 |
| 移动焦点窗格 | `prefix + h / j / k / l` | 左 / 下 / 上 / 右 |
| 轮询切换窗格 | `prefix + Tab` / `prefix + Shift+Tab` | 下一个 / 上一个 Pane |
| 缩放（全屏聚焦）当前 Pane | `prefix + z` | 再次按下恢复原布局 |
| 进入调整大小模式 | `prefix + r` | 调整分屏比例 |
| 重命名当前 Pane | `prefix + Shift+p` | 自定义窗格名称 |
| 编辑回滚内容（Scrollback） | `prefix + e` | 打开编辑器查看/复制终端历史输出 |
| 关闭当前 Pane | `prefix + x` | 关闭焦点窗格 |

### Tab（标签页）操作

| 功能 | 快捷键 | 说明 |
| :--- | :--- | :--- |
| 新建 Tab | `prefix + c` | 默认会提示输入标签名 |
| 下一个 / 上一个 Tab | `prefix + n` / `prefix + p` | 在当前工作区切换标签页 |
| 按编号直达 Tab | `prefix + 1` ~ `9` | 快速切换到第 1~9 个 Tab |
| 重命名 Tab | `prefix + Shift+t` | 修改当前 Tab 名称 |
| 关闭 Tab | `prefix + Shift+x` | 关闭当前标签页 |

### Workspace 与 Git Worktree 操作

| 功能 | 快捷键 | 说明 |
| :--- | :--- | :--- |
| 打开 Workspace 选择器 | `prefix + w` | 快速切换工作区 |
| 快速跳转（Goto） | `prefix + g` | 快速定位 Workspace / Tab / Agent |
| 新建 Workspace | `prefix + Shift+n` | 创建新工作区 |
| 新建 Git Worktree | `prefix + Shift+g` | 直接创建并打开独立 Git Worktree 工作区 |
| 重命名 Workspace | `prefix + Shift+w` | 修改当前工作区名称 |
| 关闭 Workspace | `prefix + Shift+d` | 关闭当前工作区（默认二次确认） |
| 展开 / 收起侧边栏 | `prefix + b` | 切换左侧状态栏显示 |

### 通知、系统与导航模式

| 功能 | 快捷键 | 说明 |
| :--- | :--- | :--- |
| 跳转到最新通知目标 | `prefix + o` | 快速跳到 `blocked` 或 `done` 的 Agent 所在 Pane |
| 打开设置面板 | `prefix + s` | 交互式调整常用设置 |
| 热重载配置 | `prefix + Shift+r` | 重新加载 `~/.config/herdr/config.toml` |
| 脱离会话（Detach） | `prefix + q` | 断开客户端，后台进程不中断 |
| 远程图片粘贴 | `Ctrl+v` | 仅在 `herdr --remote` 模式下生效 |

> **导航模式（Navigate Mode）内键位**：`↑ / ↓` 切换 Workspace，`h / j / k / l`（或左右方向键）在 Pane 间移动，`Enter` 确认，`Esc` 退出。
>
> **鼠标支持**：默认开启 `mouse_capture = true`，可直接鼠标点击切换侧边栏与 Pane、滚轮滚动输出、划选文本自动复制（`copy_on_select = true`）。若需把点击交给外层终端（如 `Cmd+点击` 打开链接），可在配置中关闭 `mouse_capture`。

---

## 常规 CLI 命令速查

### 1. 日常启停、更新与状态

```bash
herdr                       # 启动或重新连接默认持久化会话
herdr status                # 查看本地客户端与后台 Server 状态及版本
herdr server reload-config  # 热重载运行中 Server 的配置
herdr server stop           # 停止后台 Server（会终止所有受管 Pane 进程，慎用）
herdr update                # 检查并更新到最新版本（加 --handoff 可热交接）
herdr config check          # 检查 config.toml 配置合法性
herdr config reset-keys     # 备份配置并重置自定义快捷键
```

### 2. 命名会话管理（多组独立 Server）

```bash
herdr --session work        # 启动或连接到名为 work 的持久化会话
herdr session list          # 列出所有会话
herdr session attach work   # 连接到指定会话
herdr session stop work     # 停止指定会话
herdr session delete work   # 删除已停止的会话
```

### 3. Workspace 与 Git Worktree 管理

```bash
# Workspace
herdr workspace list
herdr workspace create --cwd ~/project --label api
herdr workspace focus <workspace-id>
herdr workspace close <workspace-id>

# Git Worktree（并行隔离开发利器）
herdr worktree list
herdr worktree create --branch feat/auth --label auth   # 创建并打开新 Worktree 工作区
herdr worktree open --path <path>                       # 打开已有 Worktree（也支持 --branch <name>）
herdr worktree remove --workspace <workspace-id>        # 移除 Worktree
```

### 4. 远程 SSH 与多机管理

```bash
# 直接通过 SSH 连接到远端 Herdr Server（默认使用本地快捷键）
herdr --remote user@host
herdr --remote user@host --session dev

# 保存并管理常用 SSH 机器
herdr machine add user@host
herdr machine list
herdr machine status
herdr machine reconnect <label-or-id>

# 跨机器执行控制命令
herdr --machine <label-or-id> agent list
```

### 5. Agent 与 Pane 控制（脚本 / 多 Agent 编排）

大多数控制命令返回 JSON（`pane read`、`agent read` 等输出读取命令默认返回纯文本），常用 ID 格式为 Workspace `w1`、Tab `w1:t1`、Pane `w1:p1`。

```bash
# 查看当前运行的 Agent 与 Pane
herdr agent list
herdr pane list
herdr pane current

# 在后台新建分屏（--no-focus 保持用户当前焦点不变）
herdr pane split --current --direction right --cwd "$PWD" --no-focus

# 在指定 Pane 中运行普通命令并等待输出
herdr pane run w1:p2 "npm test"
herdr pane wait-output w1:p2 --match "PASS" --timeout 120000
herdr pane read w1:p2 --source recent-unwrapped --lines 100

# 在空闲 Shell Pane 中启动指定编码 Agent、发送 Prompt 并等待完成或阻塞
herdr agent start reviewer --kind claude --pane w1:p2
herdr agent prompt reviewer "请审查当前分支的改动" --wait
herdr agent wait reviewer --until done --until blocked
herdr agent read reviewer --lines 120
```

---

## 典型日常用法与实用技巧

### 1. 标准多 Agent 并行工作流

1. 在项目根目录执行 `herdr` 进入主界面。
2. 按 `prefix + Shift+g` 创建一个新的 Git Worktree 工作区（隔离分支与文件改动）。
3. 在左侧 Pane 启动编码 Agent（如 `claude` 或 `codex`），按 `prefix + v` 在右侧分屏跑测试/开发服务器。
4. 切回其他 Workspace 继续并行任务；当后台 Agent 需要审批（`blocked`）或完成（`done`）时，根据侧边栏状态点/提示音，按 `prefix + o` 一键跳过去处理。
5. 临时合盖或关闭终端前按 `prefix + q` 脱离，下次执行 `herdr` 原样恢复现场。

### 2. 终端内直接看代码改动 / Diff（`lazygit` + `git-delta` 悬浮弹窗）

Herdr 本身不内置文件树与 Diff 视图。为了避免每次都要切出去开 VSCode，最顺手的做法是安装 `lazygit` 与 `git-delta`，并绑成 Herdr 的模态弹窗（不破坏现有分屏布局）：

**1）安装工具（macOS）：**

```bash
brew install lazygit git-delta
```

**2）在 `~/.config/herdr/config.toml` 中绑定弹窗快捷键：**

```toml
[[keys.command]]
key = "prefix+alt+g"
type = "popup"
command = "lazygit"
width = "90%"
height = "90%"
```

保存后按 `prefix + Shift+r`（或执行 `herdr server reload-config`）热重载生效。

**3）日常使用：**

- 在任意 Workspace 或 Worktree 中，按 **`Ctrl+b` 再按 `Option+g`**，原地弹出 `lazygit` 悬浮窗；
- 左侧浏览所有修改过的文件，右侧实时高亮查看 Diff（支持鼠标点击、滚轮翻页、`Space` 暂存、`c` 提交、`d` 丢弃改动、切回主仓库后一键 `M` 合并分支）；
- 看完按 **`q`** 关闭弹窗，直接回到原来的 Agent 界面。

### 3. 常用配置项参考（`~/.config/herdr/config.toml`）

```toml
[theme]
name = "catppuccin"              # 可选：tokyo-night, dracula, nord, gruvbox, one-dark 等
auto_switch = false              # 设为 true 可跟随系统/终端浅色深色自动切换

[keys]
prefix = "ctrl+b"                # 如习惯 tmux 可改回 ctrl+a 等

[ui]
agent_panel_sort = "priority"    # "spaces"（按工作区分组）或 "priority"（按待处理优先级排序）
status_indicators = "dots"       # "dots"（圆点）或 "symbols"（静态符号）
hide_tab_bar_when_single_tab = false

[ui.toast]
delivery = "system"              # 可选：off / herdr / terminal / system

[ui.sound]
enabled = true                   # 后台 Agent 状态变化时播放提示音

[session]
resume_agents_on_restore = true  # Server 重启后自动恢复支持的 Agent 原生会话

[experimental]
# macOS / 中文输入法用户推荐按需开启：
# 进入 prefix 模式时自动临时切回英文输入法，避免中文输入法拦截快捷键
switch_ascii_input_source_in_prefix = true
# 解决 Claude Code / Codex 等 TUI 隐藏光标导致中文输入法候选框位置错乱的问题
reveal_hidden_cursor_for_cjk_ime = true
```

修改配置后，在 Herdr 内按 `prefix + Shift+r` 或在终端执行 `herdr server reload-config` 即可生效。

---

## 实测记录

- 待补充（可记录实际并行体验、与 tmux / Ghostty 的兼容性、Agent 状态检测准确度及资源占用）。

## 与其他工具的对比 / 机制关联

- 控制面状态追踪与持久化会话设计可关联至 [Harness](../../harness/README.md)。
- 多 Agent 分工协作流程可关联至 [工作流](../../workflows/README.md)。
