# 模式 05：并行分片扇出与多路赛马（Parallel Fan-out & Best-of-N via Git Worktree）

> **一句话核心思想**：利用 `git worktree` 在毫秒级开辟多个共享 `.git` 对象库但拥有**独立文件系统与独立分支**的物理工作区，让多个编码 Agent 真正实现无锁冲突的**水平分片并发（Horizontal Sharding）**或**多方案同台赛马（Best-of-N Arena）**，最后通过确定性测试与独立 Judge 脚本择优合入主干。

---

## 一、 为什么需要“物理目录隔离”的高并发模式？

在模式 04（主从 Sub-agents）中，虽然每个子 Agent 拥有独立的**上下文窗口（Context Isolation）**，但它们如果共享同一个本地源码目录，就只能串行排队修改文件——一旦两个并发进程同时编辑同一个仓库：

1. **未提交半成品互相踩踏**：Agent A 刚改了一半的 `calculator.py` 还没写完括号，Agent B 跑 `unittest` 时就会直接遭遇 `SyntaxError`，误以为是自己的改动引入了语法错误并开始盲目回滚；
2. **Git 索引锁争用（`.git/index.lock`）**：多个进程并发执行 `git add` / `git commit` / `git checkout` 会触发致命锁冲突或分支串台；
3. **复杂逻辑单次命中率瓶颈**：面对边界条件交织的算法或财务规则（如靶场中的 `FEAT-STACK` 互斥券与可叠加券分组择优），单个 Agent 一次推理可能陷入局部贪心误区（例如漏判 `stackable=False` 不可混用，或误用 `float` 浮点除法）。

---

## 二、 并行模式的两种核心工程形态

依托 `git worktree` 提供的物理隔离底座，一线工程中衍生出两种互补的高并发战术：

### 1. 水平分片（Horizontal Sharding / Map-Reduce）

- **适用场景**：**任务同构、规模庞大且修改文件正交（互不重叠）**。典型案例如：
  - 为 20 个历史业务模块批量补齐单元测试；
  - 跨大版本 API / SDK 迁移（将 50 个 Controller 从旧鉴权装饰器迁移到新中间件）；
  - 按子目录拆分 Lint 告警清零或类型注解补全。
- **执行轨迹**：
  1. **Map（分片派发）**：按目录或模块列表切分为 $N$ 个互不相交的分片（Shard），拉起 $N$ 个 `git worktree`（如 `wt-shard-1` ~ `wt-shard-N`），每个 Worker 只允许修改分配给自己的文件集合；
  2. **Verify（局部自检）**：各 Worker 在各自 Worktree 内独立运行单测并提交分支；
  3. **Reduce（顺序汇聚）**：主控脚本将通过测试的分片分支依次 `git merge` 回主干，由于文件边界正交，几乎不会产生合并冲突，端到端耗时近似缩短至 $1/N$。

### 2. 多路赛马（Best-of-N / Arena）

- **适用场景**：**任务耦合度高、算法边界微妙或历史遗留 Bug 极难一次修对**。
- **执行轨迹**：
  1. **Fan-out（同题多发）**：把**同一份需求规范**同时派发给 $N$ 个独立 Worktree（如 `wt-candidate-a`、`wt-candidate-b`、`wt-candidate-c`）。既可以给同一种模型注入**差异化提示词策略**（保守最小改动 vs 重构式实现），也可以直接拉起 **`Claude Code` + `Codex` + `Gemini CLI` 异构模型同台竞技**；
  2. **Arena Judge（独立盲测评分）**：所有候选分支禁止自己宣称“已完成”，统一交由独立的裁判脚本（`judge.py`）或只读 Judge Agent 执行客观评估：
     - **硬门槛（Hard Gate）**：注入隐藏验收测试套件 + 原有回归基线，未 100% 通过者直接淘汰；
     - **软指标（Tie-breaker）**：对比 AST 静态合规检查（如金融场景严禁 `float` 运算、严禁吞异常）与代码净增行数（奥卡姆剃刀：同等正确性下越精炼越不易藏 Bug）；
  3. **Merge & Prune（择优录用与清理）**：仅将排名第一的 Winner 分支 `--no-ff` 合入 `main`，其余落选 Worktree 与临时分支一键销毁，主干历史保持绝对干净。

```mermaid
flowchart TD
    Main["主仓库 main 基线<br>(demo-project 初始提交)"] -->|"git worktree add -b feat/cand-a"| WTA["Worktree A (wt-candidate-a)<br>Worker A 独立分支并发编码"]
    Main -->|"git worktree add -b feat/cand-b"| WTB["Worktree B (wt-candidate-b)<br>Worker B 独立分支并发编码"]
    Main -->|"git worktree add -b feat/cand-c"| WTC["Worktree C (wt-candidate-c)<br>Worker C 独立分支并发编码"]

    subgraph SharedGit["底层共享 .git 对象库 (零拷贝、秒级创建)"]
        WTA
        WTB
        WTC
    end

    WTA --> Judge["独立裁判 demo/judge.py<br>① 6 项隐藏验收测试 + 5 项回归基线<br>② AST 浮点/异常违规扫描<br>③ Git Diff 净增行数精炼度评分"]
    WTB --> Judge
    WTC --> Judge

    Judge -->|"❌ 4/6 挂掉互斥用例：淘汰"| DropA["销毁 wt-candidate-a"]
    Judge -->|"⚠️ 6/6 全过但含 float 且冗长：亚军淘汰"| DropB["销毁 wt-candidate-b"]
    Judge -->|"🏆 6/6 全过 + 零违规 + 最精炼：冠军"| Merge["git merge --no-ff feat/cand-c<br>合入 main 并执行回归校验"]
```

---

## 三、 底层核心机制：为什么必须是 `git worktree` 而非多份 `git clone`？

| 对比维度 | 同目录并发修改 | 多份 `git clone` 拷贝 | **`git worktree add`（推荐）** |
| :--- | :--- | :--- | :--- |
| **磁盘与创建时间** | 0 开销，但**不可用** | 完整复制 `.git/objects`，中型仓库耗时数秒至数分钟、占用数 GB | **共享同一个 `.git` 对象库**，仅检出工作区源文件，毫秒级就绪 |
| **分支与提交可见性** | 共享同一 `HEAD`，直接串台 | 需额外配置 `git fetch/push` 才能把分支拉回主仓 | 所有 Worktree 分支**天然存在于主仓库本地 `refs/heads/*` 中**，立即可 `git merge` |
| **分支防撞保护** | 无保护，互相覆盖 | 无跨目录感知 | Git 原生强制**同一分支不能同时在两个 Worktree 检出**，从根源杜绝双写同一分支 |
| **单测运行时隔离** | 脏文件污染全局 | 完全隔离 | 每个 Worktree 拥有独立工作目录与 `PYTHONPATH`，并发跑测试零干扰 |

---

## 四、 主流编码工具与多 Agent 管理器对照

| 工具 / 框架 | Worktree 并行机制支持方式 | 适用形态 |
| :--- | :--- | :--- |
| **Claude Code** | 原生支持 `claude --worktree <name>`（简写 `-w`），自动在 `.claude/worktrees/<name>` 下创建独立分支工作区；亦可在自定义 Subagent Frontmatter 中声明 `isolation: worktree` | 单机快速拉起隔离任务、Subagent 并行分片 |
| **OpenAI Codex** | Codex 桌面端 / 云端沙盒原生以独立 Worktree / 容器承载每个并行 Task，支持同一需求并发跑多份方案对比 Diff | 异步水平分片与多方案对比（Best-of-N） |
| **多 Agent 调度管理器（ADE）** | 本仓库专门整理了面向终端 Agent 的多路复用与 Worktree 编排工具，详见 **[多 Agent 编码管理工具（Orca / Paseo / herdr）](../../../coding-agents/multi-agent-managers/README.md)**：<br>• **Orca**：自动创建 Git Worktree 隔离环境、可视化审查各 Agent Diff；<br>• **Paseo**：本地 Daemon 托管并行 Worktree 会话并支持 ACP 多工具接入；<br>• **herdr**：Rust 终端多路复用器，实时感知多个并发 Agent 的 `working/blocked/done` 状态 | 日常同时驾驭 3~10 个终端编码实例的开发者 |

> 💡 **分片模式（Horizontal Sharding）最小命令范式参考**：
> ```bash
> # 将多个正交模块分发到各自 Worktree 并发补齐测试，随后顺序合并
> for mod in validator calculator checkout; do
>   git worktree add -b "test/shard-${mod}" "/tmp/wt-${mod}" main
>   (cd "/tmp/wt-${mod}" && claude -p "仅为 coupon_service/${mod}.py 补充边界单测 tests/test_${mod}_shard.py 并 git commit" --allowedTools "Read,Write,Bash") &
> done
> wait
> for mod in validator calculator checkout; do
>   git merge --no-ff "test/shard-${mod}" -m "Merge shard test/${mod}"
>   git worktree remove "/tmp/wt-${mod}"
> done
> ```

---

## 五、 靶场实操演练：3 路 Worktree 赛马攻克 `FEAT-STACK`

本目录下的可执行实验针对共用靶场 [`demo-project`](../../demo-project/README.md) 演示完整的 **Git Worktree 并发赛马 + `judge.py` 盲测评分 + 自动择优合入** 闭环：

- **目标需求**：实现 `FEAT-STACK` 多券叠加与互斥择优规则，同时修复 `RULE-01`（满减等号门槛 `>=`）与 `RULE-02`（折扣不超过商品小计封顶）。
- **三路并发候选实现（`--simulate` 确定性复现）**：
  - **Candidate A（`wt-candidate-a` / `feat/cand-a`）**：陷入贪心误区，把所有满足门槛的优惠券（含 `stackable=False` 互斥券）全部相加，在隐藏验收测试中挂掉 2 项（**4/6，直接淘汰**）；
  - **Candidate B（`wt-candidate-b` / `feat/cand-b`）**：分组逻辑正确，隐藏测试 **6/6 全过**，但代码极度冗长（净增 70+ 行），且在百分比计算中引入 `float(...) / 100.0` 浮点运算与裸异常捕获，被 AST 审计扣分（**屈居亚军，淘汰**）；
  - **Candidate C（`wt-candidate-c` / `feat/cand-c`）**：纯整数美分运算（`// 100`），清晰分离互斥券最大值与可叠加券求和对比，隐藏测试 **6/6 全过**、零合规告警、代码净增仅 10 余行，被 [`demo/judge.py`](demo/judge.py) 评为 **🏆 WINNER** 并自动 `--no-ff` 合入 `main`！

### 运行方式

```bash
# 1. 默认模拟模式（零 API 消耗，毫秒级真实执行 git worktree 并发、盲测打分、合并与清理）
./agents-and-workflows/workflows/patterns/05-parallel-fanout-worktree/demo/run_demo.sh --simulate

# 2. 真实 Agent 赛马模式（需本机安装并登录 claude CLI；若同时装有 codex 可设置 HETERO_CODEX=1 体验异构模型赛马）
./agents-and-workflows/workflows/patterns/05-parallel-fanout-worktree/demo/run_demo.sh --live
```

### 目录文件说明

- [`demo/judge.py`](demo/judge.py)：独立裁判评测器，注入 6 项隐藏验收测试、执行 Python AST 浮点与异常合规扫描、统计 Git 净增行数并输出排行榜。
- [`demo/run_demo.sh`](demo/run_demo.sh)：完整编排脚本（同时支持 `--simulate` 确定性演示与 `--live` 真机多进程并发调用）。
- [`demo/simulation_output.md`](demo/simulation_output.md)：本地实测运行 `./run_demo.sh --simulate` 的真实终端输出快照。
