# Implementation Plan: `FEAT-STACK` 文件级受控实施计划

- **绑定规范**：`feat_stack_spec.md`
- **执行策略**：Test-Driven Scoped Implementation（先写验收红灯单测 → 最小范围改代码变绿 → Diff 白名单核验）

---

## 1. File Change Manifest（受控文件白名单）

> `gate_check.py` 将解析以下清单校验仓库路径合法性，并在实现后核查 `git status` 是否存在计划外文件蔓延（Scope Creep）：

- `[CREATE]` `tests/test_stacking.py`
- `[MODIFY]` `coupon_service/validator.py`
- `[MODIFY]` `coupon_service/calculator.py`

**禁止触碰文件（Frozen Files）**：`coupon_service/models.py`、`coupon_service/checkout.py`、`coupon_service/__init__.py`、`tests/test_checkout.py`。

---

## 2. Step-by-Step Execution Tasks（原子执行步骤）

### Task 1: 编写规范验收测试套件（Red Phase）
- **目标文件**：`tests/test_stacking.py`
- **落地验收用例映射**：
  - `TC-STACK-01` → `test_tc_stack_01_exact_threshold_and_stackable_sum`
  - `TC-STACK-02` → `test_tc_stack_02_multiple_exclusive_picks_highest`
  - `TC-STACK-03` → `test_tc_stack_03_mixed_coupons_stackable_pool_wins`
  - `TC-STACK-04` → `test_tc_stack_04_mixed_coupons_exclusive_wins_including_tie`
  - `TC-STACK-05` → `test_tc_stack_05_stacked_discount_capped_at_subtotal`
  - `TC-STACK-06` → `test_tc_stack_06_duplicate_code_dedup_and_invalid_coupon_raises`
- **阶段验证**：运行 `python3 -m unittest discover -s tests -v`，确认基线 5 项通过、新增用例呈预期失败（Red）。

### Task 2: 修复满减等号准入边界（`RULE-01` / `INV-01`）
- **目标文件**：`coupon_service/validator.py`
- **变更细节**：在 `is_coupon_eligible` 中将 `eligible_amount > coupon.min_spend_cents` 修正为 `eligible_amount >= coupon.min_spend_cents`。

### Task 3: 实现双池隔离择优与总额封顶（`FEAT-STACK` / `INV-02~04`）
- **目标文件**：`coupon_service/calculator.py`
- **变更细节**：重构 `calculate_discount(items, subtotal_cents, coupons)`：
  1. 按首次出现顺序对 `coupon.code` 去重，并对所有传入券调用 `is_coupon_eligible`（确保非法券立即抛 `ValidationError`，未达门槛券过滤）。
  2. 将有效券拆分为互斥池 `exclusive_coupons`（`not c.stackable`）与叠加池 `stackable_coupons`（`c.stackable`）。
  3. 计算最优单张互斥方案：`best_excl_discount = min(d(c), subtotal_cents)`，取最大值（严格大于才更新，保证平局保留最先出现券）。
  4. 计算叠加池汇总方案：`stack_discount = min(sum(d(c) for c in stackable_coupons), subtotal_cents)`。
  5. 比较两池：若 `stack_discount > best_excl_discount` 返回 `(stack_discount, [c.code for c in stackable_coupons])`；否则若 `best_excl_discount > 0` 返回 `(best_excl_discount, [best_excl.code])`；否则返回 `(0, [])`。

### Task 4: 全量回归与变更边界核验（Green & Scope Audit Phase）
- 运行 `python3 -m unittest discover -s tests -v`，确认全部 11 项单测全绿。
- 运行 `gate_check.py --verify-diff`，确认实际修改文件与 `File Change Manifest` 100% 一致。
