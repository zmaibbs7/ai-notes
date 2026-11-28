# Codex、Claude Code、DeepSeek Harness (DSH) 与 Pi 使用技巧与命令对照

> 状态：
> - **Codex**：基于本地 `codex-cli 0.170.0` 实测命令/参数与官方公开资料整理；
> - **Claude Code**：基于本地 `2.1.328 (Claude Code)` 实测命令/参数与官方公开资料整理；
> - **DeepSeek Harness (DSH)**：基于官网与官方仓库公开资料整理，待本地安装实测后补充；
> - **Pi**：基于 `pi.dev` / `@earendil-works/pi-coding-agent`（原 `@mariozechner/pi-coding-agent`）官方公开资料整理，待本地安装实测后补充。
>
> 注：本文遵循 [Agent 与工作流](../README.md) 的记录原则，区分**实测结果**、**公开资料**与**推测**。由于四者在工作流和能力上有大量交集，本文采用**横向命令对照 + 共性方法论 + 各工具差异化技巧**的结构编排，方便日常切换速查。

---

## 一、整体定位与架构总览

| 维度 | Codex (OpenAI) | Claude Code (Anthropic) | DeepSeek Harness / DSH (DeepSeek，公开资料) | Pi (Earendil Works / 原 Mario Zechner，公开资料) |
| :--- | :--- | :--- | :--- | :--- |
| **定位形态** | 终端编码 Agent CLI（配套 Desktop / Cloud） | 终端编码 Agent CLI（配套 Desktop / IDE / Cloud） | 开源、插件化的 Agent Runtime / Harness（基于 Cordis 架构） | 极简、透明、高度可定制的开源终端编码 Agent |
| **开源情况** | CLI 开源（Apache-2.0） | 闭源商业 CLI（插件/配置生态开放） | 开源（MIT，[deepseek-ai/deepseek-harness](https://github.com/deepseek-ai/deepseek-harness)） | 开源（[pi.dev](https://pi.dev) / `earendil-works/pi`） |
| **默认交互界面** | 终端 TUI（支持 `--no-alt-screen` 内联模式） | 终端 TUI（支持 `--bg` 后台与 `--desktop`） | Web Workbench（`http://127.0.0.1:3080`），亦支持 Headless / SDK / ACP 及社区 TUI | 终端 TUI（含交互式树状会话视图 `/tree`），亦支持 Print / JSON / RPC 模式 |
| **核心心智模型** | `AGENTS.md` 分层指令 + `Sandbox × Approval` 正交权限控制 | `CLAUDE.md` 记忆体系 + 权限模式切换 + Hooks / Skills / Subagents | **万物皆插件（Everything-is-a-Plugin）**，通过 Profile 与多层 `cordis.patch.yml` 组合运行环境 | **极小 Core Loop + 透明树状 JSONL 会话 + TypeScript 热重载扩展**，多模型自由切换 |
| **全局配置入口** | `~/.codex/config.toml`（`$CODEX_HOME`） | `~/.claude/settings.json`、`~/.claude.json` | `~/.dsh/settings.yaml`、`~/.dsh/cordis.patch.yml`（`$DSH_HOME`） | `~/.pi/agent/`（含 `AGENTS.md`、`mcp.json`、`extensions/`、`skills/`、`sessions/`） |
| **项目指令 / 覆写** | `AGENTS.md`（全局/仓库/子目录逐级加载） | `CLAUDE.md`、`CLAUDE.local.md`、`.claude/rules/` | Profile 级 `cordis.patch.yml` 与命令行 `--patch <file>` | `AGENTS.md` / `CLAUDE.md`（支持父目录逐级加载）、`.pi/extensions/`、`.pi/skills/` |
| **典型适用场景** | 明确权限边界的本地修改、CI 审查（`codex review`）、结构化无头执行 | 复杂长任务规划（Plan Mode）、深度自定义工作流（Hooks/Subagents）、多会话并行 | 按需拼装 Agent 外围脚手架、会话内动态写插件、基座模型干净评测（Minimal） | 多模型混用、树状分支试错（`/tree`）、轻量 TypeScript 二开、低噪声长对话 |

### 通用运行原理：Agent Loop

尽管四款工具形态和配置各异，它们的底层本质都是**围绕大模型的“感知 → 决策 → 执行 → 反馈”循环（Agent Loop）**——CLI / Harness 负责在模型外围组装上下文、执行本地工具并把结果循环喂回模型，直到任务完成：

```mermaid
flowchart TD
    U["用户输入任务 (Prompt)"] --> C["组装上下文 (系统提示词 + AGENTS/CLAUDE.md + 历史对话 + 工具清单)"]
    C --> M["调用大模型 (推理并决定下一步)"]
    M --> D{"需要调用工具？"}
    D -- "否（任务完成或需人工确认）" --> O["输出最终结果给用户"]
    D -- "是（读/改文件、执行 Shell、调用 MCP）" --> G["权限与安全门禁 (Approval / Sandbox / Hooks)"]
    G --> T["在本地环境执行工具并采集输出"]
    T --> K["结果追加回上下文 (窗口紧张时触发 /compact 压缩)"]
    K --> M
```

理解这个循环，就能快速对应上文与下文的各类配置项：
- **上下文组装阶段**：决定模型“看到什么”——`AGENTS.md` / `CLAUDE.md`、Skills、MCP 工具定义和历史消息都在这里拼装（Pi 的 `/tree`、Claude Code 的 `--bare` 本质上都是在控制这一层）。
- **权限与门禁阶段**：决定工具“能不能跑”——Codex 的 `Sandbox × Approval`、Claude Code 的权限模式与 `PreToolUse` Hooks、DSH 的策略插件、Pi 的 `--tools` 裁剪都在拦截这一层。
- **循环回写阶段**：每跑一次 Shell 或读一次大文件，输出都会追加进上下文并再次调用大模型；因此“一任务一会话”、`!!cmd` 静默执行与 `/compact` 压缩，本质都是在防止循环把上下文撑爆或带偏。

---

## 二、高频功能与命令横向对照表

以下将四者**相同功能的不同命令**并排对照，日常切换工具时可直接按场景查表。

### 1. 安装、认证与自检

| 功能 | Codex（本地实测） | Claude Code（本地实测） | DSH（官网资料） | Pi（官方资料） |
| :--- | :--- | :--- | :--- | :--- |
| **安装 / 快速运行** | `npm i -g @openai/codex` 或 `brew install codex` | 官方安装脚本 / `claude install [stable\|latest]` | `npx @deepseek-ai/dsh web` 或 `npm i -g @deepseek-ai/dsh`（需 Node.js >= 24.9.0） | `curl -fsSL https://pi.dev/install.sh \| sh` 或 `npm i -g --ignore-scripts @earendil-works/pi-coding-agent`（需 Node.js >= 22.19） |
| **登录 / 凭据管理** | `codex login` / `codex logout` | `claude auth` / `claude setup-token` | Web UI `Settings -> Models`（写入 `~/.dsh/.credentials.yaml`）或环境变量 `DEEPSEEK_API_KEY` | 各模型 Provider API Key 环境变量或内置登录流程 |
| **环境诊断 / 查看列表** | `codex doctor` | `claude doctor`（会话内 `/doctor` 可修复） | `dsh --dump-config`（打印最终生效配置树） | `pi list`（列出已安装包、本地扩展与 Skills）、`pi --list-models` |
| **升级更新** | `codex update` | `claude update`（或 `upgrade`） | 重新安装 `@deepseek-ai/dsh` 或源码 `pnpm install && pnpm run build` | `pi update`（`--extensions` / `--all` / `--models`） |

### 2. 启动、模型选择与配置集

| 功能 | Codex（本地实测） | Claude Code（本地实测） | DSH（官网资料） | Pi（官方资料） |
| :--- | :--- | :--- | :--- | :--- |
| **交互式启动** | `codex` 或 `codex "初始任务"` | `claude` 或 `claude "初始任务"` | `dsh web`（等价 `dsh --profile web`） | `pi` |
| **指定 / 切换模型** | `codex -m <model>` | `claude --model <alias\|name>`（如 `opus` / `sonnet`） | `~/.dsh/settings.yaml` 的 `providers` 或 Web UI 切换 | `pi --list-models` 查看；会话内 `Ctrl+L`（`/model`）或 `Ctrl+P` 轮换 |
| **调节推理强度** | `config.toml` 或 `-c model_reasoning_effort=...` | `claude --effort <low\|medium\|high\|xhigh\|max>` | 随模型与 Preset 配置 | 会话内 `Shift+Tab` 循环切换思考强度（如 off / low / high） |
| **切换 Profile / 配置覆写** | `codex -p <name>`（叠加 `$CODEX_HOME/<name>.config.toml`）<br>`codex -c key=value` | `claude --settings <file\|json>`<br>`claude --setting-sources user,project,local` | `dsh --profile <name>`（简写 `dsh <name>`）<br>`dsh <profile> --patch ./extra.yml` | `pi -e ./ext.ts`（单次加载扩展）、`pi --skill ./path`（单次加载 Skill） |
| **接入本地/开源模型** | `codex --oss --local-provider ollama\|lmstudio` | 自定义 Provider / 环境变量（Bedrock/Vertex/代理） | `settings.yaml` 配置 OpenAI 兼容 `baseUrl`，或 `ollama launch dsh` | 原生多 Provider 架构，支持自由切换任意兼容模型 |
| **纯净 / 排障模式** | `codex exec --ignore-user-config --ignore-rules` | `claude --safe-mode`（禁用全部用户自定义）<br>`claude --bare`（极简模式，跳过 hooks/CLAUDE.md） | `Minimal` Preset（剥离外围脚手架，用于干净评测模型） | `pi --no-extensions --no-skills --no-context-files` |

### 3. 会话恢复、后台与非交互（Headless）

| 功能 | Codex（本地实测） | Claude Code（本地实测） | DSH（官网资料） | Pi（官方资料） |
| :--- | :--- | :--- | :--- | :--- |
| **单次非交互执行** | `codex exec "任务"`（简写 `codex e`，支持 stdin 管道） | `claude -p "任务"`（`--print`，支持 stdin 管道） | `dsh headless "任务"`（等价 `dsh --profile headless "任务"`） | `pi -p "任务"`（Print 模式） |
| **结构化 / JSON 输出** | `codex exec --json`（JSONL）<br>`--output-schema <file>` / `-o <file>` | `claude -p --output-format json\|stream-json`<br>`--json-schema '<schema>'` | SDK 模式（JSON-RPC stdio：`dsh --profile sdk`） | `pi --mode json -p "任务"`（结构化事件流）<br>`pi --mode rpc`（JSONL RPC over stdio） |
| **继续最近会话** | `codex resume --last` | `claude -c`（`--continue`） | 持久化在对应 Profile 会话记录中（Web UI 直接续接） | `pi -c`（`--continue`） |
| **选择 / 按 ID 恢复会话** | `codex resume [id\|name]`（`--all` 跨目录） | `claude -r [id\|name]`（`--resume`，支持 `--from-pr`） | 通过 Web UI 会话列表恢复 | `pi -r`（`--browse` 历史浏览器）或 `pi --session <path\|id>` |
| **分叉（Fork）/ 树状分支** | `codex fork [--last]` | `claude --resume <id> --fork-session` | — | 会话内 `/tree`（任意节点分支跳转）与 `/fork`（拆分为独立会话文件） |
| **不落盘临时会话** | `codex exec --ephemeral` | `claude -p --no-session-persistence` | — | `pi --no-session` |
| **后台会话管理** | `codex agents`（会话指挥中心） | `claude --bg` + `claude agents / attach / logs / stop / rm` | Web/SDK 后台常驻（注意保持 `stdin` 不断开） | 配合 `herdr` / `tmux` 或 `--mode rpc` 由外部托管 |
| **代码审查命令** | `codex review`（`--uncommitted` / `--base <branch>` / `--commit <sha>`） | `claude ultrareview [target]`（云端多 Agent 审查） | `Code` Preset 下通过 Prompt 或社区 `codsh` 触发 | 可通过 Skill 或自定义 `/command` 扩展封装 |

### 4. 权限、沙箱与工作区隔离

| 功能 | Codex（本地实测） | Claude Code（本地实测） | DSH（官网资料） | Pi（官方资料） |
| :--- | :--- | :--- | :--- | :--- |
| **权限 / 审批模式** | `-a on-request\|never`（或 `--approve-for-me` 自动审阅） | `--permission-mode plan\|manual\|acceptEdits\|auto\|dontAsk\|bypassPermissions` | 由挂载的插件与策略层控制（如策略/治理插件） | 默认与用户同权限运行；通过 TypeScript Extension 生命周期钩子自定义拦截/确认门禁 |
| **沙箱 / 限制工具范围** | `-s read-only\|workspace-write\|danger-full-access` | `--restricted`（移除代码执行与 WebFetch）<br>`--tools` / `--allowedTools` / `--disallowedTools` | 通过 Profile/Bundle 裁剪挂载的工具插件（如 `Minimal`） | `pi --tools read,grep,find,ls`（只读裁剪工具集）<br>`pi --tools +codemode`（单次启用沙箱代码模式） |
| **全跳过模式（仅限隔离环境）** | `--dangerously-bypass-approvals-and-sandbox` | `--dangerously-skip-permissions` | — | 默认即无强制交互审批（安全边界依赖 Extension 或外部沙箱） |
| **Git Worktree 隔离** | `codex --worktree` | `claude -w [name]`（`--worktree`，可配 `--tmux`） | 配合外部工具（如 `herdr`）或 Git Worktree 目录启动 | 配合外部工具（如 `herdr`）或 Git Worktree 目录启动 |
| **追加可访问目录** | `codex --add-dir <dir>` | `claude --add-dir <dir...>` | 在工作区/插件配置中指定路径 | 按需通过 Prompt / 工具或扩展访问 |

### 5. 扩展、协议与生态集成

| 功能 | Codex（本地实测） | Claude Code（本地实测） | DSH（官网资料） | Pi（官方资料） |
| :--- | :--- | :--- | :--- | :--- |
| **MCP 管理** | `codex mcp` / `config.toml` 配置 | `claude mcp` / `.mcp.json` / `--mcp-config` | 通过对应插件/Bundle 接入 | `pi mcp list \| add \| remove`（`~/.pi/agent/mcp.json`） |
| **插件 / 能力扩展** | `codex plugin` + Skills | `claude plugin` + Skills + Hooks + Custom Agents（`--agents`） | `dsh plugin --profile <name> add <pkg>`（底层 `pnpm`）+ Creator Mode 动态写插件 | `pi install npm:<pkg>\|git:<src>`（`-l` 项目级）；TypeScript Extensions（`~/.pi/agent/extensions/`、`.pi/extensions/`）；Skills（`/skill:name`） |
| **IDE / 外部客户端桥接** | `codex app` / `codex app-server` / `--remote` | `claude --ide` / `--desktop` / `--remote-control` | `dsh --profile acp` / `dsh --profile sdk` / VS Code 扩展 | `pi --mode rpc`（stdio JSONL RPC，便于任意外层客户端/编排器集成） |
| **从其他工具迁移配置** | — | `claude import [source]` | 兼容标准环境变量与 OpenAI 兼容 Provider | 直接兼容 `AGENTS.md`、`CLAUDE.md` 与 `.agents/skills/` |

### 6. 交互模式高频快捷操作（终端 TUI 工具对照）

| 操作意图 | Codex TUI | Claude Code TUI | Pi TUI（官方资料） |
| :--- | :--- | :--- | :--- |
| **切换规划 / 权限 / 思考强度** | 启动参数 `-s` / `-a`，或会话内 `/plan`、`/approvals` | `Shift+Tab` 循环切换（Normal / Auto-Accept / Plan Mode） | `Shift+Tab` 循环切换思考强度（off / low / high）；`Ctrl+L` 或 `Ctrl+P` 切模型 |
| **压缩上下文** | `/compact` | `/compact [保留重点指令]` | `/compact [保留重点指令]` |
| **清空 / 分支 / 重载** | `/new` | `/clear` | `/tree`（树状切换/分支）、`/fork`、`/reload`（热重载配置/扩展/`AGENTS.md`） |
| **查看上下文 / 状态** | `/status` | `/context`、`/cost`、`/status` | `/tree` 查看历史节点与路径 |
| **引用文件 / 执行 Shell** | `@文件路径` | `@文件路径`、`!命令`（执行本地 Shell 并注入输出） | `@文件路径`、`!命令`（输出进模型上下文）、`!!命令`（静默执行不进上下文） |
| **运行中介入 / 中断回退** | `Esc` / `Ctrl+C` | `Esc` 中断、双击 `Esc` 回退检查点（`/rewind`） | 运行中按 `Enter` 发送 **Steering** 实时纠偏；`Alt+Enter` 发送 **Follow-up** 排队 |

---

## 三、通用实战技巧（四者相通的方法论）

无论使用 Codex、Claude Code、DSH 还是 Pi，以下 5 条实践几乎完全通用，是最直接的提效手段：

### 1. 项目规范文件“短而硬”，多工具共用一份真相
- **写什么**：只写 Agent 猜不到但会踩坑的硬规则——构建/单测/Lint 命令、目录边界、命名约定、禁止触碰的目录、提交规范；**不要把整份架构百科塞进去**（会持续消耗上下文预算）。
- **多工具复用技巧**：Codex 和 Pi 原生读 `AGENTS.md`（Pi 亦兼容 `CLAUDE.md` 与 `.agents/skills/`），Claude Code 读 `CLAUDE.md`。同一仓库混用多工具时，建议把公共规范维护在 `AGENTS.md`，在 `CLAUDE.md` 中引用它（如 `@AGENTS.md` 或软链接）并仅保留 Claude 专属补充，避免多份规范漂移。

### 2. 复杂改动坚持“先读后规划，再动手”
- 涉及多文件重构或需求不明确时，先让 Agent 在只读状态下输出改动清单、边界条件与验证方式：
  - **Claude Code**：按 `Shift+Tab` 切到 **Plan Mode**（或 `--permission-mode plan`）；
  - **Codex**：先用 `-s read-only` 调研出方案，确认后再切 `workspace-write` 执行；
  - **Pi**：用 `pi --tools read,grep,find,ls` 锁定只读工具集，或在 `/tree` 中开实验分支验证思路；
  - **DSH**：先在规划阶段确认方案与要改动的插件/文件，再放开写操作。

### 3. 做好“上下文卫生”，别把一个会话用到天荒地老
- **一任务一会话**：完成一个独立 Feature 或修完一个 Bug 后，及时 `/clear` / `/new` 或利用 Pi 的 `/tree` 回到干净节点，避免历史报错日志与无关 diff 干扰后续推理。
- **定向压缩优于被动截断**：上下文偏长但任务未完时，主动执行带约束的压缩（如 `/compact 保留接口契约、已修改文件列表和未通过的测试`），比等到自动压缩丢失关键细节更可控。
- **调研与实现分离**：大范围代码库探索尽量交给只读子 Agent（Subagent）或独立分支会话，只把提炼后的结论带回主会话。

### 4. 把 Headless 模式当成“可编程的 Unix 管道”
四者都提供非交互入口，非常适合接入 Git Hook、CI 或本地脚本：
```bash
# Codex：输出结构化 JSON 或直接把最终结论写入文件
git diff main...HEAD | codex exec "列出所有潜在破坏性变更" -o review.md

# Claude Code：限制预算并输出 JSON，适合脚本消费
git diff main...HEAD | claude -p "检查并发与错误处理隐患" \
  --output-format json --max-budget-usd 1.0 --no-session-persistence

# DSH（官网资料）：单次无头任务执行
dsh headless "运行测试套件并汇总失败用例的根因"

# Pi（官方资料）：Print 模式 + 结构化 JSON 事件流
pi --mode json -p "检查 src/ 下的循环依赖并输出修复建议"
```

### 5. 配合 Git Worktree 与多 Agent 管理器并行开发
- 不要在同一个工作目录同时开两个写代码的 Agent（必然互相覆盖文件与暂存区）。
- 轻量并行：直接用 `codex --worktree` 或 `claude -w feat-a` 自动拉起隔离 Worktree。
- 重度多任务并行（同时跑 Codex + Claude Code + Pi + 测试终端）：推荐配合 [herdr](multi-agent-managers/herdr.md) 统一管理 Worktree、接收 `blocked` / `done` 状态通知并一键跳转处理。

---

## 四、各工具专属亮点与差异化技巧

下面只记录每个工具**独有或最具代表性**的机制与技巧，不重复上文共性内容。

### 1. Codex 专属技巧（本地 `codex-cli 0.170.0` 实测）

1. **`Sandbox × Approval` 正交组合，按信任度精确配档**
   - **安全探索档**：`codex -s read-only -a on-request`（只读分析代码库，绝不意外改文件）。
   - **日常高效档**：`codex --approve-for-me`（使用 `workspace-write` 沙箱，并将审批请求交给自动审阅）。
   - **全自动 CI / 外部容器档**：`codex exec -s workspace-write -c approval_policy="never"`；仅在完全隔离的容器/沙箱内才考虑 `--dangerously-bypass-approvals-and-sandbox`。
2. **用 Profile（`-p`）+ `-c` 快速切换多套配置**
   - `codex -p <name>` 会把 `$CODEX_HOME/<name>.config.toml` 叠加在基础 `~/.codex/config.toml` 之上，适合拆出 `fast.config.toml`（低推理强度日常改小 bug）与 `deep.config.toml`（高推理强度攻克复杂问题）。
   - 临时单次覆写无需改文件，直接用 `-c key=value`（支持点号路径与 TOML 解析），例如：
     ```bash
     codex -c model="o3" -c 'sandbox_permissions=["disk-full-read-access"]'
     ```
3. **内置非交互代码审查 `codex review`**
   - 不用自己拼 diff 管道，直接按 Git 语义审查：
     ```bash
     codex review --uncommitted          # 审查当前未提交改动（含暂存/未暂存/未跟踪）
     codex review --base main            # 审查当前分支相对 main 的全部改动
     codex review --commit <SHA>         # 审查指定提交
     ```
4. **结构化输出与结果落盘（适合自动化流水线）**
   - `codex exec --output-schema schema.json -o result.json "..."` 可强制最终回答符合指定 JSON Schema，并把最终消息写入文件，省去正则提取。
5. **内联终端模式（`--no-alt-screen`）**
   - 在需要保留终端原生滚动历史（或配合某些终端分屏工具复制输出）时，加上 `--no-alt-screen` 即可禁用全屏 alternate screen。

---

### 2. Claude Code 专属技巧（本地 `2.1.328` 实测）

1. **用 Hooks 把“软约束”变成“确定性门禁”**
   - `CLAUDE.md` 是给模型的建议（可能被忽略），而 `settings.json` 里的 **Hooks**（如 `PreToolUse`、`PostToolUse`、`Stop`）是确定性脚本执行：
     - `PostToolUse`（编辑文件后）：自动跑 `prettier` / `gofmt` / 类型检查，让错误立刻反馈回当前回合；
     - `PreToolUse`：拦截危险命令或禁止修改敏感文件；
     - `Stop`：任务结束时触发系统通知（与 `herdr integration install claude` 原理一致）。
2. **原生后台会话（`--bg`）+ Worktree（`-w`）组合**
   - 不依赖外部多路复用器也能在后台并行跑长任务：
     ```bash
     claude --bg -w feat-auth -n "auth-refactor" "按设计文档重构鉴权模块并补齐单测"
     claude agents              # 查看后台运行的会话列表与短 ID
     claude logs <id|name>      # 查看近期终端输出
     claude attach <id|name>    # 切回前台交互接管
     claude rm <id>             # 安全清理后台任务及其 Worktree（对话仍可 --resume）
     ```
3. **精准控制提示词缓存与无头成本**
   - 在 CI / 自动化场景下，结合 `--max-budget-usd <amount>` 设硬预算上限，用 `--bare` 跳过不必要的插件与自动发现以加速冷启动；
   - 团队共享批量调用时，可关注 `--exclude-dynamic-system-prompt-sections` 以提升跨机器 Prompt Cache 命中率。
4. **排障与受限环境两把利器**
   - 配置或插件异常时，用 `claude --safe-mode` 一键禁用全部用户自定义（`CLAUDE.md`、Skills、Hooks、MCP、插件等）快速定位是工具问题还是配置问题；
   - 只需审查或处理不可信仓库时，用 `claude --restricted` 自动移除命令执行与 `WebFetch` 工具，并把文件访问锁死在当前工作目录。
5. **从其他编码 Agent 一键导入配置**
   - 本地版本已提供 `claude import [source]` 子命令，迁移既有配置时可先尝试自动导入。

---

### 3. DeepSeek Harness / DSH 专属技巧（官网与官方仓库资料）

1. **理解 Cordis 四层配置叠加模型，用 `--dump-config` 排障**
   - DSH 启动 Profile 时，从空根开始按固定顺序逐层叠加（后层按行覆盖前层）：
     1. **Bundle 层**：Profile 清单 `dsh.profile.bundles` 声明的内置/第三方包（如 `@deepseek-ai/dsh-base`、`@deepseek-ai/dsh-web-app`、`@deepseek-ai/dsh-headless`、`@deepseek-ai/dsh-sdk-app`、`@deepseek-ai/dsh-acp-app`）；
     2. **Profile 级 Patch**：`$DSH_HOME/profiles/<name>/cordis.patch.yml`；
     3. **Home 级共享 Patch**：`$DSH_HOME/cordis.patch.yml`（跨所有 Profile 生效的本机偏好）；
     4. **CLI 临时覆写**：`dsh <profile> --patch ./extra.yml`。
   - **关键注意（易踩坑）**：`cordis.patch.yml` 中对已有条目的 `config` 修改是**整块替换而非深度合并**。每次改动后建议执行：
     ```bash
     dsh --dump-config            # 查看叠加后的最终生效配置树
     dsh --dump-default-config    # 查看不含用户覆写的默认配置树（对照 diff 极快）
     ```
   - Patch 写法示例（向指定 Profile 插入插件或覆写配置）：
     ```yaml
     - insert:
         - id: schedule
           name: '@deepseek-ai/dsh-schedule'
     - id: session-telemetry-otel
       config:
         mode: FULL   # FULL / FEEDBACK_ONLY / DISABLED
     ```
2. **按场景切换内置 Presets（特别是 Creator 与 Minimal）**
   - **Standard / Web**：日常完整环境（含 Shell、文件 I/O、Web 搜索等）；
   - **Code**：针对代码仓库导航与工程任务优化的工具编排；
   - **Minimal**：剥离外围脚手架与复杂提示词，非常适合**干净评测基座模型本身的能力**或做 Harness 消融实验；
   - **Creator Mode**：DSH 最具特色的能力——会话内开启元工具（如 `cordis_define`、`cordis_run`），用自然语言描述需求即可让 Agent **当场编写、安装、验证并热加载新插件**。
3. **灵活的多端接入与社区终端生态**
   - 官方默认偏重 Web Workbench（`dsh web`）与 Headless（`dsh headless`），同时提供 `sdk`（JSON-RPC stdio）与 `acp` 模式用于对接外部客户端与 IDE（如 VS Code 扩展）；
   - 若偏好纯终端 coding 体验，可关注社区围绕 DSH Profile 构建的 TUI 包装（如 `codsh` 等）。
4. **常见避坑（公开资料总结）**
   - **后台运行 Web Server 勿关闭 `stdin`**：用 `nohup` 等脚本把 `dsh` 放后台时，底层 SDK Server 在 `stdin` 意外关闭时会自动退出，需要保持有效输入流（或放在持久化终端如 `herdr` / `tmux` 中运行）；
   - **工具面板为空排查**：若 Agent 提示没有可用工具，先检查当前 Profile / Preset 是否正确挂载了对应的工具 Bundle（如 bash / 文件系统插件），并用 `dsh --dump-config` 核对；
   - **API Key 管理**：在 Web UI 配置的密钥会以只写引用形式存入 `$DSH_HOME/.credentials.yaml`；若想统一用环境变量管理，UI 中留空即可自动回退到环境变量（如 `DEEPSEEK_API_KEY`）。

---

### 4. Pi 专属技巧（`pi.dev` / `@earendil-works/pi-coding-agent` 官方资料）

1. **树状会话（DAG / `/tree` + `/fork`），把试错成本降到最低**
   - 与多数线性聊天记录不同，Pi 将会话以**追加式 JSONL 树状结构**持久化在 `~/.pi/agent/sessions/` 中，并将“完整历史记录”与“发给模型的上下文”解耦。
   - 当某条修改路线跑偏，或想同时对比两种重构方案时，直接输入 `/tree` 回到任意历史节点开启新分支即可，既不丢失原有探索记录，也不污染新分支上下文；需要彻底拆成独立会话文件时用 `/fork`。
2. **运行中实时控制：Steering（`Enter`）与 Follow-up（`Alt+Enter`）**
   - Agent 正在执行工具调用时，不需要急着按 `Esc` 粗暴打断：
     - 输入纠偏指令按 **`Enter`（Steering）**：在当前工具执行结束后立刻注入模型，顺滑修正下一步方向；
     - 输入后续任务按 **`Alt+Enter`（Follow-up）**：自动排进队列，等当前整轮任务收尾后无缝接力执行。
3. **`!cmd` 与 `!!cmd` 精准隔离上下文噪声**
   - 在输入框里直接跑本地 Shell 时：
     - `!git status`：执行命令并把输出送进模型上下文（适合把报错或状态喂给模型）；
     - `!!git log -n 5`：**静默执行**，只在终端给自己看，**不送进模型上下文**（避免把无关输出塞进 Token 预算）。
4. **轻量 TypeScript 扩展 + `/reload` 零重启热重载**
   - 把 `.ts` 扩展放进 `~/.pi/agent/extensions/`（全局）或 `.pi/extensions/`（项目级），或单次用 `pi -e ./ext.ts` 加载：
     - 可通过 `pi.registerTool()` 注册自定义工具、`pi.registerCommand()` 注册斜杠命令；
     - 可拦截工具调用生命周期（例如拦截 `rm -rf` 或自定义权限确认弹窗），还能通过 `ctx.ui` 构建自定义 TUI 交互组件。
   - 修改完扩展、配置或 `AGENTS.md` 后，无需退出重启，会话内直接 **`/reload`** 即可热重载生效。
5. **随时热切模型与工具集裁剪**
   - 对话中途按 `Ctrl+L`（或 `/model`）即可无缝切换不同厂商模型（比如先用强推理模型定架构，再切快模型批量改测试），按 `Shift+Tab` 动态调整思考强度；
   - 做纯代码审计或低风险探索时，用 `pi --tools read,grep,find,ls` 只暴露只读工具；想启用沙箱代码执行能力时可加 `pi --tools +codemode`。
   - **包名迁移提示**：旧包 `@mariozechner/pi-coding-agent` 已在 v0.73.1 后废弃，新安装与更新请统一使用 **`@earendil-works/pi-coding-agent`** 或 `https://pi.dev/install.sh`。

---

## 五、实测记录

- **Codex (`codex-cli 0.170.0`)**：已通过 `codex --help`、`exec --help`、`resume --help`、`review --help` 核对全部 CLI 子命令与参数（含 `--worktree`、`--approve-for-me`、`--output-schema`、`codex agents`、`codex review` 等）。
- **Claude Code (`2.1.328`)**：已通过 `claude --help` 核对全部 CLI 子命令与参数（含 `--effort`、`--bg` / `agents` / `attach` / `logs`、`-w/--worktree`、`--bare`、`--safe-mode`、`--restricted`、`ultrareview`、`import` 等）。
- **DSH**：待本地安装 Node.js 24.9+ 与 `@deepseek-ai/dsh` 后补充实际运行体验、Creator Mode 热加载实测及与 `herdr` 的配合记录。
- **Pi**：待本地安装 `@earendil-works/pi-coding-agent` 后补充 `/tree` 树状分支、Steering / Follow-up 手感、TypeScript Extension 热重载及与 `herdr` 的配合实测。

---

## 六、相关文档与机制关联

- 多实例并行调度与状态感知：[多 Agent 编码管理工具](multi-agent-managers/README.md)（[herdr](multi-agent-managers/herdr.md) / [Orca](multi-agent-managers/orca.md) / [Paseo](multi-agent-managers/paseo.md)）
- 模型外围脚手架、极简循环与插件化设计（DSH Cordis 分层架构、Pi 极小 Core Loop 与扩展钩子）：[Harness](../harness/README.md)
- MCP 与可复用能力封装：[Skills 与 MCP](../skills-and-mcp/README.md)
- 上下文压缩、树状会话、记忆文件与长任务管理：[上下文工程](../context-engineering/README.md)
- 单 Agent 规划与多 Agent 协作流程：[工作流](../workflows/README.md)
