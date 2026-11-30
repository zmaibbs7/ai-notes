# 模式 05（Parallel Fan-out & Best-of-N Worktree）本地模拟运行快照

以下命令在本地沙盒中真实执行 `git init`、3 路 `git worktree add` 并发编码、`judge.py` 盲测打分以及胜出分支 `git merge --no-ff` 与 Worktree 清理（退出码 `0`）：

```bash
./agents-and-workflows/workflows/patterns/05-parallel-fanout-worktree/demo/run_demo.sh --simulate
```

## 实测终端完整输出

```text
================================================================================
🚀 Pattern 05 Demo: Parallel Fan-out & Best-of-N Arena (mode: --simulate)
📂 Isolated Temp Sandbox : /tmp/wf-p05-JoRS1M
📦 Shared Target Project : <repo>/agents-and-workflows/workflows/demo-project
================================================================================

[Step 1] Baseline repository initialized on branch 'main' (dd2d370).
----------------------------------------------------------------------
Ran 5 tests in 0.000s

OK

[Step 2] Creating 3 isolated Git Worktrees (zero-copy shared .git store)...
/private/tmp/wf-p05-JoRS1M/repo            dd2d370 [main]
/private/tmp/wf-p05-JoRS1M/wt-candidate-a  dd2d370 [feat/cand-a]
/private/tmp/wf-p05-JoRS1M/wt-candidate-b  dd2d370 [feat/cand-b]
/private/tmp/wf-p05-JoRS1M/wt-candidate-c  dd2d370 [feat/cand-c]

[Step 3] Spawning 3 concurrent worker processes across isolated worktrees...
  -> [Worker A | feat/cand-a] Finished in wt-candidate-a (commit 3e7da13)
  -> [Worker B | feat/cand-b] Finished in wt-candidate-b (commit 0f8eba5)
  -> [Worker C | feat/cand-c] Finished in wt-candidate-c (commit a849a49)

[Step 4] Running independent Arena Judge (judge.py) across all 3 worktrees...
==========================================================================================================
🏛️  ARENA JUDGE LEADERBOARD — Hidden Acceptance Suite (6 Cases) + AST Audit + Diff Conciseness
==========================================================================================================
Rank  | Branch (Worktree)              | Hidden  | Base  | Net LOC  | Score  | Audit & Verdict
----------------------------------------------------------------------------------------------------------
#1    | feat/cand-c (wt-candidate-c)   | 6/6     | 5/5   | +20/-15  | 100.0  | 🏆 WINNER — CLEAN_INT_MATH & MINIMAL_DIFF
#2    | feat/cand-b (wt-candidate-b)   | 6/6     | 5/5   | +78/-27  | 68.8   | 🥈 RUNNER-UP — FLOAT_RISK(5); SWALLOWED_EXC(1); VERBOSE(+51 LOC)
#3    | feat/cand-a (wt-candidate-a)   | 4/6     | 5/5   | +9/-18   | 83.3   | ❌ REJECTED — FAILED:test_01_exclusive_coupons_pick_best_single,test_03_exclusive_vs_stackable_group_no_mixing
==========================================================================================================
✅ Selected Winner Branch: feat/cand-c (Score: 100.0/100, Hidden: 6/6, Float Violations: 0)

[Step 5] Merging winning branch 'feat/cand-c' back into 'main' and cleaning up worktrees...
  -> Running post-merge baseline + hidden acceptance suite on 'main'...
----------------------------------------------------------------------
Ran 5 tests in 0.000s

OK
test_01_exclusive_coupons_pick_best_single (hidden_suite.TestHiddenFeatStackArena)
Mutual exclusion: multiple stackable=False coupons must NOT stack; pick highest. ... ok
test_02_stackable_coupons_sum_together (hidden_suite.TestHiddenFeatStackArena)
Stackable pool: multiple stackable=True eligible coupons sum together. ... ok
test_03_exclusive_vs_stackable_group_no_mixing (hidden_suite.TestHiddenFeatStackArena)
FEAT-STACK core rule: cannot mix stackable=False with stackable=True; choose better group. ... ok
test_04_rule01_exact_min_spend_threshold (hidden_suite.TestHiddenFeatStackArena)
RULE-01 boundary: subtotal == min_spend_cents must be eligible (>=). ... ok
test_05_rule02_over_subtotal_discount_cap (hidden_suite.TestHiddenFeatStackArena)
RULE-02 safety cap: stacked discount must never exceed subtotal_cents. ... ok
test_06_empty_and_ineligible_coupon_list (hidden_suite.TestHiddenFeatStackArena)
Edge fallback: empty coupon list or unmet min_spend yields zero discount cleanly. ... ok

----------------------------------------------------------------------
Ran 6 tests in 0.000s

OK

[Step 6] Pruning temporary Git Worktrees and rejected candidate branches...
  -> Active worktrees after cleanup:
/private/tmp/wf-p05-JoRS1M/repo  b9aee91 [main]
  -> Final clean Git commit graph on 'main':
*   b9aee91 (HEAD -> main) Merge winning arena candidate: feat/cand-c
|\  
| * a849a49 feat(cand-c): pure integer FEAT-STACK & RULE-01/02 boundary fix
|/  
* dd2d370 chore: initial demo-project baseline

✅ Pattern 05 Demo completed successfully (exit code 0).
```

## 结果解读

1. **硬门槛过滤（Hard Gate）**：`feat/cand-a` 代码净增最少（甚至删除了注释后净行数更少），使得基础分有 `83.3`，但由于错把 `stackable=False` 的互斥券累加，挂掉 `test_01` 与 `test_03`（`4/6`），直接触发 `❌ REJECTED`，无法参与冠军角逐。
2. **静态合规与简洁度决胜（Tie-breaker）**：`feat/cand-b` 与 `feat/cand-c` 均 `6/6` 通过隐藏测试且 `5/5` 通过回归基线，但 `judge.py` 的 AST 扫描抓出 `cand-b` 存在 5 处浮点运算风险（`FLOAT_RISK(5)`）、1 处裸异常吞没（`SWALLOWED_EXC(1)`）且净增行数高达 `+51 LOC`；`cand-c` 以满分 `100.0` 胜出并自动合入主分支。
