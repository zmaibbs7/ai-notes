#!/usr/bin/env bash
# Pattern 05: Parallel Fan-out & Best-of-N Arena via Real Git Worktrees
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEMO_PROJECT_DIR="$(cd "${SCRIPT_DIR}/../../../demo-project" && pwd)"
JUDGE_SCRIPT="${SCRIPT_DIR}/judge.py"

MODE="simulate"
KEEP_SANDBOX=0

for arg in "$@"; do
  case "$arg" in
    --simulate) MODE="simulate" ;;
    --live) MODE="live" ;;
    --keep-sandbox) KEEP_SANDBOX=1 ;;
    -h|--help)
      echo "Usage: $0 [--simulate | --live] [--keep-sandbox]"
      exit 0
      ;;
    *)
      echo "Unknown option: $arg" >&2
      exit 1
      ;;
  esac
done

SANDBOX="$(mktemp -d /tmp/wf-p05-XXXXXX)"
cleanup() {
  if [[ "$KEEP_SANDBOX" -eq 0 && -d "$SANDBOX" ]]; then
    rm -rf "$SANDBOX"
  fi
}
trap cleanup EXIT

echo "================================================================================"
echo "🚀 Pattern 05 Demo: Parallel Fan-out & Best-of-N Arena (mode: --${MODE})"
echo "📂 Isolated Temp Sandbox : ${SANDBOX}"
echo "📦 Shared Target Project : ${DEMO_PROJECT_DIR}"
echo "================================================================================"

# ------------------------------------------------------------------------------
# Step 1: Initialize main repository from shared demo-project
# ------------------------------------------------------------------------------
REPO_DIR="${SANDBOX}/repo"
mkdir -p "${REPO_DIR}"
cp -R "${DEMO_PROJECT_DIR}/." "${REPO_DIR}/"

cd "${REPO_DIR}"
git init -q -b main 2>/dev/null || (git init -q && git checkout -q -b main)
git config user.name "Workflow Arena Bot"
git config user.email "arena@example.local"
git add .
git commit -q -m "chore: initial demo-project baseline"

echo ""
echo "[Step 1] Baseline repository initialized on branch 'main' ($(git rev-parse --short HEAD))."
python3 -B -m unittest discover -s tests -q

# ------------------------------------------------------------------------------
# Step 2: Fan-out 3 physical Git Worktrees sharing the same .git object store
# ------------------------------------------------------------------------------
WT_A="${SANDBOX}/wt-candidate-a"
WT_B="${SANDBOX}/wt-candidate-b"
WT_C="${SANDBOX}/wt-candidate-c"

echo ""
echo "[Step 2] Creating 3 isolated Git Worktrees (zero-copy shared .git store)..."
git worktree add -q -b feat/cand-a "${WT_A}" main
git worktree add -q -b feat/cand-b "${WT_B}" main
git worktree add -q -b feat/cand-c "${WT_C}" main

git worktree list

# ------------------------------------------------------------------------------
# Step 3: Concurrent execution across the 3 isolated worktrees
# ------------------------------------------------------------------------------
echo ""
echo "[Step 3] Spawning 3 concurrent worker processes across isolated worktrees..."

run_simulated_candidate_a() {
  local wt="$1"
  cd "$wt"
  # Candidate A fixes RULE-01 (>=) and RULE-02 cap, BUT greedily sums ALL eligible coupons
  # (forgetting that stackable=False coupons cannot stack or mix with stackable=True).
  python3 - <<'PY'
from pathlib import Path

val_path = Path("coupon_service/validator.py")
val_path.write_text(
    val_path.read_text(encoding="utf-8").replace(
        "return eligible_amount > coupon.min_spend_cents",
        "return eligible_amount >= coupon.min_spend_cents",
    ),
    encoding="utf-8",
)

calc_code = '''"""Candidate A: Greedy sum implementation (mistakenly stacks exclusive coupons)."""

from .models import CartItem, Coupon
from .validator import is_coupon_eligible

FREE_SHIPPING_THRESHOLD_CENTS = 9900
STANDARD_SHIPPING_CENTS = 1200


def compute_single_coupon_discount(items: list[CartItem], subtotal_cents: int, coupon: Coupon) -> int:
    target_amount = subtotal_cents
    if coupon.target_category is not None:
        target_amount = sum(i.line_total_cents for i in items if i.category == coupon.target_category)
    if coupon.kind == "fixed_cents":
        return coupon.value
    if coupon.kind == "percent":
        return (target_amount * coupon.value) // 100
    return 0


def calculate_discount(items: list[CartItem], subtotal_cents: int, coupons: list[Coupon]) -> tuple[int, list[str]]:
    total_discount = 0
    applied: list[str] = []
    for coupon in coupons:
        if is_coupon_eligible(subtotal_cents, items, coupon):
            # BUG: Stacks every eligible coupon regardless of coupon.stackable!
            total_discount += compute_single_coupon_discount(items, subtotal_cents, coupon)
            applied.append(coupon.code)
    return min(total_discount, subtotal_cents), applied


def calculate_shipping(subtotal_cents: int, discount_cents: int) -> int:
    if subtotal_cents >= FREE_SHIPPING_THRESHOLD_CENTS:
        return 0
    return STANDARD_SHIPPING_CENTS
'''
Path("coupon_service/calculator.py").write_text(calc_code, encoding="utf-8")
PY
  git add -A
  git commit -q -m "feat(cand-a): greedy multi-coupon accumulation"
  echo "  -> [Worker A | feat/cand-a] Finished in ${wt##*/} (commit $(git rev-parse --short HEAD))"
}

run_simulated_candidate_b() {
  local wt="$1"
  cd "$wt"
  # Candidate B passes all 6 tests, BUT uses floating-point dollar/percent conversions,
  # bare exception swallowing, and overly verbose boilerplate classes.
  python3 - <<'PY'
from pathlib import Path

val_path = Path("coupon_service/validator.py")
val_path.write_text(
    val_path.read_text(encoding="utf-8").replace(
        "return eligible_amount > coupon.min_spend_cents",
        "return eligible_amount >= coupon.min_spend_cents",
    ),
    encoding="utf-8",
)

calc_code = '''"""Candidate B: Over-engineered OOP implementation with float conversion & swallowed exceptions."""

from .models import CartItem, Coupon
from .validator import is_coupon_eligible

FREE_SHIPPING_THRESHOLD_CENTS = 9900
STANDARD_SHIPPING_CENTS = 1200


class VerboseCouponEvaluationRecord:
    def __init__(self, code: str, raw_cents: int, is_stackable: bool) -> None:
        self.code = code
        self.raw_cents = raw_cents
        self.is_stackable = is_stackable


class OverEngineeredDiscountResolverStrategy:
    def __init__(self, items: list[CartItem], subtotal_cents: int) -> None:
        self.items = items
        self.subtotal_cents = subtotal_cents
        self.exclusive_bucket: list[VerboseCouponEvaluationRecord] = []
        self.stackable_bucket: list[VerboseCouponEvaluationRecord] = []

    def compute_amount_with_float_risk(self, coupon: Coupon) -> int:
        target_amount = self.subtotal_cents
        if coupon.target_category is not None:
            target_amount = sum(
                i.line_total_cents for i in self.items if i.category == coupon.target_category
            )
        if coupon.kind == "fixed_cents":
            return int(float(coupon.value))
        if coupon.kind == "percent":
            # ANTI-PATTERN: Floating-point division in financial cents calculation!
            ratio = float(coupon.value) / 100.0
            return int(float(target_amount) * ratio)
        return 0

    def ingest_coupons(self, coupons: list[Coupon]) -> None:
        for coupon in coupons:
            eligible = False
            try:
                eligible = is_coupon_eligible(self.subtotal_cents, self.items, coupon)
            except:
                # ANTI-PATTERN: Bare except swallowing validation errors if any
                pass
            if not eligible:
                continue
            amt = self.compute_amount_with_float_risk(coupon)
            rec = VerboseCouponEvaluationRecord(coupon.code, amt, coupon.stackable)
            if rec.is_stackable:
                self.stackable_bucket.append(rec)
            else:
                self.exclusive_bucket.append(rec)

    def resolve_best_plan(self) -> tuple[int, list[str]]:
        best_excl_amt = 0
        best_excl_codes: list[str] = []
        for rec in self.exclusive_bucket:
            if rec.raw_cents > best_excl_amt:
                best_excl_amt = rec.raw_cents
                best_excl_codes = [rec.code]

        stack_amt = 0
        stack_codes: list[str] = []
        for rec in self.stackable_bucket:
            stack_amt += rec.raw_cents
            stack_codes.append(rec.code)

        if best_excl_amt >= stack_amt and best_excl_codes:
            final_amt = best_excl_amt
            final_codes = best_excl_codes
        else:
            final_amt = stack_amt
            final_codes = stack_codes

        if final_amt > self.subtotal_cents:
            final_amt = self.subtotal_cents
        return final_amt, final_codes


def compute_single_coupon_discount(items: list[CartItem], subtotal_cents: int, coupon: Coupon) -> int:
    resolver = OverEngineeredDiscountResolverStrategy(items, subtotal_cents)
    return resolver.compute_amount_with_float_risk(coupon)


def calculate_discount(items: list[CartItem], subtotal_cents: int, coupons: list[Coupon]) -> tuple[int, list[str]]:
    resolver = OverEngineeredDiscountResolverStrategy(items, subtotal_cents)
    resolver.ingest_coupons(coupons)
    return resolver.resolve_best_plan()


def calculate_shipping(subtotal_cents: int, discount_cents: int) -> int:
    if subtotal_cents >= FREE_SHIPPING_THRESHOLD_CENTS:
        return 0
    return STANDARD_SHIPPING_CENTS
'''
Path("coupon_service/calculator.py").write_text(calc_code, encoding="utf-8")
PY
  git add -A
  git commit -q -m "feat(cand-b): strategy class resolver for coupon stacking"
  echo "  -> [Worker B | feat/cand-b] Finished in ${wt##*/} (commit $(git rev-parse --short HEAD))"
}

run_simulated_candidate_c() {
  local wt="$1"
  cd "$wt"
  # Candidate C: Pure integer cents math, clean separation of exclusive max vs stackable sum,
  # strict RULE-01 (>=) and RULE-02 (min cap) compliance, minimal LOC footprint.
  python3 - <<'PY'
from pathlib import Path

val_path = Path("coupon_service/validator.py")
val_path.write_text(
    val_path.read_text(encoding="utf-8").replace(
        "return eligible_amount > coupon.min_spend_cents",
        "return eligible_amount >= coupon.min_spend_cents",
    ),
    encoding="utf-8",
)

calc_code = '''"""Discount and shipping fee calculations (FEAT-STACK + RULE-02 compliant)."""

from .models import CartItem, Coupon
from .validator import is_coupon_eligible

FREE_SHIPPING_THRESHOLD_CENTS = 9900
STANDARD_SHIPPING_CENTS = 1200


def compute_single_coupon_discount(items: list[CartItem], subtotal_cents: int, coupon: Coupon) -> int:
    target_amount = subtotal_cents
    if coupon.target_category is not None:
        target_amount = sum(
            i.line_total_cents for i in items if i.category == coupon.target_category
        )

    if coupon.kind == "fixed_cents":
        return coupon.value
    if coupon.kind == "percent":
        return (target_amount * coupon.value) // 100
    return 0


def calculate_discount(items: list[CartItem], subtotal_cents: int, coupons: list[Coupon]) -> tuple[int, list[str]]:
    best_exclusive: tuple[int, list[str]] = (0, [])
    stackable_sum = 0
    stackable_codes: list[str] = []

    for coupon in coupons:
        if not is_coupon_eligible(subtotal_cents, items, coupon):
            continue
        saving = compute_single_coupon_discount(items, subtotal_cents, coupon)
        if coupon.stackable:
            stackable_sum += saving
            stackable_codes.append(coupon.code)
        elif saving > best_exclusive[0]:
            best_exclusive = (saving, [coupon.code])

    raw_discount, chosen_codes = (
        best_exclusive if best_exclusive[0] >= stackable_sum and best_exclusive[1]
        else (stackable_sum, stackable_codes)
    )
    return min(raw_discount, subtotal_cents), chosen_codes


def calculate_shipping(subtotal_cents: int, discount_cents: int) -> int:
    if subtotal_cents >= FREE_SHIPPING_THRESHOLD_CENTS:
        return 0
    return STANDARD_SHIPPING_CENTS
'''
Path("coupon_service/calculator.py").write_text(calc_code, encoding="utf-8")
PY
  git add -A
  git commit -q -m "feat(cand-c): pure integer FEAT-STACK & RULE-01/02 boundary fix"
  echo "  -> [Worker C | feat/cand-c] Finished in ${wt##*/} (commit $(git rev-parse --short HEAD))"
}

run_live_worker() {
  local wt="$1"
  local label="$2"
  local strategy_hint="$3"
  cd "$wt"

  local prompt="Read docs/business_rules.md, coupon_service/validator.py, and coupon_service/calculator.py.
Implement FEAT-STACK (multi-coupon stacking vs best non-stackable mutual exclusion), fix RULE-01 (>= min_spend_cents), and enforce RULE-02 (cap discount_cents at subtotal_cents).
Strategy guidance: ${strategy_hint}
Run 'python3 -m unittest discover -s tests -v' to verify before finishing. Do not commit; leave changes in the working tree."

  if [[ "${label}" == "B" && "${HETERO_CODEX:-0}" == "1" ]] && command -v codex >/dev/null 2>&1; then
    codex exec --full-auto "$prompt" >/dev/null 2>&1
  else
    claude -p "$prompt" --allowedTools "Read,Edit,Write,Bash" >/dev/null 2>&1
  fi

  local lower_label
  lower_label="$(printf '%s' "$label" | tr '[:upper:]' '[:lower:]')"
  git add -A
  git commit -q --allow-empty -m "feat(live-${lower_label}): autonomous candidate implementation"
  echo "  -> [Live Worker ${label}] Committed candidate in ${wt##*/} ($(git rev-parse --short HEAD))"
}

if [[ "$MODE" == "simulate" ]]; then
  run_simulated_candidate_a "${WT_A}" &
  PID_A=$!
  run_simulated_candidate_b "${WT_B}" &
  PID_B=$!
  run_simulated_candidate_c "${WT_C}" &
  PID_C=$!
  wait "$PID_A" "$PID_B" "$PID_C"
else
  if ! command -v claude >/dev/null 2>&1; then
    echo "Error: '--live' requires the 'claude' CLI to be installed and authenticated." >&2
    exit 1
  fi
  run_live_worker "${WT_A}" "A" "Keep changes minimal and direct." &
  PID_A=$!
  run_live_worker "${WT_B}" "B" "Write thorough explicit grouping logic and self-test edge cases." &
  PID_B=$!
  run_live_worker "${WT_C}" "C" "Strictly use pure integer cents arithmetic (no float), enforce RULE-01/02 invariants, and optimize code conciseness." &
  PID_C=$!
  wait "$PID_A" "$PID_B" "$PID_C"
fi

# ------------------------------------------------------------------------------
# Step 4: Independent Judge evaluates all 3 worktrees and selects Winner
# ------------------------------------------------------------------------------
echo ""
echo "[Step 4] Running independent Arena Judge (judge.py) across all 3 worktrees..."
WINNER_FILE="${SANDBOX}/winner_branch.txt"
python3 -B "${JUDGE_SCRIPT}" --base main --winner-out "${WINNER_FILE}" "${WT_A}" "${WT_B}" "${WT_C}"

WINNER_BRANCH="$(tr -d '[:space:]' < "${WINNER_FILE}")"

# ------------------------------------------------------------------------------
# Step 5: Merge Winner into main, verify full regression, and prune worktrees
# ------------------------------------------------------------------------------
echo ""
echo "[Step 5] Merging winning branch '${WINNER_BRANCH}' back into 'main' and cleaning up worktrees..."
cd "${REPO_DIR}"
git merge --no-ff -q "${WINNER_BRANCH}" -m "Merge winning arena candidate: ${WINNER_BRANCH}"

echo "  -> Running post-merge baseline + hidden acceptance suite on 'main'..."
python3 -B -m unittest discover -s tests -q
python3 -B "${JUDGE_SCRIPT}" --run-hidden-only "${REPO_DIR}"

echo ""
echo "[Step 6] Pruning temporary Git Worktrees and rejected candidate branches..."
git worktree remove "${WT_A}"
git worktree remove "${WT_B}"
git worktree remove "${WT_C}"

for br in feat/cand-a feat/cand-b feat/cand-c; do
  if [[ "$br" == "$WINNER_BRANCH" ]]; then
    git branch -d "$br" >/dev/null
  else
    git branch -D "$br" >/dev/null
  fi
done

echo "  -> Active worktrees after cleanup:"
git worktree list
echo "  -> Final clean Git commit graph on 'main':"
git log --graph --oneline --decorate -n 4

echo ""
echo "✅ Pattern 05 Demo completed successfully (exit code 0)."
