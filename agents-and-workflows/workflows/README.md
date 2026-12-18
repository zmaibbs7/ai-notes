# 工作流（Workflows）：从单 Agent 闭环到多 Agent 自治编排

研究在实际软件工程落地中，如何组织与编排单 Agent、多角色流水线、树状子代理、并发 Git Worktree 与跨会话自愈循环来完成研发交付。

> 注：本目录遵循 [Agent 与工作流](../README.md) 的记录原则，区分**实测机制**、**公开资料**与**架构推演**。所有可运行 Demo 均提供 `--simulate`（零 Token 确定性沙盒演练，默认）与 `--live`（调用本地真实 `claude -p` 编码 Agent）双模式。

---

## 阅读路线与核心资产

本专题采用 **「全景原理长文 + 共用微型实验靶场 + 7 大模式独立实操分册」** 的结构组织：

1. **[01 · AI 编程工程落地的 7 种工作流范式](01-ai-coding-workflow-paradigms.md)**
   - **定位**：全景综述与选型指南。开篇专门辨析 **Workflow 工程范式 vs. Harness 系统** 的分层边界与“能力下沉定律”；随后系统拆解三大阶梯 7 种落地范式的底层原理、上下文流转机制、常用工具与 Skills 组合，并给出实战选型决策树与高阶组合公式。
2. **[共用微型实验靶场（`demo-project/`）](demo-project/README.md)**
   - **定位**：统一基准代码库。一个约 180 行、零外部依赖的 Python 优惠券与结算服务（`coupon_service`），预埋了边界条件缺陷（`RULE-00 ~ RULE-03`）、多券叠加需求（`FEAT-STACK`）与前后端契约升级任务（`FEAT-AUDIT`），供 7 种模式在同一工程底座上横向对比控制流与上下文差异。
3. **[7 大工作流模式独立拆解与可运行 Demo（`patterns/`）](patterns/README.md)**
   - **定位**：逐模式实操手册。每个目录包含原理图解、主流 CLI 配置对照、真实配置文件（`SKILL.md` / `.claude/agents/` / 角色提示词 / 裁判与黑板脚本）、双模 `run_demo.sh` 以及实测输出快照 `simulation_output.md`。

---

## 7 大 AI 编程工作流模式快速跳转

| 模式目录 | 所属阶梯与拓扑 | 靶场实操任务 | 一句话核心机制 |
| :--- | :--- | :--- | :--- |
| **[01 · 单 Agent 直驱 + Skills](patterns/01-single-agent-and-skills/README.md)** | 单体增强 · ReAct 循环 | 修复满减等号边界与负数金额漏洞 | 揭秘原子工具循环与 `SKILL.md` **三级渐进式披露**（目录常驻 → 按需读 SOP → 脚本黑盒审计）。 |
| **[02 · 规范驱动开发 (SDD)](patterns/02-spec-driven-development/README.md)** | 单体增强 · 阶段门禁 | 实现 `FEAT-STACK` 多券互斥与叠加规则 | 用 `Spec → Plan → Gate 门禁校验 → Code` 读写分离机制消灭模糊需求脑补与文件蔓延。 |
| **[03 · 角色扮演流水线](patterns/03-role-based-pipeline/README.md)** | 层级与角色 · 串行对抗 | 修复折后免邮基准并扩展响应字段 | 通过 `PM → Architect → Coder ⇄ 只读干净上下文 Reviewer` 打破“自写自审”盲区并触发打回重修。 |
| **[04 · 主从规划与 Sub-agents](patterns/04-orchestrator-subagents/README.md)** | 层级与角色 · 树状委派 | 跨校验、计算、序列化三模块协同加固 | **上下文垃圾回收**：子代理销毁数千字节探索日志，仅回传精简摘要，实测主窗口降噪 >75%。 |
| **[05 · 并行分片与赛马](patterns/05-parallel-fanout-worktree/README.md)** | 规模并发 · 扇出汇聚 | 3 路 `git worktree` 并发实现与择优合并 | 基于 `git worktree` 物理目录隔离并发运行多个候选分支，由 `judge.py` 按测试与质量指标择优合并。 |
| **[06 · 自治蜂群 / 共享黑板](patterns/06-agent-swarm-blackboard/README.md)** | 规模并发 · 网状黑板 | Backend、SDK 与 QA 协同交付小票明细 | 基于文件锁共享黑板 `board.jsonl` 实时 `@` 同步接口 Schema 变更，无中心传话瓶颈完成联调。 |
| **[07 · 外部状态自愈循环](patterns/07-autonomous-ralph-loop/README.md)** | 跨会话自治 · 外层死循环 | 4 轮无状态重启攻克全量合规红线套件 | **Ralph Loop**：每轮彻底清空记忆，仅凭 `TODO.md` + `git log` + 单测报错（含防篡改哈希校验）逐项提交收敛。 |

---

## 一键体验全部 Demo

在仓库根目录下可直接运行汇总验证脚本（默认运行零 Token 沙盒演练模式 `--simulate`，每个模式自动在 `/tmp` 创建隔离沙盒并清理）：

```bash
bash agents-and-workflows/workflows/run_all_demos.sh
```

若想针对单个模式深入观察或使用本地 Claude Code 真实跑通（`--live`）：

```bash
# 零成本确定性沙盒演练（默认）
bash agents-and-workflows/workflows/patterns/01-single-agent-and-skills/demo/run_demo.sh --simulate

# 调用本地真实 claude CLI 执行（消耗模型额度）
bash agents-and-workflows/workflows/patterns/01-single-agent-and-skills/demo/run_demo.sh --live
```

---

## 与同级专题的机制关联

- **底座马具、仓库治理与外围控制面**：工作流与底层运行时（ACI 工具设计、沙箱权限、`Stop` Hooks）的边界及演进关系，详见 [Harness 总览](../harness/README.md) 与 [01 · 前置辨析](01-ai-coding-workflow-paradigms.md#一-前置辨析workflow-工程范式-vs-harness-系统)；关于中大型真实仓库在长周期迭代中的**仓库级 Harness 内功**（`AGENTS.md` 路由、`init.sh`、`feature_list.json`、静态架构守卫、三层 E2E 门禁与抗熵增清理，及其在循环工程 L13 / 图工程 L14 上与本目录模式 03–07 的交汇映射），详见 [01 · Learn Harness Engineering 课程完整精读](../harness/01-learn-harness-engineering.md)。
- **可复用技能包与外部工具协议**：模式 01 中 `SKILL.md` 的封装规范及 MCP 工具接入，详见 [Skills 与 MCP](../skills-and-mcp/README.md)。
- **窗口腐化原理与代码图谱压缩**：模式 04/07 背后的 Context Rot 机理及大仓库静态/动态压缩工具，详见 [上下文工程](../context-engineering/README.md)。
- **主流 CLI 命令对照与多实例调度器**：Claude Code / Codex / DSH / Pi 的具体参数及 Orca / Paseo / herdr 等多 Worktree 管理器，详见 [编码 Agent](../coding-agents/README.md)。
- **日常务实选型（单 Agent 优先与算力省钱）**：在 7 种编排范式之外，面向真实研发预算的克制编排与两档模型分工实践，详见 [AI 工程落地实践总纲](../../ai-engineering-practice/00-first-principles-agent-engineering.md)。
