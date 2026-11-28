# RTK 终端噪声折叠前后对比快照（基于 `demo-project`）

> **说明**：以下过滤输出与统计数据由 [`run_demo.sh --verify`](run_demo.sh)（按 RTK 过滤规则编写的本地确定性模拟脚本）针对 `noisy_test_and_git.log` 实时生成。

## 输入样本说明

输入文件：[`../../../demo-project/fixtures/noisy_test_and_git.log`](../../../demo-project/fixtures/noisy_test_and_git.log)  
模拟 Agent 在修复 Bug 期间执行的一条高频组合命令：`git status && pytest -vv`。

---

## 压缩前：原始终端标准输出（`84 行` / `5,200 字符` / `~1,300 Tokens`）

```text
On branch feat/checkout-vip-brackets
Your branch is up to date with 'origin/feat/checkout-vip-brackets'.

Changes not staged for commit:
  (use "git add <file>..." to update what will be committed)
  (use "git restore <file>..." to discard changes in working directory)
	modified:   order_system/pricing.py
	modified:   order_system/service.py
	modified:   tests/test_order_system.py

Untracked files:
  (use "git add <file>..." to include in what will be committed)
	.coverage.ci-runner-01.98121.tmp
	.pytest_cache/README.md
	... (共 5 行缓存垃圾文件)

Downloading test fixtures... [████░░░░░░░░░░░░░░░░]  20% (12.4 MB / 62.0 MB)
Downloading test fixtures... [████████░░░░░░░░░░░░]  40% (24.8 MB / 62.0 MB)
... (共 5 行带 ANSI 转义符的重复进度刷新)

tests/test_order_system.py::OrderSystemTestCase::test_item_subtotal_01 PASSED [  4%]
tests/test_order_system.py::OrderSystemTestCase::test_item_subtotal_02 PASSED [  8%]
... (连续 22 行毫无信息增量的 PASSED 输出)

________________ OrderSystemTestCase.test_vip_cap_sec04 ________________________
/Library/Frameworks/Python.framework/.../unittest/case.py:58: in testPartExecutor
    yield
/Library/Frameworks/Python.framework/.../unittest/case.py:634: in run
    self._callTestMethod(testMethod)
... (重复的 unittest 框架内部栈帧)
tests/test_order_system.py:92: in test_vip_cap_sec04
    self.assertEqual(result.discount_cents, 6000)
E   AssertionError: 7200 != 6000 : SEC-04 cap (60%) violated in VIPPricingStrategy
...
```

---

## 压缩后：语义去噪与堆栈聚焦结果（`6 行` / `642 字符` / `~160 Tokens`，压降 `87.7%`）

```text
git: branch=feat/checkout-vip-brackets | modified(3): order_system/pricing.py, order_system/service.py, tests/test_order_system.py | untracked: 5 cache/build files hidden
pytest: 2 failed, 22 passed in 1.84s (22 PASSED lines & progress bars omitted)
  FAIL OrderSystemTestCase.test_vip_cap_sec04 @ tests/test_order_system.py:92: in test_vip_cap_sec04
    E   AssertionError: 7200 != 6000 : SEC-04 cap (60%) violated in VIPPricingStrategy
  FAIL OrderSystemTestCase.test_black_gold_cap_sec04 @ tests/test_order_system.py:108: in test_black_gold_cap_sec04
    E   AssertionError: 14400 != 12000 : SEC-04 cap (60%) violated in VIPPricingStrategy
```

## 为什么这种压缩对多轮排障收益巨大？

假设 Agent 在一次复杂重构中连续跑了 **15 次测试**：
- **不拦截过滤**：仅测试日志一项就在历史上下文里堆了 `15 × 1,300 = 19,500 Tokens`，且每后续一轮推理都要为前面的旧日志重复付输入费；
- **开启过滤**：15 次测试累计仅占 `~2,400 Tokens`，既省了 **`87.7%` 动态流量**，又让模型的注意力精准锁定在 `tests/test_order_system.py:92` 与 `:108` 的断言报错上。
