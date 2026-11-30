#!/usr/bin/env bash
# 一键顺序运行并验证全部 7 种 AI 编程工作流模式的沙盒演练脚本 (--simulate)
set -euo pipefail
export PYTHONDONTWRITEBYTECODE=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PATTERNS_DIR="$SCRIPT_DIR/patterns"

echo "=================================================================="
echo "  AI Coding Workflows · 全量 7 种工程落地模式沙盒回归验证"
echo "=================================================================="

echo ""
echo "[Baseline] 验证共用靶场 demo-project 基准测试套件..."
(cd "$SCRIPT_DIR/demo-project" && python3 -B -m unittest discover -s tests -q)
echo "[Baseline] PASS"

PATTERNS=(
  "01-single-agent-and-skills"
  "02-spec-driven-development"
  "03-role-based-pipeline"
  "04-orchestrator-subagents"
  "05-parallel-fanout-worktree"
  "06-agent-swarm-blackboard"
  "07-autonomous-ralph-loop"
)

PASSED=0
for p in "${PATTERNS[@]}"; do
  DEMO_SCRIPT="$PATTERNS_DIR/$p/demo/run_demo.sh"
  echo ""
  echo "------------------------------------------------------------------"
  echo ">>> Running Pattern: $p"
  echo "------------------------------------------------------------------"
  if [[ ! -x "$DEMO_SCRIPT" ]]; then
    echo "[ERROR] Missing or non-executable script: $DEMO_SCRIPT" >&2
    exit 1
  fi
  if [[ "${1:-}" == "--verbose" ]]; then
    bash "$DEMO_SCRIPT" --simulate
  else
    bash "$DEMO_SCRIPT" --simulate >/dev/null 2>&1
  fi
  echo "[OK] $p (--simulate exited 0)"
  PASSED=$((PASSED + 1))
done

echo ""
echo "=================================================================="
echo "  全部 $PASSED / ${#PATTERNS[@]} 个工作流模式沙盒演练验证通过！"
echo "=================================================================="
