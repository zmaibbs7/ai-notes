"""Inventory reservation client with transactional rollback support."""

from typing import Dict, List

from .models import OrderItem


class InsufficientStockError(RuntimeError):
    """Raised when requested SKU units exceed available warehouse stock."""


class InventoryClient:
    """In-memory warehouse stock manager used by OrderService."""

    def __init__(self, initial_stock: Dict[str, int]) -> None:
        self._stock: Dict[str, int] = dict(initial_stock)
        self._reservations: Dict[str, List[OrderItem]] = {}
        self._seq: int = 1000

    def available_units(self, sku: str) -> int:
        return self._stock.get(sku, 0)

    def reserve_items(self, order_id: str, items: List[OrderItem]) -> str:
        """Atomically check and deduct stock for all items in an order."""
        for item in items:
            if item.quantity <= 0:
                raise ValueError(f"Invalid quantity for {item.sku}: {item.quantity}")
            available = self._stock.get(item.sku, 0)
            if available < item.quantity:
                raise InsufficientStockError(
                    f"SKU {item.sku} short by {item.quantity - available} units "
                    f"(requested={item.quantity}, available={available})"
                )

        for item in items:
            self._stock[item.sku] -= item.quantity

        self._seq += 1
        reservation_id = f"RSV-{order_id}-{self._seq}"
        self._reservations[reservation_id] = list(items)
        return reservation_id

    def rollback_reservation(self, reservation_id: str) -> bool:
        """Restore stock if downstream payment or settlement fails."""
        reserved_items = self._reservations.pop(reservation_id, None)
        if reserved_items is None:
            return False
        for item in reserved_items:
            self._stock[item.sku] = self._stock.get(item.sku, 0) + item.quantity
        return True
