"""Mini order processing package for context-engineering compression demos."""

from .models import DiscountTier, Order, OrderItem, OrderResult
from .service import OrderService

__all__ = ["DiscountTier", "Order", "OrderItem", "OrderResult", "OrderService"]
