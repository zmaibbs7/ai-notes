# 02 · AI 编程与大型代码项目上下文压缩全景

在几百行的小脚本里，你可以直接把全部源码贴给大模型；但在几万到上百万行的大型工程中，全量塞入不仅瞬间击穿上下文预算（一个中型仓库动辄 `200K～2M+ Tokens`），更会让编码 Agent 迷失在海量相似命名、历史遗留死代码与几千行的单测报错日志里。

本文将当前（2025–2026）GitHub 开源社区与主流 AI 编程工具在**压缩代码上下文与精准检索**上的探索，按真实研发痛点归纳为**五大典型使用场景流派**，拆解各自的核心算法机制、省钱原理、能力边界与代表开源项目，并在文末给出可直接落地的「正交组合拳」选型指南。

← 上一篇：[上下文工程的一般原理、需求与常见方法](01-context-fundamentals.md) ｜ 实操分册：[5 大王牌工具与 Demo](tools/README.md) →

---

## 1. 为什么大型代码库不能只靠传统文本 RAG？

把处理普通文档的「固定长度切块 + 向量相似度检索（Naive Chunk RAG）」直接搬到大型代码库中，通常会遇到四个结构性失灵：

1. **切断语法作用域**：按每 500 行或 1000 Token 硬切文件，会把类成员变量声明与下方的成员方法拆散，模型拿到孤立的方法片段时根本不知道 `self._client` 是什么类型。
2. **字面相似不等于逻辑依赖**：语义向量擅长找“长得像的代码”，却不擅长顺着 `Controller -> Service -> PricingStrategy -> DiscountTier` 追踪跨四层文件的精确调用链。
3. **「爆炸半径（Blast Radius）」盲区**：当你修改一个底层数据结构或函数签名时，最需要放进上下文的是**所有直接或间接调用它的上游函数与对应单元测试**——靠向量余弦相似度无法保证 100% 召回这些调用点，极易改一处崩三处。
4. **运行时终端废话洪泛**：编码 Agent 并不只是静静读代码；它在排障循环里频繁执行 `pytest`、`cargo build`、`npm test`、`git diff`，几百行下载进度条和重复断言堆栈会在几轮之内挤爆窗口。

正是为了分别攻克上述四类痛点，社区演化出了定位迥异的**五大技术流派**。

---

## 2. 一图看懂：AI 编程上下文压缩与检索五大流派

| 流派名称 | 对应通用原语 | 核心做法与省 Token 原理 | 典型适用场景 | 核心短板 / 边界 | 2025–2026 代表项目（GitHub） |
| :--- | :---: | :--- | :--- | :--- | :--- |
| **1. 语义向量切片流**<br>*(Semantic Vector RAG)* | `Select` | 将代码按行或 AST 语法节点切块并转为向量，靠语义相似度召回 Top-K 代码块。 | **陌生仓库模糊找概念**（如“找处理登录过期刷新的逻辑”）。 | 跨文件复杂重构易断调用链，无法精准评估修改爆炸半径；需维护 Embedding 模型/向量库。 | 早期 Cursor 默认索引、`zilliztech/claude-context` (12.7k⭐)、`yoanbernabeu/grepai` (~2k⭐)、`cocoindex-io/cocoindex` |
| **2. 结构化代码图谱流**<br>*(AST Call-Chain Graph)* | `Write` + `Select` | 用 Tree-sitter 解析函数调用、类继承、导入依赖存入本地图库（多为 SQLite），通过 MCP 按需只抓上下游「爆炸半径」子图。 | **日常高频改代码、老项目防改崩、PR 审查、十万行级纯代码库精准定位**。 | 仅理解确定性代码语法，难以直接关联外部 PDF 需求文档、设计图与非结构化业务背景。 | **[CodeGraph](tools/codegraph/README.md)** (79.0k⭐)、`GitNexus` (48.9k⭐)、`code-review-graph` (33.0k⭐)、`CodeGraphContext` (4.5k⭐) |
| **3. 多模态混合图谱流**<br>*(Cross-Artifact Graph)* | `Write` + `Select` + `Compress` | 本地 Tree-sitter 解析代码 + 语义关联 Markdown 文档、PDF 需求、SQL Schema、图表，经社区聚类生成高密知识图谱与架构摘要。 | **接手复杂全栈大系统**：代码与需求文档、接口规范、表结构混杂，需顺着文档直达代码模块。 | 纯代码极速增量响应略重于轻量 SQLite 符号图；深度处理非代码多模态资料时需按需调用模型。 | **[Graphify](tools/graphify/README.md)** (`Graphify-Labs/graphify`, 154.4k⭐) |
| **4. 代码骨架提取流**<br>*(Skeleton & Repo Map)* | `Compress` | 不建后台持久化图数据库；利用 Tree-sitter 剥离函数体内部实现细节，只保留目录树、类名、签名，或配合 PageRank 动态预算裁剪。 | **中小型项目（几万行内）一次性看清全局架构**、设计评审、自动写文档或轻量对话全局地图。 | 超大型百万行仓库即便只留签名也会超预算；静态打包无法按任务自动剔除未引用的死代码。 | **[Repomix](tools/repomix/README.md)** (`--compress`, 29.5k⭐)、`Aider Repo Map` (50.3k⭐)、`codectx` |
| **5. 终端与代理降噪流**<br>*(CLI Hook & Proxy Filter)* | `Compress` *(可逆 / 过滤)* | 挂在 CLI Hook 或本地 HTTP Proxy 层，在单测日志、构建输出、冗长 JSON 送进模型前自动去噪折叠或做 CCR 可逆缓存。 | **Agent 自动化排错**：高频跑单测、编译、查 Git 与调重型 API，防止几千行废话撑爆上下文。 | 不负责代码结构导航，需与前四类流派**正交叠加使用**效果最佳。 | **[RTK](tools/rtk/README.md)** (88.1k⭐)、**[Headroom](tools/headroom/README.md)** (81.0k⭐)、`context-mode` (34.6k⭐)、`tamp`、`llmtrim` |

---

## 3. 五大流派核心机制与代表项目深度拆解

### 3.1 流派一：语义向量与 AST 切片流（模糊搜索基石）

#### 技术演进：从「按行硬切」到「AST 分块 + Merkle 树增量索引」
第一代代码 RAG 按固定字符/行数切分源码，语义破碎严重。近两年的新一代开源语义索引工具完成了两项关键升级：
1. **AST 感知分块（AST-Aware Chunking）**：先用 Tree-sitter 解析语法树，保证每个 Chunk 落在完整的 `class`、`function` 或 `method` 边界上，并在块头部自动补全所属文件路径与外层类名签名（Contextual Header）。
2. **Merkle 树增量同步**：对目录树计算哈希树，编辑代码后仅对发生变化的叶节点重新计算 Embedding，避免全量重跑。

#### 代表开源项目对照
- **`claude-context`（`zilliztech/claude-context`，~12.7k⭐）**：面向 Claude Code 等客户端的标准语义检索 MCP 插件，采用 AST 分块 + Milvus / Zilliz 向量检索（混合 BM25 + 稠密向量），适合在缺少精确符号名时做跨仓库自然语言定位。
- **`grepai`（`yoanbernabeu/grepai`，~2k⭐）**：主打 100% 本地隐私优先的 CLI 与 MCP（`grepai mcp-serve`），用本地轻量 Embedding 结合基础调用图辅助搜索。
- **`CocoIndex`（`cocoindex-io/cocoindex`）**：以增量数据流引擎方式持续同步 AST 代码切片索引，保证分支切换后向量库不脏。

> **选型定位**：当你面对一个完全陌生的项目问出“哪里负责计算跨境运费附加税？”这类**不知道函数名和关键词**的问题时，流派一依然顺手；但一旦定位到入口函数准备动手修改，就应当交给**流派二（结构化代码图谱）**接管。

---

### 3.2 流派二：结构化代码图谱流（AST 调用链与爆炸半径）

#### 核心原理与省流账本
不再把代码当模糊文本，而是利用 **Tree-sitter**（毫秒级多语言增量解析器，零大模型 Token 开销）在本地提取确定性的程序实体与关系，写入轻量级嵌入式图存储（主流实现多采用零运维的 **SQLite + 关系边表 + FTS5 全文索引**）：

- **节点（Nodes）**：`File`、`Class / Interface / Struct`、`Function / Method`、`Type / Enum`、`TestCase`。
- **有向边（Edges）**：`IMPORTS`（导入）、`CALLS`（函数调用）、`INHERITS / IMPLEMENTS`（继承与实现）、`REFERENCES_TYPE`（类型引用）、`TESTS`（单测覆盖映射）。

当编码 Agent 需要修改某个函数时，不再用 `grep` 捞出几十个同名文本匹配再逐个 `read_file` 通读全文（动辄消耗 30K~80K Token），而是通过 **MCP（Model Context Protocol）** 发起精确图遍历：
1. 查 `callers(symbol)` / `callees(symbol)` 获取精确上下游签名；
2. 查 `impact(symbol)`（基于反向广度优先搜索 BFS）计算**爆炸半径（Blast Radius）**，只把真正受影响的 3~5 个调用点代码片段（约 500~1,500 Token）拉入窗口；
3. 顺着图边直接定位受该变更影响的单元测试文件，跳过无关的全量测试。

#### 同赛道三大高星开源项目横向辨析

这一流派在 2025–2026 年爆发出了多个数万 Star 项目，底层虽然都基于 Tree-sitter，但工程侧重点各有分工：

| 对比维度 | **[CodeGraph](tools/codegraph/README.md)**<br>`colbymchenry/codegraph` (79.0k⭐) | **GitNexus**<br>`abhigyanpatwari/GitNexus` (48.9k⭐) | **code-review-graph**<br>`tirth8205/code-review-graph` (33.0k⭐) |
| :--- | :--- | :--- | :--- |
| **实现栈与存储** | TypeScript / 内置运行时 + `.codegraph/codegraph.db` (SQLite) | TypeScript + `.gitnexus/` 本地零服务器图引擎 | Python + `.code-review-graph/graph.db` (SQLite) |
| **核心杀手锏** | **极速初始化与后台文件增量监听**；精简高信噪比的 8 个核心 MCP 工具；内置 `git diff \| codegraph affected` 直接筛选受影响单测。 | **深度调用链与可视化**：支持多跳链式调用解析（如 `a.b().c()`）、Leiden 模块聚类、本地 Web UI 交互图谱及 `detect_changes` 提交前风险映射。 | **专为 Code Review 与增量改 Bug 定制**：暴露约 30 个细粒度 MCP 工具，基于 Git Diff 计算变更风险分（Risk Score）与测试覆盖缺口。 |
| **最适合谁** | **日常主力编码首选**，多语言大仓库开箱即用，工具菜单不臃肿。 | 需要**可视化看清陌生代码调用流**、或在大型重构前重点评估上下游破坏面的团队。 | 重度依赖 AI 做 **PR 自动审查（Code Review）** 与增量变更风险卡点的团队。 |

*(注：此外还有 Python 社区较早期的 `CodeGraphContext/CodeGraphContext` [4.5k⭐，CLI 命令 `cgc`]，以及学术界在 SWE-bench 上验证行级/多跳图定位能力的代表框架 **`RepoGraph`** 与 **`LocAgent`**——后两者证明了给 Agent 提供结构化多跳图导航比单纯扩大上下文窗口更能提升真实 Issue 修复率。)*

---

### 3.3 流派三：多模态跨资料混合图谱流（打通文档与代码）

#### 解决的盲区
在真实企业级全栈系统中，“为什么要限制总折扣不超过 60%？”写在需求 PDF 或 Markdown 规范里，“字段长度限制多少？”写在 `.sql` 迁移脚本或 Protobuf 文件里，而具体实现散落在后端 Python/Go 服务里。纯 AST 代码图谱（流派二）看不懂非代码资料，导致 AI 改代码时经常违背业务文档里的隐性约束。

#### 核心机制（以 [Graphify](tools/graphify/README.md) 为标杆）
`Graphify-Labs/graphify`（~154.4k⭐）代表了将 **确定性代码图** 与 **非结构化文档语义图** 融合为一体的路线：
1. **双轨抽取**：对 ~40 种编程语言源码使用本地 Tree-sitter **零 Token 开销**提取精确 AST 节点与调用边；对 Markdown、PDF、SQL Schema、配置文件及架构图提取概念实体与跨文件引用关系。
2. **图算法浓缩（Leiden 聚类 + God Nodes 识别）**：在统一图上运行 **Leiden 社区发现算法**自动划分高内聚业务子系统，并按连接中心度标出全局核心枢纽（**God Nodes**，如核心领域模型或公共鉴权网关），预生成高浓缩的 `GRAPH_REPORT.md`。
3. **团队共享与按需查询**：构建产物落在 `graphify-out/`（含 `graph.json`、`GRAPH_REPORT.md`、`graph.html`），可直接随 Git 共享或通过 `/graphify` Skill 及 MCP（`query` / `path` / `explain`）让 Agent 先读百行浓缩架构报告、再顺着跨模态路径精准跳转，避免每次从零盲扫几十个混合文件。

---

### 3.4 流派四：代码骨架提取与全局大纲流（零数据库轻量压缩）

如果你只是想把一个 2 万行的中小型开源项目喂给网页端大模型做一次整体架构评审，或者希望 Agent 在对话第一轮就花极少的 Token（如 `1K～5K Tokens`）建立全局目录与接口视野，搭一套后台图数据库就显得过重了。**代码骨架提取流**直接在语法树层面“剃肉留骨”。

#### 两种典型实现范式：静态全量剥离 vs 动态 PageRank 预算裁剪

```mermaid
flowchart LR
    Src["原始代码仓库<br>(50,000 Tokens)"]
    Src --> Static["范式 A：静态全量骨架提取<br>代表：Repomix (--compress)"]
    Src --> Dynamic["范式 B：引用图 + PageRank 动态大纲<br>代表：Aider Repo Map / codectx"]

    Static --> OutA["保留所有文件的目录树 + 类/函数签名<br>擦除全部函数体内部逻辑 (~12,000 Tokens)"]
    Dynamic --> OutB["按跨文件引用权重排序 + 严格卡死预算<br>淘汰孤立死代码，仅输出核心签名 (~1,024 Tokens)"]
```

1. **静态全量骨架提取 —— [Repomix](tools/repomix/README.md)（`yamadashy/repomix`，~29.5k⭐）**：
   - `npx repomix --compress` 利用 Tree-sitter 遍历源码，保留 `import/export`、类定义、接口/结构体字段以及函数参数与返回值签名，将冗长的函数实现体（`if/for` 分支、内部局部变量）直接折叠擦除，通常**零配置即可砍掉 60%~75% 的 Token**，非常适合一次性全局梳理。
2. **动态图排序预算裁剪 —— `Aider Repo Map` 算法原理（`Aider-AI/aider`，~50.3k⭐）与 `codectx`**：
   - 早期标杆编码工具 Aider 提出了一套极其经典的 **「AST 引用图 + Personalized PageRank（个性化网页排名）」** 动态压缩算法（位于其源码 `repomap.py`）：
     - **构图**：用 Tree-sitter 提取全仓所有符号的定义（Definitions）与引用（References），以文件为节点、跨文件符号引用为有向边构建多重有向图（`MultiDiGraph`）。
     - **精细边权重启发式**：引用频次取平方根 $\sqrt{N}$（防止单一高频工具函数垄断权重）；符合标准驼峰/蛇形命名且长度达标的具名业务标识符加权；下划线开头的私有符号 `_helper` 降权；用户在当前提问中明确提到的符号给予大幅乘数激励。
     - **个性化偏置与二分截断**：以当前正在编辑的文件作为个性化种子向量（Personalization Vector）运行 PageRank，算出每个文件和符号对当前任务的相对重要度，再用**二分查找**刚好塞满设定的预算上限（例如 `--map-tokens 1024`）。这样既给出了全局核心骨架，又**自动淘汰了像遗留未引用模块这样的孤立死代码**。
   - 近期新兴的 **`codectx`（`granth-agarwal/codectx`）** 则进一步将这种思想做成了静态「上下文编译器」：结合依赖扇入中心度（Fan-in Centrality）与 Git 提交热度对文件分级——核心层输出详细接口摘要、中间层输出函数签名、边缘层仅保留一句话说明，编译为单份 `CONTEXT.md`（平均缩减 ~76% Token）。

---

### 3.5 流派五：终端与代理层输出拦截降噪流（运行时省流神器）

前四个流派解决的都是「怎么少读/精读静态代码」，但在真实的 Agent 自动化编程闭环里，**真正吃掉大半账单和窗口的往往是动态工具输出**：
- 跑一次 `pytest -vv` 或 `cargo test`：200 个通过的用例刷屏 + 下载依赖进度条 + 重复十遍的底层框架堆栈；
- 调一次内部接口或查数据库日志：返回包含 100 条同构对象的巨型 JSON，其中只有 1 条是报错记录；
- 跑 `git status` / `git diff`：夹杂大量构建产物提示与格式废话。

更重要的是，根据上一篇讲到的 **KV Cache 铁律**，一旦这些原始废话进入了某轮对话历史，接下来 30 轮每一次推理你都要为这团废话重复买单！因此，2026 年最火爆的另一条主线是在 **CLI 执行层或本地 HTTP 代理层** 直接把废话拦在上下文窗口门外。

#### 三种拦截架构与代表开源项目

1. **CLI Hook 命令重写派 —— [RTK (Rust Token Killer)](tools/rtk/README.md)（`rtk-ai/rtk`，~88.1k⭐）**：
   - **机制**：基于 Rust 编写的极速单二进制（单次处理延迟 `<25ms`），通过 Claude Code 等工具的 `PreToolUse` Hook 透明拦截常见开发命令（`git`、`pytest`、`npm`、`cargo`、`docker`、`grep`、`ls`），将其重写为 `rtk <cmd>`。
   - **特点**：自动剥离 ANSI 控制符、动态进度条与全部通过的冗余测试行，聚合相同根因的报错堆栈；同时具备**意图感知（Flag-Aware）**——当 Agent 显式传入 `--verbose` 或 `--nocapture` 需要看原始细节时自动放行。对目标 Shell 命令通常可缩减 **60%~90% Token**。
2. **HTTP Proxy / Wrapper 可逆压缩派 —— [Headroom](tools/headroom/README.md)（`headroomlabs-ai/headroom`，~81.0k⭐）**：
   - **机制**：提供 `headroom wrap claude|codex|cursor` 零改代码包装器或本地 `headroom proxy`（兼容 Anthropic / OpenAI 接口协议），拦截发往大模型的全量请求载荷（涵盖大段 JSON、工具返回、长日志与大文件读取）。
   - **特点**：核心创新是 **CCR（Compress-Cache-Retrieve）可逆压缩存储**——对 100 条同构 JSON 记录自动提取公共 Schema、保留首尾样本与异常离群值（Outliers），将原文缓存在本地并注入检索句柄；一旦模型判断需要核查被折叠的第 42 条原始记录，可随时按需取回，做到**高压缩率且不丢细节**，同时严格保护前序轮次的 Prompt Cache 不失效。
3. **SQLite 输出沙箱派与轻量裁剪代理（拓展对照）**：
   - **`context-mode`（`mksglu/context-mode`，~34.6k⭐）**：利用 `PostToolUse` Hook 将超长工具返回（如 Playwright 网页 DOM 快照、大型 API 响应）直接截留存入本地 SQLite FTS5 全文检索沙箱（`context.db`），窗口内只返回简短摘要与检索工具提示，彻底杜绝单次工具调用撑爆窗口。
   - **`tamp`（`sliday/tamp`）与 `llmtrim`（`fkiene/llmtrim`）**：轻量级本地透明代理，分别侧重多阶段流水线压缩（去进度条 + JSON 列式紧凑编码 + 会话内重复读文件去重）与无损缓存安全的 CLI 垃圾字符清洗。

---

## 4. 实战选型决策树与「黄金组合拳」

在实际工程中，**代码检索/图谱工具（流派 2/3/4）与运行时输出降噪工具（流派 5）处于完全正交的两个环节，叠加使用收益最大**：

```mermaid
flowchart TD
    Start["你的核心编程场景是什么？"]
    Start --> Q1{"是否需要一次性把整个中小项目<br>打包发给网页端 AI 或做全局评审？"}
    Q1 -->|"是 (<3万行)"| S4["选 流派4：Repomix (--compress)<br>零配置提取全仓接口骨架"]
    Q1 -->|"否 (在终端/IDE 用 Agent 持续开发)"| Q2{"项目资料形态以什么为主？"}

    Q2 -->|"代码 + 大量需求/架构文档/SQL 混杂"| S3["选 流派3：Graphify<br>构建跨资料混合图谱 + 浓缩架构报告"]
    Q2 -->|"中大型纯代码仓库，高频改逻辑/查影响面"| S2["选 流派2：CodeGraph (主力)<br>(重度可视化选 GitNexus / 专做 PR 审查选 code-review-graph)"]

    S3 --> Stack["⚡ 正交叠加 流派5 (运行时降噪层)"]
    S2 --> Stack
    S4 -.->|"若切回本地 Agent 跑测试"| Stack

    Stack --> R1["高频跑终端单测/编译/Git → 挂载 RTK"]
    Stack --> R2["频繁处理长日志/巨型 JSON/需可逆回查 → 套一层 Headroom wrap"]
```

### 快速选型口诀（按需自取）

- **日常在十万行纯代码库里写需求、改老逻辑怕改崩**：装 **[CodeGraph](tools/codegraph/README.md)**（SQLite 增量极快，精准查上下游调用链和受影响单测）。
- **接手复杂全栈大工程，代码和一堆 Markdown 文档、PDF、SQL 表结构混在一起**：上 **[Graphify](tools/graphify/README.md)**（打通文档与代码关系网，先看 God Nodes 再动手）。
- **几万行以内的项目，想让大模型一口气看清全局架构或写技术文档**：跑一条 **[Repomix](tools/repomix/README.md)** `npx repomix --compress`（剥掉函数体肉戏，只留干净骨架）。
- **Agent 经常自动跑单测、构建编译，被几千行报错堆栈吃光额度**：必挂 **[RTK](tools/rtk/README.md)**（终端层秒级去噪折叠）；若还涉及大量 JSON / MCP 工具大载荷且担心压丢细节，使用 **[Headroom](tools/headroom/README.md)** `headroom wrap` 做可逆代理压缩。

---

## 5. 下一步：动手查看 5 大王牌工具配置与实测对比

为了直观看到这几类工具面对同一份代码与日志时究竟把什么删掉了、把什么留下了、各自省了多少 Token，请继续浏览 [tools/ 独立工具实操目录](tools/README.md)，我们基于共用的 [demo-project](demo-project/README.md) 为每个王牌工具准备了开箱即用的配置指南与压缩前后对比快照。
