# Repomix（`yamadashy/repomix`）

> 状态：已完成公开机制与 CLI / 配置文件 / MCP 用法速查整理，并附基于 [`../../demo-project`](../../demo-project/README.md) 的 AST 骨架提取对比 Demo（GitHub 数据核验截至 `2026-11`：~29.5k ⭐）。

← [返回工具分册总览](../README.md) ｜ 所属流派：[流派 4 · 代码骨架提取流](../../02-codebase-context-compression.md#34-流派四代码骨架提取与全局大纲流零数据库轻量压缩)

---

## 1. 基本信息

- **定位**：将整个代码仓库打包成单个对 AI 高度友好的结构化文件（XML / Markdown / JSON）的事实标准工具，内置基于 **Tree-sitter** 的 `--compress` 智能代码骨架提取模式。
- **官网 / 仓库**：[repomix.com](https://repomix.com) / [yamadashy/repomix](https://github.com/yamadashy/repomix)
- **内置防护与度量**：默认遵守 `.gitignore`，内置 Secretlint 敏感密钥扫描拦截（防止误把 `.env` 或私钥发给大模型），并精确统计每个文件及总产物的 Token 数量。

---

## 2. 核心省流原理：Tree-sitter `--compress` 留什么、删什么？

不加 `--compress` 时，Repomix 只是把目录树和全量源码拼成一个大文件；一旦开启 **`--compress`**，它会调用 Tree-sitter 解析语法树，执行**无损接口语义的「剃肉留骨」**：

| 保留的高价值骨架（Keeps） | 剥离的冗长血肉（Strips） |
| :--- | :--- |
| 目录结构树（Directory Structure） | 函数与方法体内部的具体执行语句 |
| 模块导入与导出（`import` / `export`） | 复杂的 `if / elif / for / while` 分支循环细节 |
| 类、装饰器、接口、结构体、枚举成员与继承关系 | 函数内部的临时局部变量与硬编码计算过程 |
| 函数/方法的完整名称、跨行参数类型注解与返回值签名 | 冗余行内实现注释与空行（配合 `--remove-comments`） |

在业务逻辑复杂的工程中，这种静态骨架化通常能**一次性砍掉 55%～80% 的代码 Token**，让几万行的中小型项目轻松塞进单次对话窗口做全局架构评审、重构方案设计或自动编写 README/接口文档。

---

## 3. 安装与常用 CLI / MCP 用法速查

### 3.1 零安装即用与全局安装

```bash
# 最推荐：无需全局安装，直接在任意仓库根目录用 npx 运行
npx -y repomix --compress

# 或全局安装（npm / Homebrew）
npm install -g repomix
brew install repomix
```

### 3.2 高频 CLI 参数组合

```bash
# 1. 极致瘦身组合：Tree-sitter 骨架压缩 + 移除注释与空行 + 输出为 Markdown 格式
npx -y repomix --compress --remove-comments --remove-empty-lines --style markdown

# 2. 只打包指定子目录或语言，排除测试与静态样本文件
npx -y repomix --compress --include "order_system/**/*.py" --ignore "fixtures/**"

# 3. 不克隆到本地，直接把 GitHub 上的公开仓库骨架化打包成单文件！
npx -y repomix --remote yamadashy/repomix --compress

# 4. 输出格式切换（默认 xml 最适合 Claude 标签解析；markdown 适合人工阅读；json 适合脚本处理）
npx -y repomix --compress --style xml -o repo-skeleton.xml
```

### 3.3 作为 MCP Server 挂载到 Claude Code / Cursor

除了手动导出文件粘贴到网页端 ChatGPT/Claude，Repomix 也内置了 MCP Server 模式，允许本地 Agent 按需对子目录发起压缩打包：

```bash
# 在 Claude Code 中一键注册 Repomix MCP Server
claude mcp add repomix -- npx -y repomix --mcp
```

挂载后，Agent 在需要快速鸟瞰某个陌生模块时，可主动调用 `pack_codebase(directory="...", compress=true, includePatterns="src/**/*.ts")` 获取压缩骨架。

### 3.4 项目级固化配置（`repomix.config.json`）

```json
{
  "output": {
    "filePath": "repomix-skeleton.xml",
    "style": "xml",
    "compress": true,
    "removeComments": true,
    "removeEmptyLines": true
  },
  "ignore": {
    "customPatterns": ["fixtures/**", "**/legacy_*.py"]
  }
}
```

---

## 4. 基于 `demo-project` 的压缩前后对比与能力边界（Demo）

在 [`demo/`](demo/comparison_output.md) 中，我们对 [`../../demo-project/order_system`](../../demo-project/README.md) 运行了确定性 AST 骨架提取模拟对比（`run_demo.sh --verify`）：

- **显著的体积缩减（以 `pricing.py` 为例）**：`PricingStrategy._compute_regional_tax_cents`（33 行）与 `VIPPricingStrategy.compute_discount_cents`（17 行）等共计 50 余行内部税率循环与满减判断分支被全部折叠；整个 `pricing.py` 从 **125 行 / `4,440` 字符** 浓缩为 **21 行 / `871` 字符（单文件压降 `-80.4%`）**，`order_system/` 全包从 `11,858` 字符降至 `2,988` 字符（**整体压降 `-74.8%`**），同时完整保留了跨行构造函数参数、`@dataclass` 装饰器与 `DiscountTier` 枚举成员。
- **必须了解的能力边界（死代码不会自动消失）**：由于静态打包器不做跨文件调用图中心度分析，默认情况下 **`order_system/legacy_unused.py` 的类与方法签名依然会被原样保留在骨架中**（除非在 `ignore` 中手动排除）——这也直观解释了为什么超过几万行的大型仓库在日常改代码时，需要升级到 [CodeGraph](../codegraph/README.md) 或 [Graphify](../graphify/README.md) 按调用图按需拉取。

### 运行本地 Demo 脚本

```bash
# 离线确定性验证（基于 Python AST 提取 demo-project/order_system 完整接口骨架并校验压缩率）
bash agents-and-workflows/context-engineering/tools/repomix/demo/run_demo.sh --verify

# 在隔离临时目录直接调用官方 npx repomix --compress 生成真实 Markdown 骨架包并对比字节数：
bash agents-and-workflows/context-engineering/tools/repomix/demo/run_demo.sh --live
```

详细代码擦除前后逐行对比请查阅：[demo/comparison_output.md](demo/comparison_output.md)。
