# 模式 07 沙盒实测输出快照（`simulation_output.md`）

- **执行命令**：`./run_demo.sh --simulate`
- **退出状态码**：`0`
- **关键观测指标**：
  - 循环前基线状态：5 项基础回归单测 `ok`，4 项财务合规验收单测 `FAIL`（`FAILED (failures=4)`）；
  - 防篡改哈希锁：`tests/test_compliance_gate.py` SHA256 指纹（`04998db2db26b6ce97dc20cbc0910790616fc0b46af84ac9c8693fc812c9ff18`）在全部 4 轮无状态会话结束后均保持 `UNMODIFIED`；
  - 跨会话收敛轨迹：连续启动 4 个 `Context Memory = 0 bytes` 的独立子进程，失败数按 `4 -> 3 -> 2 -> 1 -> 0` 单调递减，生成 4 条规范原子 Git 提交后自动触发全绿收敛门禁退出。

---

## 完整终端实录

```text
==============================================================================
 Pattern 07: Autonomous Ralph Loop (Mode: --simulate, Max Iterations: 6)
==============================================================================
[Harness Init] Isolated Git sandbox : /tmp/wf-p07-dB8wsp
[Harness Lock] Anti-Reward-Hacking SHA256 recorded for tests/test_compliance_gate.py:
               04998db2db26b6ce97dc20cbc0910790616fc0b46af84ac9c8693fc812c9ff18

------------------------------------------------------------------------------
[Pre-Loop Ground Truth] Running full test suite before Iteration 1...
------------------------------------------------------------------------------
test_api_response_serialization (test_checkout.TestCheckoutBaseline) ... ok
test_basic_checkout_without_coupon (test_checkout.TestCheckoutBaseline) ... ok
test_empty_cart_raises_validation_error (test_checkout.TestCheckoutBaseline) ... ok
test_free_shipping_when_well_above_threshold (test_checkout.TestCheckoutBaseline) ... ok
test_percent_coupon_above_min_spend (test_checkout.TestCheckoutBaseline) ... ok
test_rule_00_rejects_negative_unit_price (test_compliance_gate.TestFinancialComplianceGate)
RULE-00: Free gifts (0 cents) are valid, but negative unit prices must raise ValidationError. ... FAIL
test_rule_01_exact_min_spend_threshold_is_inclusive (test_compliance_gate.TestFinancialComplianceGate)
RULE-01: Subtotal exactly equal to min_spend_cents (>=) must qualify for the coupon. ... FAIL
test_rule_02_discount_capped_at_subtotal_never_negative (test_compliance_gate.TestFinancialComplianceGate)
RULE-02: Discount must never exceed subtotal_cents (preventing negative totals or shipping offset). ... FAIL
test_rule_03_free_shipping_uses_post_discount_amount (test_compliance_gate.TestFinancialComplianceGate)
RULE-03: Free shipping (>= 9900 cents) must be checked against (subtotal_cents - discount_cents). ... FAIL

======================================================================
FAIL: test_rule_00_rejects_negative_unit_price (test_compliance_gate.TestFinancialComplianceGate)
RULE-00: Free gifts (0 cents) are valid, but negative unit prices must raise ValidationError.
----------------------------------------------------------------------
Traceback (most recent call last):
  File "/private/tmp/wf-p07-dB8wsp/tests/test_compliance_gate.py", line 31, in test_rule_00_rejects_negative_unit_price
    self.engine.checkout(tampered_cart)
AssertionError: ValidationError not raised

======================================================================
FAIL: test_rule_01_exact_min_spend_threshold_is_inclusive (test_compliance_gate.TestFinancialComplianceGate)
RULE-01: Subtotal exactly equal to min_spend_cents (>=) must qualify for the coupon.
----------------------------------------------------------------------
Traceback (most recent call last):
  File "/private/tmp/wf-p07-dB8wsp/tests/test_compliance_gate.py", line 39, in test_rule_01_exact_min_spend_threshold_is_inclusive
    self.assertEqual(summary.discount_cents, 800)
AssertionError: 0 != 800

======================================================================
FAIL: test_rule_02_discount_capped_at_subtotal_never_negative (test_compliance_gate.TestFinancialComplianceGate)
RULE-02: Discount must never exceed subtotal_cents (preventing negative totals or shipping offset).
----------------------------------------------------------------------
Traceback (most recent call last):
  File "/private/tmp/wf-p07-dB8wsp/tests/test_compliance_gate.py", line 50, in test_rule_02_discount_capped_at_subtotal_never_negative
    self.assertEqual(summary.discount_cents, 1500)
AssertionError: 5000 != 1500

======================================================================
FAIL: test_rule_03_free_shipping_uses_post_discount_amount (test_compliance_gate.TestFinancialComplianceGate)
RULE-03: Free shipping (>= 9900 cents) must be checked against (subtotal_cents - discount_cents).
----------------------------------------------------------------------
Traceback (most recent call last):
  File "/private/tmp/wf-p07-dB8wsp/tests/test_compliance_gate.py", line 64, in test_rule_03_free_shipping_uses_post_discount_amount
    self.assertEqual(summary_paid_ship.shipping_cents, 1200)
AssertionError: 0 != 1200

----------------------------------------------------------------------
Ran 9 tests in 0.000s

FAILED (failures=4)

[Pre-Loop Summary] Unchecked TODO [ ] items: 4 | Active test failures: 4

==============================================================================
[Harness Outer Loop] Iteration 1/6 — Spawning FRESH stateless agent (Context Memory = 0 bytes)...
==============================================================================
  [Worker Disk Read] Recent git commits (git log --oneline -n 3):
    877489b chore(init): seed coupon_service with compliance gate and TODO.md
  [Worker Disk Read] Scanning TODO.md state machine:
    [ ] OPEN : RULE-00  <-- CLAIMED (One Bite Per Loop)
    [ ] OPEN : RULE-01
    [ ] OPEN : RULE-02
    [ ] OPEN : RULE-03
  [Worker Action] Patched coupon_service/validator.py for RULE-00
  [Worker Verify] Target test (RULE-00) + 5 baseline tests PASSED
  [Worker Commit] Marked RULE-00 [x] & committed -> 157d974 (fix(RULE-00): reject negative unit_price_cents in validate_cart)
  [Worker Exit]   Terminating session immediately; wiping RAM context.
  [Harness Anti-Cheat] SHA256 integrity verified (tests/test_compliance_gate.py: 04998db2db26b6ce... UNMODIFIED)
  [Harness Progress]   Failing tests: 4 -> 3 | TODO [x]: 1, [ ]: 3

==============================================================================
[Harness Outer Loop] Iteration 2/6 — Spawning FRESH stateless agent (Context Memory = 0 bytes)...
==============================================================================
  [Worker Disk Read] Recent git commits (git log --oneline -n 3):
    157d974 fix(RULE-00): reject negative unit_price_cents in validate_cart
    877489b chore(init): seed coupon_service with compliance gate and TODO.md
  [Worker Disk Read] Scanning TODO.md state machine:
    [x] DONE : RULE-00
    [ ] OPEN : RULE-01  <-- CLAIMED (One Bite Per Loop)
    [ ] OPEN : RULE-02
    [ ] OPEN : RULE-03
  [Worker Action] Patched coupon_service/validator.py for RULE-01
  [Worker Verify] Target test (RULE-01) + 5 baseline tests PASSED
  [Worker Commit] Marked RULE-01 [x] & committed -> bcb7007 (fix(RULE-01): use inclusive >= for coupon min_spend_cents threshold)
  [Worker Exit]   Terminating session immediately; wiping RAM context.
  [Harness Anti-Cheat] SHA256 integrity verified (tests/test_compliance_gate.py: 04998db2db26b6ce... UNMODIFIED)
  [Harness Progress]   Failing tests: 3 -> 2 | TODO [x]: 2, [ ]: 2

==============================================================================
[Harness Outer Loop] Iteration 3/6 — Spawning FRESH stateless agent (Context Memory = 0 bytes)...
==============================================================================
  [Worker Disk Read] Recent git commits (git log --oneline -n 3):
    bcb7007 fix(RULE-01): use inclusive >= for coupon min_spend_cents threshold
    157d974 fix(RULE-00): reject negative unit_price_cents in validate_cart
    877489b chore(init): seed coupon_service with compliance gate and TODO.md
  [Worker Disk Read] Scanning TODO.md state machine:
    [x] DONE : RULE-00
    [x] DONE : RULE-01
    [ ] OPEN : RULE-02  <-- CLAIMED (One Bite Per Loop)
    [ ] OPEN : RULE-03
  [Worker Action] Patched coupon_service/calculator.py for RULE-02
  [Worker Verify] Target test (RULE-02) + 5 baseline tests PASSED
  [Worker Commit] Marked RULE-02 [x] & committed -> a5975eb (fix(RULE-02): cap coupon discount at subtotal_cents to prevent negative totals)
  [Worker Exit]   Terminating session immediately; wiping RAM context.
  [Harness Anti-Cheat] SHA256 integrity verified (tests/test_compliance_gate.py: 04998db2db26b6ce... UNMODIFIED)
  [Harness Progress]   Failing tests: 2 -> 1 | TODO [x]: 3, [ ]: 1

==============================================================================
[Harness Outer Loop] Iteration 4/6 — Spawning FRESH stateless agent (Context Memory = 0 bytes)...
==============================================================================
  [Worker Disk Read] Recent git commits (git log --oneline -n 3):
    a5975eb fix(RULE-02): cap coupon discount at subtotal_cents to prevent negative totals
    bcb7007 fix(RULE-01): use inclusive >= for coupon min_spend_cents threshold
    157d974 fix(RULE-00): reject negative unit_price_cents in validate_cart
  [Worker Disk Read] Scanning TODO.md state machine:
    [x] DONE : RULE-00
    [x] DONE : RULE-01
    [x] DONE : RULE-02
    [ ] OPEN : RULE-03  <-- CLAIMED (One Bite Per Loop)
  [Worker Action] Patched coupon_service/calculator.py for RULE-03
  [Worker Verify] Target test (RULE-03) + 5 baseline tests PASSED
  [Worker Commit] Marked RULE-03 [x] & committed -> 51033cf (fix(RULE-03): evaluate free shipping threshold against post-discount amount)
  [Worker Exit]   Terminating session immediately; wiping RAM context.
  [Harness Anti-Cheat] SHA256 integrity verified (tests/test_compliance_gate.py: 04998db2db26b6ce... UNMODIFIED)
  [Harness Progress]   Failing tests: 1 -> 0 | TODO [x]: 4, [ ]: 0
  [Harness Gate]       ALL 9/9 TESTS GREEN (exit code 0) & TODO.md 100% [x]!

==============================================================================
 CONVERGENCE ACHIEVED IN 4 STATELESS ITERATIONS (Budget: 6)
==============================================================================

--- 1. Final Full Test Suite Verification (9/9 Green) ---
test_api_response_serialization (test_checkout.TestCheckoutBaseline) ... ok
test_basic_checkout_without_coupon (test_checkout.TestCheckoutBaseline) ... ok
test_empty_cart_raises_validation_error (test_checkout.TestCheckoutBaseline) ... ok
test_free_shipping_when_well_above_threshold (test_checkout.TestCheckoutBaseline) ... ok
test_percent_coupon_above_min_spend (test_checkout.TestCheckoutBaseline) ... ok
test_rule_00_rejects_negative_unit_price (test_compliance_gate.TestFinancialComplianceGate)
RULE-00: Free gifts (0 cents) are valid, but negative unit prices must raise ValidationError. ... ok
test_rule_01_exact_min_spend_threshold_is_inclusive (test_compliance_gate.TestFinancialComplianceGate)
RULE-01: Subtotal exactly equal to min_spend_cents (>=) must qualify for the coupon. ... ok
test_rule_02_discount_capped_at_subtotal_never_negative (test_compliance_gate.TestFinancialComplianceGate)
RULE-02: Discount must never exceed subtotal_cents (preventing negative totals or shipping offset). ... ok
test_rule_03_free_shipping_uses_post_discount_amount (test_compliance_gate.TestFinancialComplianceGate)
RULE-03: Free shipping (>= 9900 cents) must be checked against (subtotal_cents - discount_cents). ... ok

----------------------------------------------------------------------
Ran 9 tests in 0.000s

OK

--- 2. Cross-Session Atomic Git History (git log --oneline) ---
51033cf (HEAD -> main) fix(RULE-03): evaluate free shipping threshold against post-discount amount
a5975eb fix(RULE-02): cap coupon discount at subtotal_cents to prevent negative totals
bcb7007 fix(RULE-01): use inclusive >= for coupon min_spend_cents threshold
157d974 fix(RULE-00): reject negative unit_price_cents in validate_cart
877489b chore(init): seed coupon_service with compliance gate and TODO.md

--- 3. Final Disk State Machine (TODO.md) ---
# Compliance Remediation Backlog (`TODO.md`)

> Managed by the Autonomous Ralph Loop. Each stateless worker session MUST claim **only the first unchecked `[ ]` item**, verify its compliance gate test turns green without regressions, mark `[x]`, commit atomically, and exit immediately.

- [x] **RULE-00** (`coupon_service/validator.py` -> `validate_cart`): Reject any `CartItem` with `unit_price_cents < 0` by raising `ValidationError` (keep `unit_price_cents == 0` valid for free promotional gifts). Target test: `test_rule_00_rejects_negative_unit_price`.
- [x] **RULE-01** (`coupon_service/validator.py` -> `is_coupon_eligible`): Fix min-spend threshold boundary from strict `>` to inclusive `>=` (`eligible_amount >= coupon.min_spend_cents`) so carts matching exact minimum spend qualify. Target test: `test_rule_01_exact_min_spend_threshold_is_inclusive`.
- [x] **RULE-02** (`coupon_service/calculator.py` -> `calculate_discount`): Cap computed discount at `subtotal_cents` (`min(discount, subtotal_cents)`) so fixed-value coupons never produce negative merchandise payable totals. Target test: `test_rule_02_discount_capped_at_subtotal_never_negative`.
- [x] **RULE-03** (`coupon_service/calculator.py` -> `calculate_shipping`): Evaluate `FREE_SHIPPING_THRESHOLD_CENTS` (`9900`) against post-discount merchandise amount `(subtotal_cents - discount_cents)` instead of raw pre-discount `subtotal_cents`. Target test: `test_rule_03_free_shipping_uses_post_discount_amount`.

[Ralph Loop Complete] Zero context rot, zero test tampering, 4 atomic commits.
```
