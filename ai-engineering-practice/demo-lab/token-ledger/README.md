# token-ledger（v0.2：Google Antigravity 真实采集与静默回调）

个人 AI Token 账单与缓存命中率记账 CLI，默认全局账本位于 `~/.token-ledger/ledger.db`，支持通过 **Google Antigravity 原生 `Stop` 回调**静默记账，并自动区分 `same-model-sticky`（同模型粘性）与 `model-switched`（中途切模型）的真实缓存命中率差异。

- **规划文档**：[v0.1 初版规划](docs/plans/PLAN_v0.1.md) · [v0.2 真实采集与静默回调规划](docs/plans/PLAN_v0.2.md)
- **当前任务看板**：[kanban/BOARD.md](kanban/BOARD.md)

## 快速开始（直接读取本机真实 Antigravity 数据）

```bash
cd ai-engineering-practice/demo-lab/token-ledger
uv sync

# 1. 一键同步本机所有历史 Antigravity 对话（幂等去重，可重复运行）
uv run token-ledger sync antigravity

# 2. 安装全局静默 Stop 回调（写入 ~/.gemini/config/hooks.json，自动备份原文件）
uv run token-ledger hook install antigravity

# 3. 查看真实账单汇总（默认美元 + 人民币换算 + 缓存命中率）
uv run token-ledger summary

# 4. 按路由切换状态对比真实缓存命中率（观察切模型 vs 粘性会话的差距）
uv run token-ledger summary --group-by strategy
uv run token-ledger summary --group-by project
```

## 其他常用命令

```bash
# 如不希望使用 Hook，也可用轻量 mtime 静默轮询模式
uv run token-ledger watch antigravity --interval 30

# 一键卸载全局 Stop 回调
uv run token-ledger hook uninstall antigravity

# 运行完整确定性质量门禁（ruff + mypy --strict + 防篡改测试检查 + pytest 中文清单与 HTML 报告）
bash scripts/gate_check.sh

# 直接打开本地单文件 HTML 验收报告（零 Java 依赖，双击即开）
open reports/test-report.html
```
