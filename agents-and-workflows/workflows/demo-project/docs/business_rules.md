# 结算与优惠券业务合规规范（`business_rules.md`）

本文档定义 `coupon_service` 的财务计算红线与待演进特性（供 7 种 AI 编程工作流模式演练使用）。

## 一、 财务合规红线（当前代码存在预埋缺陷）

- **`RULE-00`（单价非负校验）**：购物车中任意 `CartItem.unit_price_cents` 必须 `>= 0`（允许 0 元赠品，严禁负数单价），违者抛出 `ValidationError`。
- **`RULE-01`（门槛包含等号）**：当适用商品小计**大于或等于**（`>=`）`coupon.min_spend_cents` 时，优惠券即生效（例如满 5000 分可用，恰好买满 5000 分必须生效）。
- **`RULE-02`（折让上限兜底）**：无论单张定额券面额多大或多张券如何叠加，最终 `discount_cents` **绝不允许超过** `subtotal_cents`（商品实付部分最低为 `0` 分，严禁出现负数抵扣运费或倒贴钱）。
- **`RULE-03`（折后免邮基准）**：免运费门槛 `FREE_SHIPPING_THRESHOLD_CENTS = 9900` 必须基于**折后商品应付金额** `(subtotal_cents - discount_cents)` 判定，而非折前原价。

## 二、 待演进业务需求（Feature Backlog）

- **`FEAT-STACK`（多券叠加规则）**：
  - 若传入多张满足门槛的优惠券：非叠加券（`stackable=False`）最多只能选折让最高的一张；所有 `stackable=True` 的有效券可叠加计算，且不可与 `stackable=False` 的互斥券混用（在“最优单张互斥券”与“全部可叠加券之和”之间取对用户最优惠的方案，同时受 `RULE-02` 总额封顶约束）。
- **`FEAT-AUDIT`（API 折扣明细契约升级）**：
  - `format_api_response(summary)` 除保留向后兼容字段外，新增 `discount_breakdown` 数组（记录每张生效券的 `code` 与 `saved_cents`）及 `free_shipping_qualified: bool` 标识，供前端/客户端 SDK 展示省钱明细。
