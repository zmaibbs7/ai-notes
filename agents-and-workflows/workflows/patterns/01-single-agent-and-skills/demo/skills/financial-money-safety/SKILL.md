---
name: financial-money-safety
description: 电商结算、优惠券门槛校验、折扣分摊与运费计价的财务安全红线与属性审计规范。凡涉及金额（cents）、满减门槛（min_spend）、优惠券抵扣（discount）或应付总额（total）的代码修改与缺陷修复，必须激活本 Skill。
---

# Financial Money Safety（财务金额安全研发 SOP）

在电商与支付结算场景中，“跑通基础单测”远不足以保证资金安全。处理任何涉及价格、优惠券门槛或结算汇总的变更时，必须严格执行以下 **3 条财务红线** 与 **确定性审计闭环**。

## 一、 财务金额计算三条红线

### 红线 1：门槛比较必须核对等号边界（Inclusive Thresholds）
- 业务规则中的“满 X 可用 / 满 X 免邮”默认**包含等于号（`>=`）**，严禁误写为严格大于（`>`）。
- 修改任何门槛判断逻辑（如 `validator.py` 中的 `min_spend_cents`）时，必须同步覆盖三点边界测试：
  1. `eligible_amount == threshold - 1`（差 1 分，必须拒绝）
  2. `eligible_amount == threshold`（恰好达标，必须生效）
  3. `eligible_amount == threshold + 1`（超出 1 分，必须生效）

### 红线 2：折让金额必须受商品小计封顶（Non-Negative Goods Payable Cap）
- 无论单张定额券（`fixed_cents`）面额多大，或多张优惠券如何叠加，最终生效的 `discount_cents` 必须执行上限截断：
  ```python
  discount_cents = min(raw_discount_cents, subtotal_cents)
  ```
- **严禁出现负数商品实付额**（即 `subtotal_cents - discount_cents >= 0` 必须恒成立），绝不允许定额券溢出部分抵扣运费（`shipping_cents`）或算出负的 `total_cents` 倒贴钱。

### 红线 3：全链路整数美分计价，严禁浮点数（Integer Cents Only）
- 所有金额字段（单价、小计、折扣、运费、总计）必须全程保持 `int` 类型（单位：美分）。
- 百分比折扣必须采用整数向下取整 `(target_amount * percent_value) // 100`，禁止使用 `/` 产生 `float` 或使用二进制浮点小数运算。

---

## 二、 强制验收工作流（Verification Checklist）

在宣布任务完成前，必须按顺序通过以下两项检查：

1. **补充边界回归单测**：在 `tests/` 下为本次触及的红线编写单元测试，并运行：
   ```bash
   python3 -m unittest discover -s tests -v
   ```
2. **执行确定性财务不变量审计脚本**（Level 3 黑盒验证，请勿将脚本源码读入上下文，直接运行）：
   ```bash
   python3 .claude/skills/financial-money-safety/scripts/audit_money_invariants.py .
   ```
   > 注：若在 Codex 环境（`.agents/skills/`）或自定义目录下运行，请将脚本路径替换为当前 `SKILL.md` 所在目录下的 `scripts/audit_money_invariants.py`。只有当脚本退出码为 `0` 时方可交付。
