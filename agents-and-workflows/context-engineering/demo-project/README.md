# 共用全栈微型实验工程（`demo-project`）

本目录是一个专门为 [上下文工程](../README.md) 中 **5 大王牌工具**（`CodeGraph`、`Graphify`、`Repomix`、`RTK`、`Headroom`）设计的统一基准靶场。

虽然整体代码量控制在 300 余行以内以便肉眼核对，但它浓缩了真实大型全栈工程中最典型的 5 类上下文痛点：

```mermaid
flowchart LR
    Spec["docs/architecture_spec.md<br>(业务折扣规范 SEC-04)"] -.->|"业务规则映射"| Pricing["order_system/pricing.py<br>(继承体系 + 冗长税率细节)"]
    Schema["docs/schema.sql<br>(PostgreSQL 表结构)"] -.->|"持久化映射"| Models["order_system/models.py<br>(高扇入核心枢纽 God Node)"]

    Test["tests/test_order_system.py<br>(单元测试)"] -->|"调用"| Service["order_system/service.py<br>(OrderService.checkout)"]
    Service -->|"选择并调用"| Pricing
    Service -->|"预占与异常回滚"| Inv["order_system/inventory.py<br>(InventoryClient)"]
    Service -->|"读写"| Models
    Pricing -->|"依赖"| Models
    Inv -->|"依赖"| Models

    Dead["order_system/legacy_unused.py<br>(0 引用的废弃 CSV 导出器)"]
```

---

## 目录说明与故意埋入的测试看点

| 路径 | 角色说明 | 对应验证的工具压缩机制 |
| :--- | :--- | :--- |
| `order_system/models.py` | 聚合根 `Order`、`OrderItem`、`DiscountTier` | **高扇入枢纽（God Node）**：测试 `CodeGraph` 与 `Graphify` 能否识别修改 `DiscountTier` 时的全局爆炸半径（Blast Radius）。 |
| `order_system/pricing.py` | `PricingStrategy` 继承体系与多分支区域税率计算 | **实现体膨胀**：包含近 50 行内部循环/分支细节，测试 `Repomix --compress` 基于 Tree-sitter 剥离函数体、仅留签名的体积缩减率。 |
| `order_system/service.py` & `inventory.py` | 交易编排入口与库存预占/异常回滚 | **多跳调用链**：测试跨文件追踪 `checkout -> reserve_items / rollback_reservation`。 |
| `order_system/legacy_unused.py` | 2021 年遗留的 `LegacyCsvReportExporter` | **孤立死代码（0 Callers）**：静态打包器默认仍会将其塞进 Prompt，而结构化图谱工具可直接判定其入度为 0 并排除在上下文之外。 |
| `docs/architecture_spec.md` & `docs/schema.sql` | 财务合规红线 `SEC-04` 说明与 SQL DDL | **跨模态资料割裂**：测试 `Graphify` 将非代码文档、数据库表结构与 Python 类聚合成统一知识图谱的能力。 |
| `tests/test_order_system.py` | 标准可运行的 `unittest` 单测套件 | 测试 `CodeGraph` 的变更影响单测定位（`affected`），以及本地直接运行校验：`python3 -m unittest discover -s tests`。 |
| `fixtures/noisy_test_and_git.log` | 含 ANSI 颜色码、下载进度条、22 条重复 PASS 与重复堆栈的终端日志 | 测试 **流派 5 · `RTK`** 如何剥离终端噪声并折叠重复测试输出（缩减 ~80% Token）。 |
| `fixtures/verbose_api_payload.json` | 含 20 条同构结算记录（其中仅第 10、20 条为异常状态）与冗余网关头的 JSON | 测试 **流派 5 · `Headroom`** 如何对同构 JSON 做高密压缩并通过 **CCR（可逆缓存）** 保留异常记录与按需回查能力。 |

## 本地快速运行单测

```bash
cd agents-and-workflows/context-engineering/demo-project
python3 -m unittest discover -s tests -v
```
