# 模式 02 沙盒演练实测输出（`simulation_output.md`）

本文档记录在本地运行 `./run_demo.sh --simulate` 的真实终端输出快照，并提炼规范驱动开发（SDD）在工程落地中的关键观察点。

---

## 一、 复现命令与退出码

```bash
./agents-and-workflows/workflows/patterns/02-spec-driven-development/demo/run_demo.sh --simulate
# Exit Code: 0
```

---

## 二、 真实终端输出快照

```text
========================================================================
 Pattern 02 Demo: Spec-Driven Development (Spec -> Plan -> Gate -> Code)
 Sandbox Root : /tmp/wf-p02-f1nt7n
 Target Task  : FEAT-STACK (多优惠券互斥与叠加规则 + 总额封顶)
========================================================================

>>> [Step 1] 门禁拦截演示：残缺模糊的草稿 Spec 试图进入编码阶段
    ================================================================
     SDD Phase Gate Validator (Spec -> Plan -> Repo Integrity)
    ================================================================
    [FAIL] Spec structure check (missing 2 required section(s))
    [FAIL] Spec rigor check (incomplete matrix/invariants or unresolved TODO/TBD markers)
    [FAIL] Spec -> Plan acceptance test traceability (unmapped: TC-STACK-01)
    [FAIL] Plan repository path validation (hallucinated or missing target path)
    ----------------------------------------------------------------
    GATE STATUS: BLOCKED (7 issue(s) prevented advancing)
      1. [Spec Missing Section] Required section absent: Decision Matrix (边界决策矩阵)
      2. [Spec Missing Section] Required section absent: Formal Invariants (业务不变式)
      3. [Spec Incomplete Matrix] Decision Matrix must contain a Markdown table with header + >=2 rows (found 0 row(s))
      4. [Spec Weak Invariants] Spec must declare at least 2 formal invariants `INV-XX` (found 0)
      5. [Spec Ambiguity Unresolved] Line 5 contains unresolved marker: TODO: 互斥券与可叠加券同时传入、且优惠金额相同时选哪边待确认。
      6. [Traceability Gap] Spec test IDs missing from Plan tasks: TC-STACK-01
      7. [Plan Hallucinated Path] [MODIFY] target does not exist in repo: coupon_service/discount_engine.py

  [Step 1 结论] gate_check.py 退出码=1 -> 成功阻断进入编码！
    拦截原因包括：缺失边界决策矩阵与形式化不变式、残留未决 TODO、
    验收编号 TC-STACK-01 未映射到任务、以及幻觉路径 coupon_service/discount_engine.py。

------------------------------------------------------------------------

>>> [Step 2] 加载完备的 feat_stack_spec.md 与 feat_stack_plan.md 过门禁
    ================================================================
     SDD Phase Gate Validator (Spec -> Plan -> Repo Integrity)
    ================================================================
    [PASS] Spec structure check (all 4 mandatory sections present)
    [PASS] Spec rigor check (5 matrix rows, 4 invariants, 0 unresolved TODO/TBD)
    [PASS] Spec -> Plan acceptance test traceability (6/6 TC IDs mapped)
    [PASS] Plan repository path validation (3 target files verified in repo)
    ----------------------------------------------------------------
    GATE STATUS: PASSED — Cleared to proceed!

  [Step 2 结论] 规范完整性、6 项验收单测追踪链与 3 个仓库路径校验全部通过，签发编码准入！

------------------------------------------------------------------------

>>> [Step 3] 受控 TDD 实现阶段（严格按 feat_stack_plan.md 顺序执行）

  [Task 1 — Red Phase] 写入 tests/test_stacking.py（覆盖 TC-STACK-01 ~ TC-STACK-06）并先行验证失败：
    
    ----------------------------------------------------------------------
    Ran 11 tests in 0.000s
    
    FAILED (failures=6)
    -> Red Phase 确认：新验收单测如期失败 (unittest exit=1)，证明测试具备真实约束力。

  [Task 2 & Task 3 — Green Phase] 按计划修改 coupon_service/validator.py 与 coupon_service/calculator.py：
    - Updated coupon_service/validator.py (INV-01 exact '>=' threshold)
    - Updated coupon_service/calculator.py (INV-02..04 dual-pool FEAT-STACK & cap)

  [Task 4a — 全量单测回归验证 (Green Phase)]
    test_api_response_serialization (test_checkout.TestCheckoutBaseline) ... ok
    test_basic_checkout_without_coupon (test_checkout.TestCheckoutBaseline) ... ok
    test_empty_cart_raises_validation_error (test_checkout.TestCheckoutBaseline) ... ok
    test_free_shipping_when_well_above_threshold (test_checkout.TestCheckoutBaseline) ... ok
    test_percent_coupon_above_min_spend (test_checkout.TestCheckoutBaseline) ... ok
    test_tc_stack_01_exact_threshold_and_stackable_sum (test_stacking.TestCouponStackingSpec)
    TC-STACK-01: Exact min_spend match (>=) + independent stackable summation. ... ok
    test_tc_stack_02_multiple_exclusive_picks_highest (test_stacking.TestCouponStackingSpec)
    TC-STACK-02: Multiple stackable=False coupons select max discount instead of first match. ... ok
    test_tc_stack_03_mixed_coupons_stackable_pool_wins (test_stacking.TestCouponStackingSpec)
    TC-STACK-03: Mixed pools where sum(stackable) > best(exclusive) -> only stackable applied. ... ok
    test_tc_stack_04_mixed_coupons_exclusive_wins_including_tie (test_stacking.TestCouponStackingSpec)
    TC-STACK-04: Mixed pools where best(exclusive) >= sum(stackable) -> single exclusive wins. ... ok
    test_tc_stack_05_stacked_discount_capped_at_subtotal (test_stacking.TestCouponStackingSpec)
    TC-STACK-05: Stacked coupons exceeding subtotal_cents are strictly capped at subtotal_cents. ... ok
    test_tc_stack_06_duplicate_code_dedup_and_invalid_coupon_raises (test_stacking.TestCouponStackingSpec)
    TC-STACK-06: Duplicate coupon codes are deduplicated; trailing invalid coupon still raises. ... ok
    
    ----------------------------------------------------------------------
    Ran 11 tests in 0.000s
    
    OK

  [Task 4b — 后置变更边界门禁核验 (--verify-diff 防止 Scope Creep)]
    ================================================================
     SDD Phase Gate Validator (Spec -> Plan -> Repo Integrity)
    ================================================================
    [PASS] Spec structure check (all 4 mandatory sections present)
    [PASS] Spec rigor check (5 matrix rows, 4 invariants, 0 unresolved TODO/TBD)
    [PASS] Spec -> Plan acceptance test traceability (6/6 TC IDs mapped)
    [PASS] Plan repository path validation (3 target files verified in repo)
    [PASS] Post-implementation scope audit (exact match: ['coupon_service/calculator.py', 'coupon_service/validator.py', 'tests/test_stacking.py'], 0 unplanned Scope Creep)
    ----------------------------------------------------------------
    GATE STATUS: PASSED — Cleared to proceed!

========================================================================
 [Summary] Pattern 02 SDD Simulation Completed Successfully (Exit Code: 0)
  - Step 1: 残缺草稿 Spec 被 gate_check.py 自动阻断（消灭模糊脑补与幻觉路径）
  - Step 2: 完备 Spec + Plan 通过 5 项前置门禁核验
  - Step 3: TDD 先红后绿通过 11/11 单测，且 git diff 与 Plan 白名单 100% 吻合
========================================================================
```

---

## 三、 关键工程观察点

1. **前置阻断比事后返工便宜 10 倍（Step 1）**
   - 草稿 `draft_spec.md` 看似写出了目标，实则遗留了 `TODO: 互斥券与可叠加券优惠金额相同时选哪边待确认`，且 `draft_plan.md` 把修改目标幻觉成了根本不存在的 `coupon_service/discount_engine.py`。
   - `gate_check.py` 在消耗任何编码 Token 之前一次性揪出 7 项结构、歧义与路径错误，把问题消灭在纯文本规范阶段。
2. **先红后绿的真实追踪链（Step 3 Red → Green）**
   - `TC-STACK-01 ~ TC-STACK-06` 从 `feat_stack_spec.md` 一一映射到 `feat_stack_plan.md` 再落地到 `tests/test_stacking.py`。在未改业务代码前运行 `unittest` 产生 `FAILED (failures=6)`，证明全部 6 项测试均直击原有实现缺陷而非走过场的“假阳性单测”。
3. **双向白名单杜绝 Scope Creep（Step 3 Task 4b）**
   - 很多时候 Agent 在写新特性时会擅自重构 `models.py` 或顺手改动 `checkout.py` 的返回字段，破坏下游兼容性。`gate_check.py --verify-diff` 将 `git status` 与 `Plan` 的 `File Change Manifest` 精确比对，确保变更严格收敛在声明的 3 个文件内。
