"""Application service orchestrating pricing calculation and stock reservation."""

from typing import Callable, Optional

from .inventory import InventoryClient
from .models import Order, OrderResult
from .pricing import resolve_pricing_strategy


class PaymentDeclinedError(RuntimeError):
    """Raised when an external payment gateway rejects the charge."""


class OrderService:
    """Primary entry point for order checkout workflows."""

    def __init__(
        self,
        inventory: InventoryClient,
        payment_gateway: Optional[Callable[[str, int], bool]] = None,
    ) -> None:
        self._inventory = inventory
        self._payment_gateway = payment_gateway or (lambda _cid, _amount: True)

    def checkout(self, order: Order) -> OrderResult:
        """Execute end-to-end checkout: price -> reserve stock -> charge -> receipt."""
        if not order.items:
            raise ValueError(f"Order {order.order_id} contains no line items")

        strategy = resolve_pricing_strategy(order.tier)
        subtotal = order.subtotal_cents()
        discount, tax, final_payable = strategy.calculate_payable(order)

        reservation_id = self._inventory.reserve_items(order.order_id, order.items)
        try:
            approved = self._payment_gateway(order.customer_id, final_payable)
            if not approved:
                raise PaymentDeclinedError(
                    f"Payment declined for customer={order.customer_id}, "
                    f"payable={final_payable}"
                )
        except Exception:
            self._inventory.rollback_reservation(reservation_id)
            raise

        return OrderResult(
            order_id=order.order_id,
            reservation_id=reservation_id,
            subtotal_cents=subtotal,
            discount_cents=discount,
            tax_cents=tax,
            final_payable_cents=final_payable,
            applied_strategy=strategy.name,
        )
