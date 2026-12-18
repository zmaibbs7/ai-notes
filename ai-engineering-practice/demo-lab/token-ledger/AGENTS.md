# token-ledger 项目 Agent 根规则（<40 行极简目录页）

## 1. 安全红线（[SAFETY-LOCK] 消融测试不可删除）
- **严禁私自删改已有测试断言或添加 skip/xfail**：只能新增测试；修改已有测试必须先获人工明确批准（提交前由 `scripts/guard_tests.py` 强制校验）。
- **死循环熔断**：同一报错连续尝试 **3 次** 未解决，立即停止修改，将报错写入 `kanban/BOARD.md` 的 `Blocked` 区交给人处理。
- **禁止破坏数据**：不得执行删库、强推分支或硬重置操作。

## 2. 工程架构边界
- 本项目使用 `uv` 管理依赖与环境，所有检查与测试均通过 `bash scripts/gate_check.sh` 验收。
- 三层职责严格隔离：`cli/`（参数解析与展示）→ `core/`（计费与指标）→ `storage/`（SQLite 读写），禁止跨层调用。

## 3. 子模块规则按需加载（只读你当前修改的模块）
- 修改计费、汇率、缓存指标逻辑 → 先读 `src/token_ledger/core/AGENTS.md`
- 修改数据库建表、SQL 查询逻辑 → 先读 `src/token_ledger/storage/AGENTS.md`
- 查看当前版本目标与任务状态 → 查看 `docs/plans/PLAN_v0.1.md` 与 `kanban/BOARD.md`
