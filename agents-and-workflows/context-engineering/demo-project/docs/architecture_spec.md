# 订单结算子系统架构与折扣合规规范（Architecture Spec）

## 1. 业务目标与模块职责

本子系统负责电商交易链路中的实时计价、会员阶梯折扣核算、区域税费计算以及库存预占回滚：

- **领域模型枢纽（`order_system/models.py`）**：定义聚合根 `Order`、明细项 `OrderItem`、结算凭证 `OrderResult` 以及客户等级枚举 `DiscountTier`。
- **计价与合规引擎（`order_system/pricing.py`）**：通过 `PricingStrategy` 抽象基类及工厂函数 `resolve_pricing_strategy` 实现不同等级客户的折扣与税费计算。
- **库存预占服务（`order_system/inventory.py`）**：`InventoryClient.reserve_items` 负责原子扣减库存并生成预占单号（写入 `inventory_reservations` 表）；当支付网关拒付时，必须调用 `rollback_reservation` 归还库存。
- **交易编排入口（`order_system/service.py`）**：`OrderService.checkout` 串联完整事务流程。

## 2. 会员等级与折扣合规红线（SEC-04）

| 会员等级 (`DiscountTier`) | 对应策略类 | 基础折扣比例 | 满额阶梯立减 | 叠加优惠券 (`VIPEXTRA5`) |
| :--- | :--- | :--- | :--- | :--- |
| `STANDARD` | `StandardPricingStrategy` | 0% | 满 $50 且使用 `WELCOME10` 享 9 折（封顶 $15） | 不适用 |
| `VIP` | `VIPPricingStrategy` | 12% | 小计满 $300（`30000` 分）额外减 $10 | 额外减 5% |
| `BLACK_GOLD` | `VIPPricingStrategy` | 22% | 小计满 $500（`50000` 分）额外减 $25 | 额外减 5% |

> **财务风控硬约束（SEC-04）**：任何订单在叠加满减与优惠券后，总折扣金额不得超过商品小计（`subtotal_cents`）的 **60%**，截断逻辑统一收敛于 `PricingStrategy.calculate_payable`。

## 3. 废弃模块说明

`order_system/legacy_unused.py` 中的 `LegacyCsvReportExporter` 为 2021 年旧版 ERP 日终批处理遗留代码，现已由实时数据湖替代，新需求严禁引用。
