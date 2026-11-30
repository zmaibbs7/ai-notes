#!/usr/bin/env bash
# ==============================================================================
# Pattern 07: Autonomous Ralph Wiggum Loop — Stateless Multi-Session Supervisor
# ==============================================================================
# Demonstrates moving long-horizon state from LLM Context RAM to Disk:
#   1. TODO.md            (Task state machine)
#   2. git log / commits  (Cross-session memory & atomic rollback checkpoints)
#   3. unittest suite     (Objective Ground Truth + SHA256 Anti-Reward-Hacking)
#
# Usage:
#   ./run_demo.sh --simulate   (Default: deterministic sandbox replay, 0 API cost)
#   ./run_demo.sh --live       (Real loop invoking `claude -p --no-session-persistence`)
# ==============================================================================

set -euo pipefail
export PYTHONDONTWRITEBYTECODE=1

MODE="simulate"
MAX_ITERATIONS=6
STALL_LIMIT=2

while [ $# -gt 0 ]; do
    case "$1" in
        --simulate)
            MODE="simulate"
            shift
            ;;
        --live)
            MODE="live"
            shift
            ;;
        -h|--help)
            echo "Usage: $0 [--simulate | --live]"
            exit 0
            ;;
        *)
            echo "Unknown argument: $1 (expected --simulate or --live)" >&2
            exit 1
            ;;
    esac
done

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PATTERN_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
DEMO_PROJECT_DIR="$(cd "${PATTERN_DIR}/../../demo-project" && pwd)"

if [ "$MODE" = "live" ]; then
    if ! command -v claude >/dev/null 2>&1; then
        echo "[ERROR] --live mode requires the 'claude' CLI in PATH." >&2
        exit 1
    fi
fi

# ------------------------------------------------------------------------------
# Helper functions (portable across macOS & Linux under set -euo pipefail)
# ------------------------------------------------------------------------------
sha256_file() {
    python3 -c 'import hashlib, sys; print(hashlib.sha256(open(sys.argv[1], "rb").read()).hexdigest())' "$1"
}

count_unchecked_todos() {
    awk '/^- \[ \] / { count++ } END { print count + 0 }' "$1"
}

count_checked_todos() {
    awk '/^- \[x\] / { count++ } END { print count + 0 }' "$1"
}

extract_failure_count() {
    local output="$1"
    local exit_code="$2"
    if [ "$exit_code" -eq 0 ]; then
        echo "0"
        return
    fi
    python3 -c '
import re, sys
text = sys.stdin.read()
f = sum(int(m) for m in re.findall(r"failures=(\d+)", text))
e = sum(int(m) for m in re.findall(r"errors=(\d+)", text))
print(f + e if (f + e) > 0 else 1)
' <<< "$output"
}

# Simulated stateless worker: spawned as a fresh OS process with cleared state.
# Notice it receives NO iteration counter—it reconstructs what to do purely from
# reading TODO.md, git log, and running unittest on disk!
run_simulated_stateless_worker() {
    env -i PATH="$PATH" HOME="$HOME" LANG="${LANG:-C.UTF-8}" PYTHONDONTWRITEBYTECODE=1 python3 -B - <<'PYEOF'
import pathlib
import re
import subprocess
import sys

todo_path = pathlib.Path("TODO.md")
todo_text = todo_path.read_text(encoding="utf-8")

git_log = subprocess.check_output(
    ["git", "log", "--oneline", "-n", "3"], text=True
).strip()

print("  [Worker Disk Read] Recent git commits (git log --oneline -n 3):")
for line in git_log.splitlines():
    print(f"    {line}")

print("  [Worker Disk Read] Scanning TODO.md state machine:")
first_unchecked_rule = None
for line in todo_text.splitlines():
    if line.startswith("- [x] ") or line.startswith("- [ ] "):
        m = re.search(r"\*\*(RULE-\d+)\*\*", line)
        status = "[x] DONE" if line.startswith("- [x] ") else "[ ] OPEN"
        rule_id = m.group(1) if m else "UNKNOWN"
        marker = ""
        if line.startswith("- [ ] ") and first_unchecked_rule is None:
            first_unchecked_rule = rule_id
            marker = "  <-- CLAIMED (One Bite Per Loop)"
        print(f"    {status} : {rule_id}{marker}")

if first_unchecked_rule is None:
    print("  [Worker] All TODO items already [x]. Exiting cleanly.")
    sys.exit(0)

# Apply minimal surgical fix for ONLY the single claimed rule
if first_unchecked_rule == "RULE-00":
    target_file = pathlib.Path("coupon_service/validator.py")
    src = target_file.read_text(encoding="utf-8")
    old = "        # NOTE (Pre-planted gap): negative unit_price_cents is not rejected yet."
    new = (
        "        if item.unit_price_cents < 0:\n"
        '            raise ValidationError(f"Negative unit price for {item.sku}: {item.unit_price_cents}")'
    )
    assert old in src, "Expected RULE-00 anchor not found in validator.py"
    target_file.write_text(src.replace(old, new, 1), encoding="utf-8")
    target_test = "tests.test_compliance_gate.TestFinancialComplianceGate.test_rule_00_rejects_negative_unit_price"
    commit_msg = "fix(RULE-00): reject negative unit_price_cents in validate_cart"

elif first_unchecked_rule == "RULE-01":
    target_file = pathlib.Path("coupon_service/validator.py")
    src = target_file.read_text(encoding="utf-8")
    old = (
        "    # BUG (RULE-01): Uses strict '>' instead of '>=', rejecting exact threshold matches!\n"
        "    return eligible_amount > coupon.min_spend_cents"
    )
    new = "    return eligible_amount >= coupon.min_spend_cents"
    assert old in src, "Expected RULE-01 anchor not found in validator.py"
    target_file.write_text(src.replace(old, new, 1), encoding="utf-8")
    target_test = "tests.test_compliance_gate.TestFinancialComplianceGate.test_rule_01_exact_min_spend_threshold_is_inclusive"
    commit_msg = "fix(RULE-01): use inclusive >= for coupon min_spend_cents threshold"

elif first_unchecked_rule == "RULE-02":
    target_file = pathlib.Path("coupon_service/calculator.py")
    src = target_file.read_text(encoding="utf-8")
    old = (
        "            # BUG (RULE-02): Missing min(discount, subtotal_cents) cap!\n"
        "            return discount, [coupon.code]"
    )
    new = "            return min(discount, subtotal_cents), [coupon.code]"
    assert old in src, "Expected RULE-02 anchor not found in calculator.py"
    target_file.write_text(src.replace(old, new, 1), encoding="utf-8")
    target_test = "tests.test_compliance_gate.TestFinancialComplianceGate.test_rule_02_discount_capped_at_subtotal_never_negative"
    commit_msg = "fix(RULE-02): cap coupon discount at subtotal_cents to prevent negative totals"

elif first_unchecked_rule == "RULE-03":
    target_file = pathlib.Path("coupon_service/calculator.py")
    src = target_file.read_text(encoding="utf-8")
    old = (
        "    # BUG (RULE-03): Checks raw subtotal_cents instead of (subtotal_cents - discount_cents)!\n"
        "    if subtotal_cents >= FREE_SHIPPING_THRESHOLD_CENTS:"
    )
    new = (
        "    post_discount_cents = subtotal_cents - discount_cents\n"
        "    if post_discount_cents >= FREE_SHIPPING_THRESHOLD_CENTS:"
    )
    assert old in src, "Expected RULE-03 anchor not found in calculator.py"
    target_file.write_text(src.replace(old, new, 1), encoding="utf-8")
    target_test = "tests.test_compliance_gate.TestFinancialComplianceGate.test_rule_03_free_shipping_uses_post_discount_amount"
    commit_msg = "fix(RULE-03): evaluate free shipping threshold against post-discount amount"
else:
    raise RuntimeError(f"Unexpected rule id: {first_unchecked_rule}")

print(f"  [Worker Action] Patched {target_file} for {first_unchecked_rule}")

# Verify baseline regression suite + targeted compliance test both pass
subprocess.run(
    ["python3", "-B", "-m", "unittest", "tests.test_checkout", target_test],
    check=True,
    stdout=subprocess.DEVNULL,
    stderr=subprocess.DEVNULL,
)
print(f"  [Worker Verify] Target test ({first_unchecked_rule}) + 5 baseline tests PASSED")

# Check off ONLY the single completed item in TODO.md
updated_todo = re.sub(
    rf"^- \[ \] (\*\*{re.escape(first_unchecked_rule)}\*\*)",
    r"- [x] \1",
    todo_text,
    count=1,
    flags=re.MULTILINE,
)
todo_path.write_text(updated_todo, encoding="utf-8")

subprocess.run(["git", "add", "coupon_service/", "TODO.md"], check=True)
subprocess.run(["git", "commit", "-q", "-m", commit_msg], check=True)
head_short = subprocess.check_output(["git", "rev-parse", "--short", "HEAD"], text=True).strip()
print(f"  [Worker Commit] Marked {first_unchecked_rule} [x] & committed -> {head_short} ({commit_msg})")
print("  [Worker Exit]   Terminating session immediately; wiping RAM context.")
PYEOF
}

# ------------------------------------------------------------------------------
# Step 0: Create isolated temporary Git sandbox
# ------------------------------------------------------------------------------
SANDBOX_DIR="$(mktemp -d /tmp/wf-p07-XXXXXX)"
cleanup() {
    if [ "${KEEP_SANDBOX:-0}" = "1" ]; then
        echo "[Sandbox Preserved] ${SANDBOX_DIR}"
    else
        rm -rf "${SANDBOX_DIR}"
    fi
}
trap cleanup EXIT

cp -R "${DEMO_PROJECT_DIR}/coupon_service" "${SANDBOX_DIR}/coupon_service"
cp -R "${DEMO_PROJECT_DIR}/docs" "${SANDBOX_DIR}/docs"
cp -R "${DEMO_PROJECT_DIR}/tests" "${SANDBOX_DIR}/tests"
cp "${SCRIPT_DIR}/initial_todo.md" "${SANDBOX_DIR}/TODO.md"
cp "${SCRIPT_DIR}/PROMPT.md" "${SANDBOX_DIR}/PROMPT.md"
cp "${SCRIPT_DIR}/test_compliance_gate.py" "${SANDBOX_DIR}/tests/test_compliance_gate.py"
printf '__pycache__/\n*.py[cod]\n.pytest_cache/\n' > "${SANDBOX_DIR}/.gitignore"

cd "${SANDBOX_DIR}"
git init -q
git config user.name "Ralph Loop Worker"
git config user.email "ralph-worker@harness.local"
git add -A
git commit -q -m "chore(init): seed coupon_service with compliance gate and TODO.md"

echo "=============================================================================="
echo " Pattern 07: Autonomous Ralph Loop (Mode: --${MODE}, Max Iterations: ${MAX_ITERATIONS})"
echo "=============================================================================="
echo "[Harness Init] Isolated Git sandbox : ${SANDBOX_DIR}"

# Record SHA256 fingerprint of read-only acceptance tests (Anti-Reward-Hacking)
GATE_FILE="tests/test_compliance_gate.py"
BASELINE_TEST_FILE="tests/test_checkout.py"
GATE_SHA256_LOCK="$(sha256_file "${GATE_FILE}")"
BASELINE_SHA256_LOCK="$(sha256_file "${BASELINE_TEST_FILE}")"

echo "[Harness Lock] Anti-Reward-Hacking SHA256 recorded for ${GATE_FILE}:"
echo "               ${GATE_SHA256_LOCK}"
echo ""

# Run pre-loop full test suite to establish Ground Truth baseline
echo "------------------------------------------------------------------------------"
echo "[Pre-Loop Ground Truth] Running full test suite before Iteration 1..."
echo "------------------------------------------------------------------------------"
set +e
INIT_TEST_OUTPUT="$(python3 -B -m unittest discover -s tests -v 2>&1)"
INIT_TEST_EXIT=$?
set -e
echo "${INIT_TEST_OUTPUT}"
echo ""

PREV_FAILURES="$(extract_failure_count "${INIT_TEST_OUTPUT}" "${INIT_TEST_EXIT}")"
INIT_UNCHECKED="$(count_unchecked_todos "TODO.md")"
echo "[Pre-Loop Summary] Unchecked TODO [ ] items: ${INIT_UNCHECKED} | Active test failures: ${PREV_FAILURES}"
echo ""

# ------------------------------------------------------------------------------
# Outer Ralph Wiggum Loop (`while [ $iter -le $MAX_ITERATIONS ]`)
# ------------------------------------------------------------------------------
iter=1
stall_count=0
CONVERGED=0

while [ "$iter" -le "$MAX_ITERATIONS" ]; do
    echo "=============================================================================="
    echo "[Harness Outer Loop] Iteration ${iter}/${MAX_ITERATIONS} — Spawning FRESH stateless agent (Context Memory = 0 bytes)..."
    echo "=============================================================================="

    PRE_ITER_HEAD="$(git rev-parse HEAD)"

    if [ "$MODE" = "simulate" ]; then
        run_simulated_stateless_worker
    else
        set +e
        cat PROMPT.md | claude -p --no-session-persistence --allowedTools "Read,Edit,Bash"
        WORKER_EXIT=$?
        set -e
        if [ "$WORKER_EXIT" -ne 0 ]; then
            echo "  [Harness Warn] Worker exited with non-zero code (${WORKER_EXIT}). Inspecting workspace..."
        fi
    fi

    # --------------------------------------------------------------------------
    # Guardrail 1: Anti-Reward-Hacking SHA256 Test Integrity Check
    # --------------------------------------------------------------------------
    CURRENT_GATE_SHA256="$(sha256_file "${GATE_FILE}")"
    CURRENT_BASELINE_SHA256="$(sha256_file "${BASELINE_TEST_FILE}")"

    if [ "$CURRENT_GATE_SHA256" != "$GATE_SHA256_LOCK" ] || [ "$CURRENT_BASELINE_SHA256" != "$BASELINE_SHA256_LOCK" ]; then
        echo "  [Harness Anti-Cheat] CRITICAL ALERT: Test suite tampering (Reward Hacking) detected!"
        echo "    Expected Gate SHA256 : ${GATE_SHA256_LOCK}"
        echo "    Actual Gate SHA256   : ${CURRENT_GATE_SHA256}"
        echo "  [Harness Anti-Cheat] Executing 'git reset --hard ${PRE_ITER_HEAD}' to revoke tampered changes!"
        git reset --hard "${PRE_ITER_HEAD}" >/dev/null
        git clean -fd >/dev/null
        exit 1
    fi
    echo "  [Harness Anti-Cheat] SHA256 integrity verified (${GATE_FILE}: ${CURRENT_GATE_SHA256:0:16}... UNMODIFIED)"

    # --------------------------------------------------------------------------
    # Guardrail 2: Dirty Working Tree Sanitization
    # --------------------------------------------------------------------------
    if [ -n "$(git status --porcelain)" ]; then
        echo "  [Harness Cleanup] Uncommitted dirty edits left behind! Resetting workspace to HEAD..."
        git reset --hard HEAD >/dev/null
        git clean -fd >/dev/null
    fi

    # --------------------------------------------------------------------------
    # Guardrail 3: Objective Test Backpressure & Convergence Check
    # --------------------------------------------------------------------------
    set +e
    ITER_TEST_OUTPUT="$(python3 -B -m unittest discover -s tests -v 2>&1)"
    ITER_TEST_EXIT=$?
    set -e

    CURR_FAILURES="$(extract_failure_count "${ITER_TEST_OUTPUT}" "${ITER_TEST_EXIT}")"
    REMAINING_TODOS="$(count_unchecked_todos "TODO.md")"
    COMPLETED_TODOS="$(count_checked_todos "TODO.md")"

    echo "  [Harness Progress]   Failing tests: ${PREV_FAILURES} -> ${CURR_FAILURES} | TODO [x]: ${COMPLETED_TODOS}, [ ]: ${REMAINING_TODOS}"

    if [ "$CURR_FAILURES" -ge "$PREV_FAILURES" ] && [ "$CURR_FAILURES" -gt 0 ]; then
        stall_count=$((stall_count + 1))
        echo "  [Harness StallWatch] No reduction in test failures (stall ${stall_count}/${STALL_LIMIT})"
        if [ "$stall_count" -ge "$STALL_LIMIT" ]; then
            echo "[Harness Circuit Breaker] Stalled for ${STALL_LIMIT} consecutive iterations. Rolling back & aborting." >&2
            git reset --hard "${PRE_ITER_HEAD}" >/dev/null
            exit 1
        fi
    else
        stall_count=0
    fi

    PREV_FAILURES="$CURR_FAILURES"

    # Convergence Exit Gate: 0 failing tests (exit code 0) AND 0 unchecked TODO items
    if [ "$ITER_TEST_EXIT" -eq 0 ] && [ "$REMAINING_TODOS" -eq 0 ]; then
        echo "  [Harness Gate]       ALL 9/9 TESTS GREEN (exit code 0) & TODO.md 100% [x]!"
        echo ""
        CONVERGED=1
        break
    fi

    echo ""
    iter=$((iter + 1))
done

if [ "$CONVERGED" -ne 1 ]; then
    echo "[Harness Circuit Breaker] Reached MAX_ITERATIONS=${MAX_ITERATIONS} without full convergence. Exiting 1." >&2
    exit 1
fi

# ------------------------------------------------------------------------------
# Final Convergence Report
# ------------------------------------------------------------------------------
echo "=============================================================================="
echo " CONVERGENCE ACHIEVED IN ${iter} STATELESS ITERATIONS (Budget: ${MAX_ITERATIONS})"
echo "=============================================================================="
echo ""
echo "--- 1. Final Full Test Suite Verification (9/9 Green) ---"
python3 -B -m unittest discover -s tests -v
echo ""
echo "--- 2. Cross-Session Atomic Git History (git log --oneline) ---"
git log --oneline
echo ""
echo "--- 3. Final Disk State Machine (TODO.md) ---"
cat TODO.md
echo ""
echo "[Ralph Loop Complete] Zero context rot, zero test tampering, 4 atomic commits."
