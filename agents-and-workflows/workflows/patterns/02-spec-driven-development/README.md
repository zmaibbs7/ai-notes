# 模式 02：规范驱动开发（Spec-Driven Development, SDD）

> **所属阶梯**：单体增强阶梯 · 阶段门禁与读写分离  
> **靶场任务**：实现 [共用靶场 `demo-project`](../../demo-project/README.md) 中的 `FEAT-STACK`（多优惠券互斥与叠加择优、满减等号边界 `RULE-01` 及折让总额封顶 `RULE-02`）  
> **核心看点**：通过 **`Constitution → Spec → Plan → Gate Check → Scoped Code`** 强制读写分离流水线，阻止大模型在复杂组合逻辑中“边写代码边脑补隐性假设”与计划外文件蔓延（Scope Creep）。

---

## 一、 问题根源：为什么复杂需求直接 Vibe Coding 必然跑偏？

当任务从“单点修 Bug”升级为具备多状态交互的特性开发（如靶场中的 `FEAT-STACK` 多券叠加规则）时，若直接向单 Agent 发送一句自然语言需求（*"请支持 `stackable=True` 的优惠券叠加使用"*），模型在写代码的过程中会被迫自行脑补至少 **5 处隐性业务分叉**：

1. **百分比叠加基准歧义**：两张 `10%` 可叠加券同时用于 `$100` 商品，是各自按原价算 `10 + 10 = $20`，还是顺序折上折连乘 `100 - 90*0.9 = $19`？若混有定额券，先减定额还是先算百分比（传入顺序不同结果就会漂移）？
2. **互斥池与叠加池并存冲突**：购物车同时传入 1 张 `$15` 互斥券（`stackable=False`）和 2 张 `$6` 可叠加券（`stackable=True`），是选第一张、选叠加池 `$12`、违规混用算出 `$27`，还是在“最优单张互斥券 `$15`”与“可叠加券总和 `$12`”之间择优？
3. **跨池平局决胜（Tie-Breaking）**：若单张互斥券减 `$10`，两张可叠加券加起来也减 `$10`，返回哪组券码？从用户利益出发应优先消耗 1 张互斥券而非 2 张可叠加券，但裸模型往往随机取决于 `if/else` 先写哪支。
4. **封顶时机与重复券码**：多张券累加超过商品总价 `subtotal_cents` 时何时截断？调用方不小心传入两张同 `code` 的券是否允许双倍抵扣？
5. **计划外蔓延（Scope Creep）**：没有修改范围约束时，模型常会顺手给 `Coupon` 增加新字段或改动 `checkout.py` 序列化格式，直接打破上游契约。

**规范驱动开发（SDD）的核心哲学**：在写下第一行生产代码之前，先用受只读约束的规划态将“模糊意图”压缩为**无歧义的规范（Spec）**与**文件级白名单计划（Plan）**，并用**确定性门禁（Gate）**锁死边界。

---

## 二、 SDD 五步阶段门禁原理

```mermaid
flowchart LR
    C["1. Constitution / Context (读取全局红线与现有代码结构)"] --> S["2. Spec 规范阶段 (只读态定义 What: 决策矩阵 + 不变式 + TC 编号)"]
    S --> P["3. Plan 规划阶段 (只读态定义 How: 文件白名单 + TDD 任务映射)"]
    P --> G{"4. Gate Check (gate_check.py 自动门禁)"}
    G -- "阻断: 残留 TODO / 缺决策表 / 幻觉路径" --> S
    G -- "放行: 结构完备且路径 100% 真实" --> I["5. Scoped Implementation (先写 Red 单测 -> 最小范围改绿)"]
    I --> V{"后置 Diff 白名单审计 (--verify-diff)"}
    V -- "检测到计划外文件修改 (Scope Creep)" --> I
    V -- "11/11 单测全绿 & 文件 100% 吻合" --> Done["交付可追溯变更与 Spec 资产"]
```

### 各阶段职责与上下文契约

| 阶段 | 核心产出物 | 工具权限约束 | 关键验收标准 |
| :--- | :--- | :--- | :--- |
| **1. Constitution / Context** | 项目红线（`business_rules.md` / `constitution.md`） | 只读（`Read` / `Grep`） | 对齐不可妥协的全局技术栈、零依赖约束与财务安全底线。 |
| **2. Spec（定义 What）** | `spec.md`（目标、决策矩阵表格、`INV-*`、`TC-*`、`Non-Goals`） | 只读（禁止修改业务源码） | 消除全部隐性假设，严禁遗留 `TODO` / `TBD` / `待确认` 模糊占位符。 |
| **3. Plan（定义 How）** | `plan.md`（`[MODIFY]/[CREATE]` 文件白名单 + 原子步骤） | 只读（禁止修改业务源码） | 所有 `TC-*` 验收用例均映射到单测函数；声明修改的文件在仓库中真实存在。 |
| **4. Gate Check（门禁）** | `gate_check.py` 校验报告与退出码 | 宿主机确定性脚本 | 退出码非 `0` 时物理阻断进入编码阶段，避免带着残缺方案污染代码库。 |
| **5. Scoped Implementation** | 验收单测 + 生产代码变更 | 放开 `Edit` / `Write` / `Bash` | 遵循 TDD 先红后绿，且终态 `git status` 与 `Plan` 白名单 **100% 精确相等**。 |

---

## 三、 主流 SDD 工具与开源框架全景对照

业界围绕“先锁定规范再受控编码”已形成从原生 CLI 权限模式到专用全流程框架的完整生态：

| 工具 / 框架 | 核心阶段工件流转 | 门禁与约束机制 | 典型适用场景 |
| :--- | :--- | :--- | :--- |
| **Claude Code (`--permission-mode plan`)** | 会话内 Plan 产物 → 人工/脚本审批 → 切换 Normal/Auto-Edit 执行 | 运行时物理禁用 `Edit`/`Write` 写工具，强制先只读探索并输出方案 | 日常中等复杂度特性开发、跨多文件重构前的方案对齐 |
| **AWS Kiro IDE** | `.kiro/specs/<feat>/`：`requirements.md` (EARS 语法) → `design.md` → `tasks.md` | 三阶段显式审批卡片，任务列表逐项勾选驱动 Agent 受控编码 | 强调需求可追溯性（EARS `WHEN... THE SYSTEM SHALL...`）的产品研发 |
| **GitHub `spec-kit`** | `constitution.md` → `/specify` (`spec.md`) → `/clarify` → `/plan` → `/tasks` → `/implement` | 内置 `[NEEDS CLARIFICATION]` 标记扫描与 Checklist 门禁，未澄清前禁止进入实现 | 新特性从 0 到 1 严谨立项、跨团队协作留存持久规范文档 |
| **OpenSpec** | `openspec/specs/`（当前系统真值）+ `openspec/changes/<id>/`（增量提案 Delta Spec + Tasks） | 将“增量变更提案”与“存量规范基线”分离，合并后归档更新主规范 | 存量棕地项目（Brownfield）持续演进，避免全量重写长文档 |
| **BMAD Method** | Analyst → PM (`PRD`) → Architect (`Architecture`) → Scrum Master (`Story` 分片) → Dev | 将 SDD 工件进一步拆分为超细粒度自包含 Story 文件交由独立角色消费 | 超大型复杂特性（衔接 **[模式 03 · 角色扮演流水线](../03-role-based-pipeline/README.md)**） |

---

## 四、 优劣势与选型权衡

- **核心优势**：
  - **高信噪比人工介入点**：人类工程师审查 80 行决策表（`spec.md`）只需 2 分钟，远比事后审查 800 行跑偏的业务代码高效。
  - **杜绝幻觉路径与范围蔓延**：通过 `Plan` 文件白名单 + 后置 `git diff` 校验，彻底根治 Agent“改 A 顺手破坏 B”的顽疾。
  - **上下文可随时重建**：即便编码中途上下文窗口爆满，只需清空会话重新喂入锁定的 `spec.md` + `plan.md` 即可无损续写。
- **代价与不适用场景**：
  - **前置仪式感开销**：对于一行代码即可修复的拼写错误或简单明确的小改动，走完整四阶段门禁属于过度设计（此时直接采用 **[模式 01 · 单 Agent + Skills](../01-single-agent-and-skills/README.md)** 即可）。
  - **单执行者视角仍需交叉审查**：SDD 保证了“按规范写代码”，但如果希望在实现后对安全漏洞或代码异味做独立对抗审查，可与 **[模式 03 · 角色扮演流水线](../03-role-based-pipeline/README.md)** 组合。

---

## 五、 目录结构与可运行 Demo 指南

```text
02-spec-driven-development/
├── README.md                                # 本原理与工具对照手册
└── demo/
    ├── templates/
    │   └── spec_template.md                 # 标准化 SDD 规范编写模板
    ├── artifacts/
    │   ├── feat_stack_spec.md               # FEAT-STACK 高质量规范示例（含 5 项歧义消解与决策矩阵）
    │   └── feat_stack_plan.md               # 文件白名单与 TC-STACK-01..06 映射实施计划
    ├── gate_check.py                        # 自动化前置门禁 + 后置 Scope Creep Diff 校验器
    ├── run_demo.sh                          # 支持 --simulate (默认) 与 --live 两阶段执行的脚本
    └── simulation_output.md                 # --simulate 真实运行输出快照与观察点解读
```

### 1. 运行零成本 SDD 门禁全链路演练（`--simulate`，默认推荐）

脚本在 `/tmp/wf-p02-XXXXXX` 临时沙盒中依次演示：**① 残缺 Spec 被 `gate_check.py` 阻断 → ② 完备 Spec+Plan 过门禁放行 → ③ 先写 `test_stacking.py` 跑出 6 项 Red 失败 → ④ 受控实现 11 项全绿并通过 `--verify-diff` 零蔓延审计**：

```bash
# 运行确定性三步 SDD 演练（零 API Token 消耗）
./agents-and-workflows/workflows/patterns/02-spec-driven-development/demo/run_demo.sh --simulate

# 保留临时沙盒目录以便检查生成的测试与 Git 状态
./agents-and-workflows/workflows/patterns/02-spec-driven-development/demo/run_demo.sh --simulate --keep-sandbox
```

完整的实测输出请直接查阅：[demo/simulation_output.md](demo/simulation_output.md)。

### 2. 运行真实两阶段 Claude Code 门禁流水线（`--live`）

当本地已安装 `claude` CLI 时，`--live` 会严格分两阶段调用：第一阶段以只读 `--permission-mode plan` 生成 `.sdd/spec.md` 与 `.sdd/plan.md` 并接受 `gate_check.py` 检验；门禁通过后才开启第二阶段编码权限实施，并在结束后执行 `--verify-diff` 范围核验：

```bash
./agents-and-workflows/workflows/patterns/02-spec-driven-development/demo/run_demo.sh --live --keep-sandbox
```
