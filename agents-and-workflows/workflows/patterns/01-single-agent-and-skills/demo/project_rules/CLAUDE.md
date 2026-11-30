# CLAUDE.md — coupon_service 项目研发准则

## 1. 项目概览与架构
`coupon_service` 是一个基于纯 Python 3 标准库的电商购物车结算与优惠券计价微服务（所有金额统一以整数“美分” `cents` 计价）。

- `coupon_service/models.py`：领域数据模型（`CartItem`, `Coupon`, `CheckoutSummary`）
- `coupon_service/validator.py`：购物车合法性与优惠券门槛准入校验
- `coupon_service/calculator.py`：优惠折扣金额与免运费计算
- `coupon_service/checkout.py`：`CheckoutEngine` 主流程编排与 `format_api_response` 序列化
- `docs/business_rules.md`：财务合规红线（`RULE-00 ~ RULE-03`）与待演进需求说明

## 2. 常用验证命令
```bash
# 运行全量单元测试（无第三方依赖）
python3 -m unittest discover -s tests -v
```

## 3. 核心工程纪律
- **零外部依赖**：仅允许使用 Python 3.9+ 标准库，禁止引入第三方包。
- **契约向后兼容**：除非需求明确要求，否则不要破坏 `CheckoutEngine.checkout()` 与 `format_api_response()` 的既有字段签名。
- **领域规范先行**：涉及金额、折扣、运费或门槛逻辑修改前，务必先查阅 `docs/business_rules.md`；若当前环境挂载了匹配的领域 Skill（如财务金额安全审计 Skill），必须严格执行其 SOP 与审计脚本。
