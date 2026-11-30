# 模式 06：自治蜂群 / 共享黑板模式（Agent Swarm / Shared Blackboard）

> **一句话核心思想**：打破树状主从架构中“子 Agent 彼此失明、一切沟通必须绕经中心节点传话”的瓶颈，让多个对等自治的专业角色挂载到同一个**共享黑板（Shared Blackboard：任务认领池 + Append-only 消息流）**上，通过点对点 `@mention` 实时协商跨模块接口契约并完成端到端联调。

---

## 一、 模式 04（树状主从 Sub-agents）vs 模式 06（网状蜂群 Swarm）的本质差异

在跨前后端、跨服务端与客户端 SDK 的联合交付场景（如靶场中的 `FEAT-AUDIT`：升级后端结算 API 响应结构，同时编写客户端小票渲染 SDK 与端到端联调测试）中，两种多 Agent 拓扑的表现截然不同：

| 对比维度 | 模式 04：树状主从委派（Orchestrator-Workers） | **模式 06：网状自治蜂群（Swarm / Shared Blackboard）** |
| :--- | :--- | :--- |
| **通信拓扑** | **星型 / 树状（Hub-and-Spoke）**：Worker 之间严格盲隔离，仅能向父节点汇报 | **网状 / 共享黑板（Mesh via Blackboard）**：所有成员平级读写同一块状态板，支持点对点 `@mention` |
| **契约变更代价** | **滞后爆炸**：后端 Worker 发现原字段不够用，将猜想的 `amount` 改为精确的 `saved_cents`；并行的 SDK Worker 毫不知情，直到合并跑挂联调测试后，再由主 Agent 重新派单返工 | **实时对齐**：后端敲定 Schema 后立即在黑板贴出 `[CONTRACT] @sdk-agent @qa-agent`；SDK 与 QA 实时拉取最新字段名 `saved_cents` 并回帖 `[ACK]`，**一次联调即全绿** |
| **中心节点瓶颈** | 主控 Orchestrator 必须充当“传声筒”，上下文随轮次增加再度膨胀 | **无中心传话瓶颈**：协调逻辑下沉到结构化的任务状态机与黑板协议，各角色自治认领与唤醒 |
| **防踩踏机制** | 主控静态划分任务指令 | **原子任务锁（`pending -> claimed -> done`）** + **严格模块所有权边界（或独立 `share` Worktree）** |

```mermaid
sequenceDiagram
    autonumber
    participant Board as "共享黑板 (board.jsonl + fcntl 锁)"
    participant BE as "backend-agent<br>(负责 checkout/models)"
    participant SDK as "sdk-agent<br>(负责 client_receipt.py)"
    participant QA as "qa-agent<br>(负责 test_e2e_receipt.py)"

    Note over Board,QA: 三个自治进程同时启动，原子认领各自领域任务 (pending -> claimed)
    SDK->>Board: claim-task TASK-SDK & post [QUESTION] @backend-agent<br>"明细金额字段叫 amount 还是 saved_cents？"
    BE->>Board: claim-task TASK-BACKEND (感知契约追问，升级 CheckoutSummary)
    BE->>Board: post [CONTRACT] @sdk-agent @qa-agent<br>discount_breakdown: [{"code": str, "saved_cents": int}], free_shipping_qualified: bool
    BE->>Board: complete-task TASK-BACKEND (claimed -> done)
    Board-->>SDK: 事件唤醒：读取最新 [CONTRACT]
    SDK->>Board: post [ACK] @backend-agent @qa-agent<br>"已对齐 saved_cents，暴露 render_customer_receipt(payload) 供验收"
    SDK->>Board: 编写 client_receipt.py & complete-task TASK-SDK
    Board-->>QA: 汇聚 [CONTRACT] + [ACK] 且上游任务均已 done
    QA->>Board: 编写 test_e2e_receipt.py 执行全量联调测试 (9/9 一次全绿!)
    QA->>Board: post [DONE] @all & complete-task TASK-QA
```

---

## 二、 底层核心机制拆解

要让多个并发 Agent 形成“有序蜂群”而非“混乱群聊”，工程实现必须具备三根支柱：

### 1. 并发安全的共享状态层（`board.jsonl` + `fcntl.flock`）

黑板本质上是一个**只追加的事件日志（Append-only Event Log）**，同时承载两类原子语义：
- **原子任务状态机（Task Claim State Machine）**：每个任务遵循严格的单向流转 `pending -> claimed -> done`。当多个空闲 Worker 同时尝试 `claim-task` 时，协调器通过操作系统级排他文件锁（POSIX `fcntl.flock(fd, LOCK_EX)`）执行**比较并交换（CAS）**，确保同一任务绝不会被两个 Agent 重复认领。
- **结构化类型消息流（Typed `@mention` Stream）**：禁止无结构的长篇闲聊，强制区分消息语义类型：
  - `[QUESTION]`：下游向上游发起契约歧义追问；
  - `[CONTRACT]`：模块负责人发布权威 Schema、函数签名与业务不变量（如 `sum(saved_cents) == discount_cents`）；
  - `[ACK]`：协作者确认已按新契约对齐实现，并通告自身暴露的入口签名；
  - `[DONE]`：通告模块交付与自测结果，触发下游联调门禁放行。

### 2. 事件唤醒与反应式等待（Reactive Wakeup vs 盲轮询）

自治成员不需要靠硬编码 `sleep 10` 碰运气等待上游完工，而是订阅黑板条件事件（如本实验 `blackboard.py` 提供的 `wait-message --for sdk-agent --type contract` 与 `wait-tasks --ids TASK-BACKEND,TASK-SDK`）：一旦目标契约发布或前置任务进入 `done` 态，毫秒级唤醒下游继续推进。

### 3. 模块所有权边界与工作区隔离（Module Ownership / Shared Worktree）

网状协同并不意味着“所有人同时改同一个文件”：
- **正交模块所有权**：在同一工作区协同时，通过角色 Brief 划定严格的文件写边界（例如 `backend-agent` 仅允许改 `models.py / calculator.py / checkout.py`，`sdk-agent` 独占新建 `client_receipt.py`，`qa-agent` 独占新建 `tests/test_e2e_receipt.py`）；
- **Worktree 分支协同**：当不同角色可能触碰公共文件时，可结合模式 05 为每个蜂群成员挂载独立 `git worktree`（如 Antigravity `/swarm` 的 `workspace: "share"`），先在黑板上对齐接口，再各自提交分支合并。

---

## 三、 主流框架与编码工具对照

| 工具 / 框架 | 共享黑板与网状协同机制 | 核心原语对照 |
| :--- | :--- | :--- |
| **Claude Code (`Agent Teams`)** | 实验性原生多实例协作模式（`CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=1`）：多个独立 Claude Code 会话共享本地任务面板，且成员间可直接互相发信而无需绕经 Team Lead | `~/.claude/tasks/<team>/`（带文件锁的任务认领表） + Teammate Mailbox（点对点 `SendMessage` / Broadcast） |
| **Antigravity (`/swarm`)** | 原生共享消息面板（Shared Message Board）：Coordinator 或成员通过 `swarm(action="add")` 拉起命名角色，黑板上的 `@worker` 提及会自动按需唤醒处于 `waiting` 休眠态的成员 | Shared Message Board + `@mention` 零成本休眠唤醒 + `workspace: "share"` 独立工作树 |
| **OpenAI Swarm / Agents SDK** | 去中心化 Handoff 转移控制权，配合共享 `context_variables` 字典传递跨角色状态 | ` transfer_to_<agent>()` + 共享状态字典 |
| **LangGraph（Multi-Agent Network）** | 将共享黑板建模为显式类型化的 `TypedDict / Pydantic State`，各角色节点通过 `Annotated[list, operator.add]` 追加消息并由条件边路由到被 `@` 的下一角色 | Graph Shared State Reducer + `Command(goto=...)` 动态路由 |

---

## 四、 靶场实操演练：三角色蜂群实时对齐 `FEAT-AUDIT`

本目录下的可执行实验基于 [`demo-project`](../../demo-project/README.md) 演练 **`backend-agent`、`sdk-agent`、`qa-agent` 三进程并发协同交付 `FEAT-AUDIT`** 的完整过程：

1. **初始契约冲突隐患**：原 `CheckoutSummary` 仅包含 `applied_codes: List[str]`，没有记录每张优惠券具体省了多少钱；客户端 `sdk-agent` 起初猜测明细字段名叫 `amount`，立即在黑板上 `@backend-agent` 发出 `[QUESTION]` 求证；
2. **权威契约广播（`[CONTRACT]`）**：`backend-agent` 检查领域模型后遵循全库整数美分命名规范，扩展 `discount_breakdown: list[{"code": str, "saved_cents": int}]` 与 `free_shipping_qualified: bool`（同时落实 `RULE-02` 折扣上限与 `RULE-03` 折后免邮判定），向 `@sdk-agent @qa-agent` 广播精确 JSON Schema；
3. **无返工一次联调全绿**：
   - `sdk-agent` 从黑板实时读取 `[CONTRACT]`，放弃原先预想的 `amount`，改按 `saved_cents` 实现 `coupon_service/client_receipt.py` 的 `render_customer_receipt(payload)`，并回帖 `[ACK]`；
   - `qa-agent` 同时参考黑板上的 `[CONTRACT]` 与 `[ACK]` 编写 `tests/test_e2e_receipt.py`，待上游两个任务状态变为 `done` 后立即触发端到端测试——**基准 5 项 + 新增 E2E 4 项共 9 项单测一次全绿通过**！

### 运行方式

```bash
# 1. 默认模拟模式（零外部 API 消耗，真实拉起 3 个后台并发进程通过 fcntl 文件锁读写 board.jsonl 协同）
./agents-and-workflows/workflows/patterns/06-agent-swarm-blackboard/demo/run_demo.sh --simulate

# 2. 真实多 Claude 蜂群模式（拉起 3 个角色化 claude -p 进程挂载 blackboard.py 自治协商交付）
./agents-and-workflows/workflows/patterns/06-agent-swarm-blackboard/demo/run_demo.sh --live
```

### 目录文件说明

- [`demo/blackboard.py`](demo/blackboard.py)：基于 Python 标准库 `fcntl.flock` 实现的本地共享黑板 CLI（支持 `init`、`add-task`、`claim-task`、`complete-task`、`post`、`wait-message`、`wait-tasks`、`render-board`）。
- [`demo/run_demo.sh`](demo/run_demo.sh)：三角色蜂群并发沙盒脚本（支持 `--simulate` 与 `--live` 双模式）。
- [`demo/simulation_output.md`](demo/simulation_output.md)：本地实测运行 `./run_demo.sh --simulate` 的真实输出与完整黑板时间线快照。
