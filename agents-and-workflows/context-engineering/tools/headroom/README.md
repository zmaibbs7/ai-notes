# Headroom（`headroomlabs-ai/headroom`）

> 状态：已完成公开 **CCR（可逆缓存压缩）** 机制与 `headroom wrap` / Proxy / MCP 配置整理，并附基于 [`../../demo-project/fixtures/verbose_api_payload.json`](../../demo-project/fixtures/verbose_api_payload.json) 的本地 CCR 可逆压缩模拟验证 Demo（GitHub 数据核验截至 `2026-11`：~81.0k ⭐）。

← [返回工具分册总览](../README.md) ｜ 所属流派：[流派 5 · 终端与代理降噪流](../../02-codebase-context-compression.md#35-流派五终端与代理层输出拦截降噪流运行时省流神器)

---

## 1. 基本信息与包名提醒

- **定位**：位于编码 Agent 与大模型 API 之间的本地上下文压缩代理层与包装器（Context Compression Proxy & Wrapper），专门针对巨型 JSON 载荷、MCP 工具大返回、长日志与大文件读取执行**高压缩率且可无损找回**的实时优化。
- **官网 / 仓库**：[headroomlabs.ai](https://headroomlabs.ai) / [headroomlabs-ai/headroom](https://github.com/headroomlabs-ai/headroom)
- **PyPI 包名提醒**：安装时包名为 **`headroom-ai`**（CLI 命令名与 Python `import` 名均为 `headroom`）。

---

## 2. 核心省流黑科技：CCR（Compress-Cache-Retrieve）可逆压缩

传统的长文本截断（如粗暴执行 `output[:2000] + "...[truncated]"`）有一个致命缺陷：**万一真正引发线上故障的那条异常订单恰好排在中间或末尾，截断后模型永远看不见它，只能瞎猜或报错！**

Headroom 之所以能在不掉准确率的前提下把结构化数据/JSON 砍掉 **60%～95% Token**，靠的是 **智能离群保留 + CCR 可逆存储闭环**：

```mermaid
sequenceDiagram
    participant Tool as MCP / API 工具
    participant HR as Headroom 本地代理 + CCR 缓存库
    participant LLM as 大语言模型 (Claude / GPT / Gemini)

    Tool->>HR: 返回同构审计 JSON 载荷
    Note over HR: 1. 将完整原文存入本地 CCR Store (生成句柄 ccr_56f2dd90)<br>2. 抽取公共 Schema 与常量字段模板<br>3. 自动保留首条样本 + 状态异常离群项 (Outliers!)
    HR->>LLM: 注入浓缩视图 + 异常项 + [Retrieve Handle: ccr_56f2dd90]
    opt 若模型确需核对被折叠的某条正常记录
        LLM->>HR: 调用 headroom_retrieve(handle="ccr_56f2dd90", query="ORD-9013")
        HR->>LLM: 精准返回 ORD-9013 原始无损记录
    end
```

与此同时，Headroom 在代理层设计了专门的 **KV Cache 稳定性策略**：只对新进来的臃肿载荷做确定性规范化压缩，**绝不回头篡改前序对话轮次已经缓存好的消息前缀**，避免因压缩反而打碎 Anthropic / OpenAI 的 Prompt Cache 折扣。

---

## 3. 安装与三种接入模式

### 3.1 安装（推荐 `uv` 独立环境）

```bash
# 安装包含代理与 MCP 支持的完整版（注意包名为 headroom-ai）
uv tool install --python 3.13 "headroom-ai[all]"
# 或使用 pipx / pip：
pip install "headroom-ai[all]"
```

### 3.2 模式一：`headroom wrap` 零配置包装主流编码 Agent（最省心）

无需改任何环境变量或配置文件，直接在原命令前加 `headroom wrap`，它会自动在后台拉起本地压缩代理并托管目标工具：

```bash
headroom wrap claude      # 包装 Claude Code
headroom wrap codex       # 包装 Codex CLI
headroom wrap cursor      # 包装 Cursor
headroom wrap opencode    # 包装 OpenCode
# 如需还原配置：headroom unwrap claude
```

### 3.3 模式二：独立启动本地 HTTP 透明代理（通用多语言接入）

适合你自己的 Agent 框架或任意支持自定义 `BASE_URL` 的客户端：

```bash
# 在本地 8787 端口启动兼容 Anthropic / OpenAI / LiteLLM 的压缩代理
headroom proxy --port 8787

# 查看代理实时拦截统计与压缩比面板
headroom perf
headroom inspect
```

### 3.4 模式三：作为 MCP Server 安装（暴露主动压缩/取回原语）

```bash
headroom mcp install
```

注册后向客户端暴露 `headroom_compress`、`headroom_retrieve`（凭句柄按需查回被折叠细节）与 `headroom_stats`。

---

## 4. 基于 `demo-project` 审计 JSON 的可逆压缩对比（模拟验证 Demo）

在 [`demo/`](demo/comparison_output.md) 中，我们使用 [`../../demo-project/fixtures/verbose_api_payload.json`](../../demo-project/fixtures/verbose_api_payload.json)（共 **`7,024` 字符 / `~1,756 Tokens`**，包含 20 条订单审计 JSON，其中**第 10 条 `ORD-9010` 藏着违反 `SEC-04` 折扣上限的异常、第 20 条 `ORD-9020` 藏着拒付回滚异常**）运行了本地 CCR 闭环模拟验证（`run_demo.sh --verify`）：

1. **如果是粗暴截断前 5 条**：第 10 条和第 20 条故障证据直接丢失，排障彻底失败！
2. **CCR 可逆压缩效果**：
   - 提炼公共字段列表与重复的 `gateway_trace_header` 常量模板，折叠中间 17 条正常的 `SETTLED` 同构记录；
   - **100% 自动保留首条基准样本（`ORD-9001`）以及两条状态异常离群记录（`ORD-9010` 与 `ORD-9020`）**；
   - 生成确定性缓存句柄 `ccr_56f2dd90`，压缩后视图为 **`1,860` 字符 / `~465 Tokens`（压降 `-73.5%`；若面对 200 条记录压缩率可达 `90%+`）**，并验证凭句柄按 `ORD-9013` 无损回查原始记录完全一致！

### 运行本地 Demo 脚本

```bash
# 离线确定性验证（运行 CCR 结构化异常保留压缩 + 句柄无损回查闭环校验）
bash agents-and-workflows/context-engineering/tools/headroom/demo/run_demo.sh --verify

# 若需在隔离环境通过 uvx 查看官方 headroom-ai CLI：
bash agents-and-workflows/context-engineering/tools/headroom/demo/run_demo.sh --live
```

详细 JSON 压缩前后及回查演示请查阅：[demo/comparison_output.md](demo/comparison_output.md)。
