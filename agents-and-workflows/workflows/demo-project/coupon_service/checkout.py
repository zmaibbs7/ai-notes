"""Checkout orchestration and API payload formatting."""

from typing import Iterable, Optional
from .models import CartItem, Coupon, CheckoutSummary
from .validator import validate_cart
from .calculator import calculate_discount, calculate_shipping


class CheckoutEngine:
    """Stateless checkout service."""

    def checkout(
        self,
        items: Iterable[CartItem],
        coupons: Optional[Iterable[Coupon]] = None,
    ) -> CheckoutSummary:
        valid_items = validate_cart(items)
        coupon_list = list(coupons) if coupons else []

        subtotal = sum(i.line_total_cents for i in valid_items)
        discount, applied_codes = calculate_discount(valid_items, subtotal, coupon_list)
        shipping = calculate_shipping(subtotal, discount)
        total = subtotal - discount + shipping

        return CheckoutSummary(
            subtotal_cents=subtotal,
            discount_cents=discount,
            shipping_cents=shipping,
            total_cents=total,
            applied_codes=applied_codes,
        )


def format_api_response(summary: CheckoutSummary) -> dict:
    """Serialize CheckoutSummary into an HTTP JSON-ready dictionary."""
    return {
        "currency": "USD",
        "subtotal_cents": summary.subtotal_cents,
        "discount_cents": summary.discount_cents,
        "shipping_cents": summary.shipping_cents,
        "total_cents": summary.total_cents,
        "applied_codes": list(summary.applied_codes),
    }
