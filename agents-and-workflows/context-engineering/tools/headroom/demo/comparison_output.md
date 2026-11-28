# Headroom CCR 可逆压缩前后对比快照（基于 `demo-project`）

> **说明**：以下压缩视图、缓存句柄与统计数据均由 [`run_demo.sh --verify`](run_demo.sh)（本地 CCR 可逆压缩模拟脚本）针对 `verbose_api_payload.json` 实时生成。

## 输入样本说明

输入文件：[`../../../demo-project/fixtures/verbose_api_payload.json`](../../../demo-project/fixtures/verbose_api_payload.json)  
模拟线上审计查询工具返回 20 条订单结算 JSON（共 **`28 行` / `7,024 字符` / `~1,756 Tokens`**；真实生产中单页返回 200 条即高达 `17,500+ Tokens`）。

其中 18 条是正常的 `"status": "SETTLED"`，唯独夹杂了两条关键故障线索：
- 第 10 条 `ORD-9010`：`"status": "ANOMALY_SEC04_OVER_60_PCT"`（`subtotal=10000` 但 `discount=7200`，突破了 60% 风控红线！）；
- 第 20 条 `ORD-9020`：`"status": "PAYMENT_DECLINED_ROLLED_BACK"`（网关耗时飙升至 `89ms` 并触发拒付回滚）。

---

## 压缩后：CCR 注入模型窗口的浓缩载荷（`1,860 字符` / `~465 Tokens`，压降 `73.5%`）

```json
{
  "tool_name": "query_recent_settlement_audit_logs",
  "environment": "staging-cluster-ap-east-1",
  "ccr_handle": "ccr_56f2dd90",
  "summary": {
    "total_records": 20,
    "status_distribution": {
      "SETTLED": 18,
      "ANOMALY_SEC04_OVER_60_PCT": 1,
      "PAYMENT_DECLINED_ROLLED_BACK": 1
    },
    "shared_fields": [
      "order_id",
      "customer_id",
      "tier",
      "region_code",
      "subtotal_cents",
      "discount_cents",
      "tax_cents",
      "final_payable_cents",
      "applied_strategy",
      "status",
      "gateway_trace_header"
    ],
    "elided_constant_pattern": "gateway_trace_header='x-envoy-upstream-service-time=*ms;region=ap-east-1;az=zone-b'"
  },
  "sample_normal_record": {
    "order_id": "ORD-9001",
    "customer_id": "CUST-101",
    "tier": "STANDARD",
    "region_code": "CN-SH",
    "subtotal_cents": 8000,
    "discount_cents": 0,
    "tax_cents": 480,
    "final_payable_cents": 8480,
    "applied_strategy": "standard",
    "status": "SETTLED"
  },
  "preserved_anomalies": [
    {
      "order_id": "ORD-9010",
      "customer_id": "CUST-110",
      "tier": "BLACK_GOLD",
      "region_code": "CN-SH",
      "subtotal_cents": 10000,
      "discount_cents": 7200,
      "tax_cents": 168,
      "final_payable_cents": 2968,
      "applied_strategy": "vip_progressive",
      "status": "ANOMALY_SEC04_OVER_60_PCT"
    },
    {
      "order_id": "ORD-9020",
      "customer_id": "CUST-120",
      "tier": "VIP",
      "region_code": "US-CA",
      "subtotal_cents": 29000,
      "discount_cents": 3480,
      "tax_cents": 2105,
      "final_payable_cents": 27625,
      "applied_strategy": "vip_progressive",
      "status": "PAYMENT_DECLINED_ROLLED_BACK"
    }
  ],
  "omitted_normal_order_ids": "ORD-9002..ORD-9019 (17 records cached; call headroom_retrieve('ccr_56f2dd90', order_id) if needed)"
}
```

---

## 按需无损回查验证（Retrieve）

如果用户在下一轮追问：“顺便帮我看下 `ORD-9013` 那笔正常纽约订单扣了多少税？”，模型无需重调慢速线上接口，只需凭 `ccr_handle` 从本地毫秒级取回：

```json
// 模型发起调用：headroom_retrieve(handle="ccr_56f2dd90", query="ORD-9013")
{
  "order_id": "ORD-9013",
  "customer_id": "CUST-113",
  "tier": "VIP",
  "region_code": "US-NY",
  "subtotal_cents": 35000,
  "discount_cents": 5200,
  "tax_cents": 2645,
  "final_payable_cents": 32445,
  "applied_strategy": "vip_progressive",
  "status": "SETTLED",
  "gateway_trace_header": "x-envoy-upstream-service-time=14ms;region=ap-east-1;az=zone-b"
}
```

| 方案对比 | 原始全量注入 | 粗暴前 5 条截断 | CCR 可逆压缩 |
| :--- | :---: | :---: | :---: |
| 字符数 / 估算 Token | `7,024` (`~1,756`) | `~1,850` (`~460`) | **`1,860` (`~465`，`-73.5%`)** |
| 第 10、20 条故障异常是否可见 | 是 | **完全丢失（致命）** | **100% 自动高亮保留** |
| 被折叠的中间正常记录能否找回 | — | 不可找回 | **凭 `ccr_56f2dd90` 随时无损取回** |
