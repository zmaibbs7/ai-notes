# 7 大 AI 编程工作流模式实操索引（`patterns/`）

本目录收录 [工作流（Workflows）](../README.md) 专题下 7 种核心工程范式的独立原理拆解、真实配置文件与双模可运行脚本。

所有脚本均操作共用基准工程 [`../demo-project/`](../demo-project/README.md) 的临时沙盒副本（不会污染仓库源码），支持以下参数：
- `--simulate`（默认）：确定性沙盒演练模式，秒级展示该模式的控制流、上下文构成、Git 分支/黑板交互与真实 `unittest` 验收过程；
- `--live`：调用本地安装的 `claude`（Claude Code Headless 模式 `claude -p`）在临时沙盒中真实执行任务。

## 目录列表

1. [`01-single-agent-and-skills/`](01-single-agent-and-skills/README.md) —— 单 Agent 直驱闭环 + Skills 三级渐进式披露
2. [`02-spec-driven-development/`](02-spec-driven-development/README.md) —— 规范驱动开发（SDD：`Spec → Plan → Gate → Code`）
3. [`03-role-based-pipeline/`](03-role-based-pipeline/README.md) —— 角色扮演流水线与只读 Reviewer 打回闭环
4. [`04-orchestrator-subagents/`](04-orchestrator-subagents/README.md) —— 主从规划与隔离 Sub-agents 上下文垃圾回收
5. [`05-parallel-fanout-worktree/`](05-parallel-fanout-worktree/README.md) —— 基于 `git worktree` 的并行分片与多路赛马择优
6. [`06-agent-swarm-blackboard/`](06-agent-swarm-blackboard/README.md) —— 自治蜂群与共享黑板（`board.jsonl`）跨模块契约协商
7. [`07-autonomous-ralph-loop/`](07-autonomous-ralph-loop/README.md) —— 外部状态驱动的无记忆自愈循环（Ralph Loop + 防篡改测试门禁）
