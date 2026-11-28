# Repomix `--compress` 骨架提取前后对比快照（基于 `demo-project`）

> **说明**：以下骨架输出与统计数据由 [`run_demo.sh --verify`](run_demo.sh)（本地 Python AST 骨架提取模拟脚本）针对 `demo-project/order_system/` 实时生成；若需生成包含 Repomix 外层 XML/Markdown 包装头的官方产物，可执行 `run_demo.sh --live`。

## 核心对比：以逻辑最复杂的 `order_system/pricing.py` 为例

### 压缩前：默认全量源码（`125 行` / `4,440 字符`）

包含完整的区域税率字典、60% 折扣上限截断过程、多分支书籍/生鲜免税与奢侈品加税循环（`_compute_regional_tax_cents` 共 33 行）以及 VIP 阶梯额度判断（`compute_discount_cents` 共 17 行）：

```python
class PricingStrategy(ABC):
    ...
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
            if item.category == "books" and order.region_code.startswith("EU-"):
                effective_rate = min(effective_rate, 0.07)
            elif item.category == "groceries" and order.region_code.startswith("US-"):
                effective_rate = 0.0
            ... # 省略后续实现细节
```

---

### 压缩后：AST 骨架提取结果（`21 行` / `871 字符`，单文件压降 `80.4%`）

所有函数体内部实现细节均被安全剥离，仅保留模块导入、继承层级、装饰器与精确类型签名：

```python
from abc import ABC, abstractmethod
from typing import Dict, Tuple
from .models import DiscountTier, Order
REGION_BASE_TAX_RATES: Dict[str, float] = ...
class PricingStrategy(ABC):
    @property
    @abstractmethod
    def name(self) -> str: ...
    @abstractmethod
    def compute_discount_cents(self, order: Order) -> int: ...
    def calculate_payable(self, order: Order) -> Tuple[int, int, int]: ...
    def _compute_regional_tax_cents(self, order: Order, taxable_cents: int) -> int: ...
class StandardPricingStrategy(PricingStrategy):
    @property
    def name(self) -> str: ...
    def compute_discount_cents(self, order: Order) -> int: ...
class VIPPricingStrategy(PricingStrategy):
    @property
    def name(self) -> str: ...
    def compute_discount_cents(self, order: Order) -> int: ...
def resolve_pricing_strategy(tier: DiscountTier) -> PricingStrategy: ...
```

---

## 全包统计与边界观察

| 统计维度 | 默认全量源码 | AST 骨架提取结果 | 变化说明 |
| :--- | :---: | :---: | :--- |
| `order_system/` 全包源码字符数 | `11,858` 字符 | **`2,988` 字符** | **整体压降 `-74.8%`** |
| `pricing.py` 单文件行数 / 字符数 | `125` 行 / `4,440` 字符 | **`21` 行 / `871` 字符** | **复杂业务模块压降 `-80.4%`** |
| 跨行参数签名、`@dataclass` 与枚举成员完整度 | 100% | **100% 保留** | 适合做全局架构评审与接口契约梳理 |
| `legacy_unused.py` 死代码是否被剔除 | 未剔除 | **未剔除（仍保留类与方法签名）** | 静态骨架化不感知调用图，需手动配置 `ignore` 或改用图谱工具 |
