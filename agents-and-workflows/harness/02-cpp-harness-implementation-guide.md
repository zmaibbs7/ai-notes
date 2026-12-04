# 02 · C++ 项目 Harness 落地重点、模板取舍与原因说明

> **文档定位**：本文基于 [01 · Learn Harness Engineering 课程完整精读](01-learn-harness-engineering.md) 的通用模板体系，结合**“单日原子性功能开发”**工作准则，并以典型的 **C++ 机器人中台项目**（包含硬件抽象、总线通信、实时控制环、业务调度与仿真测试）为例，系统说明 Harness 各文件的取舍依据、落地重点、易错点沉淀位置以及多 Agent 工具的统一入口方案。
>
> **记录性质**：工程落地实践与仓库治理架构设计指南（面向真实 C++ 项目的 Harness 剪裁与演进方案）。

---

## 目录导航

- [一、前置前提：单日原子开发场景下，通用模板为何要剪裁？](#一前置前提单日原子开发场景下通用模板为何要剪裁)
- [二、核心文件逐项拆解：作用、常见误区与 C++ 落地做法](#二核心文件逐项拆解作用常见误区与-c-落地做法)
  - [2.1 `AGENTS.md`：短入口路由器（而非巨型说明书）](#21-agentsmd短入口路由器而非巨型说明书)
  - [2.2 `init.sh`：为什么不能只在 `AGENTS.md` 里写 `make build`？](#22-initsh为什么不能只在-agentsmd-里写-make-build)
  - [2.3 `clean-state-checklist.md`：单/多 Agent 统一的收尾清洁门禁](#23-clean-state-checklistmd单多-agent-统一的收尾清洁门禁)
  - [2.4 `evaluator-rubric.md`：Harness 持续进化的“诊断反馈飞轮”](#24-evaluator-rubricmdharness-持续进化的诊断反馈飞轮)
  - [2.5 `claude-progress.md` → 任务级临时状态黑板（`workpad.md`）](#25-claude-progressmd--任务级临时状态黑板workpadmd)
- [三、模块易错点与特殊逻辑记在哪里？（四层落盘体系）](#三模块易错点与特殊逻辑记在哪里四层落盘体系)
- [四、多 Agent 工具共存：为什么不用 `README.md` 当统一入口？](#四多-agent-工具共存为什么不用-readmemd-当统一入口)
- [五、落地参考：C++ 机器人中台精简 Harness 目录骨架与起步顺序](#五落地参考c-机器人中台精简-harness-目录骨架与起步顺序)

---

## 一、前置前提：单日原子开发场景下，通用模板为何要剪裁？

原课程基础模板包（`docs/zh/resources/templates/`，共 9 个文件）的核心假设是：**一个复杂大功能要拆成多天、跨多个独立会话连续接力完成**。因此它配备了大量用于“跨天续命”的状态与交接文件。

但在实际工程中，如果团队遵循**原子性开发准则**——每天交付一个独立或相对独立的功能，当日完成并合入主干（如果需求一天做不完，优先拆小需求，而不是硬拉成跨周半成品）——就需要对 9 个模板文件做明确剪裁：

| 通用模板文件 | 原始设计目的 | 单日原子开发场景下的取舍 | 核心原因 |
| :--- | :--- | :--- | :--- |
| **`AGENTS.md`** | 通用 Agent 根操作手册与路由入口 | **必需（唯一正文）** | 所有工具的入口地图、全局硬红线与完成定义（DoD）承载地。 |
| **`CLAUDE.md`** | Claude Code 根入口 | **薄适配层（1 行引用或软链）** | 绝不复制维护两份正文，仅指向 `AGENTS.md`（详见第四章）。 |
| **`init.sh`** | 一键环境就绪与基线健康自检 | **必需（可用 `make preflight` 替代）** | 与任务拆不拆天无关，解决的是“开工前确认基线健康 + 固化复杂 C++ 环境初始化”。 |
| **`clean-state-checklist.md`** | 会话提交前清洁状态检查门禁 | **必需（可精简或置底 `AGENTS.md`）** | 无论单 Agent 还是多 Sub-agent 协作，收尾都必须防半成品、防假通过、防破窗。 |
| **`evaluator-rubric.md`** | 独立评审的量化挑刺量表 | **强烈推荐（持续迭代核心）** | 应对模型更迭与高频出错点，驱动“发现问题 → 升级检查 → 沉淀文档”的进化闭环。 |
| **`claude-progress.md`** | 跨天/跨多会话的常驻进度台账 | **改造为任务级临时状态板** | 单日复杂任务仍会有长上下文重置与多 Sub-agent 状态共享需求，但不应长期污染 Git 主干。 |
| **`feature_list.json`** | 机器可读的 `WIP=1` 功能清单状态机 | **大多不需要（按需可选）** | 原子开发准则本身已约束每次只做一个功能；若任务清单已有 Issue/PR 系统管理则属重复维护。 |
| **`session-handoff.md`** | 中途被迫中断的长会话交接单 | **不需要** | 单日原子闭环下进度与边界说明直接写入 Commit Message / PR 描述即可；真超单日应拆小任务。 |
| **`quality-document.md`** | 跨阶段追踪模块健康度的 `A/B/C/D` 资产表 | **初期不需要** | 属于长期技术债排优与 Harness 消融实验工具，团队进入中长期演进阶段后再引入。 |

> **核心纠偏**：原子性开发可以省掉“跨天续命文件”，但**绝对不能省掉单次会话内的“开工体检（`init.sh`）→ 独立验证与评审（`evaluator-rubric.md`）→ 收尾清洁（`clean-state-checklist.md`）”闭环**。

---

## 二、核心文件逐项拆解：作用、常见误区与 C++ 落地做法

以下统一假设一个典型的 **C++ 机器人中台仓库**：
- **技术栈**：C++20 / CMake 3.28 / ROS2 Humble / CycloneDDS / Catch2 / Clang-Tidy
- **分层架构**：`common/ → hal/ → transport/ → motion_control/ → orchestrator/` + `sim/`（仿真测试）

### 2.1 `AGENTS.md`：短入口路由器（而非巨型说明书）

#### 为什么必须短？
受限于 LLM 长上下文的 **“中间迷失效应（Lost in the Middle）”** 与 **指令信噪比（SNR）** 约束（详见 [01 · L04](01-learn-harness-engineering.md#第-04-讲l04把指令拆分到不同文件里)），超过 300–600 行的巨型指令不仅浪费 Token，还会让埋在中间的安全红线被模型静默忽略。根 `AGENTS.md` 应严格控制在 **50–150 行**，遵循**首尾高优编排**（硬红线放开头，DoD 与收尾动作放末尾）。

#### 应该包含的 5 类核心内容
1. **项目定位与核心场景**（1–2 句话讲清系统是什么）；
2. **具体技术栈与精确版本号**（避免模型混用 C++17/20 特性或错用 ROS1/ROS2 API）；
3. **高层分层架构与全仓硬红线（≤10–15 条）**——只写依赖方向和全局不变量，**不写模块内部细节**；
4. **按需文档路由表**（带明确触发条件：“改什么模块 → 必读哪份文档”）；
5. **启动/验证入口、完成定义（DoD）与统一收尾动作**（更新文档、过清洁检查）。

#### C++ 机器人中台 `AGENTS.md` 示例骨架

```markdown
## 1. 系统定位与技术栈
机器人实时控制与调度中台：C++20 / CMake 3.28 / GCC 12 / ROS2 Humble / CycloneDDS / Catch2。

## 2. 分层架构与全局硬红线（严禁违反）
严格单向依赖：common/ → hal/ → transport/ → motion_control/ → orchestrator/（禁止反向 include）
- 1kHz 实时控制路径严禁堆分配（new/malloc/std::vector 动态扩容）及阻塞锁
- 时间差计算一律使用 std::chrono::steady_clock，禁止 system_clock
- 内部物理量统一 SI 国际单位（米、弧度、秒），外部协议边界显式转换

## 3. 按需阅读路由（触发即必读）
- 修改实时运动控制与控制环 → 必读 `src/motion_control/AGENTS.md`
- 修改 CAN/关节电机硬件驱动 → 必读 `src/hal/can/AGENTS.md`
- 修改 DDS 通信协议与 IDL → 必读 `docs/dds-qos-and-idl.md`
- 涉及跨模块线程模型或历史选型 → 必读 `docs/realtime-threading.md` 与 `docs/DECISIONS.md`

## 4. 开工体检与验证命令
- 开工基线自检：`./init.sh`（或 `make preflight`）
- 提交前全量验证：`make format-check && make lint && make build && make test`

## 5. 完成定义（DoD）与收尾动作
1. 所有新增与存量单测、仿真关键路径测试全绿，严禁放宽断言容差或注释测试；
2. 逐项通过 `.harness/clean-state-checklist.md` 检查；
3. 涉及接口、协议或模块边界约束变更时，必须在同一 Commit 内同步更新对应模块文档。
```

---

### 2.2 `init.sh`：为什么不能只在 `AGENTS.md` 里写 `make build`？

#### 常见误区
> “每次提交前要跑 `make format`、`make build`，直接写在 `AGENTS.md` 里不就行了吗？为什么还要多一个 `init.sh`？”

#### 两个核心原因（在 C++ 机器人项目里尤其关键）

1. **执行时机不同：`make build` 是收尾验证，`init.sh` 是“开工前环境就绪 + 基线体检”**
   - Agent 刚启动会话或刚切出新 `git worktree` 时，第一件事不是写代码，而是确认：**依赖与工具链齐全吗？主干基线本来是绿的吗？**
   - 如果主干代码因为上游改了 `.proto`/IDL 本来就编译不过，没跑基线检查的话，Agent 会白写一小时代码并在报错里原地打转，误以为是自己改坏的。基线若已红，规则要求**先修基线再做新功能**。
2. **载体可靠性不同：把“文档里的文字”升级为“确定性的可执行代码”**
   - C++ 机器人中台的环境链路远比普通 Web 项目复杂：往往涉及 `source /opt/ros/humble/setup.bash`、校验 GCC/Clang 版本与 Conan/vcpkg 依赖、注入 `CYCLONEDDS_URI`、生成 Protobuf/IDL 源码、选择正确的 CMake Preset（Debug vs Release/ASan），以及跑一遍最快的核心基线单测。
   - 若把这些零碎命令散写在文档里让 Agent 手敲，极易出现漏 `source`、混用构建目录、或遇到缓存错就盲目 `rm -rf build/` 的问题。封装成顶部带 `set -euo pipefail` 的幂等脚本后，Agent 只需跑一个黑盒单入口，且**文档不会与实际环境命令漂移**。

> **实用取舍**：如果项目已通过 DevContainer / Docker 锁死了底层环境，且 `Makefile` 中已经封装了完整的 `make preflight`（一键完成环境校验 + codegen + 快速基线编译与核心单测，且默认不阻塞终端），那么 **`make preflight` 本质上就承担了 `init.sh` 的职责**，无需为了套模板再强行多包一层 shell 文件。核心在于“拥有一键开工体检入口”，不拘泥于文件名。

---

### 2.3 `clean-state-checklist.md`：单/多 Agent 统一的收尾清洁门禁

#### 为什么必须保留？
Agent 天生存在两个系统性缺陷：**过度自信导致的提前宣告完成**，以及**极强的环境模仿性（破窗效应）**——仓库里只要残留一次临时脏代码或绕过的测试，后续会话就会成倍复制。在主 Agent 调度多个 Sub-agent 分工完成后，更需要一份客观、统一的收尾门禁做最终合入把关。

#### C++ 机器人中台收尾清洁核心核查项
- **构建与静态分析清洁**：`clang-format`、`clang-tidy` 零新增告警，目标 Preset（含 ASan/TSan）编译零错误。
- **验证真实无作弊**：新增和存量单测/仿真用例全绿；没有为了过测临时放大 `EXPECT_NEAR` 容差、拉长 timeout 或注释原有断言。
- **调试与运行态垃圾清零**：清理临时添加的 `std::cout` / `SPDLOG_DEBUG`、未跟踪的 `.mcap`/`.bag` 录包文件、`core.*` dump 文件，以及后台残留的 mock 仿真进程（防止继续占用 DDS 端口导致下轮测试失败）。
- **文档与代码同 Commit 演进**：修改了状态机、IDL、硬件参数或踩出新坑后，已同步更新就近文档。

> **落地建议**：若检查项精简到 5–6 条，可直接写在 `AGENTS.md` 最末尾（利用首尾高注意力特性）；若需要被主 Agent 及多个 Sub-agent 在收尾阶段逐项打勾汇报，独立存为 `.harness/clean-state-checklist.md` 并在 `AGENTS.md` 中强制引用。

---

### 2.4 `evaluator-rubric.md`：Harness 持续进化的“诊断反馈飞轮”

#### 为什么它极其重要？
随着基座模型更迭和业务复杂度上升，Agent 往往会在某些特定位置反复犯错。很多时候不是模型不够聪明，而是 Harness 缺乏针对性的评估视角把问题揪出来。因此，**持续维护 `evaluator-rubric.md`、用它发现高频根因、再倒推回写规范文档**，是让 Harness 越用越准的核心引擎。

#### 关键升级：审查反馈的两层分流（Review Feedback Promotion）
在踩坑后不要把所有条目都堆进 Rubric 或文档，而应按**“能否机械拦截”**做两层分流（详见 [01 · L10](01-learn-harness-engineering.md#第-10-讲l10跑通完整流程才算真正验证)）：

```text
发现 Agent 反复踩坑
  └─ 追问：能否通过编译器 / 静态检查 / 测试机械拦截？
       ├─ 能 ──► 升级为自动化门禁（clang-tidy / 依赖守卫脚本 / ASan+TSan / 回归单测）
       │         优势：零 Token 成本、100% 确定性拦截、犯错一次永久免疫
       └─ 不能（涉及语义、架构权衡、物理/并发边界）
            ──► 写入 evaluator-rubric.md（交由独立 Checker 重点核查）
                + 同步沉淀到对应模块的就近文档（让 Coding Agent 事前避坑）
```

#### C++ 机器人中台两层分流实例

| 归类 | C++ 机器人中台高频缺陷实例 | 推荐落地方式 |
| :--- | :--- | :--- |
| **机械可检层**<br>*(升级为工具硬拦截)* | 实时路径调用 `new`/`malloc`、跨层反向 `#include`（如 `hal/` 引用 `orchestrator/`）、内存越界与数据竞争、`system_clock` 误用 | 实时内存分配检测 Hook、30 行 Python/CMake 头文件依赖守卫（报错按 `ERROR + WHY + FIX` 三段式输出）、CI 开启 ASan/TSan、`clang-tidy` 自定义规则 |
| **语义评审层**<br>*(留在 `evaluator-rubric.md`)* | ① **安全状态机竞态**：急停（E-Stop）触发与传感器断连并发时是否可能卡死或下发异常力矩；<br>② **虚假测试**：Mock 仿真是否把核心运动学逆解或坐标变换（TF/四元数）本身也 Mock 掉了；<br>③ **隐式并发风险**：多个 DDS 回调线程与实时控制线程共享状态时是否存在锁序死锁或优先级反转；<br>④ **物理边界保护**：是否处理除零、角度跳变（$-\pi \leftrightarrow +\pi$ wrap-around）与执行器限幅 | 写入 `evaluator-rubric.md` 量化打分表，由**独立上下文的 Review Sub-agent（Checker）**逐项审查 |

#### 使用 Rubric 的两条铁律
1. **严禁写代码的同一上下文自评**：Anthropic 实证表明，同一模型在同一会话内自评会系统性放水（“老好人偏差”）。应由独立只读 Checker 拿着 Rubric 核查，并强制要求每条问题输出 **`文件:行号 + 复现/代码证据 + 严重级别`**。
2. **随模型升级定期做“消融减法”**：每当切换更强的新模型时，检查 Rubric 中哪些低级错误模型已不再犯，果断删减冗余条款，防止评审表膨胀成新的噪音源。

---

### 2.5 `claude-progress.md` → 任务级临时状态黑板（`workpad.md`）

#### 为什么单日原子开发仍需要“面向 Agent 的状态文件”？
即便不跨天开发，C++ 机器人中台的单日任务也常常具备两个特征：
1. **上下文快速膨胀**：排查驱动、阅读协议源码、拉起多次编译和仿真日志后，单次会话上下文很容易超过 60%（此时继续硬撑容易诱发模型“上下文焦虑”，草率糊弄收尾，需要存盘并开全新会话重置）。
2. **多 Sub-agent 协作接力**：例如 Research Sub-agent 摸清 `src/hal/can/` 的报文帧结构与字节序细节 → Coding Sub-agent 修改驱动和状态机 → Tester Sub-agent 跑仿真压测。没有共享状态文件时，下游 Agent 必须重读数千行驱动源码才能重建认知。

#### 与原模板的关键区别：生命周期隔离
- **跨天大项目**：使用仓库常驻的 `PROGRESS.md` / `claude-progress.md` 追踪长期里程碑。
- **单日原子开发**：改用**任务级临时状态黑板**（如 `.harness/workpad.md`，加入 `.gitignore` 或在任务完成 Commit 前清理/归档）。
- **定位清晰**：这是**给 Agent（主 Agent + Sub-agent + 重置后的新会话）读写的机器协作黑板**，不是给人看的工作周报；只记录“已验证的模块事实、已完成子步骤、已排除的错误假设、当前阻塞点与下一步动作”，任务结束即焚，不向 Git 主干堆积过期草稿。

---

## 三、模块易错点与特殊逻辑记在哪里？（四层落盘体系）

当通过 `evaluator-rubric.md` 或日常开发反复发现**“某个模块极易出错”或“某处逻辑非常特殊”**时，最忌讳的做法是一踩坑就往根 `AGENTS.md` 里追加一句话。

遵循 [L03 知识靠近代码（Proximity）](01-learn-harness-engineering.md#第-03-讲l03让代码仓库成为唯一的事实来源) 与 [L04 渐进式信息披露](01-learn-harness-engineering.md#第-04-讲l04把指令拆分到不同文件里) 原则，应按**影响半径由小到大**分成四层精准落盘：

| 层级 | 问题的影响半径 | 落盘位置 | 为什么放这里 | C++ 机器人中台具体例子 |
| :--- | :--- | :--- | :--- | :--- |
| **第 1 层** | 单函数 / 局部算法坑点 | **源码注释（重点写 WHY）+ `static_assert` / 回归单测** | 离代码物理距离最近，永不脱节；测试把坑永久锁死。 | 在 PID 微分项上方注释说明“为何用 `steady_clock` 防 NTP 对时回跳”，并补一个时钟回跳单测。 |
| **第 2 层**<br>*(最核心)* | 单模块特有的雷区、硬件怪癖与验证约定 | **模块目录内就近文件：`src/<module>/AGENTS.md`** | 改日志模块时不加载运动控制的坑，指令信噪比最高；改该模块代码时可在同一 Commit 顺手维护。 | `src/hal/can/AGENTS.md` 记录：某型号关节电机固件 CAN ID 为大端字节序、上电必须先发 `0x01` 清故障码再使能、本地模拟器无法复现总线丢帧。<br>`src/motion_control/AGENTS.md` 记录：右手系 FLU 约定、1kHz 控制环禁堆分配、改控制律必跑 `sim_step_response_test`。 |
| **第 3 层** | 跨模块的专项设计约束与历史权衡 | **`docs/` 专题文档 + `docs/DECISIONS.md`** | 防止后续 Agent 只看到代码“是什么”而不知“为什么”，误把深思熟虑的折中当“坏代码”重构破坏。 | `docs/realtime-threading.md`（全中台线程优先级与锁顺序规范）；<br>`docs/DECISIONS.md`（记录为何底盘状态同步采用共享内存并否决 gRPC，以及当时实测延迟数据）。 |
| **第 4 层**<br>*(严格克制)* | 全仓库所有模块无一例外必须遵守的红线 | **根 `AGENTS.md`（严格 ≤10–15 条）** | 只有全局铁律才值得占据每次会话的固定上下文预算。 | 单向分层依赖禁反向引用、实时路径禁堆分配、统一 SI 单位。 |

> **串联方式**：第 2 层与第 3 层的所有文档，都只需在根 `AGENTS.md` 的**按需阅读路由表**中挂一行触发条件（如 `修改 CAN 驱动 → 必读 src/hal/can/AGENTS.md`），即可在零冗余的前提下确保 Agent 触达对应模块时必定加载。

---

## 四、多 Agent 工具共存：为什么不用 `README.md` 当统一入口？

在实际开发中，团队可能同时使用 **Codex、Claude Code、DeepSeek Harness（DSH）、Pi、Cursor** 等多种工具，而它们的默认入口文件名并不一致。

**核心原则完全正确：绝不维护多份内容重复的正文，必须坚持单一事实来源（Single Source of Truth）。** 但具体落地时，**不应以 `README.md` 作为统一正文，而应以 `AGENTS.md` 作为唯一正文，再通过零重复的薄适配层兼容其他工具。**

### 4.1 为什么不建议直接用 `README.md`？

1. **工具原生自动发现机制不认 `README.md`**：
   - **Codex、Pi、Cursor、GitHub Copilot、OpenCode** 等主流工具已事实收敛到默认自动加载 **`AGENTS.md`**；
   - **Claude Code** 默认自动加载 **`CLAUDE.md`**；
   - **DSH（DeepSeek Harness）** 采用插件化注入，通过配置指定加载路径；
   - 若把规则全放 `README.md`，所有工具开新会话时均不会自动注入，必须依赖人工反复口头提示，违背 Harness 自动护航初衷。
2. **受众冲突，严重拉低信噪比**：
   - `README.md` 面向**人类开发者**（背景介绍、架构宣传图、快速上手、部署指南、FAQ、License）；
   - `AGENTS.md` 面向**AI 执行器**（约束红线、路由表、验证门禁、DoD）。两者混写既损害人类可读性，又会稀释 Agent 对关键红线的注意力。

### 4.2 两种零重复统一方案（以 `AGENTS.md` 为唯一正文）

| 适配方案 | 具体做法 | 优点 | 注意事项与适用团队 |
| :--- | :--- | :--- | :--- |
| **方案 A：1 行薄引用**<br>*(通用最推荐)* | 正文全写 `AGENTS.md`；<br>`CLAUDE.md` 仅写 1 行：`@AGENTS.md`（Claude Code 原生支持 `@` 语法自动内联展开）；<br>DSH 插件配置直接指向 `AGENTS.md`。 | ① 100% 跨平台（Windows/macOS/Linux 无 Git 坑）；<br>② 如需补充 2–3 行 Claude Code 专属指令（如特定 Hooks/Subagent 约定），可直接追加在 `@AGENTS.md` 下方，公共正文仍零重复。 | 几乎适用于所有团队，推荐默认采用。 |
| **方案 B：Git 符号链接**<br>*(纯 Unix 团队极简方案)* | 执行 `ln -s AGENTS.md CLAUDE.md`（模块子目录如 `src/motion_control/CLAUDE.md -> AGENTS.md` 同理）；<br>DSH 插件配置指向 `AGENTS.md`。 | 文件系统层面就是同一份文件，连 1 行包装都省去。 | Windows 默认 `core.symlinks = false` 会将软链检出为纯文本。**仅推荐全员 Ubuntu（ROS2 开发机）/ macOS 的纯 C++ 团队使用。** |

### 4.3 入口文件最终职责分工

| 文件 | 目标受众 | 核心内容 | 是否维护独立正文 |
| :--- | :--- | :--- | :--- |
| **`README.md`** | 人类开发者 | 项目愿景、快速上手、开发环境搭建教程、目录概览 | 是（面向人） |
| **`AGENTS.md`** | 所有 AI Agent | 定位、技术栈版本、分层红线、按需路由表、验证入口、DoD | **是（唯一 Agent 规范正文）** |
| **`CLAUDE.md`** | Claude Code | 仅 1 行 `@AGENTS.md`（或软链至 `AGENTS.md`） | **否（仅作薄指针）** |
| **DSH 插件配置** | DeepSeek Harness | 上下文加载路径指向 `AGENTS.md` | **否（配置引用）** |

---

## 五、落地参考：C++ 机器人中台精简 Harness 目录骨架与起步顺序

### 5.1 推荐目录骨架

```text
robot-platform/
├── README.md                        # 给人看：项目简介与人工上手指南
├── AGENTS.md                        # 给所有 Agent 看的唯一总入口（50–150 行）
├── CLAUDE.md                        # 仅 1 行 `@AGENTS.md`（或软链到 AGENTS.md）
├── init.sh                          # 开工体检脚本（或直接复用 Makefile 的 preflight 目标）
├── .harness/
│   ├── clean-state-checklist.md     # 单 Agent / 多 Sub-agent 合并前的统一收尾清洁门禁
│   ├── evaluator-rubric.md          # 独立 Review Sub-agent 的量化挑刺量表（持续迭代与消融）
│   ├── arch-check.py                # 机械化架构守卫（检查分层 include 方向，输出 ERROR/WHY/FIX）
│   └── workpad.md                   # （.gitignore）单日复杂任务 / 多 Sub-agent 临时共享状态黑板
├── docs/
│   ├── DECISIONS.md                 # 架构决策日志（记录 WHY 与否决方案，防后人误改）
│   ├── realtime-threading.md        # 跨模块专题：实时线程优先级、无锁通信与安全边界
│   └── dds-qos-and-idl.md           # 跨模块专题：CycloneDDS QoS 约定与协议演进规范
└── src/
    ├── common/
    ├── hal/
    │   └── can/
    │       ├── AGENTS.md            # 就近沉淀 CAN 驱动的字节序、硬件时序与仿真盲区
    │       └── ...
    ├── transport/
    ├── motion_control/
    │   ├── AGENTS.md                # 就近沉淀 1kHz 实时环红线、坐标系约定与阶跃响应仿真入口
    │   └── ...
    └── orchestrator/
```

### 5.2 渐进式落地顺序（避免第一天过度设计）

1. **第 1 步（立竿见影）**：建好短版根 `AGENTS.md`（+ 1 行 `CLAUDE.md`）与一键开工体检 `init.sh`（或 `make preflight`），确保新会话能自动读规范、一键验证基线。
2. **第 2 步（守住交付底线）**：补齐 `.harness/clean-state-checklist.md`，强制所有任务在提交前过一遍构建、静态检查、测试真实性与垃圾清理门禁。
3. **第 3 步（建立防复发飞轮）**：开启独立 Review Sub-agent 并落地 `.harness/evaluator-rubric.md`；每次踩到重复坑，**能机械拦截的进 `clang-tidy`/守卫脚本/回归单测，不能机械拦截的进 Rubric + 对应模块 `src/<module>/AGENTS.md`**。
4. **第 4 步（应对复杂单日任务与长期演进）**：当单日任务出现长上下文或 Sub-agent 协作时启用临时 `.harness/workpad.md`；每逢基座模型大版本升级时，对 `AGENTS.md` 和 `evaluator-rubric.md` 做一次消融减法，删掉已过时的冗余约束。
