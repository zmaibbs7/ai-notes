# 上下文工程（Context Engineering）

研究大语言模型与编码 Agent 在有限注意力与推理预算下的信息组织、精准检索、代码图谱构建、高密压缩与长程状态管理。

> 注：本目录遵循 [Agent 与工作流](../README.md) 的记录原则，区分**实测结果**、**公开资料**与**推测**；所有 GitHub 生态数据核验基准时间为 `2026-11`。

---

## 阅读路线与核心文档

本专题拆分为「底层通用原理」与「大型代码项目专项实践」上下两篇主文档，并配套一套共用实验靶场与 5 个赛道头部开源工具的独立实操目录：

1. **[01 · 上下文工程的一般原理、需求与常见方法](01-context-fundamentals.md)**
   - **定位**：通用理论篇。解释为什么从 Prompt Engineering 走向 Context Engineering，剖析 **Context Rot（上下文腐化）**、**KV Cache 前缀缓存经济学** 与 **工具观察膨胀** 三大瓶颈，系统拆解 **Write · Select · Compress · Isolate** 四大通用方法体系。
2. **[02 · AI 编程与大型代码项目上下文压缩全景](02-codebase-context-compression.md)**
   - **定位**：编程场景综述篇。围绕真实研发痛点，将 2025–2026 主流方案划分为 **五大典型场景流派**（语义向量切片、结构化 AST 代码图谱、多模态跨资料混合图谱、代码骨架提取与动态大纲、终端与代理层输出降噪），横向对比十余个代表开源项目（含 `GitNexus`、`code-review-graph`、`Aider Repo Map` PageRank 算法、`context-mode`、`claude-context` 等）并给出正交组合选型决策树。
3. **[共用全栈微型实验工程（`demo-project/`）](demo-project/README.md)**
   - **定位**：统一测试靶场。包含跨文件调用链、高扇入核心模型（God Node）、冗长税率实现、0 引用死代码、Markdown/SQL 规范与嘈杂测试/JSON 日志，供各工具跑「压缩前 vs 压缩后」真实对比。
4. **[5 大头部王牌工具实操与 Demo（`tools/`）](tools/README.md)**
   - **定位**：独立工具分册。精选各流派最具代表性的高影响力开源工具，提供原理拆解、Claude Code / Cursor / Codex 配置方法、CLI / MCP 命令速查与实测对比快照。

---

## 5 大王牌工具快速跳转

| 工具目录 | 所属流派 | GitHub 仓库（2026-11 核验） | 一句话核心用途 |
| :--- | :--- | :--- | :--- |
| **[Graphify](tools/graphify/README.md)** | 流派 3 · 多模态混合图谱 | `Graphify-Labs/graphify` (~154k⭐) | 打通代码 AST、Markdown 文档、PDF 与 SQL Schema，聚类生成架构知识图谱与 `/graphify` Skill。 |
| **[RTK](tools/rtk/README.md)** | 流派 5 · 终端输出拦截 | `rtk-ai/rtk` (~88k⭐) | Rust 单二进制 CLI Hook 外挂，自动剥离 `git` / 单测 / 构建输出中的进度条与重复堆栈（省 60%~90%）。 |
| **[Headroom](tools/headroom/README.md)** | 流派 5 · 代理层可逆压缩 | `headroomlabs-ai/headroom` (~81k⭐) | 本地 HTTP Proxy / Agent Wrapper（`headroom wrap`），对大 JSON 与长日志做 CCR 可逆压缩且保护 KV Cache。 |
| **[CodeGraph](tools/codegraph/README.md)** | 流派 2 · 结构化代码图谱 | `colbymchenry/codegraph` (~79k⭐) | 基于 Tree-sitter + 本地 SQLite 的极速符号调用图 MCP，精准查询上下游爆炸半径与变更关联单测。 |
| **[Repomix](tools/repomix/README.md)** | 流派 4 · 代码骨架提取 | `yamadashy/repomix` (~29.5k⭐) | 零配置单文件打包标准，`--compress` 基于 Tree-sitter 剥离函数实现体仅保留接口签名。 |

---

## 与同级专题的机制关联

- **外部检索与图查询工具协议**：CodeGraph、Graphify、Headroom 等向 Agent 暴露按需检索接口的方式，详见 [Skills 与 MCP](../skills-and-mcp/README.md)。
- **外围拦截、Hook 与长任务状态控制**：RTK 的 `PreToolUse` 命令重写、会话自动 `/compact` 与子进程隔离机制，属于 [Harness](../harness/README.md) 控制面设计的一部分。
- **多 Agent 窗口隔离（Isolate）**：在大型项目中通过并行 Git Worktree 与多实例拆分上下文压力，可结合 [编码 Agent](../coding-agents/README.md) 查阅。
- **最小够用上下文的端到端研发落地**：在日常看板任务中如何组合代码图谱、`ripgrep` 与模块化 `AGENTS.md` 同时实现提准与省 Token，详见 [AI 工程落地实践总纲](../../ai-engineering-practice/00-first-principles-agent-engineering.md)。
