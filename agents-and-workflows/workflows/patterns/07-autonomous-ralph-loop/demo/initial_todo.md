# Compliance Remediation Backlog (`TODO.md`)

> Managed by the Autonomous Ralph Loop. Each stateless worker session MUST claim **only the first unchecked `[ ]` item**, verify its compliance gate test turns green without regressions, mark `[x]`, commit atomically, and exit immediately.

- [ ] **RULE-00** (`coupon_service/validator.py` -> `validate_cart`): Reject any `CartItem` with `unit_price_cents < 0` by raising `ValidationError` (keep `unit_price_cents == 0` valid for free promotional gifts). Target test: `test_rule_00_rejects_negative_unit_price`.
- [ ] **RULE-01** (`coupon_service/validator.py` -> `is_coupon_eligible`): Fix min-spend threshold boundary from strict `>` to inclusive `>=` (`eligible_amount >= coupon.min_spend_cents`) so carts matching exact minimum spend qualify. Target test: `test_rule_01_exact_min_spend_threshold_is_inclusive`.
- [ ] **RULE-02** (`coupon_service/calculator.py` -> `calculate_discount`): Cap computed discount at `subtotal_cents` (`min(discount, subtotal_cents)`) so fixed-value coupons never produce negative merchandise payable totals. Target test: `test_rule_02_discount_capped_at_subtotal_never_negative`.
- [ ] **RULE-03** (`coupon_service/calculator.py` -> `calculate_shipping`): Evaluate `FREE_SHIPPING_THRESHOLD_CENTS` (`9900`) against post-discount merchandise amount `(subtotal_cents - discount_cents)` instead of raw pre-discount `subtotal_cents`. Target test: `test_rule_03_free_shipping_uses_post_discount_amount`.
