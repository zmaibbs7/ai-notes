#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
JSON_FILE="$(cd "${SCRIPT_DIR}/../../../demo-project/fixtures" && pwd)/verbose_api_payload.json"
MODE="${1:---verify}"

case "${MODE}" in
  --verify|--live) ;;
  *)
    echo "Usage: $0 [--verify|--live]" >&2
    exit 2
    ;;
esac

if [[ "${MODE}" == "--live" ]]; then
  uvx --python 3.13 --from "headroom-ai" headroom --help
  exit 0
fi

# Deterministic local Headroom CCR (Compress-Cache-Retrieve) simulation (--verify mode)
PYTHONDONTWRITEBYTECODE=1 python3 - "${JSON_FILE}" <<'PY'
import hashlib
import json
import pathlib
import sys
from collections import Counter

raw_str = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
payload = json.loads(raw_str)
records = payload["records"]

handle = "ccr_" + hashlib.sha256(raw_str.encode("utf-8")).hexdigest()[:8]
ccr_store = {handle: {r["order_id"]: r for r in records}}

status_counts = Counter(r["status"] for r in records)
dominant_status, _ = status_counts.most_common(1)[0]

kept_samples = [records[0]]
anomalies = [r for r in records[1:] if r["status"] != dominant_status]
omitted_ids = [r["order_id"] for r in records[1:] if r["status"] == dominant_status]

def strip_redundant_trace(rec: dict) -> dict:
    return {k: v for k, v in rec.items() if k != "gateway_trace_header"}

compressed_view = {
    "tool_name": payload["tool_name"],
    "environment": payload["environment"],
    "ccr_handle": handle,
    "summary": {
        "total_records": len(records),
        "status_distribution": dict(status_counts),
        "shared_fields": list(records[0].keys()),
        "elided_constant_pattern": "gateway_trace_header='x-envoy-upstream-service-time=*ms;region=ap-east-1;az=zone-b'",
    },
    "sample_normal_record": strip_redundant_trace(kept_samples[0]),
    "preserved_anomalies": [strip_redundant_trace(a) for a in anomalies],
    "omitted_normal_order_ids": f"{omitted_ids[0]}..{omitted_ids[-1]} ({len(omitted_ids)} records cached; call headroom_retrieve('{handle}', order_id) if needed)",
}

comp_str = json.dumps(compressed_view, indent=2)
saved_pct = (1.0 - len(comp_str) / len(raw_str)) * 100
retrieved = ccr_store[handle]["ORD-9013"]

assert saved_pct > 70.0
assert any(a["order_id"] == "ORD-9010" for a in anomalies)
assert any(a["order_id"] == "ORD-9020" for a in anomalies)
assert retrieved["subtotal_cents"] == 35000

print(f"[Headroom Verify (Local CCR Simulation)]")
print(f"  Raw JSON:        {len(raw_str.splitlines())} lines / {len(raw_str)} chars (~{len(raw_str) // 4} tokens)")
print(f"  CCR compressed:  {len(comp_str.splitlines())} lines / {len(comp_str)} chars (~{len(comp_str) // 4} tokens, -{saved_pct:.1f}%)")
print(f"  Handle:          {handle}")
print(f"  Retrieve test:   ORD-9013 -> final_payable_cents={retrieved['final_payable_cents']}")
print("--- CCR Compressed JSON ---")
print(comp_str)
PY
