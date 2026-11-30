#!/usr/bin/env python3
"""Deterministic property & boundary auditor for financial money invariants.

Part of the `financial-money-safety` Skill (Level 3 executable verification).
Runs outside the LLM context window and returns a compact pass/fail summary.
"""

from __future__ import annotations

import os
import random
import sys
from typing import List


def _is_strict_int(value: object) -> bool:
    return isinstance(value, int) and not isinstance(value, bool)


def run_audit(repo_root: str) -> int:
    abs_root = os.path.abspath(repo_root)
    if not os.path.isdir(os.path.join(abs_root, "coupon_service")):
        print(f"[AUDIT ERROR] coupon_service package not found under: {abs_root}", file=sys.stderr)
        return 2

    sys.path.insert(0, abs_root)
    from coupon_service.checkout import CheckoutEngine, format_api_response  # noqa: E402
    from coupon_service.models import CartItem, Coupon  # noqa: E402

    engine = CheckoutEngine()
    failures: List[str] = []
    checks_run = 0

    print("================================================================")
    print(" Financial Money Safety — Property & Boundary Invariant Audit")
    print("================================================================")

    # ------------------------------------------------------------------
    # Redline 1: Inclusive threshold boundaries (threshold - 1 / == / + 1)
    # ------------------------------------------------------------------
    threshold_cases = [
        (
            "General min_spend exact match",
            [CartItem(sku="ITEM-1", name="Desk Lamp", unit_price_cents=5000, quantity=1)],
            Coupon(code="SAVE500", kind="fixed_cents", value=500, min_spend_cents=5000),
            500,
        ),
        (
            "General min_spend minus 1 cent (must reject)",
            [CartItem(sku="ITEM-2", name="Cable", unit_price_cents=4999, quantity=1)],
            Coupon(code="SAVE500", kind="fixed_cents", value=500, min_spend_cents=5000),
            0,
        ),
        (
            "Category min_spend exact match",
            [
                CartItem(sku="EDU-1", name="Workbook", unit_price_cents=3000, quantity=1, category="edu"),
                CartItem(sku="GEN-1", name="Mug", unit_price_cents=2000, quantity=1, category="home"),
            ],
            Coupon(code="EDU10", kind="percent", value=10, min_spend_cents=3000, target_category="edu"),
            300,
        ),
    ]

    r1_failed = False
    for label, items, coupon, expected_discount in threshold_cases:
        checks_run += 1
        summary = engine.checkout(items, [coupon])
        if summary.discount_cents != expected_discount:
            r1_failed = True
            failures.append(
                f"[Redline-1 | Threshold Boundary] {label}: "
                f"expected discount_cents={expected_discount}, got {summary.discount_cents} "
                f"(applied_codes={summary.applied_codes})"
            )
    print(f"[{'FAIL' if r1_failed else 'PASS'}] Redline 1: Inclusive threshold boundary probes (3 cases)")

    # ------------------------------------------------------------------
    # Redline 2: Discount cap & non-negative payable invariant
    # ------------------------------------------------------------------
    extreme_cap_cases = [
        (
            "Oversized fixed coupon ($50 off on $15 cart)",
            [CartItem(sku="SNACK-1", name="Coffee Beans", unit_price_cents=1500, quantity=1)],
            Coupon(code="MEGA50", kind="fixed_cents", value=5000, min_spend_cents=1000),
        ),
        (
            "Exact wipeout fixed coupon ($20 off on $20 cart)",
            [CartItem(sku="BOOK-2", name="Pocket Guide", unit_price_cents=2000, quantity=1)],
            Coupon(code="FLAT20", kind="fixed_cents", value=2000, min_spend_cents=2000),
        ),
        (
            "Category fixed coupon exceeding total cart value",
            [CartItem(sku="EDU-9", name="Flashcards", unit_price_cents=800, quantity=1, category="edu")],
            Coupon(code="VIP30", kind="fixed_cents", value=3000, min_spend_cents=500, target_category="edu"),
        ),
    ]

    r2_failed = False
    for label, items, coupon in extreme_cap_cases:
        checks_run += 1
        summary = engine.checkout(items, [coupon])
        goods_payable = summary.subtotal_cents - summary.discount_cents
        if summary.discount_cents > summary.subtotal_cents or goods_payable < 0 or summary.total_cents < 0:
            r2_failed = True
            failures.append(
                f"[Redline-2 | Discount Cap Violation] {label}: "
                f"subtotal_cents={summary.subtotal_cents}, coupon={coupon.code}(value={coupon.value}) -> "
                f"discount_cents={summary.discount_cents}, shipping_cents={summary.shipping_cents}, "
                f"total_cents={summary.total_cents} (NEGATIVE GOODS PAYABLE: {goods_payable} cents!)"
            )
    print(f"[{'FAIL' if r2_failed else 'PASS'}] Redline 2: Oversized coupon cap & non-negative total probes (3 cases)")

    # ------------------------------------------------------------------
    # Redline 3: Deterministic property fuzzing (integer cents + ledger identity)
    # ------------------------------------------------------------------
    rng = random.Random(202601)
    r3_failed = False
    fuzz_trials = 60
    for trial in range(fuzz_trials):
        checks_run += 1
        num_items = rng.randint(1, 4)
        items = [
            CartItem(
                sku=f"SKU-{trial}-{idx}",
                name=f"Item-{idx}",
                unit_price_cents=rng.choice([0, 99, 500, 1250, 3333, 5000, 9900]),
                quantity=rng.randint(1, 3),
                category=rng.choice(["general", "edu", "tech"]),
            )
            for idx in range(num_items)
        ]
        kind = rng.choice(["percent", "fixed_cents"])
        value = rng.choice([5, 15, 33, 50, 100]) if kind == "percent" else rng.choice([100, 1500, 5000, 12000, 25000])
        coupon = Coupon(
            code=f"FUZZ-{trial}",
            kind=kind,
            value=value,
            min_spend_cents=rng.choice([0, 500, 2500, 5000]),
            target_category=rng.choice([None, "edu", "tech"]),
        )
        summary = engine.checkout(items, [coupon])
        payload = format_api_response(summary)

        monetary_fields = (
            summary.subtotal_cents,
            summary.discount_cents,
            summary.shipping_cents,
            summary.total_cents,
            payload["subtotal_cents"],
            payload["discount_cents"],
            payload["shipping_cents"],
            payload["total_cents"],
        )
        if not all(_is_strict_int(v) for v in monetary_fields):
            r3_failed = True
            failures.append(f"[Redline-3 | Float/Type Drift] Trial #{trial} produced non-int field: {payload}")
            break

        expected_total = summary.subtotal_cents - summary.discount_cents + summary.shipping_cents
        if summary.total_cents != expected_total:
            r3_failed = True
            failures.append(
                f"[Redline-3 | Ledger Mismatch] Trial #{trial}: "
                f"total_cents={summary.total_cents} != {expected_total}"
            )
            break

        if not (0 <= summary.discount_cents <= summary.subtotal_cents) or summary.total_cents < 0:
            r3_failed = True
            failures.append(
                f"[Redline-3 | Randomized Cap Breach] Trial #{trial}: "
                f"subtotal={summary.subtotal_cents}, discount={summary.discount_cents}, "
                f"shipping={summary.shipping_cents}, total={summary.total_cents} "
                f"(coupon={coupon.kind}:{coupon.value})"
            )
            break

    print(f"[{'FAIL' if r3_failed else 'PASS'}] Redline 3: Integer-cents & randomized property fuzzing ({fuzz_trials} trials)")
    print("----------------------------------------------------------------")

    if failures:
        print(f"AUDIT RESULT: FAILED ({len(failures)} violation(s) detected across {checks_run} probes)")
        for idx, msg in enumerate(failures, 1):
            print(f"  {idx}. {msg}")
        return 1

    print(f"AUDIT RESULT: PASSED ({checks_run}/{checks_run} deterministic & fuzz probes verified, 0 violations)")
    return 0


if __name__ == "__main__":
    target = sys.argv[1] if len(sys.argv) > 1 else "."
    sys.exit(run_audit(target))
