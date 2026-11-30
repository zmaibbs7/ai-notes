# 模式 01：单 Agent 直驱闭环 + Skills 渐进式挂载

> **所属阶梯**：单体增强阶梯 · ReAct 原子循环  
> **靶场任务**：修复 [共用靶场 `demo-project`](../../demo-project/README.md) 中的 `RULE-01`（满减门槛等号边界 `>=`）与 `RULE-02`（超大面额定额券折让封顶防负值 `min(discount, subtotal_cents)`）  
> **核心看点**：拆解现代 Coding Agent 最小闭环架构，对比**裸 Prompt 单 Agent** 与 **挂载领域 Skill 后的三级渐进式披露（Progressive Disclosure）** 在边界覆盖与 Token 效率上的数量级差异。

---

## 一、 底层原理：单 Agent 直驱闭环的四大支柱

在引入复杂的多 Agent 编排之前，**90% 的中小型日常编码任务**（单模块 Bug 修复、接口微调、单元测试增补）本质上都运行在**单 Agent 直驱模式（Single-Agent Direct Loop）**之上。其运行时内核由四个正交部件构成：

1. **底座系统指令（Built-in System Prompt）**：由 CLI/IDE 宿主注入，定义 Agent 的工程行为准则（先读后改、最小化变更、诚实报告报错）与工具调用协议（Tool-Use Schema）。
2. **项目静态记忆（`CLAUDE.md` / `AGENTS.md`）**：随每次会话固定注入上下文窗口的“项目宪法”，承载**全局高频信息**（构建与单测命令、目录拓扑、全局禁令）。由于常驻占用窗口，必须保持极高信噪比（通常建议 `< 150` 行）。
3. **正交原子工具集（ACI — Agent-Computer Interface）**：
   - **感知类**：`Read`（按行区间读取文件）、`Grep` / `Glob`（代码检索与定位）；
   - **行动类**：`Edit`（精确字符串替换 Patch）、`Write`（创建文件）；
   - **环境反馈类**：`Bash`（运行编译器、Linter、单元测试或审计脚本，捕获真实的 `stdout/stderr` 与退出码）。
4. **ReAct 感知-行动-观察循环（Reason → Act → Observe）**：模型在单一上下文窗口内不断迭代“推理定位 → 调用工具修改/验证 → 观察终端真实报错 → 自我修正”，直到验证通过后主动停止（Stop）。

---

## 二、 核心机制：Skills 的三级渐进式披露（Progressive Disclosure）

单 Agent 模式最经典的工程两难是：**不写领域规范，模型就会遗漏隐性业务红线（如本例中的负数账单事故）；把所有团队规范全部塞进 `CLAUDE.md`，又会导致静态上下文严重膨胀，引发注意力稀释（Context Rot）。**

**Agent Skills** 通过**三级渐进式披露（Progressive Disclosure）**完美化解了“知识完备性”与“上下文容量”的冲突：

```mermaid
flowchart TD
    Boot["会话启动: 注入 CLAUDE.md + Skills 目录索引"] --> L1["Level 1 常驻层: 仅加载 YAML Frontmatter (name + description, 约 60~100 Tokens/Skill)"]
    L1 --> Prompt["接收用户需求: 修一下满减券门槛不生效的问题"]
    Prompt --> Match{"语义路由匹配 Skill?"}
    Match -- "未命中 (如改文案/改样式)" --> Direct["直接进入常规 ReAct 循环 (零额外 SOP 开销)"]
    Match -- "命中 financial-money-safety" --> L2["Level 2 按需规范层: 调用 Read 加载完整 SKILL.md SOP (注入 3 条财务红线)"]
    L2 --> Code["编码闭环: 修复 validator.py (>=) + 主动排查 calculator.py 补折让封顶"]
    Code --> L3["Level 3 确定性执行层: Bash 运行 scripts/audit_money_invariants.py"]
    L3 --> Check{"66 项边界与随机不变量通过?"}
    Check -- "Exit Code != 0 (回传违例样本)" --> Code
    Check -- "Exit Code == 0 (源码不进窗口, 仅回传摘要)" --> Done["运行 unittest 全绿并安全交付"]
```

### 三级披露的上下文账本对比

| 披露层级 | 物理载体 | 何时进入上下文窗口 | 实测 Token 消耗（以本 Demo 为例） | 工程职责 |
| :--- | :--- | :--- | :--- | :--- |
| **Level 1：启动常驻索引** | `SKILL.md` 顶部的 YAML Frontmatter（`name` + `description`） | 会话初始化时常驻 | **`~72 tokens`** | 充当轻量级“语义路由表”，让模型知道**什么场景下该去翻哪本手册**。 |
| **Level 2：按需 SOP 正文** | `SKILL.md` 的 Markdown 正文（红线清单、三点边界规范） | 仅当任务意图命中 `description` 时，由 Agent 主动 `Read` 加载 | **`~664 tokens`** | 在关键时刻挂载高密度领域检查清单，防止局部修 Bug 漏掉关联不变量。 |
| **Level 3：外挂确定性脚本** | `scripts/audit_money_invariants.py` 等可执行校验器 | **源码永不进入上下文**；通过 `Bash` 在进程外执行，仅回传终端输出摘要 | 源码 **`0 tokens`** 入窗（省去 `~2,220 tokens`），回传摘要仅 **`~110 tokens`** | 用 100% 确定性的 Python 属性测试/AST 扫描兜底大模型不擅长的穷举算术验证。 |

---

## 三、 主流工具栈配置对照表

不同主流 AI 编程工具在“静态项目规则 + 渐进式技能/条件规则 + 确定性门禁”上已形成高度趋同的三层架构：

| 能力维度 | Claude Code | OpenAI Codex CLI | Cursor IDE / Agent |
| :--- | :--- | :--- | :--- |
| **项目级静态规则** | 根目录 `CLAUDE.md` 及子目录 `CLAUDE.md` | 根目录与分级目录 `AGENTS.md` | `.cursor/rules/*.mdc`（设置 `alwaysApply: true`） |
| **渐进式按需技能包** | `.claude/skills/<skill-name>/SKILL.md`（个人级 `~/.claude/skills/`） | `.agents/skills/<skill-name>/SKILL.md`（支持 `scripts/`、`references/`） | `.cursor/rules/*.mdc`（配置 `globs` 文件匹配或 Agent Requested `description`） |
| **确定性外挂校验** | Skill 内 `scripts/*` + `.claude/settings.json` 中的 `PreToolUse` / `Stop` Hooks | Skill 内 `scripts/*` + 沙盒受控命令执行 | Skill/Rule 引导执行测试脚本 + Task Runner |
| **非交互自动化命令** | `claude -p "<prompt>" --allowedTools "Read,Edit,Write,Bash"` | `codex exec --full-auto "<prompt>"` | Cursor Background Agent / Headless CLI |

---

## 四、 适用边界与优劣势

- **核心优势**：
  - **延迟最低、链路最短**：无跨 Agent 通信序列化损耗，单次任务交互响应极快。
  - **高扩展、低噪声**：团队可沉淀数十个领域 Skill（财务安全、数据库迁移、API 兼容审计），平时几乎不占上下文窗口。
- **固有局限（何时应升级到后续模式）**：
  - **复杂多分支需求易“边写边脑补”**：若需求本身存在组合爆炸（如多券互斥叠加 `FEAT-STACK`），仅靠单循环直接写代码容易跑偏 → 应升级至 **[模式 02 · 规范驱动开发 (SDD)](../02-spec-driven-development/README.md)**。
  - **“既当运动员又当裁判员”的自审盲区**：同一上下文窗口内自己写的代码自己审，存在确认偏误 → 应升级至 **[模式 03 · 角色扮演流水线](../03-role-based-pipeline/README.md)**。
  - **跨多模块大规模改造引发上下文膨胀**：连续读取数十个文件会污染主窗口 → 应升级至 **[模式 04 · 主从规划与 Sub-agents](../04-orchestrator-subagents/README.md)**。

---

## 五、 目录结构与可运行 Demo 指南

本目录下的 `demo/` 提供了完整的项目规则、真实的 `financial-money-safety` 技能包及双模演练脚本：

```text
01-single-agent-and-skills/
├── README.md                                              # 本原理与实践手册
└── demo/
    ├── project_rules/
    │   └── CLAUDE.md                                      # 精简高信噪比项目级静态指令示例
    ├── skills/
    │   └── financial-money-safety/
    │       ├── SKILL.md                                   # 含 YAML Frontmatter 与 3 条财务红线的标准 Skill
    │       └── scripts/
    │           └── audit_money_invariants.py              # Level 3 可真实运行的属性与极值不变量审计脚本
    ├── run_demo.sh                                        # 支持 --simulate (默认) 与 --live 的沙盒演练脚本
    └── simulation_output.md                               # --simulate 真实运行终端输出快照与深度解读
```

### 1. 运行零成本沙盒对比演练（`--simulate`，默认推荐）

无需任何 API Key，脚本会自动将 `demo-project` 拷贝至 `/tmp/wf-p01-XXXXXX` 隔离沙盒（退出自动清理），分两幕真实运行代码修改、单元测试与 `audit_money_invariants.py` 属性审计：

```bash
# 直接运行两幕对比演练（第一幕裸 Agent 暴雷倒贴 $23 vs 第二幕挂载 Skill 全绿通过）
./agents-and-workflows/workflows/patterns/01-single-agent-and-skills/demo/run_demo.sh --simulate

# 如需在运行后保留 /tmp 下的两幕沙盒目录以便手动 git diff 查看：
./agents-and-workflows/workflows/patterns/01-single-agent-and-skills/demo/run_demo.sh --simulate --keep-sandbox
```

完整的实测输出与解读请直接查阅：[demo/simulation_output.md](demo/simulation_output.md)。

### 2. 运行真实 Coding Agent 闭环（`--live`，需本地安装 `claude`）

当本地已配置 Claude Code CLI 时，可使用 `--live` 将 `CLAUDE.md` 与 `.claude/skills/financial-money-safety/` 挂载到临时沙盒并驱动真实模型完成修复与审计（注：消耗实际模型 Token）：

```bash
./agents-and-workflows/workflows/patterns/01-single-agent-and-skills/demo/run_demo.sh --live --keep-sandbox
```
