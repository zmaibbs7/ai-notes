#!/usr/bin/env python3
"""Independent Arena Judge for Pattern 05 (Parallel Fan-out & Best-of-N Worktrees).

Evaluates multiple git worktree candidates on:
  1. Hidden Acceptance Test Suite (6 edge cases covering FEAT-STACK, RULE-01, RULE-02)
     + Baseline Regression Suite (5 existing unit tests) -> Hard Gate
  2. Static AST Financial & Hygiene Audit (flags float arithmetic & bare/swallowed exceptions)
  3. Code Conciseness (net added lines in coupon_service/ relative to base branch)
"""

from __future__ import annotations

import argparse
import ast
import json
import os
import subprocess
import sys
import tempfile
from dataclasses import dataclass
from pathlib import Path


HIDDEN_ACCEPTANCE_TEST_SOURCE = '''"""Hidden acceptance test suite injected by judge.py."""

import unittest
from coupon_service.models import CartItem, Coupon
from coupon_service.checkout import CheckoutEngine


class TestHiddenFeatStackArena(unittest.TestCase):
    def setUp(self) -> None:
        self.engine = CheckoutEngine()

    def test_01_exclusive_coupons_pick_best_single(self) -> None:
        """Mutual exclusion: multiple stackable=False coupons must NOT stack; pick highest."""
        items = [CartItem(sku="PRO-1", name="Pro Suite", unit_price_cents=10000, quantity=1)]
        coupons = [
            Coupon(code="EXCL_1500", kind="fixed_cents", value=1500, min_spend_cents=5000, stackable=False),
            Coupon(code="EXCL_25PCT", kind="percent", value=25, min_spend_cents=8000, stackable=False),
        ]
        summary = self.engine.checkout(items, coupons)
        self.assertEqual(summary.discount_cents, 2500)
        self.assertEqual(summary.applied_codes, ["EXCL_25PCT"])

    def test_02_stackable_coupons_sum_together(self) -> None:
        """Stackable pool: multiple stackable=True eligible coupons sum together."""
        items = [CartItem(sku="PRO-1", name="Pro Suite", unit_price_cents=10000, quantity=1)]
        coupons = [
            Coupon(code="STK_500", kind="fixed_cents", value=500, min_spend_cents=2000, stackable=True),
            Coupon(code="STK_10PCT", kind="percent", value=10, min_spend_cents=2000, stackable=True),
        ]
        summary = self.engine.checkout(items, coupons)
        self.assertEqual(summary.discount_cents, 1500)
        self.assertEqual(set(summary.applied_codes), {"STK_500", "STK_10PCT"})
        self.assertEqual(len(summary.applied_codes), 2)

    def test_03_exclusive_vs_stackable_group_no_mixing(self) -> None:
        """FEAT-STACK core rule: cannot mix stackable=False with stackable=True; choose better group."""
        items = [CartItem(sku="PRO-1", name="Pro Suite", unit_price_cents=10000, quantity=1)]
        coupons = [
            Coupon(code="VIP_3000", kind="fixed_cents", value=3000, min_spend_cents=5000, stackable=False),
            Coupon(code="STK_800", kind="fixed_cents", value=800, min_spend_cents=1000, stackable=True),
            Coupon(code="STK_10PCT", kind="percent", value=10, min_spend_cents=1000, stackable=True),
        ]
        summary = self.engine.checkout(items, coupons)
        self.assertEqual(summary.discount_cents, 3000)
        self.assertEqual(summary.applied_codes, ["VIP_3000"])

    def test_04_rule01_exact_min_spend_threshold(self) -> None:
        """RULE-01 boundary: subtotal == min_spend_cents must be eligible (>=)."""
        items = [CartItem(sku="BOOK-2", name="Architecture Guide", unit_price_cents=2500, quantity=2)]
        coupons = [Coupon(code="EXACT50", kind="fixed_cents", value=600, min_spend_cents=5000, stackable=False)]
        summary = self.engine.checkout(items, coupons)
        self.assertEqual(summary.discount_cents, 600)
        self.assertEqual(summary.applied_codes, ["EXACT50"])

    def test_05_rule02_over_subtotal_discount_cap(self) -> None:
        """RULE-02 safety cap: stacked discount must never exceed subtotal_cents."""
        items = [CartItem(sku="MUG-1", name="Dev Mug", unit_price_cents=2000, quantity=1)]
        coupons = [
            Coupon(code="STK_1500", kind="fixed_cents", value=1500, min_spend_cents=0, stackable=True),
            Coupon(code="STK_1200", kind="fixed_cents", value=1200, min_spend_cents=0, stackable=True),
        ]
        summary = self.engine.checkout(items, coupons)
        self.assertEqual(summary.discount_cents, 2000)
        self.assertEqual(summary.total_cents, summary.shipping_cents)
        self.assertGreaterEqual(summary.total_cents, 0)

    def test_06_empty_and_ineligible_coupon_list(self) -> None:
        """Edge fallback: empty coupon list or unmet min_spend yields zero discount cleanly."""
        items = [CartItem(sku="PEN-1", name="Pen", unit_price_cents=1500, quantity=2)]
        empty_summary = self.engine.checkout(items, [])
        self.assertEqual(empty_summary.discount_cents, 0)
        self.assertEqual(empty_summary.applied_codes, [])

        high_coupon = Coupon(code="HIGH99", kind="fixed_cents", value=1000, min_spend_cents=9900, stackable=True)
        unmet_summary = self.engine.checkout(items, [high_coupon])
        self.assertEqual(unmet_summary.discount_cents, 0)
        self.assertEqual(unmet_summary.applied_codes, [])


if __name__ == "__main__":
    unittest.main()
'''


RUNNER_SNIPPET = """
import json, sys, unittest

suite = unittest.defaultTestLoader.loadTestsFromName(sys.argv[1])
result = unittest.TextTestRunner(stream=open('/dev/null', 'w'), verbosity=0).run(suite)
failed_names = [t.id().split('.')[-1] for t, _ in (result.failures + result.errors)]
print(json.dumps({
    "ran": result.testsRun,
    "passed": result.testsRun - len(result.failures) - len(result.errors),
    "failed_names": failed_names,
}))
"""


@dataclass
class CandidateReport:
    worktree_name: str
    worktree_path: str
    branch: str
    hidden_passed: int
    hidden_total: int
    failed_tests: list[str]
    baseline_passed: int
    baseline_total: int
    added_lines: int
    deleted_lines: int
    net_lines: int
    float_violations: int
    exception_smells: int
    qualified: bool
    score: float
    notes: str


def run_git(cwd: Path, *args: str) -> str:
    proc = subprocess.run(
        ["git", *args],
        cwd=str(cwd),
        capture_output=True,
        text=True,
        check=True,
    )
    return proc.stdout.strip()


def run_unittest_module(worktree: Path, module_name: str) -> tuple[int, int, list[str]]:
    env = os.environ.copy()
    env["PYTHONPATH"] = str(worktree)
    env["PYTHONDONTWRITEBYTECODE"] = "1"
    proc = subprocess.run(
        [sys.executable, "-B", "-c", RUNNER_SNIPPET, module_name],
        cwd=str(worktree),
        env=env,
        capture_output=True,
        text=True,
    )
    if proc.returncode != 0 or not proc.stdout.strip():
        fallback_total = 5 if module_name.endswith("test_checkout") else 6
        return 0, fallback_total, ["IMPORT_OR_SYNTAX_ERROR"]
    data = json.loads(proc.stdout.strip().splitlines()[-1])
    return int(data["passed"]), int(data["ran"]), list(data["failed_names"])


def audit_ast_hygiene(worktree: Path) -> tuple[int, int]:
    """Scan coupon_service/*.py for floating-point violations and swallowed exceptions."""
    float_hits = 0
    exc_smells = 0
    pkg_dir = worktree / "coupon_service"
    for py_file in sorted(pkg_dir.glob("*.py")):
        tree = ast.parse(py_file.read_text(encoding="utf-8"), filename=str(py_file))
        for node in ast.walk(tree):
            if isinstance(node, ast.BinOp) and isinstance(node.op, ast.Div):
                float_hits += 1
            elif isinstance(node, ast.Call) and isinstance(node.func, ast.Name) and node.func.id == "float":
                float_hits += 1
            elif isinstance(node, ast.Constant) and isinstance(node.value, float):
                float_hits += 1
            elif isinstance(node, ast.ExceptHandler):
                if node.type is None:
                    exc_smells += 1
                elif len(node.body) == 1 and isinstance(node.body[0], ast.Pass):
                    exc_smells += 1
    return float_hits, exc_smells


def measure_diff_lines(worktree: Path, base_ref: str) -> tuple[int, int]:
    out = run_git(worktree, "diff", "--numstat", f"{base_ref}..HEAD", "--", "coupon_service")
    added = 0
    deleted = 0
    for line in out.splitlines():
        parts = line.split("\t")
        if len(parts) >= 2 and parts[0].isdigit() and parts[1].isdigit():
            added += int(parts[0])
            deleted += int(parts[1])
    return added, deleted


def evaluate_candidate(worktree: Path, base_ref: str) -> CandidateReport:
    branch = run_git(worktree, "rev-parse", "--abbrev-ref", "HEAD")
    injected_test = worktree / "tests" / "_judge_hidden_acceptance.py"
    try:
        injected_test.write_text(HIDDEN_ACCEPTANCE_TEST_SOURCE, encoding="utf-8")
        hidden_passed, hidden_total, failed_tests = run_unittest_module(
            worktree, "tests._judge_hidden_acceptance"
        )
        base_passed, base_total, _ = run_unittest_module(worktree, "tests.test_checkout")
    finally:
        if injected_test.exists():
            injected_test.unlink()

    added, deleted = measure_diff_lines(worktree, base_ref)
    net_lines = max(0, added - deleted)
    float_hits, exc_smells = audit_ast_hygiene(worktree)

    qualified = (hidden_passed == hidden_total) and (base_passed == base_total)

    # Scoring rubric (0 - 100):
    # - 60 pts: Hidden + Baseline test pass rate
    # - 25 pts: Code conciseness (penalize net bloat beyond 15 lines)
    # - 15 pts: Financial AST safety (0 float operations, 0 swallowed exceptions)
    correctness_pts = (hidden_passed / max(1, hidden_total)) * 50.0 + (
        base_passed / max(1, base_total)
    ) * 10.0
    conciseness_pts = max(0.0, 25.0 - max(0, net_lines - 15) * 0.45)
    safety_penalty = (10.0 if float_hits > 0 else 0.0) + (5.0 if exc_smells > 0 else 0.0)
    safety_pts = max(0.0, 15.0 - safety_penalty)
    total_score = round(correctness_pts + conciseness_pts + safety_pts, 1)

    warnings: list[str] = []
    if failed_tests:
        warnings.append(f"FAILED:{','.join(failed_tests)}")
    if float_hits > 0:
        warnings.append(f"FLOAT_RISK({float_hits})")
    if exc_smells > 0:
        warnings.append(f"SWALLOWED_EXC({exc_smells})")
    if net_lines > 45:
        warnings.append(f"VERBOSE(+{net_lines} LOC)")
    notes = "; ".join(warnings) if warnings else "CLEAN_INT_MATH & MINIMAL_DIFF"

    return CandidateReport(
        worktree_name=worktree.name,
        worktree_path=str(worktree),
        branch=branch,
        hidden_passed=hidden_passed,
        hidden_total=hidden_total,
        failed_tests=failed_tests,
        baseline_passed=base_passed,
        baseline_total=base_total,
        added_lines=added,
        deleted_lines=deleted,
        net_lines=net_lines,
        float_violations=float_hits,
        exception_smells=exc_smells,
        qualified=qualified,
        score=total_score,
        notes=notes,
    )


def main() -> int:
    parser = argparse.ArgumentParser(description="Judge multiple Git Worktree candidates.")
    parser.add_argument("--base", default="main", help="Base git branch/commit for diff sizing")
    parser.add_argument("--winner-out", help="Optional path to write winning branch name")
    parser.add_argument("--run-hidden-only", help="Run hidden acceptance tests on a single repo path and exit")
    parser.add_argument("worktrees", nargs="*", help="Candidate worktree directories")
    args = parser.parse_args()

    if args.run_hidden_only:
        target = Path(args.run_hidden_only).resolve()
        with tempfile.TemporaryDirectory() as tmpdir:
            tmp_test = Path(tmpdir) / "hidden_suite.py"
            tmp_test.write_text(HIDDEN_ACCEPTANCE_TEST_SOURCE, encoding="utf-8")
            env = os.environ.copy()
            env["PYTHONPATH"] = f"{target}:{tmpdir}"
            env["PYTHONDONTWRITEBYTECODE"] = "1"
            proc = subprocess.run(
                [sys.executable, "-B", "-m", "unittest", "hidden_suite", "-v"],
                cwd=tmpdir,
                env=env,
            )
            return proc.returncode

    if not args.worktrees:
        parser.error("At least one candidate worktree path is required.")

    reports = [evaluate_candidate(Path(wt).resolve(), args.base) for wt in args.worktrees]
    ranked = sorted(
        reports,
        key=lambda r: (1 if r.qualified else 0, r.score, -r.net_lines),
        reverse=True,
    )

    print("=" * 106)
    print("🏛️  ARENA JUDGE LEADERBOARD — Hidden Acceptance Suite (6 Cases) + AST Audit + Diff Conciseness")
    print("=" * 106)
    header = (
        f"{'Rank':<5} | {'Branch (Worktree)':<30} | {'Hidden':<7} | {'Base':<5} | "
        f"{'Net LOC':<8} | {'Score':<6} | {'Audit & Verdict'}"
    )
    print(header)
    print("-" * 106)

    winner: CandidateReport | None = None
    for idx, rep in enumerate(ranked, start=1):
        if rep.qualified and winner is None:
            winner = rep
            badge = "🏆 WINNER"
        elif rep.qualified:
            badge = "🥈 RUNNER-UP"
        else:
            badge = "❌ REJECTED"

        label = f"{rep.branch} ({rep.worktree_name})"
        net_str = f"+{rep.added_lines}/-{rep.deleted_lines}"
        print(
            f"#{idx:<4} | {label:<30} | {rep.hidden_passed}/{rep.hidden_total:<5} | "
            f"{rep.baseline_passed}/{rep.baseline_total:<3} | {net_str:<8} | "
            f"{rep.score:<6.1f} | {badge} — {rep.notes}"
        )

    print("=" * 106)

    if winner is None:
        print("🚨 No candidate passed 100% of hidden acceptance and baseline regression tests!")
        return 1

    print(
        f"✅ Selected Winner Branch: {winner.branch} "
        f"(Score: {winner.score}/100, Hidden: {winner.hidden_passed}/{winner.hidden_total}, "
        f"Float Violations: {winner.float_violations})"
    )
    if args.winner_out:
        Path(args.winner_out).write_text(f"{winner.branch}\n", encoding="utf-8")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
