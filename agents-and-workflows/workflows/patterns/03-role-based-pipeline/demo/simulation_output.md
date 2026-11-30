# 模式 03 沙盒仿真运行快照（`simulation_output.md`）

执行命令：

```bash
./demo/run_demo.sh --simulate
```

退出码：`0`

## 实测标准输出（Stdout Snapshot）

```text
========================================================================
 Pattern 03 · Role-Based Pipeline (PM -> Architect -> Coder -> Reviewer)
 Mode       : --simulate
 Task       : Transparent Shipping & RULE-03 Free-Shipping Compliance
 Sandbox    : /tmp/wf-p03-TXgSwA (ephemeral Git repo, auto-cleaned)
========================================================================

[Stage 1 · PM] Session: clean | Tools: Read,Grep,Glob,Write | Prompt: roles/01_pm.md
  -> Handoff artifact written: artifacts/prd.md (1212 bytes)
  -> Defined AC-1 (10000 - 2000 = 8000 < 9900 => must charge 1200) & FR-2 (free_shipping_qualified).

[Stage 2 · Architect] Session: clean | Tools: Read,Grep,Glob,Write | Prompt: roles/02_architect.md
  -> Handoff artifact written: artifacts/design.md (789 bytes)
  -> Locked 2 code targets: coupon_service/calculator.py & coupon_service/checkout.py.

[Stage 3 · Coder (Round 1)] Session: clean | Tools: Read,Edit,Write,Grep,Glob,Bash | Prompt: roles/03_coder.md
  -> Coder modified files: coupon_service/checkout.py,tests/test_checkout.py
  -> Running unit tests after Round 1...
     OK  <-- [TRAP: False Green! Baseline + naive tests all pass!]
  -> Why Self-Review fails here: Coder sees 'shipping_cents == 0' and 'OK (6 tests)',
     rationalizing its own diff without noticing calculator.py was never touched.

[Stage 4 · Read-Only Reviewer (Round 1)] Session: clean | Tools: Read,Grep,Glob,Bash (NO Edit/Write)
  -> Inspecting 'git diff --name-only' against docs/business_rules.md (RULE-03) & artifacts/design.md...
  -> Reviewer adversarial probe: subtotal=10000, discount=2000, post_discount=8000 (<9900!), actual_shipping=0, free_shipping_qualified=True
  -> Reviewer Verdict: VERDICT: CHANGES_REQUESTED (pipeline blocked, routed back to Coder)

[Stage 5 · Coder (Round 2)] Session: clean | Input: artifacts/review_round_1.md | Tools: Read,Edit,Write,Grep,Glob,Bash
  -> Fixed coupon_service/calculator.py::calculate_shipping & added AC-1/AC-2 regression tests.
  -> Updated diff stat:
      coupon_service/calculator.py |  5 +++--
      coupon_service/checkout.py   |  1 +
      tests/test_checkout.py       | 26 ++++++++++++++++++++++++++
      3 files changed, 30 insertions(+), 2 deletions(-)

[Stage 6 · Read-Only Reviewer (Round 2)] Session: clean | Tools: Read,Grep,Glob,Bash (NO Edit/Write)
  -> Re-running counterexample probe: subtotal=10000, discount=2000, post_discount=8000, actual_shipping=1200, free_shipping_qualified=False
  -> Running full unittest suite...
     test_api_response_free_shipping_flag_above_threshold (test_checkout.TestCheckoutBaseline) ... ok
     test_api_response_serialization (test_checkout.TestCheckoutBaseline) ... ok
     test_basic_checkout_without_coupon (test_checkout.TestCheckoutBaseline) ... ok
     test_empty_cart_raises_validation_error (test_checkout.TestCheckoutBaseline) ... ok
     test_free_shipping_when_well_above_threshold (test_checkout.TestCheckoutBaseline) ... ok
     test_percent_coupon_above_min_spend (test_checkout.TestCheckoutBaseline) ... ok
     test_rule03_post_discount_drops_below_free_shipping_threshold (test_checkout.TestCheckoutBaseline) ... ok
     test_rule03_post_discount_exact_threshold_qualifies_free_shipping (test_checkout.TestCheckoutBaseline) ... ok
     
     ----------------------------------------------------------------------
     Ran 8 tests in 0.000s
     
     OK

  -> Reviewer Verdict: VERDICT: APPROVED
========================================================================
 Pipeline Completed Successfully: 1 defect caught & resolved before merge
========================================================================
```
