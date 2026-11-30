#!/usr/bin/env bash
# Pattern 06: Autonomous Agent Swarm / Shared Blackboard (Mesh Contract Negotiation)
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEMO_PROJECT_DIR="$(cd "${SCRIPT_DIR}/../../../demo-project" && pwd)"
BLACKBOARD_CLI="${SCRIPT_DIR}/blackboard.py"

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

SANDBOX="$(mktemp -d /tmp/wf-p06-XXXXXX)"
cleanup() {
  if [[ "$KEEP_SANDBOX" -eq 0 && -d "$SANDBOX" ]]; then
    rm -rf "$SANDBOX"
  fi
}
trap cleanup EXIT

WORKSPACE="${SANDBOX}/workspace"
export BLACKBOARD_FILE="${SANDBOX}/board.jsonl"

echo "================================================================================"
echo "🐝 Pattern 06 Demo: Agent Swarm / Shared Blackboard (mode: --${MODE})"
echo "📂 Isolated Temp Sandbox : ${SANDBOX}"
echo "📋 Shared Blackboard Log : ${BLACKBOARD_FILE}"
echo "================================================================================"

# ------------------------------------------------------------------------------
# Step 1: Prepare isolated workspace from shared demo-project & verify baseline
# ------------------------------------------------------------------------------
mkdir -p "${WORKSPACE}"
cp -R "${DEMO_PROJECT_DIR}/." "${WORKSPACE}/"

cd "${WORKSPACE}"
git init -q -b main 2>/dev/null || (git init -q && git checkout -q -b main)
git config user.name "Swarm Demo Bot"
git config user.email "swarm@example.local"
git add .
git commit -q -m "chore: initial demo-project baseline"

echo ""
echo "[Step 1] Workspace initialized on 'main' ($(git rev-parse --short HEAD)); running 5 baseline tests..."
python3 -B -m unittest discover -s tests -q

# ------------------------------------------------------------------------------
# Step 2: Initialize Shared Blackboard & seed autonomous task pool
# ------------------------------------------------------------------------------
echo ""
echo "[Step 2] Initializing Shared Blackboard (board.jsonl + fcntl lock) & seeding 3 peer tasks..."
python3 -B "${BLACKBOARD_CLI}" init --goal "Deliver FEAT-AUDIT end-to-end across Backend, Client SDK, and QA"
python3 -B "${BLACKBOARD_CLI}" add-task --id "TASK-BACKEND" --title "Upgrade CheckoutSummary & format_api_response for FEAT-AUDIT"
python3 -B "${BLACKBOARD_CLI}" add-task --id "TASK-SDK"     --title "Implement coupon_service/client_receipt.py receipt renderer"
python3 -B "${BLACKBOARD_CLI}" add-task --id "TASK-QA"      --title "Write & execute tests/test_e2e_receipt.py contract suite"

# ------------------------------------------------------------------------------
# Step 3: Launch 3 peer Swarm Agents concurrently (Backend, SDK, QA)
# ------------------------------------------------------------------------------
echo ""
echo "[Step 3] Launching 3 peer autonomous agents concurrently (backend-agent, sdk-agent, qa-agent)..."

run_simulated_backend_agent() {
  cd "${WORKSPACE}"
  python3 -B "${BLACKBOARD_CLI}" claim-task --id "TASK-BACKEND" --agent "backend-agent"

  # Wait briefly for sdk-agent's contract question on the shared blackboard
  python3 -B "${BLACKBOARD_CLI}" wait-message --for "backend-agent" --type "question" --timeout 10 >/dev/null

  # Inspect models.py & checkout.py and upgrade backend for FEAT-AUDIT (+ RULE-01/02/03 & FEAT-STACK)
  python3 - <<'PY'
from pathlib import Path

Path("coupon_service/models.py").write_text('''"""Domain models for coupon_service (all monetary values are integer cents)."""

from dataclasses import dataclass, field
from typing import Dict, List, Optional


@dataclass(frozen=True)
class CartItem:
    sku: str
    name: str
    unit_price_cents: int
    quantity: int
    category: str = "general"

    @property
    def line_total_cents(self) -> int:
        return self.unit_price_cents * self.quantity


@dataclass(frozen=True)
class Coupon:
    code: str
    kind: str  # "percent" or "fixed_cents"
    value: int
    min_spend_cents: int = 0
    target_category: Optional[str] = None
    stackable: bool = False


@dataclass
class CheckoutSummary:
    subtotal_cents: int
    discount_cents: int
    shipping_cents: int
    total_cents: int
    applied_codes: List[str] = field(default_factory=list)
    discount_breakdown: List[Dict[str, object]] = field(default_factory=list)
''', encoding="utf-8")

val_path = Path("coupon_service/validator.py")
val_path.write_text(
    val_path.read_text(encoding="utf-8").replace(
        "return eligible_amount > coupon.min_spend_cents",
        "return eligible_amount >= coupon.min_spend_cents",
    ),
    encoding="utf-8",
)

Path("coupon_service/calculator.py").write_text('''"""Discount and shipping fee calculations with per-coupon audit breakdown."""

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


def calculate_discount_with_breakdown(
    items: list[CartItem], subtotal_cents: int, coupons: list[Coupon]
) -> tuple[int, list[str], list[dict]]:
    best_excl_raw = 0
    best_excl_pair: list[tuple[str, int]] = []
    stack_raw = 0
    stack_pairs: list[tuple[str, int]] = []

    for coupon in coupons:
        if not is_coupon_eligible(subtotal_cents, items, coupon):
            continue
        raw_saving = compute_single_coupon_discount(items, subtotal_cents, coupon)
        if coupon.stackable:
            stack_raw += raw_saving
            stack_pairs.append((coupon.code, raw_saving))
        elif raw_saving > best_excl_raw:
            best_excl_raw = raw_saving
            best_excl_pair = [(coupon.code, raw_saving)]

    chosen = best_excl_pair if best_excl_raw >= stack_raw and best_excl_pair else stack_pairs

    remaining_cap = subtotal_cents
    breakdown: list[dict] = []
    applied_codes: list[str] = []
    total_saved = 0
    for code, raw_saving in chosen:
        effective_saved = min(raw_saving, remaining_cap)
        remaining_cap -= effective_saved
        total_saved += effective_saved
        applied_codes.append(code)
        breakdown.append({"code": code, "saved_cents": effective_saved})

    return total_saved, applied_codes, breakdown


def calculate_discount(items: list[CartItem], subtotal_cents: int, coupons: list[Coupon]) -> tuple[int, list[str]]:
    total_saved, applied_codes, _ = calculate_discount_with_breakdown(items, subtotal_cents, coupons)
    return total_saved, applied_codes


def calculate_shipping(subtotal_cents: int, discount_cents: int) -> int:
    if (subtotal_cents - discount_cents) >= FREE_SHIPPING_THRESHOLD_CENTS:
        return 0
    return STANDARD_SHIPPING_CENTS
''', encoding="utf-8")

Path("coupon_service/checkout.py").write_text('''"""Checkout orchestration and FEAT-AUDIT API payload formatting."""

from typing import Iterable, Optional
from .models import CartItem, Coupon, CheckoutSummary
from .validator import validate_cart
from .calculator import calculate_discount_with_breakdown, calculate_shipping


class CheckoutEngine:
    """Stateless checkout service."""

    def checkout(
        self,
        items: Iterable[CartItem],
        coupons: Optional[Iterable[Coupon]] = None,
    ) -> CheckoutSummary:
        valid_items = validate_cart(items)
        coupon_list = list(coupons) if coupons else []

        subtotal = sum(i.line_total_cents for i in valid_items)
        discount, applied_codes, breakdown = calculate_discount_with_breakdown(
            valid_items, subtotal, coupon_list
        )
        shipping = calculate_shipping(subtotal, discount)
        total = subtotal - discount + shipping

        return CheckoutSummary(
            subtotal_cents=subtotal,
            discount_cents=discount,
            shipping_cents=shipping,
            total_cents=total,
            applied_codes=applied_codes,
            discount_breakdown=breakdown,
        )


def format_api_response(summary: CheckoutSummary) -> dict:
    """Serialize CheckoutSummary into an HTTP JSON-ready dictionary (FEAT-AUDIT)."""
    return {
        "currency": "USD",
        "subtotal_cents": summary.subtotal_cents,
        "discount_cents": summary.discount_cents,
        "shipping_cents": summary.shipping_cents,
        "total_cents": summary.total_cents,
        "applied_codes": list(summary.applied_codes),
        "discount_breakdown": [dict(entry) for entry in summary.discount_breakdown],
        "free_shipping_qualified": summary.shipping_cents == 0,
    }
''', encoding="utf-8")
PY

  SCHEMA_JSON='{"discount_breakdown":[{"code":"str","saved_cents":"int (capped so sum == discount_cents)"}],"free_shipping_qualified":"bool (shipping_cents == 0)"}'
  python3 -B "${BLACKBOARD_CLI}" post \
    --from "backend-agent" \
    --to "@sdk-agent,@qa-agent" \
    --type "contract" \
    --msg "Original CheckoutSummary only had applied_codes. Upgraded models.py & format_api_response: per-coupon field is strictly 'saved_cents' (int cents, NOT 'amount') plus 'free_shipping_qualified' (bool)." \
    --schema-json "${SCHEMA_JSON}"

  python3 -B "${BLACKBOARD_CLI}" complete-task \
    --id "TASK-BACKEND" \
    --agent "backend-agent" \
    --summary "Added discount_breakdown[{code,saved_cents}] & free_shipping_qualified"

  python3 -B "${BLACKBOARD_CLI}" post \
    --from "backend-agent" \
    --to "@sdk-agent,@qa-agent" \
    --type "done" \
    --msg "Backend checkout.py & models.py ready; baseline compatibility preserved."
  echo "  -> [backend-agent] Published [CONTRACT] & completed TASK-BACKEND"
}

run_simulated_sdk_agent() {
  cd "${WORKSPACE}"
  python3 -B "${BLACKBOARD_CLI}" claim-task --id "TASK-SDK" --agent "sdk-agent"

  python3 -B "${BLACKBOARD_CLI}" post \
    --from "sdk-agent" \
    --to "@backend-agent" \
    --type "question" \
    --msg "Building coupon_service/client_receipt.py. CheckoutSummary currently lacks per-coupon savings — should SDK expect key 'amount' or 'saved_cents' inside discount_breakdown?"

  # Block reactively until backend-agent posts the authoritative [CONTRACT]
  CONTRACT_EVENT="$(python3 -B "${BLACKBOARD_CLI}" wait-message --for "sdk-agent" --type "contract" --from "backend-agent" --timeout 15)"

  # Verify the field name from the contract event dynamically before writing client_receipt.py
  SAVINGS_KEY="$(python3 -c 'import json,sys; ev=json.loads(sys.argv[1]); print(list(ev["schema"]["discount_breakdown"][0].keys())[1])' "${CONTRACT_EVENT}")"

  python3 -B "${BLACKBOARD_CLI}" post \
    --from "sdk-agent" \
    --to "@backend-agent,@qa-agent" \
    --type "ack" \
    --msg "Confirmed contract key '${SAVINGS_KEY}' (switching away from assumed 'amount') + 'free_shipping_qualified'. Exposing render_customer_receipt(payload: dict) -> str in coupon_service/client_receipt.py."

  python3 - "${SAVINGS_KEY}" <<'PY'
import sys
from pathlib import Path

savings_key = sys.argv[1]
assert savings_key == "saved_cents", f"Unexpected contract key: {savings_key}"

Path("coupon_service/client_receipt.py").write_text('''"""Client-side SDK consumer that renders customer receipts from format_api_response JSON."""

from typing import Any, Mapping


def _fmt_usd(cents: int) -> str:
    return f"${cents / 100:.2f}"


def render_customer_receipt(api_payload: Mapping[str, Any]) -> str:
    """Parse FEAT-AUDIT API JSON payload and render a formatted plain-text receipt."""
    currency = api_payload.get("currency", "USD")
    subtotal = int(api_payload["subtotal_cents"])
    discount = int(api_payload["discount_cents"])
    shipping = int(api_payload["shipping_cents"])
    total = int(api_payload["total_cents"])
    free_shipping = bool(api_payload["free_shipping_qualified"])
    breakdown = list(api_payload.get("discount_breakdown", []))

    lines = [
        f"=== CUSTOMER RECEIPT ({currency}) ===",
        f"Subtotal        : {_fmt_usd(subtotal)}",
    ]

    if breakdown:
        lines.append("Coupon Savings  :")
        for item in breakdown:
            code = str(item["code"])
            saved_cents = int(item["saved_cents"])
            lines.append(f"  - [{code}] -{_fmt_usd(saved_cents)}")
    else:
        lines.append("Coupon Savings  : (none)")

    lines.append(f"Total Discount  : -{_fmt_usd(discount)}")
    if free_shipping:
        lines.append("Shipping        : FREE (Qualified)")
    else:
        lines.append(f"Shipping        : {_fmt_usd(shipping)}")
    lines.append(f"Total Payable   : {_fmt_usd(total)}")
    return "\\n".join(lines)
''', encoding="utf-8")
PY

  python3 -B "${BLACKBOARD_CLI}" complete-task \
    --id "TASK-SDK" \
    --agent "sdk-agent" \
    --summary "Created coupon_service/client_receipt.py aligned with saved_cents contract"

  python3 -B "${BLACKBOARD_CLI}" post \
    --from "sdk-agent" \
    --to "@qa-agent" \
    --type "done" \
    --msg "coupon_service/client_receipt.py ready for E2E integration tests."
  echo "  -> [sdk-agent] Aligned to 'saved_cents' [CONTRACT], sent [ACK], & completed TASK-SDK"
}

run_simulated_qa_agent() {
  cd "${WORKSPACE}"
  python3 -B "${BLACKBOARD_CLI}" claim-task --id "TASK-QA" --agent "qa-agent"

  # Wait for both Backend's [CONTRACT] and SDK's [ACK] on the blackboard
  python3 -B "${BLACKBOARD_CLI}" wait-message --for "qa-agent" --type "contract" --from "backend-agent" --timeout 15 >/dev/null
  python3 -B "${BLACKBOARD_CLI}" wait-message --for "qa-agent" --type "ack" --from "sdk-agent" --timeout 15 >/dev/null

  python3 - <<'PY'
from pathlib import Path

Path("tests/test_e2e_receipt.py").write_text('''"""End-to-end contract & receipt integration tests authored by qa-agent from Blackboard."""

import unittest
from coupon_service.models import CartItem, Coupon
from coupon_service.checkout import CheckoutEngine, format_api_response
from coupon_service.client_receipt import render_customer_receipt


class TestFeatAuditEndToEndReceipt(unittest.TestCase):
    def setUp(self) -> None:
        self.engine = CheckoutEngine()

    def test_e2e_multi_coupon_breakdown_and_receipt_lines(self) -> None:
        items = [CartItem(sku="PRO-KB", name="Split Keyboard", unit_price_cents=12000, quantity=1)]
        coupons = [
            Coupon(code="STK_500", kind="fixed_cents", value=500, min_spend_cents=2000, stackable=True),
            Coupon(code="STK_10PCT", kind="percent", value=10, min_spend_cents=2000, stackable=True),
        ]
        payload = format_api_response(self.engine.checkout(items, coupons))

        self.assertEqual(
            payload["discount_breakdown"],
            [
                {"code": "STK_500", "saved_cents": 500},
                {"code": "STK_10PCT", "saved_cents": 1200},
            ],
        )
        self.assertEqual(
            sum(entry["saved_cents"] for entry in payload["discount_breakdown"]),
            payload["discount_cents"],
        )
        # 12000 - 1700 = 10300 >= 9900 -> qualifies for free shipping!
        self.assertTrue(payload["free_shipping_qualified"])

        receipt = render_customer_receipt(payload)
        self.assertIn("[STK_500] -$5.00", receipt)
        self.assertIn("[STK_10PCT] -$12.00", receipt)
        self.assertIn("Shipping        : FREE (Qualified)", receipt)
        self.assertIn("Total Payable   : $103.00", receipt)

    def test_e2e_post_discount_drops_below_free_shipping_threshold(self) -> None:
        items = [CartItem(sku="HEADSET", name="Studio Headset", unit_price_cents=10500, quantity=1)]
        coupons = [Coupon(code="VIP1500", kind="fixed_cents", value=1500, min_spend_cents=5000)]
        payload = format_api_response(self.engine.checkout(items, coupons))

        # 10500 - 1500 = 9000 < 9900 -> does NOT qualify for free shipping
        self.assertFalse(payload["free_shipping_qualified"])
        self.assertEqual(payload["shipping_cents"], 1200)
        receipt = render_customer_receipt(payload)
        self.assertIn("Shipping        : $12.00", receipt)
        self.assertIn("Total Payable   : $102.00", receipt)

    def test_e2e_capped_coupon_breakdown_matches_subtotal(self) -> None:
        items = [CartItem(sku="CABLE", name="USB-C Cable", unit_price_cents=900, quantity=1)]
        coupons = [Coupon(code="GIFT2000", kind="fixed_cents", value=2000, min_spend_cents=0)]
        payload = format_api_response(self.engine.checkout(items, coupons))

        self.assertEqual(payload["discount_cents"], 900)
        self.assertEqual(payload["discount_breakdown"], [{"code": "GIFT2000", "saved_cents": 900}])

    def test_e2e_no_coupon_receipt_fallback(self) -> None:
        items = [CartItem(sku="NOTE", name="Notebook", unit_price_cents=2500, quantity=1)]
        payload = format_api_response(self.engine.checkout(items))
        self.assertEqual(payload["discount_breakdown"], [])
        self.assertFalse(payload["free_shipping_qualified"])
        receipt = render_customer_receipt(payload)
        self.assertIn("Coupon Savings  : (none)", receipt)
''', encoding="utf-8")
PY

  # Wait until both TASK-BACKEND and TASK-SDK transition to 'done' before running E2E suite
  python3 -B "${BLACKBOARD_CLI}" wait-tasks --ids "TASK-BACKEND,TASK-SDK" --timeout 20

  TEST_OUT="$(python3 -B -m unittest discover -s tests -v 2>&1)"
  echo "${TEST_OUT}" > "${SANDBOX}/qa_test_run.log"

  python3 -B "${BLACKBOARD_CLI}" complete-task \
    --id "TASK-QA" \
    --agent "qa-agent" \
    --summary "9/9 unit & E2E contract tests passed on first run"

  python3 -B "${BLACKBOARD_CLI}" post \
    --from "qa-agent" \
    --to "@all" \
    --type "done" \
    --msg "E2E integration verified on first run: 9/9 tests green (5 baseline + 4 FEAT-AUDIT receipt tests), zero contract mismatch!"
  echo "  -> [qa-agent] Executed E2E integration suite (9/9 PASS on first try) & completed TASK-QA"
}

run_live_swarm() {
  if ! command -v claude >/dev/null 2>&1; then
    echo "Error: '--live' requires the 'claude' CLI to be installed and authenticated." >&2
    exit 1
  fi

  (
    cd "${WORKSPACE}"
    claude -p "You are backend-agent in a 3-agent swarm sharing BLACKBOARD_FILE=${BLACKBOARD_FILE}.
1. Run: python3 ${BLACKBOARD_CLI} claim-task --id TASK-BACKEND --agent backend-agent
2. Read docs/business_rules.md (FEAT-AUDIT, RULE-01..03, FEAT-STACK) and upgrade ONLY coupon_service/models.py, validator.py, calculator.py, and checkout.py so format_api_response adds discount_breakdown: [{'code': str, 'saved_cents': int}] and free_shipping_qualified: bool.
3. Post the exact JSON schema to @sdk-agent,@qa-agent via: python3 ${BLACKBOARD_CLI} post --from backend-agent --to @sdk-agent,@qa-agent --type contract --msg '...'
4. Mark done via: python3 ${BLACKBOARD_CLI} complete-task --id TASK-BACKEND --agent backend-agent --summary 'Backend FEAT-AUDIT ready'" \
      --allowedTools "Read,Edit,Write,Bash" >/dev/null 2>&1
  ) &
  PID_BE=$!

  (
    cd "${WORKSPACE}"
    claude -p "You are sdk-agent in a 3-agent swarm sharing BLACKBOARD_FILE=${BLACKBOARD_FILE}.
1. Claim TASK-SDK via python3 ${BLACKBOARD_CLI} claim-task --id TASK-SDK --agent sdk-agent
2. Wait for backend-agent's contract via python3 ${BLACKBOARD_CLI} wait-message --for sdk-agent --type contract --timeout 120
3. Create ONLY coupon_service/client_receipt.py exposing render_customer_receipt(api_payload: dict) -> str matching the exact contract fields, post an --type ack message to @backend-agent,@qa-agent, and complete-task TASK-SDK." \
      --allowedTools "Read,Edit,Write,Bash" >/dev/null 2>&1
  ) &
  PID_SDK=$!

  (
    cd "${WORKSPACE}"
    claude -p "You are qa-agent in a 3-agent swarm sharing BLACKBOARD_FILE=${BLACKBOARD_FILE}.
1. Claim TASK-QA via python3 ${BLACKBOARD_CLI} claim-task --id TASK-QA --agent qa-agent
2. Wait for TASK-BACKEND and TASK-SDK via python3 ${BLACKBOARD_CLI} wait-tasks --ids TASK-BACKEND,TASK-SDK --timeout 180
3. Read the blackboard via python3 ${BLACKBOARD_CLI} render-board, create ONLY tests/test_e2e_receipt.py, run python3 -m unittest discover -s tests -v, post --type done to @all, and complete-task TASK-QA." \
      --allowedTools "Read,Edit,Write,Bash" >/dev/null 2>&1
  ) &
  PID_QA=$!

  wait "$PID_BE" "$PID_SDK" "$PID_QA"
  (cd "${WORKSPACE}" && python3 -B -m unittest discover -s tests -v > "${SANDBOX}/qa_test_run.log" 2>&1)
}

if [[ "$MODE" == "simulate" ]]; then
  run_simulated_backend_agent &
  PID_BE=$!
  run_simulated_sdk_agent &
  PID_SDK=$!
  run_simulated_qa_agent &
  PID_QA=$!
  wait "$PID_BE" "$PID_SDK" "$PID_QA"
else
  run_live_swarm
fi

# ------------------------------------------------------------------------------
# Step 4: Inspect E2E test execution log, sample receipt, and Blackboard timeline
# ------------------------------------------------------------------------------
echo ""
echo "[Step 4] E2E Test Execution Output (captured by qa-agent):"
cat "${SANDBOX}/qa_test_run.log"

echo ""
echo "[Step 5] Sample End-to-End Customer Receipt Rendered by client_receipt.py:"
python3 -B - <<'PY'
from coupon_service.models import CartItem, Coupon
from coupon_service.checkout import CheckoutEngine, format_api_response
from coupon_service.client_receipt import render_customer_receipt

engine = CheckoutEngine()
items = [CartItem(sku="PRO-KB", name="Split Keyboard", unit_price_cents=12000, quantity=1)]
coupons = [
    Coupon(code="STK_500", kind="fixed_cents", value=500, min_spend_cents=2000, stackable=True),
    Coupon(code="STK_10PCT", kind="percent", value=10, min_spend_cents=2000, stackable=True),
]
print(render_customer_receipt(format_api_response(engine.checkout(items, coupons))))
PY

echo ""
echo "[Step 6] Rendering Complete Shared Blackboard Timeline:"
python3 -B "${BLACKBOARD_CLI}" render-board

echo ""
echo "✅ Pattern 06 Demo completed successfully (exit code 0)."
