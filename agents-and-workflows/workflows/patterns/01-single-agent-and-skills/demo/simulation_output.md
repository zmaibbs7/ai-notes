# 模式 01 沙盒演练实测输出（`simulation_output.md`）

本文档记录在本地运行 `./run_demo.sh --simulate` 得到的真实终端输出快照，并解析每一幕背后的上下文构成与工程防线差异。

---

## 一、 复现命令与退出码

```bash
./agents-and-workflows/workflows/patterns/01-single-agent-and-skills/demo/run_demo.sh --simulate
# Exit Code: 0
```

---

## 二、 真实终端输出快照

```text
========================================================================
 Pattern 01 Demo: Single-Agent ReAct Loop & Skills Progressive Disclosure
 Sandbox Root : /tmp/wf-p01-tJnJdU
 Mode         : --simulate (Deterministic Sandbox Comparison)
========================================================================

>>> [第一幕 / Act 1] 裸 Prompt 单 Agent 直驱（无项目规范 / 无领域 Skill）
    用户模糊指令: "修一下满减券门槛不生效的问题"

  [Context Window 构成快照 — Act 1]
    - Built-in System Prompt + Tool Schemas (Read/Grep/Edit/Bash) : ~1,800 tokens
    - User Prompt ("修一下满减券门槛不生效的问题")                 :    ~18 tokens
    - Project Rules (CLAUDE.md)                                   :      0 tokens (未配置)
    - Domain Skills (.claude/skills/*)                            :      0 tokens (未挂载)
    - Active Observation: Read(coupon_service/validator.py)       :   ~320 tokens

  [ReAct Trace]
    1. [Thought] 用户反馈满减门槛不生效，先搜索 min_spend_cents 定位校验逻辑。
    2. [Action ] Edit coupon_service/validator.py: 'eligible_amount > coupon.min_spend_cents' -> '>='
    3. [Action ] Bash: python3 -m unittest discover -s tests -v
       .....
       ----------------------------------------------------------------------
       Ran 5 tests in 0.000s
       
       OK
    4. [Stop   ] 基础单测 5/5 全绿！裸 Agent 认为修复完毕并结束循环。

  [事后独立财务审计 — 检验裸 Agent 遗漏的隐性红线]
    ================================================================
     Financial Money Safety — Property & Boundary Invariant Audit
    ================================================================
    [PASS] Redline 1: Inclusive threshold boundary probes (3 cases)
    [FAIL] Redline 2: Oversized coupon cap & non-negative total probes (3 cases)
    [FAIL] Redline 3: Integer-cents & randomized property fuzzing (60 trials)
    ----------------------------------------------------------------
    AUDIT RESULT: FAILED (3 violation(s) detected across 9 probes)
      1. [Redline-2 | Discount Cap Violation] Oversized fixed coupon ($50 off on $15 cart): subtotal_cents=1500, coupon=MEGA50(value=5000) -> discount_cents=5000, shipping_cents=1200, total_cents=-2300 (NEGATIVE GOODS PAYABLE: -3500 cents!)
      2. [Redline-2 | Discount Cap Violation] Category fixed coupon exceeding total cart value: subtotal_cents=800, coupon=VIP30(value=3000) -> discount_cents=3000, shipping_cents=1200, total_cents=-1000 (NEGATIVE GOODS PAYABLE: -2200 cents!)
      3. [Redline-3 | Randomized Cap Breach] Trial #2: subtotal=8833, discount=12000, shipping=1200, total=-1967 (coupon=fixed_cents:12000)

  [Act 1 结论] 审计退出码=1（未通过财务安全红线）！
    裸 Agent 存在典型的“局部视野盲区”：只盯住字面提到的 validator.py (> 改 >=)，
    未查阅财务红线，导致 $15 订单叠加 $50 定额券时算出 total_cents = -2300（倒贴 $23）！

------------------------------------------------------------------------

>>> [第二幕 / Act 2] 挂载 CLAUDE.md + financial-money-safety Skill（三级渐进式披露）
    同一用户模糊指令: "修一下满减券门槛不生效的问题"

  [Progressive Disclosure — Level 1: 启动常驻索引]
    | name: financial-money-safety
    | description: 电商结算、优惠券门槛校验、折扣分摊与运费计价的财务安全红线与属性审计规范。凡涉及金额（cents）、满减门槛（min_spend）、优惠券抵扣（discount）或应付总额（total）的代码修改与缺陷修复，必须激活本 Skill。
    -> 常驻上下文开销仅 ~72 tokens（SKILL.md 正文 ~664 tokens 与审计脚本 ~2220 tokens 均未加载）

  [Progressive Disclosure — Level 2: 意图命中按需加载 SOP]
    1. [Thought] 用户请求涉及“满减券门槛”，语义命中 Skill `financial-money-safety`。
    2. [Action ] Read(.claude/skills/financial-money-safety/SKILL.md) & Read(docs/business_rules.md)
       -> 按需注入 3 条财务安全红线（+664 tokens）：
          - 红线 1: 门槛必须核对 >= 并覆盖 (threshold-1, threshold, threshold+1) 三点边界
          - 红线 2: 折让金额必须执行 min(discount_cents, subtotal_cents) 封顶防负值
          - 红线 3: 全链路整数美分计价，交付前强制运行 scripts/audit_money_invariants.py

  [ReAct 编码与测试闭环]
    3. [Action ] Edit coupon_service/validator.py  -> 修复 RULE-01 ('>=' 含等号门槛)
    4. [Action ] Edit coupon_service/calculator.py -> 修复 RULE-02 ('min(discount, subtotal_cents)' 折让封顶)
    5. [Action ] Write tests/test_money_safety.py  -> 补充三点边界与超大面额券封顶回归单测

  [Progressive Disclosure — Level 3: 确定性外挂脚本黑盒执行]
    6. [Action ] Bash: python3 .claude/skills/financial-money-safety/scripts/audit_money_invariants.py .
       (脚本 150+ 行源码不进入 LLM 上下文，仅标准输出审计摘要回传)
       ================================================================
        Financial Money Safety — Property & Boundary Invariant Audit
       ================================================================
       [PASS] Redline 1: Inclusive threshold boundary probes (3 cases)
       [PASS] Redline 2: Oversized coupon cap & non-negative total probes (3 cases)
       [PASS] Redline 3: Integer-cents & randomized property fuzzing (60 trials)
       ----------------------------------------------------------------
       AUDIT RESULT: PASSED (66/66 deterministic & fuzz probes verified, 0 violations)

    7. [Action ] Bash: python3 -m unittest discover -s tests -v
       test_api_response_serialization (test_checkout.TestCheckoutBaseline) ... ok
       test_basic_checkout_without_coupon (test_checkout.TestCheckoutBaseline) ... ok
       test_empty_cart_raises_validation_error (test_checkout.TestCheckoutBaseline) ... ok
       test_free_shipping_when_well_above_threshold (test_checkout.TestCheckoutBaseline) ... ok
       test_percent_coupon_above_min_spend (test_checkout.TestCheckoutBaseline) ... ok
       test_oversized_fixed_coupon_is_capped_at_subtotal (test_money_safety.TestFinancialMoneySafety) ... ok
       test_threshold_three_point_boundaries (test_money_safety.TestFinancialMoneySafety) ... ok
       
       ----------------------------------------------------------------------
       Ran 7 tests in 0.000s
       
       OK

  [Git 变更统计 — Act 2]
     M coupon_service/calculator.py
     M coupon_service/validator.py
    ?? tests/test_money_safety.py

========================================================================
 [Summary] Pattern 01 Simulation Completed Successfully (Exit Code: 0)
  - Act 1 (无 Skill): 仅修 validator.py，漏掉 RULE-02 导致 total_cents=-2300 财务事故
  - Act 2 (有 Skill): ~60 tokens 常驻索引 -> 按需读 SOP -> 双修 RULE-01/02 + 66 项审计全绿
========================================================================
```

---

## 三、 实测观察与关键工程洞察

1. **为什么“单测全绿”不等于“交付安全”？（Act 1 的教训）**
   - 原仓库的 `tests/test_checkout.py` 只覆盖了正常路径（5 项常规用例）。当裸 Agent 将 `validator.py` 的 `>` 改成 `>=` 后，基础单测 5/5 立即全绿，ReAct 循环随即满足停止条件（Stop）。
   - 然而，由于没有领域规范提醒，Agent 完全没有检查相邻的 `calculator.py`，导致一张面额 `$50`（`5000` 分）的定额券作用在 `$15`（`1500` 分）购物车上时，不仅吞掉了 `$12`（`1200` 分）运费，还算出了 **`total_cents = -2300`** 的倒贴账单。
2. **渐进式披露（Progressive Disclosure）的真实 Token 账本（Act 2 的优势）**
   - 如果把项目中 20 个不同领域（财务、鉴权、SQL 迁移、前端无障碍等）的完整 SOP 与校验代码全部硬塞进 `CLAUDE.md`，每次对话起步就会白白消耗数万 Token，严重挤占有效推理注意力。
   - 拆分为 Skill 后：
     - **平时闲置时（Level 1）**：`financial-money-safety` 仅占 **`~72 tokens`**（YAML Frontmatter 索引）；
     - **修改计价代码时（Level 2）**：按需加载 `SKILL.md` 正文（**`+664 tokens`**），强制对齐三点边界与折让封顶红线；
     - **终态验证时（Level 3）**：`audit_money_invariants.py` 本身约 **`~2,220 tokens`** 的源码完全不进入上下文，仅将 66 组确定性/随机探测的 8 行摘要回传给模型，兼具**低上下文开销**与**100% 确定性数学不变量保障**。
