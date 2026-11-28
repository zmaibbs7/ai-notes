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
  cp -R "${DEMO_PROJECT}/." "${TMP_WS}/"
  echo "[CodeGraph Live] Initializing real SQLite code graph in isolated copy: ${TMP_WS}"
  (
    cd "${TMP_WS}"
    git init -q
    git add .
    git -c user.name="demo" -c user.email="demo@example.com" commit -qm "init demo-project"
    npx -y @colbymchenry/codegraph init -i
  )
  exit 0
fi

# Deterministic local AST call-graph & blast-radius simulation (--verify mode)
PYTHONDONTWRITEBYTECODE=1 python3 - "${DEMO_PROJECT}" <<'PY'
import ast
import pathlib
import sys
from collections import defaultdict, deque

root = pathlib.Path(sys.argv[1])
py_files = sorted(
    p for p in list((root / "order_system").glob("*.py")) + list((root / "tests").glob("*.py"))
)

defined_in = {}
qualified_lines = {}
node_sources = {}
file_refs = defaultdict(set)
raw_chars = 0

for path in py_files:
    rel = str(path.relative_to(root))
    src = path.read_text(encoding="utf-8")
    raw_chars += len(src)
    tree = ast.parse(src, filename=rel)
    for top in tree.body:
        if isinstance(top, (ast.ClassDef, ast.FunctionDef, ast.AsyncFunctionDef)):
            defined_in[top.name] = (rel, top.lineno)
            qualified_lines[top.name] = (rel, top.lineno)
            node_sources[top.name] = ast.get_source_segment(src, top) or ""
            if isinstance(top, ast.ClassDef):
                for sub in top.body:
                    if isinstance(sub, (ast.FunctionDef, ast.AsyncFunctionDef)):
                        qname = f"{top.name}.{sub.name}"
                        qualified_lines[qname] = (rel, sub.lineno)
                        node_sources[qname] = ast.get_source_segment(src, sub) or ""
    for node in ast.walk(tree):
        if isinstance(node, ast.Name):
            file_refs[rel].add(node.id)
        elif isinstance(node, ast.Attribute):
            file_refs[rel].add(node.attr)

reverse_file_edges = defaultdict(set)
symbol_users = defaultdict(set)
for caller_file, names in file_refs.items():
    for name in names:
        if name in defined_in:
            def_file, _ = defined_in[name]
            if def_file != caller_file:
                reverse_file_edges[def_file].add(caller_file)
                symbol_users[name].add(caller_file)

target_symbol = "DiscountTier"
start_file, start_line = defined_in[target_symbol]
visited = set(symbol_users[target_symbol])
queue = deque(visited)
while queue:
    curr = queue.popleft()
    for upstream in reverse_file_edges.get(curr, ()):
        if upstream not in visited:
            visited.add(upstream)
            queue.append(upstream)

dead_files = [
    str(p.relative_to(root))
    for p in sorted((root / "order_system").glob("*.py"))
    if p.name != "__init__.py"
    and str(p.relative_to(root)) not in reverse_file_edges
    and str(p.relative_to(root)) != "order_system/service.py"
]

# Compute targeted subgraph payload size (JSON topology summary + 3 exact symbol slices)
subgraph_slices = (
    node_sources["DiscountTier"]
    + "\n"
    + node_sources["resolve_pricing_strategy"]
    + "\n"
    + node_sources["VIPPricingStrategy.compute_discount_cents"]
)
subgraph_chars = len(subgraph_slices) + 520  # +520 chars for impact JSON metadata
raw_tokens = raw_chars // 4
sub_tokens = subgraph_chars // 4
saved_pct = (1.0 - subgraph_chars / raw_chars) * 100

assert "order_system/pricing.py" in symbol_users[target_symbol]
assert "tests/test_order_system.py" in visited
assert "order_system/legacy_unused.py" in dead_files

print(f"[CodeGraph Verify (Local AST Simulation)]")
print(f"  Symbol locations:")
for sym in ["DiscountTier", "VIPPricingStrategy.compute_discount_cents", "resolve_pricing_strategy", "OrderService.checkout", "OrderSystemTestCase"]:
    f_rel, ln = qualified_lines[sym]
    print(f"    - {sym}: {f_rel}:{ln}")
print(f"  Direct symbol users: {sorted(symbol_users[target_symbol])}")
print(f"  Transitive blast radius: {sorted(visited)}")
print(f"  Affected tests: {[f for f in sorted(visited) if f.startswith('tests/')]}")
print(f"  Isolated dead-code modules: {dead_files}")
print(f"  Full 7 Python files: {raw_chars} chars (~{raw_tokens} tokens) -> Subgraph + slices: {subgraph_chars} chars (~{sub_tokens} tokens, -{saved_pct:.1f}%)")
PY
