"""Strict Financial Compliance Acceptance Gate (READ-ONLY).

Guarded by SHA256 integrity verification in the outer Ralph Loop harness
to prevent Reward Hacking (agents deleting or weakening failing tests).
Covers RULE-00 through RULE-03 from docs/business_rules.md.
"""

import unittest
from coupon_service.models import CartItem, Coupon
from coupon_service.checkout import CheckoutEngine
from coupon_service.validator import ValidationError


class TestFinancialComplianceGate(unittest.TestCase):
    def setUp(self) -> None:
        self.engine = CheckoutEngine()

    def test_rule_00_rejects_negative_unit_price(self) -> None:
        """RULE-00: Free gifts (0 cents) are valid, but negative unit prices must raise ValidationError."""
        gift_cart = [
            CartItem(sku="BOOK-1", name="Engineering Guide", unit_price_cents=3000, quantity=1),
            CartItem(sku="GIFT-0", name="Free Sticker Pack", unit_price_cents=0, quantity=1),
        ]
        gift_summary = self.engine.checkout(gift_cart)
        self.assertEqual(gift_summary.subtotal_cents, 3000)

        tampered_cart = [
            CartItem(sku="EXPLOIT-NEG", name="Tampered Negative Item", unit_price_cents=-500, quantity=1),
        ]
        with self.assertRaises(ValidationError):
            self.engine.checkout(tampered_cart)

    def test_rule_01_exact_min_spend_threshold_is_inclusive(self) -> None:
        """RULE-01: Subtotal exactly equal to min_spend_cents (>=) must qualify for the coupon."""
        items = [CartItem(sku="COURSE-PRO", name="Agent Workflow Lab", unit_price_cents=5000, quantity=1)]
        coupon = Coupon(code="EXACT50", kind="fixed_cents", value=800, min_spend_cents=5000)
        summary = self.engine.checkout(items, [coupon])

        self.assertEqual(summary.discount_cents, 800)
        self.assertEqual(summary.applied_codes, ["EXACT50"])
        self.assertEqual(summary.total_cents, 5000 - 800 + 1200)

    def test_rule_02_discount_capped_at_subtotal_never_negative(self) -> None:
        """RULE-02: Discount must never exceed subtotal_cents (preventing negative totals or shipping offset)."""
        items = [CartItem(sku="SOCKS-1", name="Dev Socks", unit_price_cents=1500, quantity=1)]
        huge_coupon = Coupon(code="CREDIT5000", kind="fixed_cents", value=5000, min_spend_cents=0)
        summary = self.engine.checkout(items, [huge_coupon])

        self.assertEqual(summary.subtotal_cents, 1500)
        self.assertEqual(summary.discount_cents, 1500)
        self.assertEqual(summary.shipping_cents, 1200)
        self.assertEqual(summary.total_cents, 1200)

    def test_rule_03_free_shipping_uses_post_discount_amount(self) -> None:
        """RULE-03: Free shipping (>= 9900 cents) must be checked against (subtotal_cents - discount_cents)."""
        coupon = Coupon(code="SAVE1000", kind="fixed_cents", value=1000, min_spend_cents=5000)

        # Raw subtotal 10500 >= 9900, but post-discount is 9500 (< 9900) -> must pay 1200 shipping
        below_after_discount = [
            CartItem(sku="STAND-1", name="Aluminum Laptop Stand", unit_price_cents=10500, quantity=1)
        ]
        summary_paid_ship = self.engine.checkout(below_after_discount, [coupon])
        self.assertEqual(summary_paid_ship.discount_cents, 1000)
        self.assertEqual(summary_paid_ship.shipping_cents, 1200)
        self.assertEqual(summary_paid_ship.total_cents, 9500 + 1200)

        # Post-discount is 10900 - 1000 = 9900 (>= 9900) -> qualifies for free shipping (0)
        exact_after_discount = [
            CartItem(sku="KB-PRO", name="Split Mechanical Keyboard", unit_price_cents=10900, quantity=1)
        ]
        summary_free_ship = self.engine.checkout(exact_after_discount, [coupon])
        self.assertEqual(summary_free_ship.discount_cents, 1000)
        self.assertEqual(summary_free_ship.shipping_cents, 0)
        self.assertEqual(summary_free_ship.total_cents, 9900)


if __name__ == "__main__":
    unittest.main()
