#!/usr/bin/env bash
# Pattern 01: Single Agent Direct Loop + Progressive Skills Demo
# Supports:
#   ./run_demo.sh --simulate       (default: deterministic two-act comparison, 0 API tokens)
#   ./run_demo.sh --live           (runs real `claude -p` with CLAUDE.md + .claude/skills/)
#   ./run_demo.sh --keep-sandbox   (preserves /tmp/wf-p01-XXXXXX for manual inspection)

set -euo pipefail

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
  --simulate       Run deterministic 2-act comparison in /tmp sandbox (default, 0 tokens)
  --live           Invoke local Claude Code CLI (`claude -p`) with mounted CLAUDE.md & Skill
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

SANDBOX_ROOT="$(mktemp -d /tmp/wf-p01-XXXXXX)"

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
  echo "========================================================================"
  echo " Pattern 01 Demo: Single-Agent ReAct Loop & Skills Progressive Disclosure"
  echo " Sandbox Root : ${SANDBOX_ROOT}"
  echo " Mode         : --simulate (Deterministic Sandbox Comparison)"
  echo "========================================================================"
  echo ""

  # ----------------------------------------------------------------------
  # ACT 1: Bare Single Agent (Vague Prompt, No CLAUDE.md, No Skill)
  # ----------------------------------------------------------------------
  local act1_dir="${SANDBOX_ROOT}/act1-bare-agent"
  prepare_workspace "${act1_dir}"

  echo ">>> [第一幕 / Act 1] 裸 Prompt 单 Agent 直驱（无项目规范 / 无领域 Skill）"
  echo "    用户模糊指令: \"修一下满减券门槛不生效的问题\""
  echo ""
  echo "  [Context Window 构成快照 — Act 1]"
  echo "    - Built-in System Prompt + Tool Schemas (Read/Grep/Edit/Bash) : ~1,800 tokens"
  echo "    - User Prompt (\"修一下满减券门槛不生效的问题\")                 :    ~18 tokens"
  echo "    - Project Rules (CLAUDE.md)                                   :      0 tokens (未配置)"
  echo "    - Domain Skills (.claude/skills/*)                            :      0 tokens (未挂载)"
  echo "    - Active Observation: Read(coupon_service/validator.py)       :   ~320 tokens"
  echo ""
  echo "  [ReAct Trace]"
  echo "    1. [Thought] 用户反馈满减门槛不生效，先搜索 min_spend_cents 定位校验逻辑。"
  echo "    2. [Action ] Edit coupon_service/validator.py: 'eligible_amount > coupon.min_spend_cents' -> '>='"

  python3 - "${act1_dir}/coupon_service/validator.py" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
text = p.read_text(encoding="utf-8")
assert "eligible_amount > coupon.min_spend_cents" in text
p.write_text(
    text.replace(
        "eligible_amount > coupon.min_spend_cents",
        "eligible_amount >= coupon.min_spend_cents",
    ),
    encoding="utf-8",
)
PY

  echo "    3. [Action ] Bash: python3 -m unittest discover -s tests -v"
  (
    cd "${act1_dir}"
    python3 -m unittest discover -s tests 2>&1 | sed 's/^/       /'
  )
  echo "    4. [Stop   ] 基础单测 5/5 全绿！裸 Agent 认为修复完毕并结束循环。"
  echo ""
  echo "  [事后独立财务审计 — 检验裸 Agent 遗漏的隐性红线]"
  set +e
  python3 "${SCRIPT_DIR}/skills/financial-money-safety/scripts/audit_money_invariants.py" "${act1_dir}" | sed 's/^/    /'
  local act1_audit_rc=${PIPESTATUS[0]}
  set -e
  echo ""
  echo "  [Act 1 结论] 审计退出码=${act1_audit_rc}（未通过财务安全红线）！"
  echo "    裸 Agent 存在典型的“局部视野盲区”：只盯住字面提到的 validator.py (> 改 >=)，"
  echo "    未查阅财务红线，导致 \$15 订单叠加 \$50 定额券时算出 total_cents = -2300（倒贴 \$23）！"
  echo ""
  echo "------------------------------------------------------------------------"
  echo ""

  # ----------------------------------------------------------------------
  # ACT 2: Single Agent + CLAUDE.md + `financial-money-safety` Skill
  # ----------------------------------------------------------------------
  local act2_dir="${SANDBOX_ROOT}/act2-with-skill"
  prepare_workspace "${act2_dir}"
  cp "${SCRIPT_DIR}/project_rules/CLAUDE.md" "${act2_dir}/CLAUDE.md"
  mkdir -p "${act2_dir}/.claude/skills"
  cp -R "${SCRIPT_DIR}/skills/financial-money-safety" "${act2_dir}/.claude/skills/financial-money-safety"

  echo ">>> [第二幕 / Act 2] 挂载 CLAUDE.md + financial-money-safety Skill（三级渐进式披露）"
  echo "    同一用户模糊指令: \"修一下满减券门槛不生效的问题\""
  echo ""

  # Level 1: Parse only YAML frontmatter
  python3 - "${act2_dir}/.claude/skills/financial-money-safety/SKILL.md" <<'PY'
import pathlib, sys

skill_path = pathlib.Path(sys.argv[1])
raw = skill_path.read_text(encoding="utf-8")
parts = raw.split("---", 2)
frontmatter = parts[1].strip()
body = parts[2].strip()
script_path = skill_path.parent / "scripts" / "audit_money_invariants.py"
script_raw = script_path.read_text(encoding="utf-8")

fm_tokens = max(1, round(len(frontmatter) / 2.2))
body_tokens = max(1, round(len(body) / 2.2))
script_tokens = max(1, round(len(script_raw) / 3.8))

print("  [Progressive Disclosure — Level 1: 启动常驻索引]")
for line in frontmatter.splitlines():
    print(f"    | {line}")
print(f"    -> 常驻上下文开销仅 ~{fm_tokens} tokens（SKILL.md 正文 ~{body_tokens} tokens 与审计脚本 ~{script_tokens} tokens 均未加载）")
print("")
print("  [Progressive Disclosure — Level 2: 意图命中按需加载 SOP]")
print("    1. [Thought] 用户请求涉及“满减券门槛”，语义命中 Skill `financial-money-safety`。")
print("    2. [Action ] Read(.claude/skills/financial-money-safety/SKILL.md) & Read(docs/business_rules.md)")
print(f"       -> 按需注入 3 条财务安全红线（+{body_tokens} tokens）：")
print("          - 红线 1: 门槛必须核对 >= 并覆盖 (threshold-1, threshold, threshold+1) 三点边界")
print("          - 红线 2: 折让金额必须执行 min(discount_cents, subtotal_cents) 封顶防负值")
print("          - 红线 3: 全链路整数美分计价，交付前强制运行 scripts/audit_money_invariants.py")
PY

  echo ""
  echo "  [ReAct 编码与测试闭环]"
  echo "    3. [Action ] Edit coupon_service/validator.py  -> 修复 RULE-01 ('>=' 含等号门槛)"
  echo "    4. [Action ] Edit coupon_service/calculator.py -> 修复 RULE-02 ('min(discount, subtotal_cents)' 折让封顶)"
  echo "    5. [Action ] Write tests/test_money_safety.py  -> 补充三点边界与超大面额券封顶回归单测"

  python3 - "${act2_dir}" <<'PY'
import pathlib, sys

root = pathlib.Path(sys.argv[1])

# 1. Fix RULE-01 in validator.py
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

# 2. Fix RULE-02 in calculator.py
calc_path = root / "coupon_service" / "calculator.py"
calc_src = calc_path.read_text(encoding="utf-8")
assert "return discount, [coupon.code]" in calc_src
calc_path.write_text(
    calc_src.replace(
        "            # BUG (RULE-02): Missing min(discount, subtotal_cents) cap!\n"
        "            return discount, [coupon.code]",
        "            capped_discount = min(discount, subtotal_cents)\n"
        "            return capped_discount, [coupon.code]",
    ),
    encoding="utf-8",
)

# 3. Add boundary & cap unit tests required by SKILL.md SOP
test_path = root / "tests" / "test_money_safety.py"
test_path.write_text(
    '''"""Regression tests required by financial-money-safety Skill."""

import unittest
from coupon_service.models import CartItem, Coupon
from coupon_service.checkout import CheckoutEngine


class TestFinancialMoneySafety(unittest.TestCase):
    def setUp(self) -> None:
        self.engine = CheckoutEngine()

    def test_threshold_three_point_boundaries(self) -> None:
        coupon = Coupon(code="MIN5000", kind="fixed_cents", value=500, min_spend_cents=5000)

        below = self.engine.checkout(
            [CartItem(sku="A", name="Below", unit_price_cents=4999, quantity=1)], [coupon]
        )
        exact = self.engine.checkout(
            [CartItem(sku="B", name="Exact", unit_price_cents=5000, quantity=1)], [coupon]
        )
        above = self.engine.checkout(
            [CartItem(sku="C", name="Above", unit_price_cents=5001, quantity=1)], [coupon]
        )

        self.assertEqual(below.discount_cents, 0)
        self.assertEqual(exact.discount_cents, 500)
        self.assertEqual(exact.applied_codes, ["MIN5000"])
        self.assertEqual(above.discount_cents, 500)

    def test_oversized_fixed_coupon_is_capped_at_subtotal(self) -> None:
        items = [CartItem(sku="COFFEE", name="Beans", unit_price_cents=1500, quantity=1)]
        mega_coupon = Coupon(code="MEGA50", kind="fixed_cents", value=5000, min_spend_cents=1000)
        summary = self.engine.checkout(items, [mega_coupon])

        self.assertEqual(summary.subtotal_cents, 1500)
        self.assertEqual(summary.discount_cents, 1500)
        self.assertEqual(summary.shipping_cents, 1200)
        self.assertEqual(summary.total_cents, 1200)
        self.assertGreaterEqual(summary.total_cents, 0)


if __name__ == "__main__":
    unittest.main()
''',
    encoding="utf-8",
)
PY

  echo ""
  echo "  [Progressive Disclosure — Level 3: 确定性外挂脚本黑盒执行]"
  echo "    6. [Action ] Bash: python3 .claude/skills/financial-money-safety/scripts/audit_money_invariants.py ."
  echo "       (脚本 150+ 行源码不进入 LLM 上下文，仅标准输出审计摘要回传)"
  (
    cd "${act2_dir}"
    python3 .claude/skills/financial-money-safety/scripts/audit_money_invariants.py . | sed 's/^/       /'
  )

  echo ""
  echo "    7. [Action ] Bash: python3 -m unittest discover -s tests -v"
  (
    cd "${act2_dir}"
    python3 -m unittest discover -s tests -v 2>&1 | sed 's/^/       /'
  )

  echo ""
  echo "  [Git 变更统计 — Act 2]"
  (
    cd "${act2_dir}"
    git status -s coupon_service tests | sed 's/^/    /'
  )
  echo ""
  echo "========================================================================"
  echo " [Summary] Pattern 01 Simulation Completed Successfully (Exit Code: 0)"
  echo "  - Act 1 (无 Skill): 仅修 validator.py，漏掉 RULE-02 导致 total_cents=-2300 财务事故"
  echo "  - Act 2 (有 Skill): ~60 tokens 常驻索引 -> 按需读 SOP -> 双修 RULE-01/02 + 66 项审计全绿"
  echo "========================================================================"
}

run_live() {
  if ! command -v claude >/dev/null 2>&1; then
    echo "[ERROR] 'claude' CLI not found in PATH. Install Claude Code or run with --simulate." >&2
    echo "        (Equivalent OpenAI Codex CLI command: codex exec --full-auto \"<prompt>\")" >&2
    exit 1
  fi

  local live_dir="${SANDBOX_ROOT}/live-workspace"
  prepare_workspace "${live_dir}"

  # Mount CLAUDE.md + .claude/skills/financial-money-safety/
  cp "${SCRIPT_DIR}/project_rules/CLAUDE.md" "${live_dir}/CLAUDE.md"
  mkdir -p "${live_dir}/.claude/skills"
  cp -R "${SCRIPT_DIR}/skills/financial-money-safety" "${live_dir}/.claude/skills/financial-money-safety"

  # Also mirror AGENTS.md + .agents/skills/ for developers testing with `codex exec`
  cp "${SCRIPT_DIR}/project_rules/CLAUDE.md" "${live_dir}/AGENTS.md"
  mkdir -p "${live_dir}/.agents/skills"
  cp -R "${SCRIPT_DIR}/skills/financial-money-safety" "${live_dir}/.agents/skills/financial-money-safety"

  echo "========================================================================"
  echo " Pattern 01 Demo: LIVE Execution with Claude Code CLI"
  echo " Workspace : ${live_dir}"
  echo "========================================================================"

  local prompt="用户反馈满减优惠券恰好凑够门槛金额时不生效。请排查并修复 coupon_service 中的门槛与金额计算安全隐患，严格遵守项目规范与匹配的领域 Skill 要求，补充边界单测并完成审计验证。"

  (
    cd "${live_dir}"
    # Note: Equivalent Codex CLI invocation:
    #   codex exec --full-auto "${prompt}"
    claude -p "${prompt}" --allowedTools "Read,Edit,Write,Bash"

    echo ""
    echo ">>> [Host Verification] Running unit tests & financial invariant audit..."
    python3 -m unittest discover -s tests -v
    python3 .claude/skills/financial-money-safety/scripts/audit_money_invariants.py .
  )
}

if [[ "${MODE}" == "simulate" ]]; then
  run_simulate
else
  run_live
fi
