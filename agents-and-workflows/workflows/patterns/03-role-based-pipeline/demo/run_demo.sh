#!/usr/bin/env bash
# Pattern 03: Role-Based Pipeline (PM -> Architect -> Coder -> Read-Only Reviewer)
# Target task: Fix RULE-03 (post-discount free shipping) + add free_shipping_qualified to API response.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROLES_DIR="$SCRIPT_DIR/roles"
DEMO_PROJECT_DIR="$(cd "$SCRIPT_DIR/../../../demo-project" && pwd)"

MODE="simulate"
for arg in "$@"; do
    case "$arg" in
        --simulate) MODE="simulate" ;;
        --live)     MODE="live" ;;
        -h|--help)
            echo "Usage: $(basename "$0") [--simulate | --live]"
            echo "  --simulate  Run deterministic 4-role pipeline + rejection loop in /tmp Git sandbox (default)"
            echo "  --live      Run real stateless multi-session pipeline via 'claude -p --no-session-persistence'"
            exit 0
            ;;
        *)
            echo "Unknown option: $arg (use --simulate or --live)" >&2
            exit 1
            ;;
    esac
done

SANDBOX_DIR="$(mktemp -d /tmp/wf-p03-XXXXXX)"
cleanup() {
    rm -rf "$SANDBOX_DIR"
}
trap cleanup EXIT

# Initialize clean Git sandbox from shared demo-project (never mutating demo-project)
cp -R "$DEMO_PROJECT_DIR/." "$SANDBOX_DIR/"
mkdir -p "$SANDBOX_DIR/artifacts"

cd "$SANDBOX_DIR"
git init -q
git config user.name "Pipeline Bot"
git config user.email "pipeline@example.local"
git add -A
git commit -q -m "chore: baseline demo-project snapshot"

echo "========================================================================"
echo " Pattern 03 · Role-Based Pipeline (PM -> Architect -> Coder -> Reviewer)"
echo " Mode       : --$MODE"
echo " Task       : Transparent Shipping & RULE-03 Free-Shipping Compliance"
echo " Sandbox    : /tmp/$(basename "$SANDBOX_DIR") (ephemeral Git repo, auto-cleaned)"
echo "========================================================================"
echo ""

run_simulate() {
    # ------------------------------------------------------------------
    # Stage 1: PM produces artifacts/prd.md
    # ------------------------------------------------------------------
    echo "[Stage 1 · PM] Session: clean | Tools: Read,Grep,Glob,Write | Prompt: roles/01_pm.md"
    cat > artifacts/prd.md <<'EOF'
# PRD: Transparent Shipping & Free-Shipping Compliance Upgrade

## 1. Background & Financial Risk
`docs/business_rules.md` (`RULE-03`) mandates that `FREE_SHIPPING_THRESHOLD_CENTS = 9900` must be evaluated against **post-discount payable item amount** `(subtotal_cents - discount_cents)`. Currently, orders that drop below $99.00 after applying coupons leak shipping revenue, and API consumers lack a boolean `free_shipping_qualified` flag.

## 2. Functional Requirements
- **FR-1 (`RULE-03`)**: Charge `1200` cents shipping whenever `(subtotal_cents - discount_cents) < 9900`; grant `0` cents shipping when `>= 9900`.
- **FR-2 (`API Contract`)**: Add `"free_shipping_qualified": bool` to `format_api_response(summary)` while keeping all 6 existing keys intact.

## 3. Acceptance Criteria
- **AC-1 (Counterexample Trap)**: `subtotal=10000`, `discount=2000` -> payable `8000 < 9900` -> `shipping_cents=1200`, `total_cents=9200`, `free_shipping_qualified=False`.
- **AC-2 (Exact Post-Discount Threshold)**: `subtotal=11900`, `discount=2000` -> payable `9900 >= 9900` -> `shipping_cents=0`, `total_cents=9900`, `free_shipping_qualified=True`.
- **AC-3 (Regression Safety)**: All 5 baseline unit tests remain green.
EOF
    echo "  -> Handoff artifact written: artifacts/prd.md ($(wc -c < artifacts/prd.md | tr -d ' ') bytes)"
    echo "  -> Defined AC-1 (10000 - 2000 = 8000 < 9900 => must charge 1200) & FR-2 (free_shipping_qualified)."
    echo ""

    # ------------------------------------------------------------------
    # Stage 2: Architect produces artifacts/design.md
    # ------------------------------------------------------------------
    echo "[Stage 2 · Architect] Session: clean | Tools: Read,Grep,Glob,Write | Prompt: roles/02_architect.md"
    cat > artifacts/design.md <<'EOF'
# Technical Design: RULE-03 & API Free-Shipping Flag

## Affected Modules & Contracts
1. `coupon_service/models.py`: No schema change to `CheckoutSummary` (backward compatible).
2. `coupon_service/calculator.py`:
   - Update `calculate_shipping(subtotal_cents: int, discount_cents: int) -> int`:
   - Compute `payable_items_cents = max(0, subtotal_cents - discount_cents)`.
   - Return `0` iff `payable_items_cents >= FREE_SHIPPING_THRESHOLD_CENTS`, else `STANDARD_SHIPPING_CENTS`.
3. `coupon_service/checkout.py`:
   - Update `format_api_response(summary: CheckoutSummary) -> dict`:
   - Add `"free_shipping_qualified": summary.shipping_cents == 0`.
4. `tests/test_checkout.py`:
   - Add unit tests for AC-1 (post-discount below 9900), AC-2 (post-discount == 9900), and API boolean flag.
EOF
    echo "  -> Handoff artifact written: artifacts/design.md ($(wc -c < artifacts/design.md | tr -d ' ') bytes)"
    echo "  -> Locked 2 code targets: coupon_service/calculator.py & coupon_service/checkout.py."
    echo ""

    # ------------------------------------------------------------------
    # Stage 3: Coder (Round 1) — Anchored on API surface, misses calculator.py!
    # ------------------------------------------------------------------
    echo "[Stage 3 · Coder (Round 1)] Session: clean | Tools: Read,Edit,Write,Grep,Glob,Bash | Prompt: roles/03_coder.md"
    python3 - <<'PY'
from pathlib import Path

# Coder Round 1 updates checkout.py and adds a naive API test,
# but forgets to update coupon_service/calculator.py!
checkout_path = Path("coupon_service/checkout.py")
text = checkout_path.read_text()
target = '        "applied_codes": list(summary.applied_codes),\n    }'
replacement = (
    '        "applied_codes": list(summary.applied_codes),\n'
    '        "free_shipping_qualified": summary.shipping_cents == 0,\n'
    '    }'
)
assert target in text, "Target block not found in checkout.py"
checkout_path.write_text(text.replace(target, replacement, 1))

test_path = Path("tests/test_checkout.py")
t_text = test_path.read_text()
t_target = '        self.assertEqual(payload["total_cents"], 2200)\n'
t_replacement = (
    '        self.assertEqual(payload["total_cents"], 2200)\n'
    '        self.assertFalse(payload["free_shipping_qualified"])\n\n'
    '    def test_api_response_free_shipping_flag_above_threshold(self) -> None:\n'
    '        items = [CartItem(sku="KB-1", name="Mechanical Keyboard", unit_price_cents=12000, quantity=1)]\n'
    '        payload = format_api_response(self.engine.checkout(items))\n'
    '        self.assertTrue(payload["free_shipping_qualified"])\n'
)
assert t_target in t_text, "Target block not found in test_checkout.py"
test_path.write_text(t_text.replace(t_target, t_replacement, 1))
PY

    echo "  -> Coder modified files: $(git diff --name-only | paste -sd ', ' -)"
    echo "  -> Running unit tests after Round 1..."
    R1_TEST_OUT="$(python3 -m unittest discover -s tests 2>&1)"
    echo "     $(echo "$R1_TEST_OUT" | tail -n 1)  <-- [TRAP: False Green! Baseline + naive tests all pass!]"
    echo "  -> Why Self-Review fails here: Coder sees 'shipping_cents == 0' and 'OK (6 tests)',"
    echo "     rationalizing its own diff without noticing calculator.py was never touched."
    echo ""

    # ------------------------------------------------------------------
    # Stage 4: Read-Only Reviewer (Round 1) — Clean Context catches RULE-03!
    # ------------------------------------------------------------------
    echo "[Stage 4 · Read-Only Reviewer (Round 1)] Session: clean | Tools: Read,Grep,Glob,Bash (NO Edit/Write)"
    echo "  -> Inspecting 'git diff --name-only' against docs/business_rules.md (RULE-03) & artifacts/design.md..."

    R1_PROVE_TRAP="$(python3 - <<'PY'
from coupon_service.models import CartItem, Coupon
from coupon_service.checkout import CheckoutEngine, format_api_response

engine = CheckoutEngine()
items = [CartItem(sku="JACKET-1", name="Winter Jacket", unit_price_cents=10000, quantity=1)]
coupon = Coupon(code="SAVE2000", kind="fixed_cents", value=2000, min_spend_cents=5000)
summary = engine.checkout(items, [coupon])
payload = format_api_response(summary)
print(
    f"subtotal={summary.subtotal_cents}, discount={summary.discount_cents}, "
    f"post_discount={summary.subtotal_cents - summary.discount_cents} (<9900!), "
    f"actual_shipping={summary.shipping_cents}, free_shipping_qualified={payload['free_shipping_qualified']}"
)
PY
)"
    echo "  -> Reviewer adversarial probe: $R1_PROVE_TRAP"

    cat > artifacts/review_round_1.md <<EOF
## Audit Summary (Round 1)
- **Checked Rules**: \`RULE-03\` (\`docs/business_rules.md\`), \`artifacts/design.md\`
- **Files Changed in Diff**: \`coupon_service/checkout.py\`, \`tests/test_checkout.py\`
- **Blocking Issues**:
  1. **Missing Core Fix (\`coupon_service/calculator.py:40-44\`)**: \`calculate_shipping\` was NOT modified! It still checks raw \`subtotal_cents >= FREE_SHIPPING_THRESHOLD_CENTS\` instead of \`(subtotal_cents - discount_cents) >= FREE_SHIPPING_THRESHOLD_CENTS\`.
  2. **Concrete Counterexample**: \`$R1_PROVE_TRAP\` — expected \`shipping_cents=1200\` and \`free_shipping_qualified=False\`, but got free shipping!
  3. **Missing Regression Test**: \`tests/test_checkout.py\` has no test where a coupon pulls a \`>=9900\` cart below \`9900\`.

VERDICT: CHANGES_REQUESTED
EOF
    echo "  -> Reviewer Verdict: VERDICT: CHANGES_REQUESTED (pipeline blocked, routed back to Coder)"
    echo ""

    # ------------------------------------------------------------------
    # Stage 5: Coder (Round 2) — Rework guided by artifacts/review_round_1.md
    # ------------------------------------------------------------------
    echo "[Stage 5 · Coder (Round 2)] Session: clean | Input: artifacts/review_round_1.md | Tools: Read,Edit,Write,Grep,Glob,Bash"
    python3 - <<'PY'
from pathlib import Path

calc_path = Path("coupon_service/calculator.py")
c_text = calc_path.read_text()
c_target = """def calculate_shipping(subtotal_cents: int, discount_cents: int) -> int:
    # BUG (RULE-03): Checks raw subtotal_cents instead of (subtotal_cents - discount_cents)!
    if subtotal_cents >= FREE_SHIPPING_THRESHOLD_CENTS:
        return 0
    return STANDARD_SHIPPING_CENTS"""
c_replacement = """def calculate_shipping(subtotal_cents: int, discount_cents: int) -> int:
    # RULE-03: Evaluate free-shipping threshold on post-discount payable item total.
    payable_items_cents = max(0, subtotal_cents - discount_cents)
    if payable_items_cents >= FREE_SHIPPING_THRESHOLD_CENTS:
        return 0
    return STANDARD_SHIPPING_CENTS"""
assert c_target in c_text, "Target block not found in calculator.py"
calc_path.write_text(c_text.replace(c_target, c_replacement, 1))

test_path = Path("tests/test_checkout.py")
t_text = test_path.read_text()
t_target = '        self.assertTrue(payload["free_shipping_qualified"])\n'
t_replacement = (
    '        self.assertTrue(payload["free_shipping_qualified"])\n\n'
    '    def test_rule03_post_discount_drops_below_free_shipping_threshold(self) -> None:\n'
    '        items = [CartItem(sku="JACKET-1", name="Winter Jacket", unit_price_cents=10000, quantity=1)]\n'
    '        coupon = Coupon(code="SAVE2000", kind="fixed_cents", value=2000, min_spend_cents=5000)\n'
    '        summary = self.engine.checkout(items, [coupon])\n'
    '        payload = format_api_response(summary)\n'
    '        self.assertEqual(summary.subtotal_cents, 10000)\n'
    '        self.assertEqual(summary.discount_cents, 2000)\n'
    '        self.assertEqual(summary.shipping_cents, 1200)\n'
    '        self.assertEqual(summary.total_cents, 9200)\n'
    '        self.assertFalse(payload["free_shipping_qualified"])\n\n'
    '    def test_rule03_post_discount_exact_threshold_qualifies_free_shipping(self) -> None:\n'
    '        items = [CartItem(sku="MONITOR-1", name="4K Display", unit_price_cents=11900, quantity=1)]\n'
    '        coupon = Coupon(code="SAVE2000", kind="fixed_cents", value=2000, min_spend_cents=5000)\n'
    '        summary = self.engine.checkout(items, [coupon])\n'
    '        payload = format_api_response(summary)\n'
    '        self.assertEqual(summary.shipping_cents, 0)\n'
    '        self.assertEqual(summary.total_cents, 9900)\n'
    '        self.assertTrue(payload["free_shipping_qualified"])\n'
)
assert t_target in t_text, "Target block not found in test_checkout.py"
test_path.write_text(t_text.replace(t_target, t_replacement, 1))
PY

    echo "  -> Fixed coupon_service/calculator.py::calculate_shipping & added AC-1/AC-2 regression tests."
    echo "  -> Updated diff stat:"
    git diff --stat | sed 's/^/     /'
    echo ""

    # ------------------------------------------------------------------
    # Stage 6: Read-Only Reviewer (Round 2) — Re-audit & Approve
    # ------------------------------------------------------------------
    echo "[Stage 6 · Read-Only Reviewer (Round 2)] Session: clean | Tools: Read,Grep,Glob,Bash (NO Edit/Write)"
    R2_PROVE_FIX="$(python3 - <<'PY'
from coupon_service.models import CartItem, Coupon
from coupon_service.checkout import CheckoutEngine, format_api_response

engine = CheckoutEngine()
items = [CartItem(sku="JACKET-1", name="Winter Jacket", unit_price_cents=10000, quantity=1)]
coupon = Coupon(code="SAVE2000", kind="fixed_cents", value=2000, min_spend_cents=5000)
summary = engine.checkout(items, [coupon])
payload = format_api_response(summary)
assert summary.shipping_cents == 1200 and payload["free_shipping_qualified"] is False
print(
    f"subtotal={summary.subtotal_cents}, discount={summary.discount_cents}, "
    f"post_discount={summary.subtotal_cents - summary.discount_cents}, "
    f"actual_shipping={summary.shipping_cents}, free_shipping_qualified={payload['free_shipping_qualified']}"
)
PY
)"
    echo "  -> Re-running counterexample probe: $R2_PROVE_FIX"
    echo "  -> Running full unittest suite..."
    R2_UNITTEST="$(python3 -m unittest discover -s tests -v 2>&1)"
    echo "$R2_UNITTEST" | sed 's/^/     /'

    cat > artifacts/review_round_2.md <<EOF
## Audit Summary (Round 2)
- **Checked Rules**: \`RULE-03\`, API Contract (\`free_shipping_qualified\`)
- **Files Changed in Diff**: \`coupon_service/calculator.py\`, \`coupon_service/checkout.py\`, \`tests/test_checkout.py\`
- **Blocking Issues**:
  - None. Post-discount shipping threshold \`(subtotal_cents - discount_cents) >= 9900\` and boolean serialization are verified by 8/8 unit tests.

VERDICT: APPROVED
EOF
    echo ""
    echo "  -> Reviewer Verdict: VERDICT: APPROVED"
    echo "========================================================================"
    echo " Pipeline Completed Successfully: 1 defect caught & resolved before merge"
    echo "========================================================================"
}

run_live() {
    if ! command -v claude >/dev/null 2>&1; then
        echo "Error: 'claude' CLI not found in PATH. Install Claude Code or run with --simulate." >&2
        exit 1
    fi

    echo "[Stage 1 · PM (Live)] Spawning stateless PM session..."
    claude -p --no-session-persistence \
        --system-prompt-file "$ROLES_DIR/01_pm.md" \
        --allowedTools "Read,Grep,Glob,Write" \
        "Read docs/business_rules.md and coupon_service/*.py, then write artifacts/prd.md for the Transparent Shipping & RULE-03 Free-Shipping Compliance Upgrade."

    echo "[Stage 2 · Architect (Live)] Spawning stateless Architect session..."
    claude -p --no-session-persistence \
        --system-prompt-file "$ROLES_DIR/02_architect.md" \
        --allowedTools "Read,Grep,Glob,Write" \
        "Read artifacts/prd.md, docs/business_rules.md, and coupon_service/*.py, then write artifacts/design.md specifying exact changes to calculator.py, checkout.py, and tests/test_checkout.py."

    MAX_REVIEW_ROUNDS=2
    APPROVED=0
    for (( round=1; round<=MAX_REVIEW_ROUNDS+1; round++ )); do
        echo "[Coder · Round $round (Live)] Spawning stateless Coder session..."
        FEEDBACK_PROMPT=""
        if [[ $round -gt 1 && -f "artifacts/review_round_$((round-1)).md" ]]; then
            FEEDBACK_PROMPT="Address every blocking issue in artifacts/review_round_$((round-1)).md."
        fi
        claude -p --no-session-persistence \
            --system-prompt-file "$ROLES_DIR/03_coder.md" \
            --allowedTools "Read,Edit,Write,Grep,Glob,Bash" \
            "Implement artifacts/prd.md and artifacts/design.md. $FEEDBACK_PROMPT Run 'python3 -m unittest discover -s tests -v' before finishing."

        echo "[Read-Only Reviewer · Round $round (Live)] Spawning clean Read-Only Reviewer session..."
        REVIEW_FILE="artifacts/review_round_${round}.md"
        claude -p --no-session-persistence \
            --system-prompt-file "$ROLES_DIR/04_reviewer.md" \
            --allowedTools "Read,Grep,Glob,Bash" \
            "Audit current 'git diff' against docs/business_rules.md (RULE-03), artifacts/prd.md, and artifacts/design.md. Run unit tests and end with 'VERDICT: APPROVED' or 'VERDICT: CHANGES_REQUESTED'." \
            | tee "$REVIEW_FILE"

        if grep -qE "^VERDICT:[[:space:]]*APPROVED\b" "$REVIEW_FILE"; then
            APPROVED=1
            echo "Reviewer APPROVED in Round $round!"
            break
        fi

        if [[ $round -gt $MAX_REVIEW_ROUNDS ]]; then
            echo "Pipeline halted: Exceeded maximum ($MAX_REVIEW_ROUNDS) review rejection loops without approval." >&2
            exit 1
        fi
        echo "Reviewer requested changes in Round $round — routing back to Coder..."
    done

    if [[ $APPROVED -eq 1 ]]; then
        python3 -m unittest discover -s tests -v
    fi
}

if [[ "$MODE" == "simulate" ]]; then
    run_simulate
else
    run_live
fi
