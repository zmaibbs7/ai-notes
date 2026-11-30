"""Cart and coupon eligibility validation.

Intentionally contains subtle boundary defects documented in docs/business_rules.md
so that workflow demos can reproduce and fix them cleanly.
"""

from typing import Iterable
from .models import CartItem, Coupon


class ValidationError(ValueError):
    """Raised when cart items or coupons violate business constraints."""


def validate_cart(items: Iterable[CartItem]) -> list[CartItem]:
    item_list = list(items)
    if not item_list:
        raise ValidationError("Cart cannot be empty")
    for item in item_list:
        if item.quantity <= 0:
            raise ValidationError(f"Invalid quantity for {item.sku}: {item.quantity}")
        # NOTE (Pre-planted gap): negative unit_price_cents is not rejected yet.
    return item_list


def is_coupon_eligible(subtotal_cents: int, items: list[CartItem], coupon: Coupon) -> bool:
    if coupon.kind not in ("percent", "fixed_cents"):
        raise ValidationError(f"Unsupported coupon kind: {coupon.kind}")
    if coupon.value <= 0:
        raise ValidationError(f"Coupon value must be positive: {coupon.code}")

    eligible_amount = subtotal_cents
    if coupon.target_category is not None:
        eligible_amount = sum(
            i.line_total_cents for i in items if i.category == coupon.target_category
        )
        if eligible_amount == 0:
            return False

    # BUG (RULE-01): Uses strict '>' instead of '>=', rejecting exact threshold matches!
    return eligible_amount > coupon.min_spend_cents
