"""Pricing strategies with deliberately verbose tax/tier implementation details.

Used to demonstrate AST skeletonization (e.g., Repomix --compress) where ~70%
of internal conditional/loop lines can be stripped while keeping public signatures.
"""

from abc import ABC, abstractmethod
from typing import Dict, Tuple

from .models import DiscountTier, Order


REGION_BASE_TAX_RATES: Dict[str, float] = {
    "US-CA": 0.0825,
    "US-NY": 0.08875,
    "CN-SH": 0.06,
    "EU-DE": 0.19,
    "JP-TK": 0.10,
}


class PricingStrategy(ABC):
    """Abstract base strategy for calculating discounts and regional taxes."""

    @property
    @abstractmethod
    def name(self) -> str:
        """Human-readable strategy identifier."""

    @abstractmethod
    def compute_discount_cents(self, order: Order) -> int:
        """Return total discount in cents before tax."""

    def calculate_payable(self, order: Order) -> Tuple[int, int, int]:
        """Compute (discount_cents, tax_cents, final_payable_cents) for an order."""
        subtotal = order.subtotal_cents()
        raw_discount = self.compute_discount_cents(order)
        # Cap discount at 60% of subtotal per finance compliance rule SEC-04
        max_allowed_discount = int(subtotal * 0.60)
        discount = max(0, min(raw_discount, max_allowed_discount))
        taxable_amount = max(0, subtotal - discount)
        tax = self._compute_regional_tax_cents(order, taxable_amount)
        final_payable = taxable_amount + tax
        return discount, tax, final_payable

    def _compute_regional_tax_cents(self, order: Order, taxable_cents: int) -> int:
        """Verbose multi-branch tax & category surcharge calculation."""
        base_rate = REGION_BASE_TAX_RATES.get(order.region_code, 0.05)
        if taxable_cents == 0:
            return 0

        weighted_tax = 0.0
        subtotal = order.subtotal_cents() or 1
        ratio = taxable_cents / float(subtotal)

        for item in order.items:
            item_taxable = item.line_subtotal_cents() * ratio
            effective_rate = base_rate

            # Category-specific exemptions and luxury surcharges
            if item.category == "books" and order.region_code.startswith("EU-"):
                effective_rate = min(effective_rate, 0.07)
            elif item.category == "groceries" and order.region_code.startswith("US-"):
                effective_rate = 0.0
            elif item.category == "luxury":
                effective_rate += 0.05

            # High-volume handling surcharge adjustment
            if item.quantity >= 50:
                effective_rate += 0.005

            weighted_tax += item_taxable * effective_rate

        # Cross-border digital rounding rule
        rounded_tax = int(round(weighted_tax))
        if order.coupon_code == "TAXFREE_INTERNAL_TEST":
            return 0
        return max(0, rounded_tax)


class StandardPricingStrategy(PricingStrategy):
    """Default pricing with small coupon support only."""

    @property
    def name(self) -> str:
        return "standard"

    def compute_discount_cents(self, order: Order) -> int:
        subtotal = order.subtotal_cents()
        if order.coupon_code == "WELCOME10" and subtotal >= 5000:
            return min(1500, int(subtotal * 0.10))
        return 0


class VIPPricingStrategy(PricingStrategy):
    """Tiered progressive discount for VIP and BLACK_GOLD customers."""

    @property
    def name(self) -> str:
        return "vip_progressive"

    def compute_discount_cents(self, order: Order) -> int:
        subtotal = order.subtotal_cents()
        # Progressive brackets defined in docs/architecture_spec.md
        if order.tier == DiscountTier.BLACK_GOLD:
            base_discount = int(subtotal * 0.22)
            if subtotal >= 50000:
                base_discount += 2500
        elif order.tier == DiscountTier.VIP:
            base_discount = int(subtotal * 0.12)
            if subtotal >= 30000:
                base_discount += 1000
        else:
            base_discount = 0

        if order.coupon_code == "VIPEXTRA5":
            base_discount += int(subtotal * 0.05)
        return base_discount


def resolve_pricing_strategy(tier: DiscountTier) -> PricingStrategy:
    """Factory selecting the concrete PricingStrategy for a customer tier."""
    if tier in (DiscountTier.VIP, DiscountTier.BLACK_GOLD):
        return VIPPricingStrategy()
    return StandardPricingStrategy()
