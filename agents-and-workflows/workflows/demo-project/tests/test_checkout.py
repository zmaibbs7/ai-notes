"""Baseline unit tests for coupon_service."""

import unittest
from coupon_service.models import CartItem, Coupon
from coupon_service.checkout import CheckoutEngine, format_api_response
from coupon_service.validator import ValidationError


class TestCheckoutBaseline(unittest.TestCase):
    def setUp(self) -> None:
        self.engine = CheckoutEngine()

    def test_basic_checkout_without_coupon(self) -> None:
        items = [CartItem(sku="BOOK-1", name="AI Engineering", unit_price_cents=4500, quantity=1)]
        summary = self.engine.checkout(items)
        self.assertEqual(summary.subtotal_cents, 4500)
        self.assertEqual(summary.discount_cents, 0)
        self.assertEqual(summary.shipping_cents, 1200)
        self.assertEqual(summary.total_cents, 5700)
        self.assertEqual(summary.applied_codes, [])

    def test_free_shipping_when_well_above_threshold(self) -> None:
        items = [CartItem(sku="KB-1", name="Mechanical Keyboard", unit_price_cents=12000, quantity=1)]
        summary = self.engine.checkout(items)
        self.assertEqual(summary.shipping_cents, 0)
        self.assertEqual(summary.total_cents, 12000)

    def test_percent_coupon_above_min_spend(self) -> None:
        items = [CartItem(sku="COURSE-1", name="Agent Course", unit_price_cents=8000, quantity=1, category="edu")]
        coupon = Coupon(code="EDU10", kind="percent", value=10, min_spend_cents=5000, target_category="edu")
        summary = self.engine.checkout(items, [coupon])
        self.assertEqual(summary.discount_cents, 800)
        self.assertEqual(summary.applied_codes, ["EDU10"])
        self.assertEqual(summary.total_cents, 8000 - 800 + 1200)

    def test_empty_cart_raises_validation_error(self) -> None:
        with self.assertRaises(ValidationError):
            self.engine.checkout([])

    def test_api_response_serialization(self) -> None:
        items = [CartItem(sku="PEN-1", name="Gel Pen", unit_price_cents=500, quantity=2)]
        payload = format_api_response(self.engine.checkout(items))
        self.assertEqual(payload["currency"], "USD")
        self.assertEqual(payload["subtotal_cents"], 1000)
        self.assertEqual(payload["total_cents"], 2200)


if __name__ == "__main__":
    unittest.main()
