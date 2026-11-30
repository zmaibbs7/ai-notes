# AI 编程工程落地的 7 种工作流范式：从单 Agent 循环到多 Agent 自治编排

> 注：本文遵循 [Agent 与工作流](../README.md) 的记录原则，区分**本地实测机制**、**公开工程资料**与**架构推演**。文中配套的 7 套可运行实验全部基于本目录下的共用靶场 [`demo-project/`](demo-project/README.md) 构建。

在真实的软件研发中，“用 AI 写代码”早已不再局限于在聊天框里粘贴一段需求等代码生成。随着任务规模从**单函数补全**扩展到**跨模块重构、全栈特性交付乃至跨天级自治演进**，核心瓶颈迅速从“基座模型够不够聪明”转移到了**“如何管理有限的注意力窗口、隔离过程噪声、消除自审盲区并建立确定性验收闭环”**。

本文系统梳理当前工业界与开源社区真正落地的 **7 种 AI 编程工程工作流（Workflow）范式**，剖析每种模式的底层运行原理、典型工具与 Skills 组合，并提供可一键运行的沙盒实验。

---

## 一、 前置辨析：Workflow 工程范式 vs. Harness 系统

在深入具体模式前，有必要先厘清一个高频混淆的问题：**这些 AI 编程落地方法（Workflow），与当下常说的 [Harness 系统](../harness/README.md)（如 Claude Code 底座、Codex CLI、DeepSeek Harness）到底是什么关系？是不是 Harness 只是更全面而已？**

从系统架构上看，它们并非简单的“谁包含谁”，而是处于**上下正交的两个分层**——

> **核心隐喻：Harness 是驯服野马的“安全马具与操作系统内核”（管单兵怎么跑稳、跑安全）；Workflow 则是“施工蓝图与团队作战阵型”（管复杂战役怎么拆活、怎么配合）。**

```mermaid
flowchart TB
    subgraph WF["上层：Workflow 工程落地范式（策略与协作拓扑层 / Policy & Topology）"]
        direction LR
        P2["阶段门禁<br>(SDD: Spec → Plan → Code)"]
        P3["视角与角色分离<br>(Writer vs 只读 Reviewer)"]
        P456["并发与上下文拓扑<br>(主从 Subagents / Worktree 赛马 / Swarm 黑板)"]
        P7["跨会话状态演进<br>(Ralph 无记忆自愈循环)"]
    end

    subgraph HN["下层：Harness 系统（运行时机制底座 / Runtime & Mechanism）"]
        direction LR
        ACI["ACI 工具原子接口<br>(Read / Edit Diff / PTY 终端)"]
        SBX["沙箱与权限门禁<br>(Seatbelt / Approval / Hooks)"]
        CTX["会话与缓存管理<br>(JSONL 持久化 / KV Cache / Compact)"]
    end

    LLM["底层：裸大语言模型（Stateless Token Predictor）"]

    WF -->|"编排一个或多个实例"| HN
    HN -->|"组装 Prompt · 解析 Tool Call"| LLM
```

### 1. 两者的职责边界对照

| 对比维度 | Harness 系统（模型外围运行时底座） | Workflow 工程范式（任务编排与协作模式） |
| :--- | :--- | :--- |
| **解决的根本矛盾** | 裸模型摸不到本地环境、改文件易破坏语法、执行命令有安全风险、长对话会撑爆窗口。 | 复杂工程需求易理解跑偏、“自己写自己审”存在盲区、多模块串行修改太慢且上下文互相污染。 |
| **核心技术构件** | 1. **ACI（代理计算机接口）**：行号/精确字符串替换、后台进程托管、超时熔断。<br>2. **安全控制面**：目录读写沙箱、危险命令拦截审批、`PreToolUse`/`Stop` 生命周期钩子。<br>3. **状态与缓存**：断点续传（Resume/Fork）、前缀 KV Cache 保活、自动 `/compact` 压缩。 | 1. **阶段门禁**：是否强制先产出设计规范经人工/脚本签字后再动代码？（模式 02）<br>2. **认知隔离**：是否将编码者与审查者拆成权限对立的独立上下文？（模式 03）<br>3. **并发与通信拓扑**：树状委派（模式 04）、分片赛马（模式 05）、网状黑板（模式 06）或无状态重启（模式 07）。 |
| **工具耦合度** | **强绑定具体底座实现**（Claude Code、Codex、DSH、Pi 各自是一套具体的 Harness）。 | **跨底座可移植**。同一套 SDD 或角色流水线方法论，底层既可调 `claude -p`，也可调 `codex exec`，甚至在一次赛马中混用多个底座。 |

### 2. 为什么体感上两者正在融合？（“能力下沉定律”）

之所以会觉得“Harness 只是更全面”，是因为 AI 工具链遵循着与操作系统演进完全一致的**能力下沉定律**：**凡是在上层被验证极度高频、有效的 Workflow 模式，都会迅速被主流编码工具吸收，下沉固化为 Harness 的原生内置原语。**

- **重叠区 1（模式 01 贴近裸底座）**：当你只开一个终端窗口直接提需求时，工作的几乎就是 Harness 默认自带的 Core Loop（组装 `CLAUDE.md` + 调工具 + 报错回写），此时上层编排极薄，感知到的几乎全是 Harness 本身。
- **重叠区 2（模式 02 / 04 / 06 下沉为内置开关）**：早期的“先规划后执行”与“主从子代理”需要开发者自己在外部写 Python 脚本拼装；如今 Claude Code 等工具已将 `--permission-mode plan`（只读规划门禁）、`.claude/agents/`（原生 Subagent 上下文隔离）乃至 `Agent Teams` 直接内置进了底座。
- **重叠区 3（模式 07 横跨两界）**：通过外层循环 + `Stop` Hook 强制跑单测不过不准退出，既是一种长程任务编排工作流，也是社区定义的 **Harness Engineering（用外部确定性硬约束兜底模型软弱点）** 的标杆实践。

理解这层关系后，我们在实际工程中就能做到心中有数：**选好顺手的 Harness 解决“单兵战斗力与安全边界”，再根据项目复杂度选用或组合下面这 7 种 Workflow 解决“架构协同与交付确定性”。**

---

## 二、 7 大工程落地范式演进全景

按照**上下文组织方式（单窗口共享 vs 多窗口隔离 vs 跨轮次清空）**与**控制流拓扑（线性、树状、扇出、网状、外循环）**，目前主流的 AI 编程落地方式可系统划分为三大阶梯、共 **7 种标准范式**：

```mermaid
flowchart LR
    subgraph L1["第一阶梯：单体与规范增强（单窗口）"]
        M1["01 · 单 Agent 直驱 + Skills<br>(ReAct 循环 + 渐进式技能注入)"]
        M2["02 · 规范驱动开发 SDD<br>(Spec → Plan → 门禁 → Code)"]
    end

    subgraph L2["第二阶梯：多角色与层级隔离（多窗口受控）"]
        M3["03 · 角色扮演流水线<br>(PM → Arch → Coder ⇄ Reviewer)"]
        M4["04 · 主从规划与 Sub-agents<br>(树状委派 + 子上下文垃圾回收)"]
    end

    subgraph L3["第三阶梯：规模并发与自治演进（物理隔离 / 跨会话）"]
        M5["05 · 并行分片与赛马<br>(Git Worktree 扇出 + Judge 择优)"]
        M6["06 · 自治蜂群 / 共享黑板<br>(去中心化任务池 + 实时契约协商)"]
        M7["07 · 外部状态自愈循环<br>(Ralph Loop: 清空记忆 + 磁盘打卡)"]
    end

    M1 -->|"需求变复杂，防跑偏"| M2
    M2 -->|"消除自写自审盲区"| M3
    M1 -->|"子任务过多，防窗口腐化"| M4
    M4 -->|"突破单线程耗时 / 疑难攻坚"| M5
    M4 -->|"跨模块接口需高频协商"| M6
    M4 -->|"超长周期任务，防上下文泥潭"| M7
```

### 全景对比速查表

| 编号与模式 | 控制流拓扑 | 解决的首要痛点 | 典型工具 / 原语支撑 | 主要代价与适用禁区 | 实操目录与可运行 Demo |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **01 · 单 Agent 直驱 (+ Skills)** | 单点 ReAct 闭环 | 中小需求极速闭环；通过 `SKILL.md` 按需复用团队 SOP | Claude Code / Codex / Cursor、`CLAUDE.md`、`AGENTS.md`、`.claude/skills/` | 任务跨度一大即触发 **Context Rot（上下文腐化）**，易遗忘早期约束 | [`01-single-agent-and-skills`](patterns/01-single-agent-and-skills/README.md) |
| **02 · 规范驱动开发 (SDD)** | 阶段门禁串行 | 防止模糊需求直接生成“能跑但逻辑全错”的失控代码 | `--permission-mode plan`、`OpenSpec`、GitHub `spec-kit`、Kiro | 前期撰写与人工评审 Spec 有固定开销；几行代码的小修补无需杀鸡用牛刀 | [`02-spec-driven-development`](patterns/02-spec-driven-development/README.md) |
| **03 · 角色扮演流水线 (Pipeline)** | 线性交接 + 评审打回 | 职能与权限分离，用**只读干净上下文 Reviewer** 打破自审幻觉 | `codex review`、独立只读审查会话、MetaGPT / BMAD 角色链 | 串行角色过多（>4 个）会产生“传话游戏”信息衰减与高延迟 | [`03-role-based-pipeline`](patterns/03-role-based-pipeline/README.md) |
| **04 · 主从委派 (Sub-agents)** | 树状中心辐射（Star/Tree） | **上下文垃圾回收**：子代理销毁数千行探索噪声，仅回传百字摘要 | Claude Code `.claude/agents/`、Cline `Boomerang Tasks` | 子代理之间彼此失明；若子任务存在紧耦合隐性契约，合并时易对不上 | [`04-orchestrator-subagents`](patterns/04-orchestrator-subagents/README.md) |
| **05 · 并行分片与赛马 (Fan-out)** | 扇出并发 → 汇聚评测 | 突破单线程串行耗时（分片）；提高核心难题一次命中率（Best-of-N） | `git worktree`、`claude -w`、[Orca / Paseo / herdr](../coding-agents/multi-agent-managers/README.md) | Token 消耗乘以 $N$ 倍；若分片文件边界重叠会导致严重的 Git Merge 冲突 | [`05-parallel-fanout-worktree`](patterns/05-parallel-fanout-worktree/README.md) |
| **06 · 自治蜂群 (Swarm / 黑板)** | 网状共享状态机（Mesh） | 前后端/跨模块角色实时 `@` 协商接口变更，消除主节点传话瓶颈 | Claude Code `Agent Teams`、Antigravity `/swarm`、共享任务黑板 | 协调通信开销大；缺乏明确收敛条件时容易陷入多 Agent 无效寒暄 | [`06-agent-swarm-blackboard`](patterns/06-agent-swarm-blackboard/README.md) |
| **07 · 外部自愈循环 (Ralph Loop)** | 跨会话无状态 `while` 循环 | 彻底根治超长工程的上下文泥潭，支持数小时无人值守逐项通关 | 外层守护脚本 + `TODO.md` + Git + 严格测试门禁（`ralph-claude-code`） | **强依赖高质量自动化测试兜底**；若测试有漏洞，AI 可能“面向测试作弊” | [`07-autonomous-ralph-loop`](patterns/07-autonomous-ralph-loop/README.md) |

---

## 三、 7 种模式核心原理与工具栈逐一拆解

### 模式 01：单 Agent 直驱闭环 + Skills 渐进式挂载

这是所有现代 AI 编码工具的**原子基石**。开发者给出自然语言目标，单个 Agent 在同一个上下文窗口内不断重复 **“感知（读取文件/搜索符号）→ 推理决策 → 行动（编辑代码/执行测试命令）→ 观察（读取终端报错并自修）”** 的 ReAct 闭环，直至测试通过。

#### 1. 底层核心工具集与分工
一个成熟的编码单 Agent 通常只需要 **5~7 个正交原子工具** 即可图灵完备地操作代码库：
- **导航与检索**：`Glob`（按路径模式找文件）、`Grep` / `ripgrep`（正则搜代码符号）、`Read`（按行区间读源码，避免一次性读入巨型文件）。
- **精确修改**：`Edit`（精确字符串替换 `old_string -> new_string` 或结构化 Patch，相比整文件重写大幅降低漏行风险与输出耗时）、`Write`（新建文件）。
- **环境反馈与验证**：`Bash`（运行 `pytest` / `tsc` / `git diff`，将编译器的确定性报错转化为下一轮自修信号）以及按需接入的外部 **MCP 工具**（如查数据库 Schema、拉取 Sentry 报错或调用 [CodeGraph](../context-engineering/tools/codegraph/README.md) 查调用链）。

#### 2. 静态项目记忆 vs. Skills 渐进式披露原理
单靠裸模型写业务代码极易违反团队隐性规范（比如“金额统一用整数美分严禁 `float`”）。工程上通过两级机制注入规范：
1. **常驻项目记忆（`CLAUDE.md` / `AGENTS.md`）**：每次会话启动固定拼入上下文前缀（利用 KV Cache 缓存），适合存放全仓通用的百行级构建命令与红线公约。
2. **可复用技能包（Skills，`SKILL.md`）的三级渐进式披露（Progressive Disclosure）**：
   如果团队有 30 个专项 SOP（数据库迁移、金融结算审计、安全发版、Git 合并），全塞进 `CLAUDE.md` 会瞬间吃掉数万 Token 注意力预算。Skills 的精妙之处在于**按需分层加载**：
   - **Level 1（目录索引常驻，~50–100 Tokens/Skill）**：会话启动时，Harness 仅扫描 `.claude/skills/*/SKILL.md` 顶部的 YAML Frontmatter（`name` 与 `description`）注入系统提示词，让模型“知道自己有哪些锦囊”。
   - **Level 2（SOP 正文按需读取）**：只有当用户需求命中某个 Skill 的触发场景（例如修改优惠券金额逻辑命中 `financial-money-safety`）时，Agent 才会主动调用 `Read` 工具把完整 `SKILL.md` 读入当前窗口。
   - **Level 3（确定性脚本黑盒执行）**：`SKILL.md` 同级目录可附带 `scripts/audit.py` 等辅助校验工具。Agent 直接通过 `Bash` 运行脚本，**几百行校验代码本身完全不占用模型上下文**，只有几十字节的审计结论回到窗口中。

> **实操体验**：详见 [`patterns/01-single-agent-and-skills/`](patterns/01-single-agent-and-skills/README.md)，对比裸 Prompt 漏掉负数金额漏洞与挂载金融安全 Skill 后自动触发属性审计脚本的完整过程。

---

### 模式 02：规范驱动开发（Spec-Driven Development, SDD）

当需求存在多分支业务组合（例如靶场中的 `FEAT-STACK`：“互斥券与可叠加券混传时怎么算？满减门槛按原价还是分类小计？封顶在哪一步做？”）时，直接让模式 01 开写，模型会在写代码的同时**自行脑补所有未声明的边界假设**，等几百行代码写完才发现方向错了，返工成本极高。

- **核心原理（读写分离的阶段门禁）**：
  将研发动作硬性切分为 **探索规划期（只读环境）** 与 **受控编码期（可写环境）**：
  1. **`Spec`（定义 What 与边界矩阵）**：强制输出包含不变量、异常分支决策表与验收用例的规格文档；
  2. **`Plan`（定义 How 与文件级改动清单）**：明确列出要改哪几个文件、新增哪些函数签名，禁止编码阶段出现计划外的文件蔓延（Scope Creep）；
  3. **`Gate`（人工审批 + 自动化门禁校验）**：人审阅几十行 Markdown 远比审阅上千行代码容易；确认签字后才解锁写文件权限。
- **典型工具形态**：Claude Code 的 `--permission-mode plan`（`Shift+Tab` 切入只读规划态）、AWS Kiro 的 `requirements.md -> design.md -> tasks.md` 三件套、开源社区的 `OpenSpec` 与 GitHub `spec-kit`。

> **实操体验**：详见 [`patterns/02-spec-driven-development/`](patterns/02-spec-driven-development/README.md)，体验 `gate_check.py` 拦截残缺 Spec，以及按审批后的决策表零偏差实现复杂叠券逻辑。

---

### 模式 03：角色扮演流水线（Role-Based Pipeline & Writer-Reviewer 对抗）

即使有了 Spec，同一个 Agent 在写完代码后如果紧接着被要求“检查一下自己有没有漏掉什么 Bug”，准确率往往很低——因为在同一个上下文窗口里，模型刚为自己的实现生成了大量合理化推理（**自洽锚定偏见**）。

- **核心原理（视角对立 + 最小权限集）**：
  将职责拆给持有**独立全新上下文**、**不同角色提示词**与**不同工具权限**的多个 Agent 串行交接：
  - 早期学术/开源框架（如 MetaGPT、ChatDev）常模拟完整软件公司（`PM → Architect → Coder → QA`）；
  - 现代一线工程中最具性价比的变体则是精简的 **Writer ⇄ Read-Only Reviewer 双角色对抗闭环**：Coder 拥有读写权限负责实现，随后拉起一个**彻底清空编码过程记忆、且被剥夺 `Edit/Write` 权限（仅保留 `Read/Grep/Bash`）**的 Reviewer Agent，仅对着 `git diff` 和业务红线文档逐条挑刺。一旦发现偏离立即输出 `CHANGES_REQUESTED` 打回 Coder 重修。
- **注意事项**：串行角色不宜超过 3~4 个，否则上游微小的信息遗漏会在逐级摘要交接中被放大（“传话失真”）。

> **实操体验**：详见 [`patterns/03-role-based-pipeline/`](patterns/03-role-based-pipeline/README.md)，观察只读 Reviewer 如何抓出 Coder 漏改折后免邮基准（`RULE-03`）并触发打回重修闭环。

---

### 模式 04：主从规划与 Sub-agents 委派（Orchestrator-Workers）

当一次改动横跨多个模块（如同时加固校验层、计算引擎与序列化接口，或排查涉及几十个文件的调用链）时，单窗口模式会遭遇严重的**工具观察膨胀**——每读一个文件、跑一次单测报错，几千字的中间日志就会永久沉积在历史记录里，挤占后续任务的推理注意力。

- **核心原理（子上下文垃圾回收 Context Garbage Collection）**：
  - **主控 Agent（Orchestrator / Tech Lead）**：自己尽量不读具体实现细节、不跑冗长命令，只负责维护全局架构视图与任务拆解清单；
  - **子代理（Sub-agents / Workers）**：每派发一个子任务，系统在后台开辟一个**全新的隔离上下文窗口**。Sub-agent 在里面读 20 个文件、经历 5 次编译报错自修，消耗掉数万 Token 的“施工脚手架”；但在任务完成退出时，**子窗口连同所有中间过程垃圾直接销毁**，仅向主控 Agent 回传一段 100~200 字的结构化变更摘要。
- **典型工具形态**：Claude Code 原生 `.claude/agents/*.md` 定义（通过内置 `Task/Agent` 工具派生独立上下文）、Cline 的 `Boomerang Tasks`（回旋镖父子任务拆解）。

> **实操体验**：详见 [`patterns/04-orchestrator-subagents/`](patterns/04-orchestrator-subagents/README.md)，脚本实测对比了单窗口累积上下文与主从委派模式下主窗口的字节占用缩减率（节省超过 75% 的主窗口上下文体积）。

---

### 模式 05：并行分片扇出与多路赛马（Parallel Fan-out & Best-of-N）

模式 04 虽然隔离了上下文，但如果子任务只是排队一个个跑，端到端耗时依然很长；此外，遇到算法边界极易出错的硬骨头时，单次生成的成功率存在上限。

- **核心原理（基于 `git worktree` 的物理目录隔离并发）**：
  为什么多 Agent 不能直接在同一个源码目录里并发改代码？因为未提交的半成品文件会互相覆盖，导致单测环境彻底混乱。利用 **`git worktree add`**，可以在毫秒级（共享底层 `.git` 对象库，无需重复 Clone）开辟出多个拥有独立分支与独立文件系统的工作目录，支撑两种高并发战术：
  1. **水平分片（Horizontal Sharding）**：将 30 个互不依赖的待迁移文件或待补单测模块均分给 5 个 Worktree 并发推进，耗时直接缩短近 $5\times$，最后逐一合并过 CI。
  2. **多路赛马（Best-of-N / Arena）**：把**同一个高难度任务**同时发给 3 个独立 Worktree（可配置不同解题策略，甚至让 `claude`、`codex` 等异构模型同台竞技），完成后由确定性测试套件与 `Judge` 脚本从正确性、代码简洁度与合规性维度自动打分，择优合入主干。
- **典型工具形态**：Claude Code `--worktree`（`-w`）、多 Agent 调度管理器 [Orca / Paseo / herdr](../coding-agents/multi-agent-managers/README.md)。

> **实操体验**：详见 [`patterns/05-parallel-fanout-worktree/`](patterns/05-parallel-fanout-worktree/README.md)，脚本真实创建 3 个 `git worktree` 并发生成候选方案，由 `judge.py` 跑隐藏验收套件自动打出排行榜并合并冠军分支。

---

### 模式 06：自治蜂群 / 共享黑板模式（Agent Swarm / Shared Blackboard）

仔细审视模式 04（树状主从）与模式 05（独立分片），会发现一个共同短板：**各个 Worker 之间是“盲隔离”的**。如果后端 Worker 在开发过程中发现原定的响应结构无法表达业务明细，临时把字段 `amount` 改成了 `saved_cents`，正在并行写客户端解析器的 SDK Worker 对此一无所知，直到最后合并联调时才会集中爆炸。

- **核心原理（去中心化共享状态面板 + 点对点契约协商）**：
  引入一个所有成员可见的**共享黑板（Shared Blackboard：包含任务认领状态机 + Append-only 消息流）**：
  - 后端 Agent、客户端 SDK Agent、QA Agent 平级挂接在黑板上，自主认领（Claim）各自领域的任务；
  - 一旦上游模块敲定或变更了接口 Schema，立即在黑板上发布 `[CONTRACT]` 消息并 `@` 下游协作者；下游实时拉取最新契约调整实现或发 `[QUESTION]` 追问，QA Agent 也直接依据黑板契约编写端到端验收测试，无需所有信息都绕经中心节点中转。
- **典型工具形态**：Claude Code 实验性 `Agent Teams`（共享任务表 + 成员邮箱通信）、Antigravity `/swarm`（共享消息板 + `@mention` 按需唤醒 + Worktree 隔离）。

> **实操体验**：详见 [`patterns/06-agent-swarm-blackboard/`](patterns/06-agent-swarm-blackboard/README.md)，通过带 `fcntl` 文件锁的本地 `blackboard.py`，演示 Backend、SDK 与 QA 三个自治进程实时对齐 `discount_breakdown` 接口契约并一次通过端到端测试。

---

### 模式 07：外部状态驱动的自愈死循环（Autonomous "Ralph" Loop）

如果要让 AI 无人值守运行几个小时，一次性修完几十个遗留缺陷或从头实现一套包含数十个功能点的完整子系统，哪怕用了压缩机制，单个长会话最终也会因为历史残余信息过多而陷入注意力退化、原地打转或“谎报完工”。

- **核心原理（会话彻底无状态化 + 磁盘与 Git 充当唯一记忆体）**：
  社区以 *Ralph Wiggum Loop* 闻名的这种范式给出了一个极其反直觉却异常稳健的工程解法——**既然上下文留久了必腐化，那就干脆每做完一小步就强制“杀死”当前 Agent，彻底清空上下文内存！**
  - 外层由一段确定性的 Shell / Python `while` 守护循环接管；
  - 每一轮拉起一个 **0 历史记忆的全新 Agent 实例**，它只允许读取磁盘上的三样客观锚点：
    1. **任务进度清单（`TODO.md` / `features.json`）**：挑选第一个尚未勾选 `[ ]` 的原子任务；
    2. **版本演进历史（`git log -n 5`）**：了解前几任“无名英雄”刚提交了什么；
    3. **测试套件实时报错（`unittest` / `pytest` / `tsc`）**：以机器验收结果作为唯一完成标准。
  - 当前实例修好这 1 个小点、勾选 `TODO.md`、留下一条干净的 `git commit` 后立即退出；外层守护脚本校验**测试文件哈希未被篡改（防 AI 删测试作弊）**并检查是否全绿，未全绿则立刻唤醒下一轮全新实例，直至全部收敛或达到 `MAX_ITERATIONS` 熔断上限。

> **实操体验**：详见 [`patterns/07-autonomous-ralph-loop/`](patterns/07-autonomous-ralph-loop/README.md)，观看外层守护引擎连续拉起 4 轮无记忆实例、配合 SHA256 防篡改门禁将 4 项初始全红的合规测试逐个击破并生成清晰的 Git 提交链。

---

## 四、 实战选型决策树与高阶组合公式

在日常研发中，**切忌盲目追求复杂的多 Agent 架构**——每增加一层编排，都会引入额外的延迟、Token 成本与调试复杂度。应当始终遵循**“能用单兵加 Skill 解决的，绝不上多 Agent；能用确定性脚本校验的，绝不让大模型猜”**的最小复杂度原则：

```mermaid
flowchart TD
    Start["拿到一个研发任务"] --> Q1{"改动范围 ≤ 3 个文件<br>且需求边界清晰？"}
    Q1 -- "是" --> UseM1["首选 模式 01：单 Agent + 专项 Skill<br>(最快闭环，低开销)"]
    Q1 -- "否" --> Q2{"核心风险是需求模糊、<br>多分支业务规则易跑偏？"}
    Q2 -- "是" --> UseM2["先走 模式 02：SDD 规范门禁<br>(产出 Spec & Plan 确认后再写代码)"]
    Q2 -- "否（需求明确但规模大/难度高）" --> Q3{"任务主要瓶颈是什么？"}

    UseM2 --> Q3

    Q3 -- "单人写易漏隐蔽边界 / 合规要求极严" --> UseM3["叠加 模式 03：独立只读 Reviewer 对抗闭环"]
    Q3 -- "涉及多模块排查修改，单窗口上下文易爆" --> UseM4["采用 模式 04：Orchestrator + 隔离 Sub-agents"]
    Q3 -- "几十个同构文件迁移 / 核心难题单次命中率低" --> UseM5["采用 模式 05：Git Worktree 并行分片或赛马"]
    Q3 -- "前后端/多组件并行开发且接口契约动态变化" --> UseM6["采用 模式 06：Agent Swarm 共享黑板实时对齐"]
    Q3 -- "任务拆解超过 10+ 步且具备完备自动化验收测试" --> UseM7["采用 模式 07：Ralph 外层无状态自愈循环"]
```

### 一线工程最常用的 3 套“黄金组合拳”

在真实大型项目中，上述 7 种模式往往是**正交嵌套组合**使用的：

1. **稳健日常特性交付流（`模式 02 + 模式 04 + 模式 03`）**：
   外层先用 **SDD（02）** 对齐 `spec.md` 与 `plan.md`；执行阶段由主控按模块派生 **Sub-agents（04）** 挂着领域 **Skills（01）** 隔离编码；合入前强制拉起一个**只读 Reviewer（03）** 扫描整份 `git diff`。这是目前兼顾质量与 Token 效率的**主力标准范式**。
2. **疑难核心模块攻坚流（`模式 02 + 模式 05`）**：
   先用 **SDD（02）** 写死验收测试矩阵与不变量，然后用 **Worktree 多路赛马（05）** 同时让 3 个分支尝试不同算法实现，由验收测试自动选出最优解。
3. **长周末/夜间无人值守重构流（`模式 02 + 模式 07`）**：
   先花 20 分钟用 **SDD（02）** 生成颗粒度极细的 `TODO.md`（每项不超过一个函数/模块的改动）与防篡改验收测试套件，随后启动 **Ralph 自愈循环（07）** 挂机逐项打卡提交，第二天早上直接审查干净的线性 `git log`。
