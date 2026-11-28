# 代表性上下文压缩与代码图谱工具实操分册（`tools/`）

本目录收录了 [AI 编程上下文压缩五大流派](../02-codebase-context-compression.md) 中社区影响力最高、且彼此定位正交互补的 **5 个头部王牌开源工具**。每个子目录均包含：**核心省流原理、Claude Code / Cursor / Codex 接入配置、常用 CLI / MCP 命令速查，以及基于共用靶场 [`../demo-project`](../demo-project/README.md) 的可复现 Demo 与压缩前后效果对比**。

> **数据来源边界说明**：遵循 [Agent 与工作流](../../README.md) 记录原则，工具架构、CLI/MCP 参数与生态数据整理自**官方公开文档与 GitHub API 核验（截至 `2026-11`）**；各子目录 `demo/run_demo.sh --verify` 与 `comparison_output.md` 中的统计数字为**基于 Python 标准库针对 `demo-project` 执行的确定性原理模拟验证结果**（无需联网下载第三方依赖即可离线复现），若需调用上游官方 CLI 二进制可使用 `--live` 模式。

← [返回上下文工程总览](../README.md) ｜ [查看五大流派全景综述](../02-codebase-context-compression.md)

---

## 1. 5 大王牌工具总览与安装避坑表

> [!WARNING]
> **包名防踩坑提示**：部分热门项目因 PyPI / npm 早期命名占用，**仓库名、安装包名与可执行命令名并不完全一致**（尤其是 `Graphify` 的包名带双 `y`、`Headroom` 带 `-ai`、`CodeGraph` 需带 `@colbymchenry/` 作用域），安装时请严格核对下表：

| 工具目录 | 流派定位 | GitHub 仓库 | 正确安装命令（防同名李鬼） | CLI 命令名 | 模拟验证 Demo 看点 |
| :--- | :--- | :--- | :--- | :---: | :--- |
| **[graphify/](graphify/README.md)** | 流派 3 · 多模态混合图谱 | `Graphify-Labs/graphify` | `uv tool install graphifyy` *(注意双 y)* | `graphify` | 打通 `order_system/` 与 `docs/`，识别 God Nodes 与跨介质最短路径 |
| **[codegraph/](codegraph/README.md)** | 流派 2 · 结构化代码图谱 | `colbymchenry/codegraph` | `npm i -g @colbymchenry/codegraph` | `codegraph` | 追踪 `DiscountTier` 爆炸半径与受影响单测，排除孤立死代码 |
| **[repomix/](repomix/README.md)** | 流派 4 · 代码骨架提取 | `yamadashy/repomix` | `npx -y repomix` / `npm i -g repomix` | `repomix` | AST 剥离 `pricing.py` 函数体（`-80.4%`），对比静态打包死代码边界 |
| **[rtk/](rtk/README.md)** | 流派 5 · 终端输出拦截 | `rtk-ai/rtk` | `brew install rtk` 或官方脚本 *(勿用 `cargo install rtk`)* | `rtk` | 剥离 `noisy_test_and_git.log` 进度条、ANSI 码与 22 条重复 PASS 行（`-87.7%`） |
| **[headroom/](headroom/README.md)** | 流派 5 · 代理层可逆压缩 | `headroomlabs-ai/headroom` | `uv tool install "headroom-ai[all]"` | `headroom` | 对 20 条同构审计 JSON 做 CCR 可逆压缩（`-73.5%`），保留异常记录并按需回查 |

---

## 2. 推荐的「正交组合拳」工作流配置

在日常终端编码 Agent（以 Claude Code / Codex 为例）开发中，推荐将 **「1 个图谱工具（管静态代码理解）」+「1 个降噪工具（管动态命令/API 输出）」** 组合挂载，互不冲突且省流效果叠加：

### 组合方案一：大型纯代码仓库日常开发（`CodeGraph` + `RTK`）

```bash
# 1. 全局配置 CodeGraph MCP 与 RTK PreToolUse Hook（一次性执行）
npx -y @colbymchenry/codegraph install --yes
rtk init --global

# 2. 进入具体业务仓库初始化符号图（后续编辑自动增量更新）
cd /path/to/your-large-repo
npx -y @colbymchenry/codegraph init

# 3. 正常启动 Claude Code，读代码走图谱子图、跑测试走 RTK 折叠输出
claude
```

### 组合方案二：复杂文档+代码全栈工程排障（`Graphify` + `Headroom`）

```bash
# 1. 安装并构建跨资料知识图谱（生成 graphify-out/ 架构报告与图数据）
uv tool install graphifyy
graphify install
# 在助手内运行 /graphify . 或使用 CLI 查询

# 2. 用 Headroom 包装器启动 Agent，自动对长日志与巨型 JSON 做 CCR 可逆压缩
uv tool install "headroom-ai[all]"
headroom wrap claude
```

---

## 3. 一键运行全部工具 Demo 校验

每个工具子目录下的 `demo/run_demo.sh` 都支持 `--verify`（本地零依赖确定性模拟验证）与 `--live`（调用上游包/CLI，在隔离临时目录执行并自动清理，不污染 Git 工作区）：

```bash
for tool in codegraph graphify repomix rtk headroom; do
  echo "=== Running demo verification for ${tool} ==="
  bash "agents-and-workflows/context-engineering/tools/${tool}/demo/run_demo.sh" --verify
done
```
