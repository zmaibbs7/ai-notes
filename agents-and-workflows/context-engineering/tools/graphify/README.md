# Graphify（`Graphify-Labs/graphify`）

> 状态：已完成公开跨模态图谱机制与 CLI / Skill / MCP 配置整理，并附基于 [`../../demo-project`](../../demo-project/README.md) 的「代码 + 文档 + SQL」本地联合构图模拟验证 Demo（GitHub 数据核验截至 `2026-11`：~154.4k ⭐）。

← [返回工具分册总览](../README.md) ｜ 所属流派：[流派 3 · 多模态混合图谱流](../../02-codebase-context-compression.md#33-流派三多模态跨资料混合图谱流打通文档与代码)

---

## 1. 基本信息与包名防坑提醒

- **定位**：将项目中的**源代码、Markdown 架构文档、PDF 需求说明、SQL Schema、配置文件乃至图表/音视频**统一抽取为本地可查询知识图谱的 AI 编码助手 Skill 与 CLI/MCP 工具。
- **GitHub 仓库**：[Graphify-Labs/graphify](https://github.com/Graphify-Labs/graphify)
- **底层核心机制**：
  1. **代码侧零 Token 确定性解析**：通过本地 **Tree-sitter** 解析约 40 种编程语言的 AST 调用链、继承树与导入依赖（不调大模型、不发云端）。
  2. **非代码多模态语义桥接**：抽取文档规范、数据库表结构与代码实体之间的业务映射关系（也可加 `--code-only` 纯离线运行）。
  3. **图聚类与核心枢纽提炼**：内置 **Leiden 社区检测算法**划分业务子模块，自动识别高连接度的 **God Nodes（核心枢纽节点）**，输出结构化知识库 `graphify-out/`。

> [!WARNING]
> **安装重名防坑**：由于 PyPI 上早年已有同名废弃包，Graphify 官方发布的 PyPI 包名末尾有**两个 `y`** —— **`graphifyy`**！安装完成后终端命令名与助手斜杠命令名仍为单 `y` 的 **`graphify` / `/graphify`**。

---

## 2. 核心省流原理：一份 `GRAPH_REPORT.md` 顶替五十次盲搜

在接手复杂全栈项目时，编码 Agent 最大的浪费在于**「跨介质盲人摸象」**：为了搞懂某条折扣上限规则，先扫一遍 `docs/` 下的十几个 Markdown，再去 `sql/` 找表字段，最后去后端目录 `grep` 类名，单次前置调研就烧掉 50K+ Token，且换一个新会话又得重来一遍。

Graphify 通过 **Write（外置预编译图谱）+ Compress（社区聚类报告）+ Select（路径按需查询）** 三步压缩上下文：

1. **构建产物落盘（`graphify-out/`）**：
   - `graph.json`：包含所有代码符号、数据表、文档章节及有向关系边的机器可读知识图谱；
   - `GRAPH_REPORT.md`：高度浓缩的系统拓扑体检报告（列出子系统聚类簇、Top God Nodes 核心枢纽、跨模块关键耦合边）；
   - `graph.html`：浏览器端交互式力导向架构可视化视图（可加 `--no-viz` 跳过生成）。
2. **多会话零成本共享**：团队可将 `graphify-out/` 提交进仓库或挂载 Git Hook 自动增量刷新。任何新启动的 Agent 只需先读几百 Token 的 `GRAPH_REPORT.md` 就能瞬间掌握全局架构，再通过 `graphify path` 或 `explain` 精准展开目标链路。

---

## 3. 安装与编码 Agent（Skill / MCP）配置

### 3.1 安装 CLI 工具（推荐 `uv` 隔离安装）

```bash
# 注意包名是双 y：graphifyy
uv tool install graphifyy
# 或使用 pipx：
pipx install graphifyy
```

### 3.2 注册编码助手 `/graphify` Skill 与 Git 自动同步

```bash
# 自动检测本机已安装的助手（Claude Code、Codex、Cursor、Gemini CLI 等）并注册全局 Skill
graphify install

# 仅安装到当前项目目录（写入 .claude/ 或 .agents/ 供团队共享）
graphify install --project

# 安装 Git Hook，每次提交代码后自动增量更新知识图谱
graphify hook install
```

---

## 4. 高频用法速查（助手内斜杠命令 vs 终端 CLI）

### 4.1 在 Claude Code / Cursor / Codex 对话框内使用

```text
/graphify .                          # 对当前项目全量构建代码+文档知识图谱
/graphify . --code-only --no-viz     # 纯离线仅解析代码 AST（零外部模型调用，不生成重型 HTML）
/graphify . --update                 # 仅对变更过的文件做增量重抽
/graphify https://github.com/org/repo # 直接拉取远端仓库构建架构图谱
```

### 4.2 终端 CLI 与 Agent 子图按需查询命令

| 命令 | 用途说明 |
| :--- | :--- |
| `graphify query "<自然语言问题>"` | 在本地图谱中检索与问题相关的跨模态子图（同时命中文档规则与代码类）。 |
| `graphify path <NodeA> <NodeB>` | 查找并输出两个实体（如业务入口 `OrderService` 到数据库表 `orders` 或规范 `SEC-04`）之间的最短关系路径。 |
| `graphify explain <Node>` | 输出指定模块/类的直接上下游邻居、所属 Leiden 社区簇及关联文档说明。 |
| `graphify <path> --mcp` | 以 `stdio` 模式启动 MCP Server，供任意 MCP 客户端编程式查图。 |

---

## 5. 基于 `demo-project` 的跨资料整合对比（模拟验证 Demo）

在 [`demo/`](demo/comparison_output.md) 中，我们针对 [`../../demo-project`](../../demo-project/README.md) 运行了「Python AST + Markdown 规范 + SQL 表」跨介质构图模拟验证（`run_demo.sh --verify`）：
> **任务**：“财务合规规范 `SEC-04` 规定了什么上限？它对应哪张数据库表的哪个字段，又在哪个 Python 类中落地执行？”

- **纯代码工具或传统跨目录通读**：需要依次读取 `docs/architecture_spec.md`、`docs/schema.sql`、`order_system/` 与 `tests/`（共 `17,703` 字符 / **`~4,425 Tokens`**）。
- **多源混合图谱浓缩输出**：
  1. 自动按连接度识别 `Order`（`order_system/models.py:34`，`Degree: 8`）为连接业务计价、服务编排、单测与 `SQL:orders` 表的第一核心枢纽（**#1 God Node**），同时识别 `LegacyCsvReportExporter` 为孤立废弃节点；
  2. 执行跨介质最短路径查询直接串起 `Spec:SEC-04 (docs/architecture_spec.md) -> PricingStrategy (calculate_payable @ order_system/pricing.py:34) -> Order (order_system/models.py:34) -> SQL:orders (docs/schema.sql)`，浓缩报告加路径子图仅需 `1,360` 字符（**`~340 Tokens`，压降 `-92.3%`**）。

### 运行本地 Demo 脚本

```bash
# 离线确定性验证（抽取 demo-project 代码 AST + Markdown 规范 + SQL 表构建 18 节点联合图谱并校验最短路径）
bash agents-and-workflows/context-engineering/tools/graphify/demo/run_demo.sh --verify

# 在隔离临时目录通过 uvx 拉起官方 graphifyy CLI：
bash agents-and-workflows/context-engineering/tools/graphify/demo/run_demo.sh --live
```

详细输出报告与子图快照请查阅：[demo/comparison_output.md](demo/comparison_output.md)。

---

## 6. 优缺点与适用边界

- **优势**：将「确定性 Tree-sitter 代码解析」与「需求文档/SQL/多模态资料」融合成高密架构图并普及为通用 Agent Skill；God Node 与社区聚类对新接手复杂大系统极有价值。
- **局限**：如果只是纯代码仓库做高频毫秒级单函数调用查询或 CI 受影响单测筛选，轻量纯粹的 [CodeGraph](../codegraph/README.md) 更加直接轻快。
