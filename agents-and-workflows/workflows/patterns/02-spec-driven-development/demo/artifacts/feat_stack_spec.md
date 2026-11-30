# Feature Specification: `FEAT-STACK` 多优惠券互斥与叠加计价规则

- **状态**：Approved for Implementation
- **关联基线文档**：`docs/business_rules.md`（`FEAT-STACK`、`RULE-01`、`RULE-02`）
- **目标服务**：`coupon_service`

---

## 1. Goal & Scope（需求目标与范围）

当前 `coupon_service.calculator.calculate_discount` 仅简单返回列表中第一张满足门槛的优惠券（First-Match Wins），既不支持 `stackable=True` 多券叠加，也不会在多张 `stackable=False` 互斥券之间为用户挑选最优折扣，且底层门槛校验存在 `>` 漏掉等号边界的缺陷（`RULE-01`）与无上限折让漏洞（`RULE-02`）。

本次迭代在不改变 `Coupon`、`CheckoutSummary` 数据模型与 `calculate_discount(items, subtotal_cents, coupons) -> tuple[int, list[str]]` 函数签名的前提下，完整交付确定性的多券择优与叠加计算引擎。

### 消解的 5 处隐性需求歧义（防止编码阶段模型脑补）
1. **百分比叠加基准**：多张 `stackable=True` 券同时生效时，每张券**独立基于原始适用商品金额（`subtotal_cents` 或 `target_category` 小计）** 调用 `compute_single_coupon_discount` 求和，**不采用**顺序折上折连乘（避免传入顺序不同导致结果不一致）。
2. **重复券码去重**：若调用方传入重复 `Coupon.code`，按首次出现位置去重（同一张券码严禁重复抵扣两次）。
3. **跨池混用禁令**：`stackable=False`（互斥池）与 `stackable=True`（叠加池）严格隔离，绝不允许“1 张互斥券 + N 张可叠加券”混合生效。
4. **池内与跨池平局决胜（Tie-Breaking）**：
   - 多张 `stackable=False` 互斥券封顶后折让金额相同时，保留**输入列表中排在最前**的一张；
   - 当“最优单张互斥券”与“全部可叠加有效券之和”封顶后折让金额**完全相等**（且 `> 0`）时，**优先选择单张互斥券**（帮用户少消耗优惠券张数）。
5. **非法券强校验保持不变**：遍历全部传入券执行 `is_coupon_eligible` 校验；若任意传入券的 `kind` 非法或 `value <= 0`，即使其排在后面也必须立即抛出 `ValidationError`，不得静默吞掉异常。

---

## 2. Decision Matrix & Edge Cases（边界决策矩阵）

将通过 `is_coupon_eligible`（含 `>=` 等号门槛）的有效去重券划分为**互斥池 $E$（`stackable=False`）**与**叠加池 $S$（`stackable=True`）**，设单券原始折扣函数为 $d(c)$，商品小计为 $M = \text{subtotal\_cents}$：

- 互斥池候选额：$D_E = \max_{c \in E} \min(d(c), M)$（若 $E = \emptyset$ 则 $D_E = 0$）
- 叠加池候选额：$D_S = \min\left(\sum_{c \in S} d(c), M\right)$（若 $S = \emptyset$ 则 $D_S = 0$）

| 场景编号 | 互斥池 $E$ 状态 | 叠加池 $S$ 状态 | 比较关系 | 期望生效方案 | 期望 `applied_codes` 顺序 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **MAT-01** | 空 ($E=\emptyset$) | 空 ($S=\emptyset$) | $D_E = D_S = 0$ | 无优惠生效 | `[]` |
| **MAT-02** | 多张有效互斥券 | 空 ($S=\emptyset$) | $D_E > 0, D_S = 0$ | 取折让最高的单张互斥券（平局取先出现者） | `[best_exclusive.code]` |
| **MAT-03** | 空 ($E=\emptyset$) | 多张有效可叠加券 | $D_S > 0, D_E = 0$ | 汇总全部有效可叠加券并受 $M$ 封顶 | 按输入顺序返回 $S$ 中全部券码 |
| **MAT-04A** | 非空 ($E \neq \emptyset$) | 非空 ($S \neq \emptyset$) | $D_S > D_E$ | **叠加池胜出**（严禁混入互斥券） | 按输入顺序返回 $S$ 中全部券码 |
| **MAT-04B** | 非空 ($E \neq \emptyset$) | 非空 ($S \neq \emptyset$) | $D_E \ge D_S$ 且 $D_E > 0$ | **最优单张互斥券胜出**（含平局优先省券规则） | `[best_exclusive.code]` |

---

## 3. Formal Invariants（形式化业务不变式）

- **INV-01（等号门槛准入 `RULE-01`）**：当适用商品总额 `eligible_amount == coupon.min_spend_cents` 时，`is_coupon_eligible` 必须返回 `True`。
- **INV-02（折让总额封顶 `RULE-02`）**：对任意输入组合，返回值必须满足 `0 <= discount_cents <= subtotal_cents`，保证商品实付额 `subtotal_cents - discount_cents >= 0`。
- **INV-03（互斥隔离性）**：返回的 `applied_codes` 对应的优惠券集合中，若 `len(applied_codes) > 1`，则每一张券必须满足 `coupon.stackable is True`。
- **INV-04（顺序无关的金额确定性）**：对于同一组有效可叠加券集合 $S$，无论传入顺序如何排列，计算出的 `discount_cents` 恒定不变。

---

## 4. Acceptance Test Cases（可追踪验收单测列表）

- **`TC-STACK-01`**：恰好达到 `min_spend_cents` 等号边界的多张可叠加券（百分比 + 定额）同时生效并正确累加。
- **`TC-STACK-02`**：仅传入多张 `stackable=False` 互斥券时，不再盲目选第一张，而是自动挑选折让最高的一张。
- **`TC-STACK-03`**：同时传入互斥券与多张可叠加券，当“可叠加券总和 > 最优单张互斥券”时，仅应用全部可叠加券，互斥券被排除。
- **`TC-STACK-04`**：同时传入高面额互斥券与小额可叠加券，当“最优单张互斥券 >= 可叠加券总和”（含平局场景）时，仅应用该单张互斥券。
- **`TC-STACK-05`**：多张可叠加券累加金额超过 `subtotal_cents` 时，`discount_cents` 严格封顶于 `subtotal_cents`，不会倒扣运费或产生负数总价。
- **`TC-STACK-06`**：重复传入相同 `code` 的可叠加券时仅计入一次；列表中夹杂非法券（如 `value <= 0`）时依然抛出 `ValidationError`。

---

## 5. Non-Goals（明确不做事项 / 防蔓延边界）

- **不修改** `coupon_service/models.py` 中的任何 Dataclass 字段定义。
- **不修改** `coupon_service/checkout.py` 中的 `format_api_response` 字段结构（`FEAT-AUDIT` 属于独立后续特性）。
- **不修改** `calculate_shipping` 的免邮计算逻辑（`RULE-03` 不在本次 Spec 范围内）。
