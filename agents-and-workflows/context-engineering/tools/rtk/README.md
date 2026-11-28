# RTK · Rust Token Killer（`rtk-ai/rtk`）

> 状态：已完成公开 `PreToolUse` Hook 拦截原理、安装避坑指南与常用命令整理，并附基于 [`../../demo-project/fixtures/noisy_test_and_git.log`](../../demo-project/fixtures/noisy_test_and_git.log) 的本地去噪折叠模拟 Demo（GitHub 数据核验截至 `2026-11`：~88.1k ⭐）。

← [返回工具分册总览](../README.md) ｜ 所属流派：[流派 5 · 终端与代理降噪流](../../02-codebase-context-compression.md#35-流派五终端与代理层输出拦截降噪流运行时省流神器)

---

## 1. 基本信息与安装防坑警告

- **定位**：用 Rust 编写的超轻量终端命令输出压缩代理（单二进制、零运行时依赖、处理延迟 `<25ms`），专为 Claude Code、Cursor、OpenCode 等高频调 Shell 的编码 Agent 削减 60%～90% 的命令输出废话。
- **GitHub 仓库**：[rtk-ai/rtk](https://github.com/rtk-ai/rtk)

> [!CAUTION]
> **严禁盲目执行 `cargo install rtk`！**
> Rust 官方 `crates.io` 注册表上的 `rtk` 包名早期已被另一个完全无关的项目占用。请务必使用 **Homebrew** 或 **官方安装脚本** 安装正版 `rtk-ai/rtk`！

---

## 2. 核心省流原理：把废话拦在进入 KV Cache 之前

编码 Agent 在自动化排障循环里最费钱、最伤注意力的行为就是跑 `git status`、`pytest -vv`、`cargo test`、`npm run build`。原始终端输出充斥着四类纯粹浪费 Token 的噪声：
1. **ANSI 颜色控制码与刷新式下载进度条**（20%、40%、60%……每行都进上下文）；
2. **Git 提示套话**（如 `(use "git add <file>..." to update what will be committed)` 与一堆 `.pytest_cache` 临时文件）；
3. **成百上千行 `PASSED` 测试用例刷屏**（Agent 其实只关心挂掉的那 2 个用例）；
4. **重复十遍的标准库/测试框架内部调用栈帧**（如 `unittest/case.py:589 in _callTestMethod`）。

### RTK 的透明拦截流水线

```mermaid
flowchart LR
    Agent["Claude Code 发起命令<br>git status && pytest -vv"]
    Hook["PreToolUse Hook<br>透明重写为 rtk git status && rtk pytest"]
    Exec["执行真实底层命令<br>捕获原始 stdout/stderr (5,200 chars)"]
    Filter["RTK Rust 语义过滤器 (<25ms)<br>剥离 ANSI/进度条 · 隐藏 PASS · 折叠框架栈"]
    Window["送入模型上下文窗口<br>高密度故障摘要 (642 chars, -87.7%)"]

    Agent --> Hook --> Exec --> Filter --> Window
```

> **意图感知退避机制（Flag-Aware Backoff）**：如果 Agent 明确想看全量细节（例如主动带上了 `cargo test -- --nocapture` 或 `git log --stat -p` 等显式详细参数），RTK 会自动退避放行原始输出，绝不强行阉割排障线索。

---

## 3. 安装、Agent 挂载与统计查看

### 3.1 安装正版二进制

```bash
# macOS / Linux（Homebrew 推荐）
brew install rtk

# Linux / macOS 官方一键安装脚本
curl -fsSL https://raw.githubusercontent.com/rtk-ai/rtk/refs/heads/master/install.sh | sh

# 验证安装确认为 Rust Token Killer
rtk --version
```

### 3.2 一键挂载到 Claude Code（`PreToolUse` Hook）

```bash
# 自动在 ~/.claude/settings.json 注入 PreToolUse Hook，后续你和 Agent 无需改变任何命令习惯
rtk init --global
```

挂载后，Claude Code 每次准备执行 `git ...`、`pytest ...`、`npm ...`、`cargo ...`、`docker ...`、`gh ...`、`grep ...` 时，Hook 会自动将其桥接给对应的 `rtk` 子处理器。

### 3.3 查看累计省下了多少 Token（`rtk gain`）

```bash
rtk gain              # 查看累计拦截次数、原始 Token、压缩后 Token 与总节省比例
rtk gain --history    # 按天/按命令类别查看省流排行榜
```

---

## 4. 基于 `demo-project` 嘈杂日志的去噪对比（模拟验证 Demo）

在 [`demo/`](demo/comparison_output.md) 中，我们使用 [`../../demo-project/fixtures/noisy_test_and_git.log`](../../demo-project/fixtures/noisy_test_and_git.log)（共 **84 行 / `5,200` 字符 / `~1,300 Tokens`**）运行了本地 RTK 规则模拟验证（`run_demo.sh --verify`）：

- **原始输出**：包含 Git 操作提示套话、5 个 `.pytest_cache` / 构建临时文件、5 行 `Downloading test fixtures...` ANSI 进度条、22 行无意义的 `PASSED` 用例刷屏，以及两段重复的 Python `unittest/case.py` 框架内部栈帧。
- **去噪折叠后输出**：仅 **6 行 / `642` 字符 / `~160 Tokens`（压降 `-87.7%`）**，却 100% 保留了分支名、3 个已修改业务源码路径、`2 failed, 22 passed` 汇总，以及两个失败用例在 `tests/test_order_system.py:92` 与 `:108` 的精确断言差异 `SEC-04 cap (60%) violated`！

### 运行本地 Demo 脚本

```bash
# 离线确定性验证（对 noisy_test_and_git.log 执行去噪折叠并校验压缩率）
bash agents-and-workflows/context-engineering/tools/rtk/demo/run_demo.sh --verify

# 若本机已通过 brew install rtk 安装了二进制，可查看实时版本与省流统计：
bash agents-and-workflows/context-engineering/tools/rtk/demo/run_demo.sh --live
```

完整输入输出逐行对照请查阅：[demo/comparison_output.md](demo/comparison_output.md)。

---

## 5. 与 Headroom 的分工关系

- **RTK** 专精于 **Shell / CLI 命令行标准输出**（速度快如闪电、零外部服务、直接挂 Hook 即用）；
- 如果你的 Agent 还频繁通过 MCP 工具或 SDK 读取**几千行巨型 JSON 接口返回、数据库查询结果集或网页快照**，且需要「模型发现压缩摘要里缺某个字段时能无损取回原文」，请继续看同属第 5 流派的搭档工具：[Headroom](../headroom/README.md)。
