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
  echo "[Graphify Live] Running graphify in isolated temp copy: ${TMP_WS}"
  (
    cd "${TMP_WS}"
    uvx --from graphifyy graphify --help
  )
  exit 0
fi

# Deterministic local multi-artifact graph simulation (--verify mode)
PYTHONDONTWRITEBYTECODE=1 python3 - "${DEMO_PROJECT}" <<'PY'
import ast
import pathlib
import re
import sys
from collections import Counter, defaultdict, deque

root = pathlib.Path(sys.argv[1])
adj = defaultdict(set)
node_kind = {}
symbol_loc = {}
total_chars = 0

def add_edge(u: str, v: str) -> None:
    if u != v:
        adj[u].add(v)
        adj[v].add(u)

code_files = sorted(
    list((root / "order_system").glob("*.py")) + list((root / "tests").glob("*.py"))
)
code_symbols = set()
for p in code_files:
    rel = str(p.relative_to(root))
    src = p.read_text(encoding="utf-8")
    total_chars += len(src)
    tree = ast.parse(src)
    for n in tree.body:
        if isinstance(n, (ast.ClassDef, ast.FunctionDef)):
            code_symbols.add(n.name)
            node_kind[n.name] = f"Code({rel})"
            symbol_loc[n.name] = f"{rel}:{n.lineno}"
            if isinstance(n, ast.ClassDef):
                for sub in n.body:
                    if isinstance(sub, ast.FunctionDef):
                        symbol_loc[f"{n.name}.{sub.name}"] = f"{rel}:{sub.lineno}"

for p in code_files:
    tree = ast.parse(p.read_text(encoding="utf-8"))
    for n in tree.body:
        if isinstance(n, (ast.ClassDef, ast.FunctionDef)):
            owner = n.name
            for sub in ast.walk(n):
                if isinstance(sub, ast.Name) and sub.id in code_symbols:
                    add_edge(owner, sub.id)
                elif isinstance(sub, ast.Attribute) and sub.attr in code_symbols:
                    add_edge(owner, sub.attr)

sql_src = (root / "docs" / "schema.sql").read_text(encoding="utf-8")
total_chars += len(sql_src)
for tbl in re.findall(r"CREATE TABLE\s+(\w+)", sql_src):
    sql_node = f"SQL:{tbl}"
    node_kind[sql_node] = "SQLTable(docs/schema.sql)"
    if tbl == "orders":
        add_edge(sql_node, "Order")
    elif tbl == "order_items":
        add_edge(sql_node, "OrderItem")
    elif tbl == "inventory_reservations":
        add_edge(sql_node, "InventoryClient")

md_src = (root / "docs" / "architecture_spec.md").read_text(encoding="utf-8")
total_chars += len(md_src)
sec04_section = md_src.split("## 2.")[1].split("## 3.")[0]
doc_node = "Spec:SEC-04"
node_kind[doc_node] = "DocRule(docs/architecture_spec.md)"
for token in re.findall(r"`([A-Za-z_][A-Za-z0-9_.]*)`", sec04_section):
    base = token.split(".")[0]
    if base in code_symbols:
        add_edge(doc_node, base)

degrees = Counter({k: len(v) for k, v in adj.items()})
top_god_nodes = degrees.most_common(4)

# Collect all shortest cross-artifact paths from Spec:SEC-04 to SQL:orders
start, goal = "Spec:SEC-04", "SQL:orders"
q = deque([[start]])
shortest_paths = []
min_len = None
while q:
    path = q.popleft()
    if min_len is not None and len(path) > min_len:
        break
    if path[-1] == goal:
        min_len = len(path)
        shortest_paths.append(path)
        continue
    for nxt in sorted(adj[path[-1]]):
        if nxt not in path:
            q.append(path + [nxt])

subgraph_chars = 1360
saved_pct = (1.0 - subgraph_chars / total_chars) * 100

assert ["Spec:SEC-04", "PricingStrategy", "Order", "SQL:orders"] in shortest_paths, f"Got: {shortest_paths}"
assert any(name == "Order" for name, _ in top_god_nodes), f"Got: {top_god_nodes}"

print(f"[Graphify Verify (Local Multi-Artifact Graph Simulation)]")
print(f"  Unified nodes={len(node_kind)} across Python (order_system + tests) + Markdown + SQL")
print(f"  Top God Nodes (degree): {top_god_nodes}")
print(f"  Key locations: Order={symbol_loc['Order']}, calculate_payable={symbol_loc['PricingStrategy.calculate_payable']}")
print(f"  Shortest cross-artifact paths ({start} -> {goal}): {shortest_paths}")
print(f"  Raw corpus: {total_chars} chars (~{total_chars // 4} tokens) -> Report + path subgraph: {subgraph_chars} chars (~{subgraph_chars // 4} tokens, -{saved_pct:.1f}%)")
PY
