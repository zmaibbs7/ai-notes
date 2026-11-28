# CodeGraph（`colbymchenry/codegraph`）

> 状态：已完成公开机制与 CLI / MCP 配置整理，并附基于 [`../../demo-project`](../../demo-project/README.md) 的本地 AST 爆炸半径模拟验证 Demo（GitHub 数据核验截至 `2026-11`：~79.0k ⭐）。

← [返回工具分册总览](../README.md) ｜ 所属流派：[流派 2 · 结构化代码图谱流](../../02-codebase-context-compression.md#32-流派二结构化代码图谱流ast-调用链与爆炸半径)

---

## 1. 基本信息与同名项目辨析

- **定位**：本地优先（Local-first）的高速代码符号知识图谱引擎与 MCP Server，专为十万行级多语言纯代码仓库的日常迭代、上下游调用追踪与变更影响面分析设计。
- **GitHub 仓库**：[colbymchenry/codegraph](https://github.com/colbymchenry/codegraph)
- **底层技术栈**：TypeScript（内置独立运行时打包）+ **Tree-sitter**（多语言确定性 AST 解析）+ **SQLite**（本地持久化图库 `.codegraph/codegraph.db`）+ 文件监听器增量更新。
- **支持客户端**：Claude Code、Cursor、Codex CLI、OpenCode、Gemini CLI、GitHub Copilot 等支持 MCP 协议的编码 Agent。

> [!NOTE]
> **GitHub 同名项目辨析（防混淆）**：
> 搜索 `codegraph` 时常会遇到三个不同项目，安装配置时请注意区分：
> 1. **`colbymchenry/codegraph`（本文档主角，~79k⭐）**：npm 包名为 `@colbymchenry/codegraph`，生成 `.codegraph/codegraph.db`，以极简零配置与 `codegraph affected` 见长。
> 2. **`CodeGraphContext/CodeGraphContext`（简称 CGC，~4.5k⭐）**：Python 编写（`pip install codegraphcontext`，命令为 `cgc`），支持对接外部图数据库后端（FalkorDB / Neo4j / SQLite）。
> 3. **`Jakedismo/codegraph-rust`**：纯 Rust 实现的嵌入式 GraphRAG + MCP 变体。

---

## 2. 核心省流原理：为什么它能砍掉 80%+ 无效读文件？

在没有代码图谱时，你让 Agent 修改 `DiscountTier` 枚举或某个底层方法签名，Agent 的典型动作是：
1. 跑 `grep "DiscountTier"` 搜出一堆文本出现位置（包含注释、废弃文件、无关同名字符串）；
2. 把搜到的多个源码文件逐个完整 `read_file` 塞进上下文窗口（消耗数万 Token）；
3. 仍然可能漏掉通过工厂函数间接依赖它的下游单测。

**CodeGraph 的做法**是在本地预先用 Tree-sitter（零大模型费用）构建一张精确到符号级的有向关系图：
- **节点**：文件（File）、类/接口（Class/Interface）、函数/方法（Function/Method）、类型/枚举（Type/Enum）。
- **有向边**：`IMPORTS`、`CALLS`、`INHERITS`、`TESTS`。

当 Agent 通过 MCP 调用 `codegraph_impact` 或 `codegraph_callers` 时，SQLite 在几毫秒内完成图遍历，**只返回真正处于「爆炸半径（Blast Radius）」内的符号签名、精确起止行号与最小代码切片**，既不会漏掉跨层调用方，也不会把无关的函数体和孤立死代码（如 `legacy_unused.py`）读进窗口。

---

## 3. 安装与编码 Agent 接入配置

### 3.1 安装 CLI

```bash
# 方式一：macOS / Linux 官方一键脚本（自带运行时，无需折腾 Node 版本）
curl -fsSL https://raw.githubusercontent.com/colbymchenry/codegraph/main/install.sh | sh

# 方式二：通过 npm 全局安装（需 Node.js >= 18/22，注意必须带 @colbymchenry 作用域）
npm install -g @colbymchenry/codegraph
```

### 3.2 一键接入 Claude Code / Cursor / Codex 并初始化仓库

```bash
# 1. 自动扫描本机已安装的编码 Agent，写入 MCP 配置并注入图谱使用提示词
codegraph install --yes
# 如只想针对特定工具或当前仓库配置：
# codegraph install --target=claude --location=local

# 2. 进入你的代码仓库根目录，构建初始 SQLite 知识图谱（.codegraph/codegraph.db）
cd /path/to/your-project
codegraph init
```

> **提示**：建议将 `.codegraph/` 加入项目的 `.gitignore`（每位开发者本地毫秒级增量维护即可，无需把二进制 `.db` 提交进 Git）。

---

## 4. 高频 CLI 命令与 MCP 工具速查

### 4.1 终端 CLI 命令

| 命令 | 作用说明 |
| :--- | :--- |
| `codegraph init`（或 `init -i`） | 解析当前仓库并在 `.codegraph/codegraph.db` 生成符号知识图谱，后续编辑自动增量同步。 |
| `codegraph install [--target=<agent>]` | 自动为 Claude Code、Cursor、Codex 等注册 MCP Server 配置。 |
| `git diff --name-only \| codegraph affected --stdin` | **CI / 提交前利器**：根据当前修改的文件，顺着调用图反向查出所有受影响的测试文件，实现精准跑单测。 |
| `codegraph upgrade` / `codegraph uninstall` | 原地升级二进制版本 / 卸载清理已注入的 Agent MCP 配置。 |

### 4.2 暴露给编码 Agent 的 8 个核心 MCP 工具

CodeGraph 特意将工具菜单控制在精炼的 **8 个工具**以内（避免像某些暴露三四十个工具的 Server 那样光 Schema 描述就吃掉上万 Token）：

| MCP Tool 名称 | 调用时机 | 返回内容（高信噪比压缩结果） |
| :--- | :--- | :--- |
| `codegraph_context` | 接到自然语言任务时的第一步 | 根据任务描述自动检索并返回最相关的核心符号子图与代码片段。 |
| `codegraph_search` | 已知部分类名/函数名定位定义 | 按符号名模糊/精确匹配符号节点及其所在文件行号。 |
| `codegraph_node` | 查看某个具体函数或类的详情 | 仅返回该目标符号的元数据与源码块（避免读入同文件其他几百行无关函数）。 |
| `codegraph_callers` | 查“谁调用了这个函数？” | 该符号的所有直接上游调用方列表及调用位置。 |
| `codegraph_callees` | 查“这个函数内部调了谁？” | 该符号向外调用的所有下游函数/方法签名。 |
| `codegraph_impact` | **改代码前评估爆炸半径** | 多跳反向追踪修改该符号可能波及的所有上游业务入口与测试点。 |
| `codegraph_files` | 快速浏览模块目录结构 | 已索引的文件拓扑概览。 |
| `codegraph_status` | 检查图谱新鲜度 | 返回当前仓库节点数、边数与最近增量同步状态。 |

---

## 5. 基于 `demo-project` 的效果对比（本地确定性模拟 Demo）

在 [`demo/`](demo/comparison_output.md) 中，我们针对 [`../../demo-project`](../../demo-project/README.md) 模拟了一个最典型的重构任务（注：以下数字来自 `run_demo.sh --verify` 的本地 Python AST 调用图确定性模拟计算）：
> **任务**：“计划在 `DiscountTier` 中新增一个 `PLATINUM` 会员等级，请找出所有受影响的计算逻辑、业务入口与需要补齐的单元测试。”

- **传统全文读取方式**：Agent 把 `order_system/` 下全部 6 个 `.py` 文件 + `tests/test_order_system.py`（共 7 个文件，`15,024` 字符）通读一遍，共消耗 **`~3,756 Tokens`**（其中包含大量无关区域税率循环以及完全无引用的死代码 `legacy_unused.py`）。
- **结构化子图与精确切片拉取**：反向追踪 `DiscountTier` 爆炸半径，精准锁定 `models.py:8 -> pricing.py (:102, :121) -> service.py (:25) -> tests/test_order_system.py (:10)`，仅注入拓扑摘要与 3 个目标符号源码切片共 `1,639` 字符（**`~409 Tokens`，压降 `-89.1%`**），同时明确识别 `legacy_unused.py` 入度为 `0`（零干扰排除）。

### 运行本地 Demo 脚本

```bash
# 离线确定性验证（解析 demo-project AST 调用图，校验爆炸半径、受影响单测与死代码排除）
bash agents-and-workflows/context-engineering/tools/codegraph/demo/run_demo.sh --verify

# 在隔离临时目录初始化临时 Git 仓库并调用官方 npm 包执行 codegraph init -i：
bash agents-and-workflows/context-engineering/tools/codegraph/demo/run_demo.sh --live
```

详细输入输出对比请查阅：[demo/comparison_output.md](demo/comparison_output.md)。

---

## 6. 优缺点与适用边界

- **优势**：本地零 LLM 索引开销、增量更新极快、工具定义精简不污染前缀窗口、`affected` 测试筛选非常契合 TDD 与自动化排障。
- **局限**：只解析确定性编程语言源码，无法理解写在外部 PDF、飞书/Markdown 需求文档或 SQL 迁移脚本里的业务规则——若项目存在大量跨文档约束，建议改用或搭配 [Graphify](../graphify/README.md)。
