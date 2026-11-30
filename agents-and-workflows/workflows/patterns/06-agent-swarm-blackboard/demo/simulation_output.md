# 模式 06（Agent Swarm / Shared Blackboard）本地模拟运行快照

以下命令在本地沙盒中初始化带 `fcntl.flock` 排他锁的 `board.jsonl` 共享黑板，并发启动 `backend-agent`、`sdk-agent`、`qa-agent` 三个自治进程，演示跨模块接口契约实时协商与一次全绿端到端联调（退出码 `0`）：

```bash
./agents-and-workflows/workflows/patterns/06-agent-swarm-blackboard/demo/run_demo.sh --simulate
```

## 实测终端完整输出

```text
================================================================================
🐝 Pattern 06 Demo: Agent Swarm / Shared Blackboard (mode: --simulate)
📂 Isolated Temp Sandbox : /tmp/wf-p06-dwklRI
📋 Shared Blackboard Log : /tmp/wf-p06-dwklRI/board.jsonl
================================================================================

[Step 1] Workspace initialized on 'main' (90280b8); running 5 baseline tests...
----------------------------------------------------------------------
Ran 5 tests in 0.000s

OK

[Step 2] Initializing Shared Blackboard (board.jsonl + fcntl lock) & seeding 3 peer tasks...

[Step 3] Launching 3 peer autonomous agents concurrently (backend-agent, sdk-agent, qa-agent)...
  -> [backend-agent] Published [CONTRACT] & completed TASK-BACKEND
  -> [sdk-agent] Aligned to 'saved_cents' [CONTRACT], sent [ACK], & completed TASK-SDK
  -> [qa-agent] Executed E2E integration suite (9/9 PASS on first try) & completed TASK-QA

[Step 4] E2E Test Execution Output (captured by qa-agent):
test_api_response_serialization (test_checkout.TestCheckoutBaseline) ... ok
test_basic_checkout_without_coupon (test_checkout.TestCheckoutBaseline) ... ok
test_empty_cart_raises_validation_error (test_checkout.TestCheckoutBaseline) ... ok
test_free_shipping_when_well_above_threshold (test_checkout.TestCheckoutBaseline) ... ok
test_percent_coupon_above_min_spend (test_checkout.TestCheckoutBaseline) ... ok
test_e2e_capped_coupon_breakdown_matches_subtotal (test_e2e_receipt.TestFeatAuditEndToEndReceipt) ... ok
test_e2e_multi_coupon_breakdown_and_receipt_lines (test_e2e_receipt.TestFeatAuditEndToEndReceipt) ... ok
test_e2e_no_coupon_receipt_fallback (test_e2e_receipt.TestFeatAuditEndToEndReceipt) ... ok
test_e2e_post_discount_drops_below_free_shipping_threshold (test_e2e_receipt.TestFeatAuditEndToEndReceipt) ... ok

----------------------------------------------------------------------
Ran 9 tests in 0.000s

OK

[Step 5] Sample End-to-End Customer Receipt Rendered by client_receipt.py:
=== CUSTOMER RECEIPT (USD) ===
Subtotal        : $120.00
Coupon Savings  :
  - [STK_500] -$5.00
  - [STK_10PCT] -$12.00
Total Discount  : -$17.00
Shipping        : FREE (Qualified)
Total Payable   : $103.00

[Step 6] Rendering Complete Shared Blackboard Timeline:
========================================================================================================
📋 SHARED BLACKBOARD SNAPSHOT (board.jsonl — 16 atomic fcntl-locked events)
========================================================================================================
1️⃣  Task Claim Pool (Atomic State Machine: pending -> claimed -> done)
--------------------------------------------------------------------------------------------------------
Task ID        | Status     | Owner Agent     | Title / Completion Summary
--------------------------------------------------------------------------------------------------------
TASK-BACKEND   | ✅ done     | backend-agent   | Upgrade CheckoutSummary & format_api_response for FEAT-AUDIT -> [Added discount_breakdown[{code,saved_cents}] & free_shipping_qualified]
TASK-SDK       | ✅ done     | sdk-agent       | Implement coupon_service/client_receipt.py receipt renderer -> [Created coupon_service/client_receipt.py aligned with saved_cents contract]
TASK-QA        | ✅ done     | qa-agent        | Write & execute tests/test_e2e_receipt.py contract suite -> [9/9 unit & E2E contract tests passed on first run]

2️⃣  Peer-to-Peer @mention Message Stream (Chronological Event Log)
--------------------------------------------------------------------------------------------------------
  #08 09:14:51.178Z  [QUESTION]  sdk-agent -> @backend-agent
      💬 Building coupon_service/client_receipt.py. CheckoutSummary currently lacks per-coupon savings — should SDK expect key 'amount' or 'saved_cents' inside discount_breakdown?
  #09 09:14:51.232Z  [CONTRACT]  backend-agent -> @sdk-agent @qa-agent
      💬 Original CheckoutSummary only had applied_codes. Upgraded models.py & format_api_response: per-coupon field is strictly 'saved_cents' (int cents, NOT 'amount') plus 'free_shipping_qualified' (bool).
      📐 Schema: {"discount_breakdown": [{"code": "str", "saved_cents": "int (capped so sum == discount_cents)"}], "free_shipping_qualified": "bool (shipping_cents == 0)"}
  #11 09:14:51.295Z  [DONE]      backend-agent -> @sdk-agent @qa-agent
      💬 Backend checkout.py & models.py ready; baseline compatibility preserved.
  #12 09:14:51.319Z  [ACK]       sdk-agent -> @backend-agent @qa-agent
      💬 Confirmed contract key 'saved_cents' (switching away from assumed 'amount') + 'free_shipping_qualified'. Exposing render_customer_receipt(payload: dict) -> str in coupon_service/client_receipt.py.
  #14 09:14:51.406Z  [DONE]      sdk-agent -> @qa-agent
      💬 coupon_service/client_receipt.py ready for E2E integration tests.
  #16 09:14:51.527Z  [DONE]      qa-agent -> @all
      💬 E2E integration verified on first run: 9/9 tests green (5 baseline + 4 FEAT-AUDIT receipt tests), zero contract mismatch!
========================================================================================================

✅ Pattern 06 Demo completed successfully (exit code 0).
```

## 结果解读

1. **前置消除接口错配**：事件 `#08` 中 `sdk-agent` 主动抛出字段命名疑问（`amount` vs `saved_cents`），事件 `#09` 中 `backend-agent` 贴出结构化 JSON Schema 契约，事件 `#12` 中 `sdk-agent` 实时解析契约并回帖 `[ACK]` 切换为 `saved_cents`，避免了主从架构下“先各写各的、合并炸单后再由中心节点传话返工”的高昂开销。
2. **原子状态门禁放行联调**：`qa-agent` 基于同一份黑板契约提前准备好 `tests/test_e2e_receipt.py`，通过 `wait-tasks` 监测到 `TASK-BACKEND` 与 `TASK-SDK` 双双进入 `done` 状态后立即触发全量测试，9 项用例（5 项回归基线 + 4 项跨端小票验收）一次全绿。
