"""Unit tests verifying checkout, VIP progressive discounts, and stock rollback."""

import unittest

from order_system.inventory import InsufficientStockError, InventoryClient
from order_system.models import DiscountTier, Order, OrderItem
from order_system.service import OrderService, PaymentDeclinedError


class OrderSystemTestCase(unittest.TestCase):
    def setUp(self) -> None:
        self.inventory = InventoryClient({"SKU-BOOK-1": 20, "SKU-PRO-9": 5})

    def test_standard_checkout_with_welcome_coupon(self) -> None:
        service = OrderService(self.inventory)
        order = Order(
            order_id="ORD-101",
            customer_id="CUST-01",
            tier=DiscountTier.STANDARD,
            region_code="CN-SH",
            items=[OrderItem(sku="SKU-BOOK-1", unit_price_cents=3000, quantity=2, category="books")],
            coupon_code="WELCOME10",
        )
        result = service.checkout(order)
        self.assertEqual(result.subtotal_cents, 6000)
        self.assertEqual(result.discount_cents, 600)
        self.assertEqual(result.applied_strategy, "standard")
        self.assertEqual(self.inventory.available_units("SKU-BOOK-1"), 18)

    def test_black_gold_progressive_discount_and_tax(self) -> None:
        service = OrderService(self.inventory)
        order = Order(
            order_id="ORD-102",
            customer_id="CUST-VIP-88",
            tier=DiscountTier.BLACK_GOLD,
            region_code="JP-TK",
            items=[OrderItem(sku="SKU-PRO-9", unit_price_cents=20000, quantity=3, category="general")],
            coupon_code="VIPEXTRA5",
        )
        result = service.checkout(order)
        # subtotal = 60000; 22% (13200) + bracket 2500 + extra 5% (3000) = 18700
        self.assertEqual(result.subtotal_cents, 60000)
        self.assertEqual(result.discount_cents, 18700)
        self.assertEqual(result.tax_cents, 4130)
        self.assertEqual(result.final_payable_cents, 45430)
        self.assertEqual(result.applied_strategy, "vip_progressive")

    def test_payment_decline_triggers_inventory_rollback(self) -> None:
        service = OrderService(self.inventory, payment_gateway=lambda _c, _a: False)
        order = Order(
            order_id="ORD-103",
            customer_id="CUST-DECLINED",
            tier=DiscountTier.VIP,
            region_code="US-CA",
            items=[OrderItem(sku="SKU-PRO-9", unit_price_cents=10000, quantity=4)],
        )
        with self.assertRaises(PaymentDeclinedError):
            service.checkout(order)
        # Stock must be restored to initial 5 units
        self.assertEqual(self.inventory.available_units("SKU-PRO-9"), 5)

    def test_insufficient_stock_raises_before_payment(self) -> None:
        service = OrderService(self.inventory)
        order = Order(
            order_id="ORD-104",
            customer_id="CUST-02",
            tier=DiscountTier.STANDARD,
            region_code="US-NY",
            items=[OrderItem(sku="SKU-PRO-9", unit_price_cents=10000, quantity=99)],
        )
        with self.assertRaises(InsufficientStockError):
            service.checkout(order)


if __name__ == "__main__":
    unittest.main()
