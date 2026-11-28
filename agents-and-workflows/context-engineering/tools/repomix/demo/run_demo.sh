#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEMO_PROJECT="$(cd "${SCRIPT_DIR}/../../../demo-project" && pwd)"
MODE="${1:---verify}"

case "${MODE}" in
  --verify|--live) ;;
  *)
    echo "Usage: $0 [--verify|--live]" >&2
    exit 2
    ;;
esac

if [[ "${MODE}" == "--live" ]]; then
  TMP_WS="$(mktemp -d)"
  trap 'rm -rf "${TMP_WS}"' EXIT
  npx -y repomix "${DEMO_PROJECT}/order_system" --style markdown -o "${TMP_WS}/full.md"
  npx -y repomix "${DEMO_PROJECT}/order_system" --compress --remove-comments --remove-empty-lines --style markdown -o "${TMP_WS}/compressed.md"
  echo "[Repomix Live] Full bundle bytes:       $(wc -c < "${TMP_WS}/full.md")"
  echo "[Repomix Live] Compressed bundle bytes: $(wc -c < "${TMP_WS}/compressed.md")"
  exit 0
fi

# Deterministic local AST skeletonizer simulation (--verify mode)
PYTHONDONTWRITEBYTECODE=1 python3 - "${DEMO_PROJECT}/order_system" <<'PY'
import ast
import pathlib
import sys

pkg_dir = pathlib.Path(sys.argv[1])

def format_signature_header(src: str, lines: list, fn_node: ast.AST, indent: str = "") -> list:
    out = []
    for d in fn_node.decorator_list:
        out.append(f"{indent}@{ast.unparse(d)}")
    # Extract full multi-line def header up to the line before first body statement
    first_body_line = fn_node.body[0].lineno
    header_lines = [lines[i].strip() for i in range(fn_node.lineno - 1, first_body_line - 1)]
    joined_sig = " ".join(header_lines)
    out.append(f"{indent}{joined_sig} ...")
    return out

def render_skeleton(src: str) -> str:
    tree = ast.parse(src)
    lines = src.splitlines()
    out = []
    for node in tree.body:
        if isinstance(node, (ast.Import, ast.ImportFrom)):
            out.append(ast.unparse(node))
        elif isinstance(node, ast.Assign):
            targets = ", ".join(ast.unparse(t) for t in node.targets)
            out.append(f"{targets} = ...")
        elif isinstance(node, ast.AnnAssign):
            target = ast.unparse(node.target)
            ann = ast.unparse(node.annotation)
            out.append(f"{target}: {ann} = ...")
        elif isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef)):
            out.extend(format_signature_header(src, lines, node, indent=""))
        elif isinstance(node, ast.ClassDef):
            for d in node.decorator_list:
                out.append(f"@{ast.unparse(d)}")
            out.append(lines[node.lineno - 1].rstrip())
            for sub in node.body:
                if isinstance(sub, (ast.FunctionDef, ast.AsyncFunctionDef)):
                    out.extend(format_signature_header(src, lines, sub, indent="    "))
                elif isinstance(sub, ast.AnnAssign):
                    out.append(f"    {ast.unparse(sub)}")
                elif isinstance(sub, ast.Assign):
                    out.append(f"    {ast.unparse(sub)}")
    return "\n".join(out)

raw_total = 0
compressed_total = 0
pricing_stats = ()
skeletons = {}

for p in sorted(pkg_dir.glob("*.py")):
    src = p.read_text(encoding="utf-8")
    skel = render_skeleton(src)
    skeletons[p.name] = skel
    raw_total += len(src)
    compressed_total += len(skel)
    if p.name == "pricing.py":
        pricing_stats = (len(src.splitlines()), len(src), len(skel.splitlines()), len(skel))

ratio = (1.0 - compressed_total / raw_total) * 100
p_raw_lines, p_raw_chars, p_comp_lines, p_comp_chars = pricing_stats
p_ratio = (1.0 - p_comp_chars / p_raw_chars) * 100

# Verify multi-line signature, dataclass decorator, and enum members are 100% preserved
assert "inventory: InventoryClient" in skeletons["service.py"] and "-> None:" in skeletons["service.py"], (
    f"Multi-line __init__ signature broken: {skeletons['service.py']}"
)
assert "@dataclass(frozen=True)" in skeletons["models.py"], "Missing @dataclass decorator"
assert "BLACK_GOLD = 'BLACK_GOLD'" in skeletons["models.py"], "Missing DiscountTier enum members"
assert "LegacyCsvReportExporter" in skeletons["legacy_unused.py"], "Expected dead code retained in static skeleton"
assert ratio > 50.0

print(f"[Repomix Verify (Local AST Skeleton Simulation)]")
print(f"  order_system/ raw: {raw_total} chars -> skeleton: {compressed_total} chars (-{ratio:.1f}%)")
print(f"  pricing.py raw:    {p_raw_lines} lines / {p_raw_chars} chars -> skeleton: {p_comp_lines} lines / {p_comp_chars} chars (-{p_ratio:.1f}%)")
print(f"  Multi-line signatures, @dataclass decorators, and Enum members preserved: OK")
print("--- pricing.py Skeleton ---")
print(skeletons["pricing.py"])
PY
