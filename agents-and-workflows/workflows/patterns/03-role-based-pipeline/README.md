# 模式 03：角色扮演流水线（Role-Based Pipeline）

> **核心命题**：当单个编码 Agent 在同一上下文里“既当运动员又当裁判员”时，为什么即使测试全绿也会漏掉致命的业务逻辑缺陷？如何用**认知视角分离 + 最小权限约束 + 结构化产物交接**构建高可靠的多角色交付闭环？

本目录围绕共用靶场 [`demo-project`](../../demo-project/README.md) 的**“透明运费与免邮合规升级”**任务（修复 `RULE-03` 折后免邮计算缺陷，并在 `format_api_response` 中新增 `free_shipping_qualified: bool` 字段），完整演示 **`PM -> Architect -> Coder -> 只读 Reviewer`** 四角色流水线及**评审打回重修（Rejection Loop）**机制。

---

## 一、 核心原理剖析

角色扮演流水线（Role-Based Pipeline）并非简单地给大模型套上“你是产品经理 / 架构师”的人设标签，而是一套由**上下文隔离、权限收敛与契约交接**共同构成的系统工程机制。

### 1. 认知视角分离（Cognitive Separation）：打破“自己查自己”的自洽偏见

在单 Agent 工作流中，开发者经常在 Prompt 末尾追加一句：*“写完代码后请仔细检查有没有遗漏业务规则。”* 然而工程实践表明，**同会话自检（Self-Review in Shared Context）的漏检率极高**：

- **锚定效应（Anchoring Bias）**：Coder 在阅读需求时一旦先被显性特征吸引（例如“给 API 返回值增加 `free_shipping_qualified` 字段”），后续注意力便高度锚定在序列化层 `checkout.py` 上。
- **自洽合理化（Self-Consistency Bias）**：自回归模型倾向于与自己前文刚生成的推理轨迹保持一致。既然它刚写出 `"free_shipping_qualified": summary.shipping_cents == 0`，当它在同一窗口内“复查”时，看到 `shipping_cents == 0` 语义通顺且原有 5 个基线单测 100% 通过（**假阳性 / False Green**），便会自信地宣告任务完成——完全忽略底层 `calculator.py` 仍在用**折前原价** `subtotal_cents` 计算免邮！

而**独立上下文的 Reviewer Agent** 彻底切断了这条自洽链路：
1. **零沉没成本（Zero Sunk Cost）**：Reviewer 启动于全新的干净会话（`--no-session-persistence`），看不到 Coder 的心路历程与侥幸假设，只看到冰冷的 `git diff` 与规范文档 `docs/business_rules.md`。
2. **对抗式激励（Adversarial Incentive）**：Coder 的目标是“让功能跑通（Constructive）”，而 Reviewer 的唯一 KPI 是“证伪并构造反例（Falsification）”。当 Reviewer 将 `RULE-03`（免邮基于折后实付 `subtotal_cents - discount_cents`）与 `git diff` 对照时，`calculator.py` 的缺席会瞬间暴露无遗。

### 2. 最小权限约束（Principle of Least Privilege）

如果允许 Reviewer 拥有 `Edit` / `Write` 工具，它往往会退化成“第二个鲁莽的 Coder”——在没有通盘理解设计意图的情况下顺手改几行代码掩盖表面报错，破坏职责边界。

因此，流水线在系统层面对各阶段施加**硬性工具白名单约束**：

| 阶段角色 | System Prompt | 允许的工具集（`--allowedTools`） | 权限设计意图 |
| :--- | :--- | :--- | :--- |
| **Stage 1 · PM** | [`demo/roles/01_pm.md`](demo/roles/01_pm.md) | `Read, Grep, Glob, Write` | 调研业务规则与现状，仅产出需求文档 `artifacts/prd.md`，不碰源码 |
| **Stage 2 · Architect** | [`demo/roles/02_architect.md`](demo/roles/02_architect.md) | `Read, Grep, Glob, Write` | 锁定模块边界、函数签名与兼容策略，产出 `artifacts/design.md` |
| **Stage 3 · Coder** | [`demo/roles/03_coder.md`](demo/roles/03_coder.md) | `Read, Edit, Write, Grep, Glob, Bash` | 唯一拥有业务源码与单测修改权的角色，必须跑通本地测试 |
| **Stage 4 · Reviewer** | [`demo/roles/04_reviewer.md`](demo/roles/04_reviewer.md) | **`Read, Grep, Glob, Bash`（严格只读）** | **剥夺 `Edit`/`Write` 写权限**；只能读 `git diff`、跑单测并输出 `APPROVED` / `CHANGES_REQUESTED` 裁决 |

> [!IMPORTANT]
> **为什么 Reviewer 保留受控 `Bash` 但禁用 `Edit`/`Write`？**
> Reviewer 需要运行 `git diff`、`git status` 和 `python3 -m unittest` 验证客观事实，但在架构契约与工具层彻底禁止修改源码文件，迫使一切缺陷都通过结构化评审报告打回给 Coder 闭环修复，保证代码演进轨迹可审计。

### 3. 结构化产物交接（Artifact Handoff）

上下游角色之间**不传递散乱的对话历史**，而是通过磁盘上的标准化契约工件（Artifacts）单向或闭环交接：
- `PM` $\xrightarrow{\text{artifacts/prd.md}}$ `Architect`（业务验收标准 AC 与财务红线映射）
- `Architect` $\xrightarrow{\text{artifacts/design.md}}$ `Coder`（精确到文件路径、函数签名与边界公式）
- `Coder` $\xrightarrow{\text{git diff + test report}}$ `Reviewer`（客观代码变更补丁）
- `Reviewer` $\xrightarrow{\text{artifacts/review\_round\_N.md}}$ `Coder`（包含 `VERDICT`、违规条款编号与精确数学反例的整改单）

---

## 二、 四角色交接与打回重修时序图

```mermaid
sequenceDiagram
    autonumber
    participant Orch as Pipeline Runner (Shell)
    participant PM as PM Agent (Clean Context)
    participant Arch as Architect Agent (Clean Context)
    participant Coder as Coder Agent (Write Enabled)
    participant Rev as Reviewer Agent (Read-Only)

    Orch->>PM: 输入业务目标 + docs/business_rules.md
    PM-->>Orch: 落盘 artifacts/prd.md (明确 RULE-03 与 API 字段 AC)

    Orch->>Arch: 输入 artifacts/prd.md + coupon_service/*.py
    Arch-->>Orch: 落盘 artifacts/design.md (锁定 calculator.py 与 checkout.py 变更点)

    Orch->>Coder: Round 1 实现请求 (prd.md + design.md)
    Note over Coder: 只在 checkout.py 新增 free_shipping_qualified, 漏改 calculator.py (假阳性全绿!)
    Coder-->>Orch: 提交工作区变更 (unittest PASS)

    Orch->>Rev: Round 1 独立审查 (Read/Grep/Glob/Bash Only)
    Note over Rev: 对照 git diff 与 RULE-03 发现 calculator.py 未改! 反例: 10000 - 2000 = 8000 < 9900 仍免邮
    Rev-->>Orch: VERDICT: CHANGES_REQUESTED (附反例与阻塞项)

    Orch->>Coder: Round 2 打回重修 (附 review_round_1.md)
    Note over Coder: 修复 calculator.py 按 (subtotal - discount) 判免邮并补齐反例单测
    Coder-->>Orch: 提交修复后变更 (全量 unittest PASS)

    Orch->>Rev: Round 2 复审验证 (Read-Only)
    Note over Rev: 核验 git diff 覆盖双模块 + 执行全量单测通过
    Rev-->>Orch: VERDICT: APPROVED (放行交付)
```

---

## 三、 架构演进对比：多角色重流水线 vs 现代双角色对抗闭环

早期的多 Agent 框架热衷于完整复刻人类软件外包公司的组织架构，而在现代工程一线，角色编排正在向更精悍的形态收敛：

| 对比维度 | 经典多角色重流水线（MetaGPT / ChatDev / BMAD） | 现代精简双角色对抗闭环（Writer-Reviewer Loop） |
| :--- | :--- | :--- |
| **典型拓扑** | `PM -> Architect -> Project Manager -> Coder -> QA -> Doc`（4~6 个串行角色） | `Builder (Writer) <-> Independent Reviewer`（如 `codex review`、Claude Code 独立 `/review` 会话） |
| **核心优势** | 阶段产物齐全（PRD、架构图、接口文档完整留痕），适合从 0 到 1 的模块级设计与强合规审计场景 | 链路极短、延迟与 Token 开销减半，直击最有价值的**“写-审认知分离”**痛点 |
| **“传话失真”风险** | **高（Telephone Game Degradation）**：串行跳数越多，上游隐性上下文在每层 Markdown 摘要中逐级损耗，PM 的微妙约束传到第 4 棒 Coder 时可能变形 | **极低**：Writer 与 Reviewer 同时直接对齐原始业务规范（如 `business_rules.md`）与真实代码库 |
| **适用工程场景** | 跨团队契约变更、金融/计费等需留存设计审计链的需求、新手团队规范化引导 | 日常 Feature 开发、Bug 修复、PR 合并前自动化对抗代码审查（性价比最高） |

> [!TIP]
> **工程落地黄金法则**：
> 1. **不要为了“角色扮演”而凑角色数量**——如果需求本身只有 20 行代码且边界清晰，省去 PM 与 Architect，直接采用 **`Coder + 只读独立 Reviewer`** 双角色闭环即可获得本模式 80% 的质量收益。
> 2. **无论裁剪多少中间角色，永远保留“独立上下文 + 只读权限”的 Reviewer 最后一道门禁**，且必须让 Reviewer 同时读取**原始业务红线文档**与 **`git diff`**，防止顺着上游错误的架构文档一路错到底。

---

## 四、 目录结构与运行方式

```text
03-role-based-pipeline/
├── README.md                     # 模式原理、时序图与架构权衡剖析
└── demo/
    ├── roles/                    # 4 个角色的独立 System Prompt 与权限契约
    │   ├── 01_pm.md
    │   ├── 02_architect.md
    │   ├── 03_coder.md
    │   └── 04_reviewer.md
    ├── run_demo.sh               # 支持 --simulate（默认）与 --live（真实 Claude CLI）
    └── simulation_output.md      # 本地实测 --simulate 的完整终端输出快照
```

### 1. 运行本地沙盒仿真（零 API 消耗，毫秒级复现打回闭环）

脚本会将 `demo-project` 拷贝至 `/tmp/wf-p03-XXXXXX` 临时 Git 仓库（退出时自动清理），真实执行代码变更、`git diff` 审计与 `unittest` 回归：

```bash
./demo/run_demo.sh --simulate
```

### 2. 运行真实 Claude CLI 跨会话角色流水线（`--live`）

本机已安装并登录 `claude` CLI 时，可执行真实无状态多会话接力（Reviewer 阶段强制施加 `--allowedTools "Read,Grep,Glob,Bash"` 只读隔离，最多支持 2 轮打回重修）：

```bash
./demo/run_demo.sh --live
```
