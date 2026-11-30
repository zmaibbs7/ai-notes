"""Coupon & Checkout mini-service used as the shared target project for AI coding workflow demos."""

from .models import CartItem, Coupon, CheckoutSummary
from .checkout import CheckoutEngine, format_api_response

__all__ = [
    "CartItem",
    "Coupon",
    "CheckoutSummary",
    "CheckoutEngine",
    "format_api_response",
]
