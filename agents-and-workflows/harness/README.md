# Harness（模型外围运行底座与仓库治理）

研究大语言模型外围的上下文组装、工具执行、权限控制、仓库级状态与验证治理，以及运行循环与抗腐化机制。

> 注：本目录遵循 [Agent 与工作流](../README.md) 的记录原则，区分**实测机制**、**公开资料**与**架构推演**。

---

## 一、概念分层：Runtime Harness vs. 仓库级 Harness vs. 上层 Workflow

在行业文献与工程实践中，“Harness”存在**狭义（工具运行时内核）**与**广义（模型权重之外的一切工程基础设施）**两种常见口径。结合同级专题 [工作流（Workflows）](../workflows/README.md)，可将完整的 AI 编程工程体系清晰划分为自底向上的三层架构：

```mermaid
flowchart TB
    L3["上层：任务编排与多体协作拓扑（Workflows / Loop & Graph Engineering）"]
    L2["中层：仓库级用户态治理底座（Repo-local Harness）"]
    L1["底层：CLI 运行时内核（Runtime Harness）"]

    L3 -->|"调度一个或多个受控会话实例"| L2
    L2 -->|"提供项目规范、持久状态与确定性验收门禁"| L1
```

| 架构层级 | 核心关注问题 | 代表性技术构件与工程产物 | 本知识库对应位置 |
| :--- | :--- | :--- | :--- |
| **底层：Runtime Harness**<br>*(CLI 工具内核层)* | 裸模型如何安全读写本地文件、执行命令、保活缓存并管理单次会话窗口？ | ACI 原子工具接口（Read/Edit/PTY）、沙箱与权限分类器、`PreToolUse`/`Stop` Hooks、JSONL 会话树、KV Cache 与多级 `/compact` 压缩。 | [编码 Agent CLI 对照](../coding-agents/cli-coding-agents.md) & 本文档第 **四** 章（四大前沿拆解） |
| **中层：Repo-local Harness**<br>*(仓库级治理底座层)* | 同一编码 Agent 进入中大型真实仓库跨多轮迭代时，如何不摸黑、不越界、不提前谎报完成、不堆积代码腐化？ | `AGENTS.md` / `CLAUDE.md` 短目录页路由、`init.sh` 独立初始化、`feature_list.json`（强制 `WIP=1`）、进度与决策日志、静态架构守卫、结构化日志、三层串行 E2E 校验、周期除熵清理与组件消融减法。 | **[01 · Learn Harness Engineering 课程完整精读](01-learn-harness-engineering.md)**（L01–L12 & P01–P06 核心主线） |
| **上层：Workflows**<br>*(任务编排与协作拓扑层)* | 面对复杂需求、自审盲区、跨模块高并发或数小时无人值守任务，如何设计单/多 Agent 的控制流与通信阵型？ | SDD 规范阶段门禁、Writer ⇄ 只读 Reviewer 对抗、主从 Subagents 上下文垃圾回收、`git worktree` 分片与多路赛马、Swarm 共享黑板实时契约协商、无状态 Ralph 自愈循环。 | **[工作流（Workflows）全景与 7 大模式](../workflows/README.md)** & 本文档 **L13 循环工程 / L14 图工程** |

> **演进双螺旋规律**：
> 1. **能力下沉定律**（见 [Workflow vs. Harness 前置辨析](../workflows/01-ai-coding-workflow-paradigms.md#一-前置辨析workflow-工程范式-vs-harness-系统)）：上层被反复验证高频有效的 Workflow 模式（如只读规划门禁、Subagent 隔离、Worktree 并发），会持续下沉固化为底层 Runtime Harness 的原生内置原语。
> 2. **Harness 消融减法定律**（见 [01 · L12 与 P06 毕业消融实验](01-learn-harness-engineering.md#第-12-讲l12每次会话结束前都做好交接)）：随着基座模型原生规划与长程能力提升，早期为弥补旧模型短板而搭建的重型外围脚手架会沦为多余“协调税”，需定期通过基准消融实验精简移除。

---

## 二、阅读路线与核心文档

1. **[01 · Learn Harness Engineering 课程完整精读与重点汇总](01-learn-harness-engineering.md)**
   - **定位**：仓库级 Harness 工程体系全景教材与速查字典（基于 `walkinglabs/learn-harness-engineering` 全量讲义、源码与模板库精读整理）。
   - **核心大纲结构**：
     - **零 & 一 · 总纲与演进地图**：能力鸿沟 vs. 验证缺口、五大子系统双视角模型、标准 16 步会话生命周期、AI 工程四层叠加栈（`Prompt → Context → Loop → Graph`）及 8 大学习阶段路线图。
     - **二 · 14 讲核心理论深度精讲（L01–L14）**：完整涵盖仓库单一事实源、渐进式指令拆分、跨会话连续性（压缩 vs. 重置）、独立初始化、`WIP=1` 与功能清单原语、防过早宣告胜利的三层校验、单测四大跨组件盲区与修复导向报错、双层可观测性、抗熵增双模清理，以及高阶 **Loop Engineering（含 Karpathy `autoresearch` 棘轮）** 与 **Graph Engineering（含单循环三大结构性失败与编排税）**。
     - **三 · 8 大渐进式实战项目解析（P01–P08）**：围绕同一 Electron 四层架构桌面应用的螺旋演进实验（含 P04 静默空分块缺陷排查、P05 单/双/三角色 `1.6 → 3.3 → 4.9` 分实证、P06 `D+ → A` 满配架构与组件消融实验）。
     - **四 · 前沿生产级 Harness 架构拆解**：横向逆向拆解 **Pi**（极简微内核+会话树）、**Claude Code**（四级记忆+五层压缩漏斗+Sidechain 隔离）、**Codex**（100 行目录页+保留推理压缩+`app-server` 协议）、**DeepSeek Harness**（Cordis 万物皆插件+能力接缝+`Model-visible means logged`）。
     - **五 & 六 · 模板、示例、技能工具与排障速查卡**：独立汇编 3 套内置模板体系（含最小启动四件套与 OpenAI 高级包 20 文件 + 4 大 SOP）、随堂可运行脚本、`harness-creator` 元技能（含 6 大架构模式与 15 个反直觉踩坑点 `gotchas.md`）、`audit-harness.sh` 审计脚本、四层外部权威文献索引及常见翻车处方速查表。

2. **[02 · C++ 项目 Harness 落地重点、模板取舍与原因说明](02-cpp-harness-implementation-guide.md)**
   - **定位**：面向**单日原子性功能开发**场景与 **C++ 机器人中台项目**的 Harness 实战剪裁与落地指南。
   - **核心内容**：
     - 9 文件基础模板在单日原子开发下的逐项取舍矩阵；
     - `AGENTS.md`、`init.sh`（与 `make build` 的本质差异）、`clean-state-checklist.md`、`evaluator-rubric.md`（机械拦截 vs. 语义评审两层分流飞轮）与任务级临时黑板 `workpad.md` 的落地做法与原因说明；
     - 模块易错点与特殊逻辑的**四层就近落盘体系**（源码注释+单测 → `src/<module>/AGENTS.md` → `docs/` & `DECISIONS.md` → 根 `AGENTS.md`）；
     - 多 Agent 工具（Codex / Claude Code / DSH 等）统一入口方案（为何不用 `README.md`，以及 `AGENTS.md` 单一正文 + 1 行薄引用/软链实践）与完整 C++ 参考目录骨架。

---

## 三、与同级专题的机制关联

- **上层编排拓扑与可运行靶场**：单/多 Agent 的 7 种实战落地阵型、选型决策树及双模沙盒 Demo，详见 [工作流（Workflows）](../workflows/README.md) 与 [Workflow 工程范式 vs. Harness 系统分层辨析](../workflows/01-ai-coding-workflow-paradigms.md#一-前置辨析workflow-工程范式-vs-harness-系统)。
- **主流编码 CLI 实测与命令对照**：Codex、Claude Code、DeepSeek Harness (DSH) 与 Pi 的本地版本实测参数、权限沙箱配置与日常技巧，详见 [编码 Agent](../coding-agents/cli-coding-agents.md) 与 [多 Agent 编码管理工具](../coding-agents/multi-agent-managers/README.md)。
- **上下文腐化机理与大仓库压缩工具**：`Lost in the Middle`、KV Cache 保活铁律及 AST 图谱/终端输出降噪外挂（RTK / Headroom / CodeGraph），详见 [上下文工程](../context-engineering/README.md)。
- **渐进式技能封装与外部连接器协议**：`SKILL.md` 规范与 MCP 工具接入机制，详见 [Skills 与 MCP](../skills-and-mcp/README.md)。
- **去理论化的端到端实战落地体系**：将看板熔断、防篡改测试门禁、错题代码化与低成本换代消融整合为个人/小团队可直接套用的极简组合拳，详见 [AI 工程落地实践总纲](../../ai-engineering-practice/00-first-principles-agent-engineering.md)。
