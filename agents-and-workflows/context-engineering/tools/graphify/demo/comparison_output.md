# Graphify 跨资料知识图谱浓缩对比快照（基于 `demo-project`）

> **说明**：以下节点连接度、行号与路径追踪数据由 [`run_demo.sh --verify`](run_demo.sh)（本地跨 Python AST + Markdown + SQL 确定性构图模拟脚本）针对 `demo-project` 实时计算得出。

## 测试场景设定

**接手复杂系统提问**：“请结合业务文档、数据库表结构与后端代码，说明财务合规规则 `SEC-04` 是如何从需求落到代码与数据库表约束的，并指出整个子系统的核心枢纽节点。”

---

## 对比一：传统跨目录全文翻阅（`17,703 字符` / `~4,425 Tokens`）

没有多模态混合图谱时，Agent 需要依次读取：
1. `docs/architecture_spec.md` 全文；
2. `docs/schema.sql` 全文；
3. `order_system/` 与 `tests/` 下全部 7 个 Python 文件。
合计吞入 **`17,703` 字符（`~4,425 Tokens`）**；在真实包含 50+ 份文档与上百个代码文件的全栈仓库中，这一步通常会消耗 `60,000+ Tokens`。

---

## 对比二：浓缩拓扑摘要 + 跨模态最短路径查询（`1,360 字符` / `~340 Tokens`，压降 `92.3%`）

### 1. 自动提炼的拓扑摘要（模拟 `GRAPH_REPORT.md` 核心节选）

```markdown
## Top God Nodes (Highest Structural Degree across 18 Unified Nodes)
1. `Order` (`order_system/models.py:34`) — Degree: 8 | Bridges PricingStrategy, OrderService, OrderSystemTestCase, OrderItem, and `SQL:orders`
2. `OrderSystemTestCase` (`tests/test_order_system.py:10`) — Degree: 7 | Covers OrderService, InventoryClient, Order, OrderItem, DiscountTier
3. `OrderService` (`order_system/service.py:14`) — Degree: 6 | Orchestrates Order, OrderResult, InventoryClient, resolve_pricing_strategy
4. `InventoryClient` (`order_system/inventory.py:12`) — Degree: 5 | Bridges OrderService, OrderItem, and `SQL:inventory_reservations`

## Detected Functional Clusters
- **Cluster A (Settlement & Compliance)**: `Spec:SEC-04`, `PricingStrategy`, `VIPPricingStrategy`, `StandardPricingStrategy`, `DiscountTier`
- **Cluster B (Order Fulfillment & Persistence)**: `OrderService`, `Order`, `OrderItem`, `InventoryClient`, `SQL:orders`, `SQL:order_items`, `SQL:inventory_reservations`
- **Cluster C (Deprecated / Isolated)**: `LegacyCsvReportExporter` (`order_system/legacy_unused.py`) — Marked deprecated in `docs/architecture_spec.md#3`, 0 code callers.
```

### 2. 跨介质最短路径追踪：`Spec:SEC-04` ──▶ `SQL:orders`

```text
Spec:SEC-04 (docs/architecture_spec.md: max discount <= 60% subtotal)
  ──[implemented_by]──▶ PricingStrategy (calculate_payable @ order_system/pricing.py:34)
  ──[reads_aggregate]─▶ Order (order_system/models.py:34)
  ──[persisted_in]────▶ SQL:orders (docs/schema.sql:3, discount_cents CHECK >= 0)
```

| 评估项 | 传统跨目录扫描 | 跨资料混合图谱查询 |
| :--- | :---: | :---: |
| 能否关联 Markdown 规范与 SQL 表 | 需全部读入靠模型硬凑 | **图谱原生显式边直连** |
| 能否一眼识别系统核心枢纽（God Nodes） | 否 | **自动按中心度排序（`Order` Degree=8 居首）** |
| 单次问答上下文消耗 | `~4,425 Tokens` (`17,703` 字符) | **`~340 Tokens` (`1,360` 字符，压降 `92.3%`)** |
