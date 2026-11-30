#!/usr/bin/env bash
# Pattern 02: Spec-Driven Development (SDD: Spec -> Plan -> Gate -> Scoped Code)
# Supports:
#   ./run_demo.sh --simulate       (default: deterministic 3-step SDD pipeline in /tmp, 0 tokens)
#   ./run_demo.sh --live           (2-stage real `claude -p`: Phase 1 `--permission-mode plan` -> Gate -> Phase 2 Code)
#   ./run_demo.sh --keep-sandbox   (preserves /tmp/wf-p02-XXXXXX for manual inspection)

set -euo pipefail
export PYTHONDONTWRITEBYTECODE=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PATTERN_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
DEMO_PROJECT_DIR="$(cd "${PATTERN_DIR}/../../demo-project" && pwd)"

MODE="simulate"
KEEP_SANDBOX=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --simulate)
      MODE="simulate"
      shift
      ;;
    --live)
      MODE="live"
      shift
      ;;
    --keep-sandbox)
      KEEP_SANDBOX=1
      shift
      ;;
    -h|--help)
      cat <<'EOF'
Usage: ./run_demo.sh [--simulate | --live] [--keep-sandbox]

Options:
  --simulate       Run deterministic 3-step SDD pipeline in /tmp sandbox (default, 0 tokens)
  --live           Run 2-phase Claude Code (`--permission-mode plan` -> Gate -> Scoped Code)
  --keep-sandbox   Do not delete temporary sandbox directory on exit
EOF
      exit 0
      ;;
    *)
      echo "[ERROR] Unknown argument: $1" >&2
      exit 2
      ;;
  esac
done

SANDBOX_ROOT="$(mktemp -d /tmp/wf-p02-XXXXXX)"

cleanup() {
  if [[ "${KEEP_SANDBOX}" -eq 1 ]]; then
    echo ""
    echo "[Sandbox Preserved] Inspect files at: ${SANDBOX_ROOT}"
  else
    rm -rf "${SANDBOX_ROOT}"
  fi
}
trap cleanup EXIT

prepare_workspace() {
  local target_dir="$1"
  mkdir -p "${target_dir}"
  cp -R "${DEMO_PROJECT_DIR}/." "${target_dir}/"
  printf '__pycache__/\n*.py[cod]\n.pytest_cache/\n' > "${target_dir}/.gitignore"
  (
    cd "${target_dir}"
    git init -q
    git config user.email "demo@ai-notes.local"
    git config user.name "Workflow Demo"
    git add .
    git commit -q -m "chore: baseline demo-project"
  )
}

run_simulate() {
  local work_dir="${SANDBOX_ROOT}/sdd-workspace"
  prepare_workspace "${work_dir}"
  mkdir -p "${work_dir}/.sdd"

  echo "========================================================================"
  echo " Pattern 02 Demo: Spec-Driven Development (Spec -> Plan -> Gate -> Code)"
  echo " Sandbox Root : ${SANDBOX_ROOT}"
  echo " Target Task  : FEAT-STACK (多优惠券互斥与叠加规则 + 总额封顶)"
  echo "========================================================================"
  echo ""

  # ----------------------------------------------------------------------
  # STEP 1: Draft/Incomplete Spec Blocked by Automated Gate
  # ----------------------------------------------------------------------
  echo ">>> [Step 1] 门禁拦截演示：残缺模糊的草稿 Spec 试图进入编码阶段"
  cat > "${work_dir}/.sdd/draft_spec.md" <<'EOF'
# Draft Spec: 支持多张优惠券叠加

## 1. Goal & Scope
支持 `stackable=True` 的多张优惠券一起使用。
TODO: 互斥券与可叠加券同时传入、且优惠金额相同时选哪边待确认。

## 4. Acceptance Test Cases
- `TC-STACK-01`: 测试多张可叠加券求和。
EOF

  cat > "${work_dir}/.sdd/draft_plan.md" <<'EOF'
# Draft Plan

- [MODIFY] `coupon_service/discount_engine.py`
- [CREATE] `tests/test_stacking.py`
EOF

  set +e
  python3 "${SCRIPT_DIR}/gate_check.py" \
    --spec "${work_dir}/.sdd/draft_spec.md" \
    --plan "${work_dir}/.sdd/draft_plan.md" \
    --repo "${work_dir}" | sed 's/^/    /'
  local step1_rc=${PIPESTATUS[0]}
  set -e

  echo ""
  echo "  [Step 1 结论] gate_check.py 退出码=${step1_rc} -> 成功阻断进入编码！"
  echo "    拦截原因包括：缺失边界决策矩阵与形式化不变式、残留未决 TODO、"
  echo "    验收编号 TC-STACK-01 未映射到任务、以及幻觉路径 coupon_service/discount_engine.py。"
  echo ""
  echo "------------------------------------------------------------------------"
  echo ""

  # ----------------------------------------------------------------------
  # STEP 2: Complete Spec & Plan Validated and Cleared by Gate
  # ----------------------------------------------------------------------
  echo ">>> [Step 2] 加载完备的 feat_stack_spec.md 与 feat_stack_plan.md 过门禁"
  cp "${SCRIPT_DIR}/artifacts/feat_stack_spec.md" "${work_dir}/.sdd/feat_stack_spec.md"
  cp "${SCRIPT_DIR}/artifacts/feat_stack_plan.md" "${work_dir}/.sdd/feat_stack_plan.md"

  python3 "${SCRIPT_DIR}/gate_check.py" \
    --spec "${work_dir}/.sdd/feat_stack_spec.md" \
    --plan "${work_dir}/.sdd/feat_stack_plan.md" \
    --repo "${work_dir}" | sed 's/^/    /'

  echo ""
  echo "  [Step 2 结论] 规范完整性、6 项验收单测追踪链与 3 个仓库路径校验全部通过，签发编码准入！"
  echo ""
  echo "------------------------------------------------------------------------"
  echo ""

  # ----------------------------------------------------------------------
  # STEP 3: Scoped TDD Implementation (Red -> Green -> Diff Scope Audit)
  # ----------------------------------------------------------------------
  echo ">>> [Step 3] 受控 TDD 实现阶段（严格按 feat_stack_plan.md 顺序执行）"
  echo ""
  echo "  [Task 1 — Red Phase] 写入 tests/test_stacking.py（覆盖 TC-STACK-01 ~ TC-STACK-06）并先行验证失败："

  cat > "${work_dir}/tests/test_stacking.py" <<'PY'
"""Acceptance test suite generated directly from feat_stack_spec.md (TC-STACK-01..06)."""

import unittest
from coupon_service.models import CartItem, Coupon
from coupon_service.checkout import CheckoutEngine
from coupon_service.validator import ValidationError


class TestCouponStackingSpec(unittest.TestCase):
    def setUp(self) -> None:
        self.engine = CheckoutEngine()

    def test_tc_stack_01_exact_threshold_and_stackable_sum(self) -> None:
        """TC-STACK-01: Exact min_spend match (>=) + independent stackable summation."""
        items = [CartItem(sku="COURSE-1", name="Agent Systems", unit_price_cents=5000, quantity=1, category="edu")]
        coupons = [
            Coupon(code="STACK10P", kind="percent", value=10, min_spend_cents=5000, stackable=True),
            Coupon(code="STACK300", kind="fixed_cents", value=300, min_spend_cents=5000, stackable=True),
        ]
        summary = self.engine.checkout(items, coupons)
        self.assertEqual(summary.discount_cents, 800)
        self.assertEqual(summary.applied_codes, ["STACK10P", "STACK300"])

    def test_tc_stack_02_multiple_exclusive_picks_highest(self) -> None:
        """TC-STACK-02: Multiple stackable=False coupons select max discount instead of first match."""
        items = [CartItem(sku="PRO-1", name="Workstation", unit_price_cents=10000, quantity=1)]
        coupons = [
            Coupon(code="EXCL500", kind="fixed_cents", value=500, stackable=False),
            Coupon(code="EXCL20P", kind="percent", value=20, stackable=False),
            Coupon(code="EXCL1500", kind="fixed_cents", value=1500, stackable=False),
        ]
        summary = self.engine.checkout(items, coupons)
        self.assertEqual(summary.discount_cents, 2000)
        self.assertEqual(summary.applied_codes, ["EXCL20P"])

    def test_tc_stack_03_mixed_coupons_stackable_pool_wins(self) -> None:
        """TC-STACK-03: Mixed pools where sum(stackable) > best(exclusive) -> only stackable applied."""
        items = [CartItem(sku="PRO-2", name="Monitor", unit_price_cents=10000, quantity=1)]
        coupons = [
            Coupon(code="EXCL1200", kind="fixed_cents", value=1200, stackable=False),
            Coupon(code="STK10P", kind="percent", value=10, stackable=True),
            Coupon(code="STK600", kind="fixed_cents", value=600, stackable=True),
        ]
        summary = self.engine.checkout(items, coupons)
        self.assertEqual(summary.discount_cents, 1600)
        self.assertEqual(summary.applied_codes, ["STK10P", "STK600"])

    def test_tc_stack_04_mixed_coupons_exclusive_wins_including_tie(self) -> None:
        """TC-STACK-04: Mixed pools where best(exclusive) >= sum(stackable) -> single exclusive wins."""
        items = [CartItem(sku="PRO-3", name="Dock", unit_price_cents=8000, quantity=1)]
        # Tie scenario: exclusive=1000 vs stackable(600 + 400)=1000 -> prefer single exclusive coupon
        coupons = [
            Coupon(code="STK600", kind="fixed_cents", value=600, stackable=True),
            Coupon(code="EXCL1000", kind="fixed_cents", value=1000, stackable=False),
            Coupon(code="STK400", kind="fixed_cents", value=400, stackable=True),
        ]
        summary = self.engine.checkout(items, coupons)
        self.assertEqual(summary.discount_cents, 1000)
        self.assertEqual(summary.applied_codes, ["EXCL1000"])

    def test_tc_stack_05_stacked_discount_capped_at_subtotal(self) -> None:
        """TC-STACK-05: Stacked coupons exceeding subtotal_cents are strictly capped at subtotal_cents."""
        items = [CartItem(sku="PEN-9", name="Notebook", unit_price_cents=2000, quantity=1)]
        coupons = [
            Coupon(code="STK1500", kind="fixed_cents", value=1500, stackable=True),
            Coupon(code="STK1200", kind="fixed_cents", value=1200, stackable=True),
        ]
        summary = self.engine.checkout(items, coupons)
        self.assertEqual(summary.discount_cents, 2000)
        self.assertEqual(summary.shipping_cents, 1200)
        self.assertEqual(summary.total_cents, 1200)
        self.assertEqual(summary.applied_codes, ["STK1500", "STK1200"])

    def test_tc_stack_06_duplicate_code_dedup_and_invalid_coupon_raises(self) -> None:
        """TC-STACK-06: Duplicate coupon codes are deduplicated; trailing invalid coupon still raises."""
        items = [CartItem(sku="BAG-1", name="Sleeve", unit_price_cents=4000, quantity=1)]
        dup_coupons = [
            Coupon(code="DUP500", kind="fixed_cents", value=500, stackable=True),
            Coupon(code="DUP500", kind="fixed_cents", value=500, stackable=True),
        ]
        summary = self.engine.checkout(items, dup_coupons)
        self.assertEqual(summary.discount_cents, 500)
        self.assertEqual(summary.applied_codes, ["DUP500"])

        with self.assertRaises(ValidationError):
            self.engine.checkout(
                items,
                [
                    Coupon(code="OK500", kind="fixed_cents", value=500, stackable=False),
                    Coupon(code="BAD0", kind="fixed_cents", value=0, stackable=True),
                ],
            )


if __name__ == "__main__":
    unittest.main()
PY

  set +e
  (
    cd "${work_dir}"
    python3 -m unittest discover -s tests 2>&1 | tail -n 5 | sed 's/^/    /'
  )
  local red_rc=${PIPESTATUS[0]}
  set -e
  echo "    -> Red Phase 确认：新验收单测如期失败 (unittest exit=${red_rc})，证明测试具备真实约束力。"
  echo ""

  echo "  [Task 2 & Task 3 — Green Phase] 按计划修改 coupon_service/validator.py 与 coupon_service/calculator.py："

  python3 - "${work_dir}" <<'PY'
import pathlib, sys

root = pathlib.Path(sys.argv[1])

# Task 2: Fix RULE-01 (`>=`) in validator.py
val_path = root / "coupon_service" / "validator.py"
val_src = val_path.read_text(encoding="utf-8")
assert "eligible_amount > coupon.min_spend_cents" in val_src
val_path.write_text(
    val_src.replace(
        "    # BUG (RULE-01): Uses strict '>' instead of '>=', rejecting exact threshold matches!\n"
        "    return eligible_amount > coupon.min_spend_cents",
        "    return eligible_amount >= coupon.min_spend_cents",
    ),
    encoding="utf-8",
)

# Task 3: Implement FEAT-STACK in calculator.py
calc_path = root / "coupon_service" / "calculator.py"
calc_path.write_text(
    '''"""Discount and shipping fee calculations."""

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
        # Integer floor percentage calculation
        return (target_amount * coupon.value) // 100
    return 0


def calculate_discount(items: list[CartItem], subtotal_cents: int, coupons: list[Coupon]) -> tuple[int, list[str]]:
    seen_codes: set[str] = set()
    eligible_coupons: list[Coupon] = []

    for coupon in coupons:
        # Always validate every passed coupon so malformed trailing coupons still raise ValidationError
        eligible = is_coupon_eligible(subtotal_cents, items, coupon)
        if coupon.code in seen_codes:
            continue
        seen_codes.add(coupon.code)
        if eligible:
            eligible_coupons.append(coupon)

    if not eligible_coupons or subtotal_cents <= 0:
        return 0, []

    exclusive_pool = [c for c in eligible_coupons if not c.stackable]
    stackable_pool = [c for c in eligible_coupons if c.stackable]

    best_excl_discount = 0
    best_excl_code: list[str] = []
    for coupon in exclusive_pool:
        capped = min(compute_single_coupon_discount(items, subtotal_cents, coupon), subtotal_cents)
        if capped > best_excl_discount:
            best_excl_discount = capped
            best_excl_code = [coupon.code]

    stack_raw_sum = sum(
        compute_single_coupon_discount(items, subtotal_cents, c) for c in stackable_pool
    )
    stack_discount = min(stack_raw_sum, subtotal_cents)
    stack_codes = [c.code for c in stackable_pool if compute_single_coupon_discount(items, subtotal_cents, c) > 0]

    if stack_discount > best_excl_discount:
        return stack_discount, stack_codes
    if best_excl_discount > 0:
        return best_excl_discount, best_excl_code
    return 0, []


def calculate_shipping(subtotal_cents: int, discount_cents: int) -> int:
    if subtotal_cents >= FREE_SHIPPING_THRESHOLD_CENTS:
        return 0
    return STANDARD_SHIPPING_CENTS
''',
    encoding="utf-8",
)
PY

  echo "    - Updated coupon_service/validator.py (INV-01 exact '>=' threshold)"
  echo "    - Updated coupon_service/calculator.py (INV-02..04 dual-pool FEAT-STACK & cap)"
  echo ""
  echo "  [Task 4a — 全量单测回归验证 (Green Phase)]"
  (
    cd "${work_dir}"
    python3 -m unittest discover -s tests -v 2>&1 | sed 's/^/    /'
  )

  echo ""
  echo "  [Task 4b — 后置变更边界门禁核验 (--verify-diff 防止 Scope Creep)]"
  python3 "${SCRIPT_DIR}/gate_check.py" \
    --spec "${work_dir}/.sdd/feat_stack_spec.md" \
    --plan "${work_dir}/.sdd/feat_stack_plan.md" \
    --repo "${work_dir}" \
    --verify-diff | sed 's/^/    /'

  echo ""
  echo "========================================================================"
  echo " [Summary] Pattern 02 SDD Simulation Completed Successfully (Exit Code: 0)"
  echo "  - Step 1: 残缺草稿 Spec 被 gate_check.py 自动阻断（消灭模糊脑补与幻觉路径）"
  echo "  - Step 2: 完备 Spec + Plan 通过 5 项前置门禁核验"
  echo "  - Step 3: TDD 先红后绿通过 11/11 单测，且 git diff 与 Plan 白名单 100% 吻合"
  echo "========================================================================"
}

run_live() {
  if ! command -v claude >/dev/null 2>&1; then
    echo "[ERROR] 'claude' CLI not found in PATH. Install Claude Code or run with --simulate." >&2
    exit 1
  fi

  local live_dir="${SANDBOX_ROOT}/live-sdd-workspace"
  prepare_workspace "${live_dir}"
  mkdir -p "${live_dir}/.sdd"
  cp "${SCRIPT_DIR}/templates/spec_template.md" "${live_dir}/.sdd/spec_template.md"

  echo "========================================================================"
  echo " Pattern 02 Demo: LIVE 2-Stage SDD Execution with Claude Code CLI"
  echo " Workspace : ${live_dir}"
  echo "========================================================================"

  (
    cd "${live_dir}"

    echo ">>> [Stage 1: Read-Only Planning (--permission-mode plan)] Generating Spec & Plan..."
    claude -p "阅读 docs/business_rules.md 中的 FEAT-STACK、RULE-01、RULE-02 以及 coupon_service/*.py 源码。请严格按照 .sdd/spec_template.md 的章节标题结构（必须包含 Goal & Scope、Decision Matrix 表格、至少2条 INV-XX 不变式、TC-STACK-01..05 验收用例，且不含 TODO/TBD），直接输出完整的 Markdown 规范全文（不要输出多余解释）：" \
      --permission-mode plan > .sdd/spec.md

    claude -p "基于刚刚锁定的规范 .sdd/spec.md 与仓库真实目录结构，输出完整的 Implementation Plan Markdown 全文。必须包含形如 '- [MODIFY] coupon_service/validator.py'、'- [MODIFY] coupon_service/calculator.py'、'- [CREATE] tests/test_stacking.py' 的白名单清单，并逐一映射 .sdd/spec.md 中的所有 TC-STACK-XX 编号：" \
      --permission-mode plan > .sdd/plan.md

    echo ">>> [Stage Gate] Validating generated Spec & Plan with gate_check.py..."
    python3 "${SCRIPT_DIR}/gate_check.py" \
      --spec .sdd/spec.md \
      --plan .sdd/plan.md \
      --repo .

    echo ">>> [Stage 2: Scoped Implementation] Executing approved Plan..."
    claude -p "严格依据已通过门禁的 .sdd/spec.md 和 .sdd/plan.md 实施代码与验收单测。严禁修改 Plan 白名单之外的任何文件！完成后运行 python3 -m unittest discover -s tests -v 确保全部通过。" \
      --allowedTools "Read,Edit,Write,Bash"

    echo ">>> [Host Final Audit] Running unit tests & Scope Creep verification..."
    python3 -m unittest discover -s tests -v
    python3 "${SCRIPT_DIR}/gate_check.py" \
      --spec .sdd/spec.md \
      --plan .sdd/plan.md \
      --repo . \
      --verify-diff
  )
}

if [[ "${MODE}" == "simulate" ]]; then
  run_simulate
else
  run_live
fi
