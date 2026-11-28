"""Core domain models (high fan-in hub / 'God Node' in the dependency graph)."""

from dataclasses import dataclass, field
from enum import Enum
from typing import List, Optional


class DiscountTier(str, Enum):
    """Customer membership tier mapped to pricing strategies."""

    STANDARD = "STANDARD"
    VIP = "VIP"
    BLACK_GOLD = "BLACK_GOLD"


@dataclass(frozen=True)
class OrderItem:
    """Single SKU line item inside an order."""

    sku: str
    unit_price_cents: int
    quantity: int
    category: str = "general"

    def line_subtotal_cents(self) -> int:
        if self.quantity <= 0:
            raise ValueError(f"Invalid quantity for {self.sku}: {self.quantity}")
        if self.unit_price_cents < 0:
            raise ValueError(f"Negative unit price for {self.sku}")
        return self.unit_price_cents * self.quantity


@dataclass
class Order:
    """Aggregate root referenced across service, pricing, inventory, and tests."""

    order_id: str
    customer_id: str
    tier: DiscountTier
    region_code: str
    items: List[OrderItem] = field(default_factory=list)
    coupon_code: Optional[str] = None

    def subtotal_cents(self) -> int:
        return sum(item.line_subtotal_cents() for item in self.items)

    def total_units(self) -> int:
        return sum(item.quantity for item in self.items)


@dataclass(frozen=True)
class OrderResult:
    """Immutable settlement receipt returned by OrderService.checkout."""

    order_id: str
    reservation_id: str
    subtotal_cents: int
    discount_cents: int
    tax_cents: int
    final_payable_cents: int
    applied_strategy: str
