# 模式 04：主从规划与 Sub-agents 委派（Orchestrator-Workers）

> **核心命题**：当一项跨模块改造同时触及 `validator`、`calculator`、`checkout` 三个子系统时，为什么单窗口顺序执行越到后期越容易“顾此失彼”？主从架构（Orchestrator + Sub-agents）如何用**树状控制流 + 子上下文垃圾回收（Context GC）**把主窗口噪声砍掉 **80% 以上**？

本目录围绕共用靶场 [`demo-project`](../../demo-project/README.md) 的**跨三模块财务合规综合加固**任务，演示由 Tech Lead（Orchestrator）统筹全局规划、向隔离上下文的 `module-worker` 与 `integration-verifier` Sub-agents 分派子任务并仅回收精简摘要的完整工程范式：

- **子任务 A（`coupon_service/validator.py`）**：落实 `RULE-00`（拦截负数单价，允许 0 元赠品）与 `RULE-01`（满减门槛改为 `>=`）；
- **子任务 B（`coupon_service/calculator.py`）**：落实 `RULE-02`（折扣上限封顶 `min(discount, subtotal_cents)`）与 `RULE-03`（按折后应付额判定免邮）；
- **子任务 C（`coupon_service/checkout.py` + `tests/test_checkout.py`）**：升级 `format_api_response` 新增 `payable_items_cents` 与 `free_shipping_qualified` 字段，并补齐跨模块集成测试。

---

## 一、 核心原理：树状控制流与子上下文垃圾回收（Context GC）

与模式 03 的**线性接力流水线（Pipeline）**不同，主从委派（Orchestrator-Workers / Lead + Sub-agents）采用**星型 / 树状（Hub-and-Spoke / Tree）控制流**：

1. **中心化契约规划（Centralized Decomposition）**：父级 Orchestrator 站在仓库全景高度阅读业务规范与目录树，将跨模块需求拆解为边界互不重叠（或顺序清晰）的**受限作用域工作包（Scoped Task Brief）**，明确指定每个 Worker 允许修改的文件白名单与跨模块不变量。
2. **沙盒化过程隔离（Scoped Execution）**：每个 Sub-agent 拥有全新、独立的上下文窗口（Context Window）。它在子窗口内自由开展高噪声操作——反复 `Read` 源码、`Grep` 调用链、编辑文件、跑局部验证报错再修补、查看完整 `git diff`。
3. **子上下文垃圾回收（Context Garbage Collection）**：当 Sub-agent 完成任务退出时，**子会话中的数千字符过程日志（源码原文、命令输出、中间推理草稿）随栈帧一并销毁**，只向父级 Orchestrator 返回一份约 **150 字（~350 Bytes）的结构化完工摘要**！

```mermaid
flowchart TD
    Orch["Orchestrator 主窗口 (仅持有规划 + 4 份回传摘要 = 2,293 B)"]

    Orch -->|"1. 委派 Task Brief A (仅限 validator.py)"| WA["Sub-agent A: module-worker (内部 6,769 B -> 退出时 Context GC 销毁)"]
    WA -.->|"回传摘要 378 B"| Orch

    Orch -->|"2. 委派 Task Brief B (仅限 calculator.py)"| WB["Sub-agent B: module-worker (内部 6,995 B -> 退出时 Context GC 销毁)"]
    WB -.->|"回传摘要 378 B"| Orch

    Orch -->|"3. 委派 Task Brief C (checkout.py + 集成测试)"| WC["Sub-agent C: module-worker (内部 9,755 B -> 退出时 Context GC 销毁)"]
    WC -.->|"回传摘要 391 B"| Orch

    Orch -->|"4. 委派全局回归审计 (Read/Grep/Glob/Bash 只读)"| Ver["Sub-agent D: integration-verifier (内部 9,047 B -> 退出时 Context GC 销毁)"]
    Ver -.->|"回传 PASS 裁决 300 B"| Orch
```

---

## 二、 算清一笔“上下文经济学账”（Context Economics）

许多工程师误以为“现在大模型支持 200K / 1M 上下文，单 Agent 顺序做完 A、B、C 根本装得下，何必拆 Sub-agent？”——这混淆了**“装得下（Capacity）”**与**“注意力信噪比及计费成本（Signal-to-Noise & Cost）”**。

我们来算一笔精确的账：假设每个模块子任务在探索、改码、跑测试、核对 `git diff` 过程中产生约 **4,500 字符（~1,125 Tokens）** 的过程轨迹：

### 1. 单 Agent 单窗口顺序执行（Monolithic Sequential Agent）

由于同一个会话的历史只增不减，后续每一个动作都要为前面所有模块的过期过程日志买单：

- **执行子任务 A 时**：主窗口承载 `Plan (700) + Trace_A (4,500) = 5,200 chars`
- **执行子任务 B 时**：主窗口背负 `5,200` 历史噪声 + `Trace_B (4,500)` = **`9,700 chars`**（此时 `validator.py` 的局部异常报错和行号细节仍在干扰 `calculator.py` 的注意力）
- **执行子任务 C 时**：主窗口背负 `9,700` 历史噪声 + `Trace_C (5,500)` = **`15,200 chars`**
- **最终全局回归时**：主窗口累积膨胀至 **`~19,800 chars`（近 5,000 Tokens）**！

更严重的是，在真实中型项目（单任务过程轨迹往往高达 `30,000~80,000` 字符）中：
1. **阶梯式计费膨胀**：第 $k$ 个子任务的每一轮 Tool Call 都会重复把前 $k-1$ 个子任务的全部源码切片和报错堆栈作为 Input Tokens 重新送入模型，总预填充开销呈 $\mathcal{O}(N^2)$ 增长。
2. **上下文腐化（Context Rot）**：前序模块废弃的中间假设、相似的变量名（如 `eligible_amount` vs `target_amount` vs `payable_items_cents`）滞留在注意力窗口中，极易诱发跨模块张冠李戴。

### 2. 主从 Sub-agents 隔离执行（Orchestrator + Ephemeral Workers）

采用 Context GC 后，主窗口的上下文增长曲线从**“把整座工地的建筑垃圾背在身上”**变为**“只收集每栋楼的竣工验收单”**：

```mermaid
xychart-beta
    title "主窗口上下文累积体积实测对比 (Bytes: 单窗口累积 vs Orchestrator 主窗口)"
    x-axis ["Init Plan", "After Task A", "After Task B", "After Task C", "After Verify"]
    y-axis "Main Window Context (Bytes)" 0 --> 35000
    bar [846, 7615, 14610, 24365, 33412]
    line [846, 1224, 1602, 1993, 2293]
```

> **实测图表解读**（数据来自 [`demo/simulation_output.md`](demo/simulation_output.md)）：柱状图为**单窗口顺序执行**驻留上下文体积（一路飙升至 `33,412 Bytes / ~8,353 est. tokens`）；折线图为 **Orchestrator 主窗口实际承载体积**（4 轮委派结束后仅 `2,293 Bytes / ~573 est. tokens`，**主窗口上下文降噪率实测高达 `93.1%`**！）。

---

## 三、 主流 AI 编程工具原生实现对照

如今，主从 Sub-agents 委派已不再需要手写复杂的 LangGraph 框架，主流终端与 IDE 编码工具均已将其内建为一等公民原语：

| 工具生态 | 原生机制名称 | 定义与触发方式 | 上下文隔离与权限模型 |
| :--- | :--- | :--- | :--- |
| **Claude Code** | **Custom Subagents** (`Task` / `Agent` 工具) | 在仓库 `.claude/agents/*.md` 定义带 YAML frontmatter（`name`, `description`, `tools`, `model`）的 Markdown 文件 | 主 Agent 自动按 `description` 路由或显式调用子代理；子代理拥有**全新独立上下文**与受限 `tools` 白名单，仅最终回复注入主会话 |
| **Cline / Roo Code** | **Boomerang Tasks**（回旋镖任务 / Orchestrator Mode） | 父任务处于 `Orchestrator` 模式，调用 `new_task` 工具派生子会话 | 子会话在独立历史中闭环执行，调用 `attempt_completion(result)` 时销毁子窗口，摘要像“回旋镖”一样弹回父任务 |
| **Cursor** | **Subagents** | Agent 模式内置派生子代理能力，用于代码库深度检索、独立模块修改或跑测试排障 | 高噪声的文件遍历与终端输出封装在 Subagent 内部，保护主对话窗口清晰度与长程规划稳定性 |

> [!TIP]
> **主从委派的边界切分原则**：
> - **按文件所有权正交切分（Disjoint File Ownership）**：如本例中 Sub-agent A 只改 `validator.py`、Sub-agent B 只改 `calculator.py`、Sub-agent C 改 `checkout.py` 与集成测试，从根源杜绝写入冲突。
> - **契约先行，验证殿后**：跨模块共享的语义（例如“所有金额均为整数美分”、“`RULE-02` 保证 `discount_cents <= subtotal_cents`”）必须由 Orchestrator 在派单 Brief 中显式声明，并在最后专门派一个**只读 + Bash 执行权限的 `integration-verifier`** 做端到端合龙验收。

---

## 四、 目录结构与运行方式

```text
04-orchestrator-subagents/
├── README.md                                 # 树状控制流、上下文经济学与主流工具对照
└── demo/
    ├── .claude/
    │   └── agents/                           # 真实 Claude Code 原生 Subagent 定义文件
    │       ├── module-worker.md              # 受限模块改造与局部验证 Worker
    │       └── integration-verifier.md       # 只读跨模块回归审计 Verifier
    ├── run_demo.sh                           # 支持 --simulate（默认）与 --live（真实 Claude CLI）
    └── simulation_output.md                  # 本地实测 --simulate 的完整终端输出快照
```

### 1. 运行本地沙盒仿真与上下文经济学实测（`--simulate`）

在 `/tmp/wf-p04-XXXXXX` 临时沙盒中真实执行三模块加固改造，实时测量每个 Sub-agent 内部过程轨迹字节数 vs 回传摘要字节数，打印**上下文降噪对比账单**并跑通全量单元测试：

```bash
./demo/run_demo.sh --simulate
```

### 2. 运行真实 Claude Code 主从 Subagents 编排（`--live`）

将 `.claude/agents/` 拷入临时沙盒，启动主控 `claude -p` 作为 Tech Lead 自动按模块委派 `module-worker` 与 `integration-verifier` 完成全链路交付：

```bash
./demo/run_demo.sh --live
```
