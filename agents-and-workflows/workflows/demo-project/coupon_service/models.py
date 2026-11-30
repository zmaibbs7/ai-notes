"""Domain models for coupon_service (all monetary values are integer cents)."""

from dataclasses import dataclass, field
from typing import List, Optional


@dataclass(frozen=True)
class CartItem:
    sku: str
    name: str
    unit_price_cents: int
    quantity: int
    category: str = "general"

    @property
    def line_total_cents(self) -> int:
        return self.unit_price_cents * self.quantity


@dataclass(frozen=True)
class Coupon:
    code: str
    kind: str  # "percent" (e.g. 15 means 15% off) or "fixed_cents" (e.g. 500 means $5.00 off)
    value: int
    min_spend_cents: int = 0
    target_category: Optional[str] = None
    stackable: bool = False


@dataclass
class CheckoutSummary:
    subtotal_cents: int
    discount_cents: int
    shipping_cents: int
    total_cents: int
    applied_codes: List[str] = field(default_factory=list)
