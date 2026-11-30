# 共用微型实验靶场（`demo-project`）

本目录是 [工作流（Workflows）](../README.md) 专题下 **7 种 AI 编程工程落地模式** 共用的基准代码库。

代码总量控制在 **180 行左右**（纯 Python 3 标准库，零第三方依赖），使任何模式的 `run_demo.sh` 都能在毫秒级拷贝到临时沙盒（`/tmp/...`）中初始化 Git 仓库、运行单测并直观对比不同 Agent 编排架构的执行轨迹。

---

## 一、 模块架构与预埋缺陷

```mermaid
flowchart LR
    Rules["docs/business_rules.md<br>(RULE-00~03 合规红线 & Backlog)"] -.->|"业务约束"| Val["coupon_service/validator.py<br>(预埋 RULE-00/01 边界缺陷)"]
    Rules -.->|"金额与运费规则"| Calc["coupon_service/calculator.py<br>(预埋 RULE-02/03 & FEAT-STACK)"]
    Test["tests/test_checkout.py<br>(5 个基础通过单测)"] -->|"验收调用"| Engine["coupon_service/checkout.py<br>(CheckoutEngine + format_api_response)"]
    Engine --> Val
    Engine --> Calc
    Val --> Models["coupon_service/models.py<br>(CartItem / Coupon / CheckoutSummary)"]
    Calc --> Models
```

| 文件路径 | 核心职责 | 故意预埋的工程看点（供 7 种模式实操演练） |
| :--- | :--- | :--- |
| `coupon_service/models.py` | 定义 `CartItem`、`Coupon`、`CheckoutSummary`（统一以整数“美分”计价） | 跨模块共享数据结构，修改字段时需同步校验器、计算器与序列化接口。 |
| `coupon_service/validator.py` | 购物车与优惠券准入校验 | **预埋 `RULE-00` 缺失**（未拦截负数单价）与 **`RULE-01` 边界 Bug**（误将 `>=` 写成 `>`，导致恰好凑满门槛无法用券）。 |
| `coupon_service/calculator.py` | 优惠金额与免邮运费计算 | **预埋 `RULE-02` 漏洞**（定额券面值大于商品总价时算出负数应付额）、**`RULE-03` 缺陷**（按折前原价而非折后实付判定免邮），且尚未实现 **`FEAT-STACK`** 多券叠加。 |
| `coupon_service/checkout.py` | 结算主流程编排与 `format_api_response` | 预留 **`FEAT-AUDIT`** 接口升级空间（新增 `discount_breakdown` 与免邮标识，测试前后端 Agent 契约同步）。 |
| `docs/business_rules.md` | 财务合规红线与需求 Backlog | 测试 Agent 能否主动查阅规范或通过 Skill / Spec 门禁对齐隐性业务规则。 |
| `tests/test_checkout.py` | 初始全绿的基准单测套件（5 项） | 提供安全回归基线；各模式在此基础上新增红灯测试并闭环修绿。 |

---

## 二、 7 大模式与靶场任务映射表

| 模式目录 | 演练任务 | 重点体会的架构机制 |
| :--- | :--- | :--- |
| `patterns/01-single-agent-and-skills/` | 修复 `RULE-01` 满减边界与 `RULE-02` 负数金额漏洞 | 单 Agent ReAct 循环原理，以及挂载 `financial-money-safety` Skill 前后的边界测试覆盖差异。 |
| `patterns/02-spec-driven-development/` | 实现 `FEAT-STACK` 多券叠加与互斥最优选择 | `Spec -> Plan -> Gate -> Code` 阶段门禁如何防止复杂规则直接写代码跑偏。 |
| `patterns/03-role-based-pipeline/` | 修复 `RULE-03` 折后免邮重算并补充接口字段 | `PM -> Architect -> Coder -> 只读 Reviewer` 串行交接，演示独立 Reviewer 抓出漏网缺陷并打回重修。 |
| `patterns/04-orchestrator-subagents/` | 跨 `validator` / `calculator` / `checkout` 三模块同步加固 | 主控 Orchestrator 派发 3 个隔离上下文 Sub-agent，对比单窗口上下文膨胀 vs 主从摘要回传的 Token 节省率。 |
| `patterns/05-parallel-fanout-worktree/` | 基于 `git worktree` 并行分片补单测 & 多方案赛马实现 `FEAT-STACK` | 真实创建多个 Git Worktree 并发修改、独立跑单测评分并由 Judge 择优合并。 |
| `patterns/06-agent-swarm-blackboard/` | `Backend`、`Client-SDK`、`QA` 三角色协同交付 `FEAT-AUDIT` | 去中心化共享黑板（`board.jsonl`）上跨角色 `@` 同步字段契约变更，无中心瓶颈联调。 |
| `patterns/07-autonomous-ralph-loop/` | 连续 4 轮无状态重启攻克 `RULE-00 ~ RULE-03` 全量验收套件 | 外层 `while` 自愈守护循环：每次清空记忆，仅凭 `TODO.md` + `git log` + 单测报错逐项打卡提交直至全绿。 |

---

## 三、 本地快速验证基线测试

```bash
cd agents-and-workflows/workflows/demo-project
python3 -m unittest discover -s tests -v
```
