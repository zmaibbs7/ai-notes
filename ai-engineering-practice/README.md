# AI 工程落地实践（AI Engineering Practice）

本目录聚焦**去理论化、面向个人开发者与务实团队直接落地的 AI 研发工程实践**。

与偏重机制拆解、流派科普与工具横向对比的 [Agent 与工作流](../agents-and-workflows/README.md) 不同，本目录只回答一个核心问题：
> **在真实项目与有限的 Token 算力预算下，如何用最简单透明的工程规则打破 AI“黑盒”，把代码交付拉回确定性，并在持续试错中越用越准、越用越省？**

---

## 一、核心文档与落地路线图

本目录采用 **「1 篇第一性原理总纲 + 5 篇实操分册 + 1 套开箱脚手架模板 + 1 套端到端实战 Demo 靶场」** 的结构组织：

| 编号 / 目录 | 主题与定位 | 对应演练资产 | 当前状态 |
| :--- | :--- | :--- | :--- |
| **[00 · 基于第一性原理的 AI Agent 研发工程化体系](00-first-principles-agent-engineering.md)** | **总纲篇**：从 4 个底层基本事实出发，确立透明交互、单 Agent 优先、精益算力、确定性门禁与动态做减法的五大支柱。 | 全局设计蓝图 | ✅ 已完成 |
| **[参考文档](参考文档.md)** | **开源参考索引**：汇总 GitHub 现成的开箱脚手架、看板、死循环熔断、防篡改测试护栏与 `AGENTS.md` 消融评估项目。 | 外部开源轮子速查 | ✅ 已完成 |
| `01-plan-and-intent-alignment.md` | **支柱一实操**：三档分级 `Plan` 最小模板、“反向复述三问”话术与验收测试前置 SOP。 | `demo-lab/demos/01-plan-alignment/` | 🚧 规划中 |
| `02-kanban-breaker-and-lean-context.md` | **支柱二实操**：轻量本地看板状态卡、3 条硬性 `Blocked` 熔断脚本、30 行根 `AGENTS.md` + 子模块挂载与代码切片。 | `demo-lab/demos/02-kanban-breaker-and-context/` | 🚧 规划中 |
| `03-single-agent-first-and-cost-control.md` | **支柱三实操**：单 Agent 按卡干净接力流、启用多 Agent 的 3 个明确信号、CLI 强弱两档模型省钱与缓存保活配置。 | `demo-lab/demos/03-single-vs-multi-cost/` | 🚧 规划中 |
| `04-deterministic-gates-and-test-guardrails.md` | **支柱四实操**：静态检查 → 局部快测 → 全量回归三道脚本门禁，以及**防 AI 私自删改既有测试断言**的拦截护栏。 | `demo-lab/demos/04-anti-tamper-test-gate/` | 🚧 规划中 |
| `05-error-codification-and-ablation-pruning.md` | **支柱五实操**：错题转 0-Token AST/Linter 静态守卫实战、规则来源标签规范，以及模型升级后的低成本消融瘦身流程。 | `demo-lab/demos/05-error-to-linter-and-ablation/` | 🚧 规划中 |

---

## 二、端到端实战演练项目与后续沉淀

### 1. 主演练项目：`token-ledger`（个人 AI Token 账单与缓存分析记账本）
- **项目入口**：[demo-lab/token-ledger/README.md](demo-lab/token-ledger/README.md)（标准 `uv` + `ruff` + `mypy` + `pytest` + `pre-commit` 现代 Python 工程）
- **规划与看板**：[PLAN_v0.1.md](demo-lab/token-ledger/docs/plans/PLAN_v0.1.md) · [PLAN_v0.2.md](demo-lab/token-ledger/docs/plans/PLAN_v0.2.md) · [BOARD.md](demo-lab/token-ledger/kanban/BOARD.md)
- **三阶段演进节奏**：
  - ✅ **初版（v0.1）已完成**：标准 `uv` + `pre-commit` 底座、`config.toml` 配置驱动、整数精度美元/人民币换算与基础门禁护栏。
  - ✅ **进阶版（v0.2 · Antigravity 真实采集）已完成**：只读解析本机 Google Antigravity 真实 `transcript.jsonl`、`step_index` 严格幂等去重、全局 `~/.gemini/config/hooks.json` 的 `Stop` 静默回调、默认全局账本 `~/.token-ledger/ledger.db`，并自动识别 `same-model-sticky` vs `model-switched` 缓存命中率差异。
  - 🚧 **最终版（v0.3）规划中**：扩展 Claude Code / Codex / Gemini CLI 真实采集器、多币种与预算拦截、错题转 0-Token AST 守卫、消融自测脚本，以及可交给他人亲手对比“裸奔 vs 工程化体系”的实战体验包。

### 2. 通用最小脚手架（`starter-kit/`，待 Demo 成熟后反向提炼）
- 遵循“先跑通真实项目，再高度总结提取”的原则，待 `token-ledger` 进阶版/最终版经过充分实战验证后，再从中提炼出通用的零废话项目脚手架模板。

---

## 三、与仓库其他目录的边界与关联

- **[Agent 与工作流](../agents-and-workflows/README.md)**（机制调研与工具横向评测）：本目录中的每个实操做法都可回溯至对应的底层专题——包括 [上下文工程](../agents-and-workflows/context-engineering/README.md)（代码图谱与终端降噪工具）、[Harness](../agents-and-workflows/harness/README.md)（仓库级治理原语与 C++ 剪裁指南）、[工作流](../agents-and-workflows/workflows/README.md)（7 大编排范式全景）与 [编码 Agent](../agents-and-workflows/coding-agents/README.md)（主流 CLI 工具实测）。
- **[架构与项目实践](../architecture-and-projects/README.md)**（具体业务项目复盘）：用于沉淀将本目录落地方法应用于真实完整业务系统后的架构档案与项目复盘。
