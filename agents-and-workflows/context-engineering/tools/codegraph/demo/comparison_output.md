# CodeGraph 压缩前后效果对比快照（基于 `demo-project`）

> **说明**：以下行号与字符/Token 统计均由 [`run_demo.sh --verify`](run_demo.sh)（本地 Python AST 确定性调用图模拟脚本）对 `demo-project` 实时计算得出，可离线精确复现。

## 测试场景设定

**用户需求**：准备在 `order_system/models.py` 的 `DiscountTier` 枚举中增加 `PLATINUM` 档位，要求 AI 评估影响范围、修改计价分派逻辑并更新对应单测。

---

## 对比一：传统 `grep + read_file` 全量读入（`15,024 字符` / `~3,756 Tokens`）

没有结构化代码图谱时，Agent 通常遍历读取整个 `order_system/`（6 个文件）与 `tests/test_order_system.py`（合计 7 个 Python 文件，`15,024` 字符）：

- 被迫读入 `pricing.py` 中与会员等级完全无关的区域税率与奢侈品附加费计算逻辑（`_compute_regional_tax_cents`）；
- 被迫读入 `inventory.py` 全部库存扣减实现细节；
- 甚至可能读入 `order_system/legacy_unused.py`（`LegacyCsvReportExporter`，完全无人调用的废弃代码），浪费预算且容易误导模型去修改已废弃的 CSV 导出器。

---

## 对比二：结构化子图与爆炸半径按需拉取（`1,639 字符` / `~409 Tokens`，节省 `89.1%`）

### Step 1：按 `DiscountTier` 查询上下游爆炸半径（模拟 `codegraph_impact` 返回结构）

直接返回确定性的上下游影响路径与真实行号，无需通读无关实现：

```json
{
  "symbol": "DiscountTier",
  "defined_at": "order_system/models.py:8",
  "direct_dependents": [
    {
      "symbol": "VIPPricingStrategy.compute_discount_cents",
      "location": "order_system/pricing.py:102",
      "relation": "REFERENCES_ENUM"
    },
    {
      "symbol": "resolve_pricing_strategy",
      "location": "order_system/pricing.py:121",
      "relation": "REFERENCES_ENUM"
    },
    {
      "symbol": "OrderSystemTestCase",
      "location": "tests/test_order_system.py:10",
      "relation": "TESTS"
    }
  ],
  "transitive_callers": [
    {
      "symbol": "OrderService.checkout",
      "location": "order_system/service.py:25",
      "via": "resolve_pricing_strategy"
    }
  ],
  "isolated_unreferenced_modules_excluded": [
    "order_system/legacy_unused.py"
  ]
}
```

### Step 2：仅拉取需修改的 3 个目标符号节点源码切片

Agent 只需拉取 `DiscountTier`、`resolve_pricing_strategy` 与 `VIPPricingStrategy.compute_discount_cents` 的精确节点切片，并锁定受影响测试文件 `tests/test_order_system.py`：

| 指标 | 传统扫描全目录源码 | 结构化子图 + 节点切片查询 |
| :--- | :---: | :---: |
| 读入文件/代码块数量 | 7 个完整文件 (`15,024` 字符) | 1 份拓扑摘要 + 3 个符号节点 (`1,639` 字符) |
| 混入无关死代码（`legacy_unused.py`） | 是 | **否（入度为 0 自动排除）** |
| 上下文消耗估算 | `~3,756 Tokens` | **`~409 Tokens`（压降 `89.1%`）** |
