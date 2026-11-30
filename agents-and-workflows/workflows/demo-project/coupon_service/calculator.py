"""Discount and shipping fee calculations.

Intentionally contains pre-planted business rule gaps (see docs/business_rules.md):
- RULE-02: Discount is not capped at subtotal_cents (can produce negative payable totals).
- RULE-03: Free shipping threshold is checked against raw subtotal instead of post-discount amount.
- FEAT-STACK: Multi-coupon stacking (stackable=True) is not implemented yet; only first eligible coupon applies.
"""

from .models import CartItem, Coupon
from .validator import is_coupon_eligible

FREE_SHIPPING_THRESHOLD_CENTS = 9900
STANDARD_SHIPPING_CENTS = 1200


def compute_single_coupon_discount(items: list[CartItem], subtotal_cents: int, coupon: Coupon) -> int:
    target_amount = subtotal_cents
    if coupon.target_category is not None:
        target_amount = sum(
            i.line_total_cents for i in items if i.category == coupon.target_category
        )

    if coupon.kind == "fixed_cents":
        return coupon.value
    if coupon.kind == "percent":
        # Integer floor percentage calculation
        return (target_amount * coupon.value) // 100
    return 0


def calculate_discount(items: list[CartItem], subtotal_cents: int, coupons: list[Coupon]) -> tuple[int, list[str]]:
    for coupon in coupons:
        if is_coupon_eligible(subtotal_cents, items, coupon):
            discount = compute_single_coupon_discount(items, subtotal_cents, coupon)
            # BUG (RULE-02): Missing min(discount, subtotal_cents) cap!
            return discount, [coupon.code]
    return 0, []


def calculate_shipping(subtotal_cents: int, discount_cents: int) -> int:
    # BUG (RULE-03): Checks raw subtotal_cents instead of (subtotal_cents - discount_cents)!
    if subtotal_cents >= FREE_SHIPPING_THRESHOLD_CENTS:
        return 0
    return STANDARD_SHIPPING_CENTS
