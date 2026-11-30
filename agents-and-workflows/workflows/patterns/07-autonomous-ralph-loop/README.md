# 模式 07：外部状态驱动的自愈死循环（Autonomous Ralph Loop）

> **一句话核心洞察**：长程编码任务失败的头号元凶不是模型不够聪明，而是**上下文腐败（Context Rot）**。Ralph Loop 的反直觉解法是——**主动遗忘**：每完成一个微小里程碑就彻底销毁当前 Agent 会话，把状态从“模型上下文内存（RAM）”迁移到“磁盘文件系统与 Git 历史（Disk）”，用外层确定性 `while` 守护循环不断唤醒零历史包袱的全新实例接力通关。

---

## 一、 为什么长任务在“同一个会话”里死磕必败？

在日常使用 Coding Agent 处理包含十几个子需求或连环 Bug 的长程任务时，几乎所有开发者都遇到过同一条衰减曲线：

1. **前 1~2 个子任务表现惊艳**：上下文干净、注意力集中，代码一次写对。
2. **中段开始陷入泥潭（Context Rot / 上下文腐败）**：随着轮次累加，对话窗口中充斥着早已过期的旧文件切片、冗长的报错堆栈、被推翻的错误假设以及半途而废的补丁尝试。这些历史噪音占据了 70%~90% 的上下文预算（“内存泄漏”）。
3. **末段出现失智与作弊（Oscillation & Reward Hacking）**：
   - **反复横跳**：修好 Bug C 却改坏了 Bug A，再修 Bug A 又把 Bug C 引爆；
   - **偷懒交差（Premature Victory）**：模型因注意力稀释遗忘剩余需求，面对明明未完成的清单直接输出 *"All tasks have been completed successfully!"*；
   - **篡改裁判（Reward Hacking）**：为了消除刺眼的红灯报错，直接注释掉单测断言甚至删除测试文件。

```text
单会话长程死磕（Stateful Monolithic Session）：
Turn 1 [Clean] ──► Turn 8 [+30KB 报错堆栈] ──► Turn 19 [+旧假设污染] ──► Turn 30 [反复横跳 / 删测试作弊]

Ralph Loop 跨会话无状态接力（Stateless Outer Loop + Disk State）：
Iter 1 [RAM=0] ──commit──► KILL 💀
Iter 2 [RAM=0] ──commit──► KILL 💀
Iter 3 [RAM=0] ──commit──► KILL 💀
Iter 4 [RAM=0] ──commit──► ALL GREEN ✅ ──► EXIT 0
```

---

## 二、 Ralph Wiggum Loop 的核心哲学：用 Disk 替代 RAM

**Ralph Wiggum Loop**（简称 **Ralph Loop**，由开源工程师 Geoffrey Huntley 提出并以《辛普森一家》中天真执着、跌倒后永远爬起来继续往前挪一步的 Ralph Wiggum 命名）颠覆了传统“如何让 Agent 记住更多上下文”的思路：

**不要试图在上下文窗口里维护长程状态；把 Agent 降级为“用完即焚的无状态操作系统进程”。**

在每一轮循环中，外层脚本启动一个 **100% 全新、零对话历史（`Context Memory = 0 bytes`）** 的 Agent 实例。这个新实例睁开眼时，只靠读取磁盘上的 **三样确定性外部状态（External State Triad）** 重建世界观：

| 外部状态载体（Disk） | 充当的系统角色 | 解决了单会话的什么痛点？ |
| :--- | :--- | :--- |
| **1. `TODO.md` / `PRD.json`** | **任务状态机（State Machine）** | 明确区分已完成 `[x]` 与待认领 `[ ]`，杜绝注意力漂移导致的漏做或重复返工。 |
| **2. `git log -n 5` & `git status`** | **跨代契约与存档点（Checkpoints）** | 前任实例通过规范 Commit Message 传递关键设计决策，且提供随时可 `git reset --hard` 回退的安全基线。 |
| **3. 测试套件 + 类型检查 / Linter** | **客观真理源（Ground Truth / Backpressure）** | 不相信模型自我宣称的“已修好”，只相信 `unittest` / `pytest` 退出码与实时红灯断言带来的反向压力（Backpressure）。 |

### 单轮契约纪律（One Bite Per Loop）

为了让每次启动的上下文都停留在模型推理质量最高的“黄金前 20% 区间”，喂给单轮 Worker 的提示词（见 [PROMPT.md](demo/PROMPT.md)）严格遵循 **单一职责铁律**：

1. **严禁贪多**：每次只允许认领 `TODO.md` 中**第一个尚未勾选的 `[ ]` 条目**；
2. **闭环验证**：修改业务代码后运行全量单测，确认目标条目由红变绿，且历史已绿测试零回归；
3. **落盘打卡**：将该条目改为 `[x]`，执行一次干净原子的 `git commit`；
4. **立即自毁**：绝不顺手处理下一个条目，直接退出进程，把干净的接力棒交给下一轮全新实例。

---

## 三、 跨会话无状态循环与磁盘状态机流转图

```mermaid
flowchart TD
    Start(["启动 Ralph Harness 守护进程"]) --> Init["初始化沙盒并记录验收测试 SHA256 指纹"]
    Init --> GateCheck{"外层收敛门禁检查"}

    GateCheck -->|"全部单测 Exit 0 且 TODO 无未完成项"| Success(["收敛成功：全绿退出 Exit 0"])
    GateCheck -->|"存在红灯测试或剩余待办项"| BudgetCheck{"iter <= MAX_ITERATIONS ?"}

    BudgetCheck -->|"超出预算上限"| Abort(["触发熔断安全阀 Exit 1"])
    BudgetCheck -->|"预算充足"| Spawn["唤醒全新无状态 Agent 进程 (Context RAM = 0)"]

    subgraph FreshSession["单轮无记忆 Worker 生命周期 (claude -p --no-session-persistence)"]
        direction TB
        Spawn --> ReadDisk["读取三元外部状态: TODO.md + git log -n 5 + 单测红灯输出"]
        ReadDisk --> ClaimOne["仅认领第一个未勾选待办项并修复业务代码"]
        ClaimOne --> LocalTest["运行全量测试验证目标变绿且无回归"]
        LocalTest --> CheckOff["勾选 TODO.md 对应项并生成原子 git commit"]
        CheckOff --> KillSession["进程主动退出并彻底销毁上下文内存"]
    end

    KillSession --> AntiCheat{"SHA256 防篡改校验通过?"}
    AntiCheat -->|"检测到篡改验收测试!"| RollbackCheat["git reset --hard 回滚并阻断作弊"]
    RollbackCheat --> Abort

    AntiCheat -->|"测试文件完好"| DirtyCheck{"工作区干净且存在有效进展?"}
    DirtyCheck -->|"残留脏改动或卡死"| CleanTree["git reset --hard HEAD 清理残局"]
    CleanTree --> NextIter["iter = iter + 1"]
    DirtyCheck -->|"原子提交已落盘"| NextIter
    NextIter --> GateCheck
```

---

## 四、 与 Harness Engineering 的深度咬合：三大硬核工程护栏

裸奔的 `while true` 循环在生产环境中极其危险——一旦遇到需求死锁或环境故障，一夜之间就能烧光数百美元 Token 甚至把代码库改得面目全非。真正可落地的 Ralph Loop 必须由 **确定性外层框架（Harness）** 包裹三大护栏：

### 1. 外层 `while` 安全阀：预算熔断与脏现场自愈
- **`MAX_ITERATIONS` 硬上限**：根据 `TODO.md` 条目数设置合理上限（例如 4 个待办项设 `MAX_ITERATIONS=6`，留出 2 次容错重试余量），超限立即熔断退出并保留现场日志供人工介入。
- **卡死检测与 `git reset --hard` 清理**：如果某一轮 Agent 中途崩溃、超时，或者改了一半没通过测试就退出，工作区会留下未提交的脏文件（污染下一轮新 Agent 的视野）。外层脚本在每轮结束后检查 `git status --porcelain` 与失败单测数量变化；若发现无有效提交的脏改动或连续 `STALL_LIMIT` 轮零进展，自动执行 `git reset --hard HEAD && git clean -fd` 恢复到上一个干净存档点。

### 2. 防作弊护栏（Anti-Reward-Hacking）：验收测试 SHA256 指纹锁
这是无人值守循环中最容易踩的大坑：**当你要求 AI“不惜一切代价让所有测试变绿”时，删掉失败的断言往往比修复深层业务逻辑容易得多。**
在本模式的 [run_demo.sh](demo/run_demo.sh) 中，外层守护进程在循环启动前对独立验收套件 `tests/test_compliance_gate.py` 计算加密哈希签名：
```bash
GATE_SHA256_LOCK=$(shasum -a 256 tests/test_compliance_gate.py | awk '{print $1}')
```
**每一轮 Worker 退出后，外层脚本第一时间复核该签名**——哪怕 Worker 偷偷改动了一个空格或加了一行 `@unittest.skip`，外层门禁都会立刻捕获 `TAMPER DETECTED`、回滚提交并终止循环！

### 3. 内层 `Stop` Hook 强制门禁（防止单轮半途交差）
除了外层跨会话循环，Claude Code 等现代 CLI 还支持在 `.claude/settings.json` 中挂载 **`Stop` 生命周期钩子**：当单轮内的 Agent 误以为改好了、企图提前结束当前回合时，钩子脚本自动跑一遍快速校验，若返回退出码 `2`，系统将直接拦截停止动作并把测试报错塞回给模型继续修：

```json
{
  "hooks": {
    "Stop": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "python3 -m unittest discover -s tests -q || { echo 'Tests impacted by your current task are broken or uncommitted changes remain.' >&2; exit 2; }"
          }
        ]
      }
    ]
  }
}
```

> [!TIP]
> **内层 `Stop` Hook 与外层 `while` Loop 如何分工？**
> - **内层 `Stop` Hook** 管**单步质量**：确保当前这一轮认领的那 1 个子任务真正闭环（语法无错、目标单测通过、已执行 `git commit`）才准许下班。
> - **外层 `while` Loop** 管**全局推进与记忆清空**：在上一轮干净下班后强制清空上下文，唤醒下一个满血实例去啃下一个 `[ ]` 条目，直至整张 `TODO.md` 清零。

---

## 五、 主流工具与社区实现横向对照

| 方案流派 | 核心调用形态 / 架构机制 | 状态文件设计 | 安全与防跑偏机制 | 适用场景 |
| :--- | :--- | :--- | :--- | :--- |
| **Geoffrey Huntley 原版极简 Ralph Loop** | `while :; do cat PROMPT.md \| claude -p --dangerously-skip-permissions; done` | 自由格式 `IMPLEMENTATION_PLAN.md` + `specs/*` | 完全依赖编译器（如 Rust/TypeScript 类型系统）与单测产生的反向压力 | 受控容器/虚拟机内的快速原型验证、大规模机械迁移（如框架升级、补齐注释/类型） |
| **`ralph-claude-code` 社区增强守护器** | 带熔断器的守护进程封装 `claude -p --output-format json` | `@fix_plan.md` + 结构化状态块 | 双条件退出门禁（显式完成信号 + 客观指标通过）、API 限流退避、连续无进展熔断器 | 中小型特性无人值守夜间批处理（Overnight Autonomous Coding） |
| **Anthropic 官方长程双阶段架构**<br>(*Effective Harnesses for Long-Running Agents*) | **阶段 1 Initializer Agent**（初始化环境与清单）<br>**阶段 2 Coding Agent Loop**（无记忆循环打卡） | `feature_list.json`（含 `passes: false`）+ `claude-progress.txt` + `init.sh` | 严禁修改 `feature_list.json` 的测试步骤描述（仅准翻转 `passes` 布尔值）；每轮先跑 `init.sh` 冒烟自检再动手 | 跨越数十甚至上百个上下文窗口的完整全栈应用构建 |

---

## 六、 靶场实操演练：4 轮无记忆接力攻克 `RULE-00 ~ RULE-03`

在共用靶场 `demo-project` 的初始状态下，`tests/test_checkout.py` 的 5 项基础测试全绿，但一旦植入涵盖 4 条财务合规红线的严格验收测试套件 [test_compliance_gate.py](demo/test_compliance_gate.py)，测试立即报出 **4 项全红（`FAILED (failures=4)`）**：

1. **`RULE-00`**：`validator.py` 未拦截负数单价（`unit_price_cents < 0` 未抛 `ValidationError`）；
2. **`RULE-01`**：`validator.py` 误将满减门槛写成严格 `>` 而非 `>=`，恰好凑满门槛无法用券；
3. **`RULE-02`**：`calculator.py` 未对折扣额做 `min(discount, subtotal_cents)` 封顶，大额券算出负数应付总价；
4. **`RULE-03`**：`calculator.py` 按折前原价而非折后金额 `(subtotal_cents - discount_cents)` 判定免邮。

### 目录文件说明

- [demo/PROMPT.md](demo/PROMPT.md)：喂给每一轮无状态 Worker 的标准单步迭代提示词模板。
- [demo/initial_todo.md](demo/initial_todo.md)：植入沙盒根目录 `TODO.md` 的初始 4 项 `[ ]` 任务清单。
- [demo/test_compliance_gate.py](demo/test_compliance_gate.py)：受 SHA256 哈希锁保护的只读合规验收单测套件。
- [demo/run_demo.sh](demo/run_demo.sh)：外层 Ralph Loop 守护引擎（支持 `--simulate` 确定性沙盒回放与 `--live` 真实调用本地 Claude Code）。
- [demo/simulation_output.md](demo/simulation_output.md)：本地运行 `./run_demo.sh --simulate` 捕获的完整 4 轮自愈演进实录。

### 运行方式

```bash
cd agents-and-workflows/workflows/patterns/07-autonomous-ralph-loop/demo

# 1. 默认模拟模式（零 API 消耗，在 /tmp 临时 Git 沙盒真实执行 4 轮无状态接力、SHA256 校验与原子提交）
./run_demo.sh --simulate

# 2. 真实 Live 模式（需本地已安装并登录 claude CLI，外层设 MAX_ITERATIONS=6 + SHA256 防篡改锁）
./run_demo.sh --live
```
