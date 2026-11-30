# 模式 04 沙盒仿真运行快照（`simulation_output.md`）

执行命令：

```bash
./demo/run_demo.sh --simulate
```

退出码：`0`

## 实测标准输出（Stdout Snapshot）

```text
========================================================================
 Pattern 04 · Orchestrator + Sub-agents (Context Garbage Collection)
 Mode       : --simulate
 Task       : Cross-Module Hardening (validator + calculator + checkout)
 Subagents  : .claude/agents/{module-worker.md, integration-verifier.md}
 Sandbox    : /tmp/wf-p04-4P85GT (ephemeral Git repo, auto-cleaned)
========================================================================

[Orchestrator · Main Window] Inspected repo tree & created 4-part Scoped Task Plan
  -> Main window initial plan size: 846 bytes

[Sub-agent A · module-worker] Spawned isolated context | Scope: coupon_service/validator.py
  -> Internal trace: 6,769 bytes [GC Freed] | Returned digest: 378 bytes
[Sub-agent B · module-worker] Spawned isolated context | Scope: coupon_service/calculator.py
  -> Internal trace: 6,995 bytes [GC Freed] | Returned digest: 378 bytes
[Sub-agent C · module-worker] Spawned isolated context | Scope: checkout.py & tests/test_checkout.py
  -> Internal trace: 9,755 bytes [GC Freed] | Returned digest: 391 bytes
[Sub-agent D · integration-verifier] Spawned read-only context | Tools: Read,Grep,Glob,Bash
  -> Internal trace: 9,047 bytes [GC Freed] | Returned digest: 300 bytes

------------------------------------------------------------------------
 Context Economics Ledger (Measured Sandbox Artifacts, ~4 bytes/token)
------------------------------------------------------------------------
Execution Unit                 | Sub-context Trace | Returned Digest | GC Saved
------------------------------------------------------------------------------
Sub-agent A (validator)        |       6,769 bytes |       378 bytes |   94.4%
Sub-agent B (calculator)       |       6,995 bytes |       378 bytes |   94.6%
Sub-agent C (checkout+tests)   |       9,755 bytes |       391 bytes |   96.0%
Sub-agent D (verifier)         |       9,047 bytes |       300 bytes |   96.7%
------------------------------------------------------------------------------
Sub-agents Total               |      32,566 bytes |     1,447 bytes |   95.6%

Main Window Context Burden Comparison (at Final Synthesis):
  1) Monolithic Single-Window Cumulative :  33,412 bytes (~8,353 est. tokens)
  2) Orchestrator Main Window (with GC)  :   2,293 bytes (~  573 est. tokens)
  => Main Window Context Noise Reduction : 93.1% (>75% target achieved!)
------------------------------------------------------------------------

[Final Regression Suite Output]
  test_api_response_serialization (test_checkout.TestCheckoutBaseline) ... ok
  test_basic_checkout_without_coupon (test_checkout.TestCheckoutBaseline) ... ok
  test_empty_cart_raises_validation_error (test_checkout.TestCheckoutBaseline) ... ok
  test_free_shipping_when_well_above_threshold (test_checkout.TestCheckoutBaseline) ... ok
  test_percent_coupon_above_min_spend (test_checkout.TestCheckoutBaseline) ... ok
  test_rule00_negative_unit_price_rejected_and_zero_gift_allowed (test_checkout.TestCheckoutBaseline) ... ok
  test_rule01_exact_min_spend_threshold_applies_coupon (test_checkout.TestCheckoutBaseline) ... ok
  test_rule02_oversized_coupon_capped_at_subtotal (test_checkout.TestCheckoutBaseline) ... ok
  test_rule03_and_api_contract_post_discount_free_shipping (test_checkout.TestCheckoutBaseline) ... ok
  
  ----------------------------------------------------------------------
  Ran 9 tests in 0.000s
  
  OK

========================================================================
 Orchestrator Run Completed: 3 modules upgraded, 9/9 tests green
========================================================================
```
