#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOG_FILE="$(cd "${SCRIPT_DIR}/../../../demo-project/fixtures" && pwd)/noisy_test_and_git.log"
MODE="${1:---verify}"

case "${MODE}" in
  --verify|--live) ;;
  *)
    echo "Usage: $0 [--verify|--live]" >&2
    exit 2
    ;;
esac

if [[ "${MODE}" == "--live" ]]; then
  if command -v rtk >/dev/null 2>&1; then
    rtk --version
    rtk gain || true
  else
    echo "[RTK Live] 'rtk' binary not installed locally. Install via: brew install rtk"
  fi
  exit 0
fi

# Deterministic local RTK-style CLI output denoiser simulation (--verify mode)
PYTHONDONTWRITEBYTECODE=1 python3 - "${LOG_FILE}" <<'PY'
import pathlib
import re
import sys

raw_text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
ansi_re = re.compile(r"\x1b\[[0-9;]*m")

branch = ""
modified = []
untracked_count = 0
in_untracked = False
failures = []
current_fail = None
summary_line = ""

for raw_line in raw_text.splitlines():
    line = ansi_re.sub("", raw_line).rstrip()
    if not line or "Downloading test fixtures..." in line:
        continue
    if line.startswith("On branch "):
        branch = line.replace("On branch ", "").strip()
    elif line.startswith("\tmodified:"):
        modified.append(line.split("modified:", 1)[1].strip())
    elif line.startswith("Untracked files:"):
        in_untracked = True
    elif line.startswith("===") and "test session starts" in line:
        in_untracked = False
    elif in_untracked and line.startswith("\t"):
        untracked_count += 1
    elif line.startswith("_") and line.endswith("_") and "OrderSystemTestCase." in line:
        current_fail = line.strip("_ ").strip()
    elif current_fail and line.startswith("tests/"):
        loc = line.strip()
        failures.append([current_fail, loc])
    elif current_fail and line.startswith("E   "):
        failures[-1].append(line.strip())
        current_fail = None
    elif re.search(r"\d+ failed, \d+ passed", line):
        summary_line = line.strip("= ").strip()

compact_lines = [
    f"git: branch={branch} | modified({len(modified)}): {', '.join(modified)} | untracked: {untracked_count} cache/build files hidden",
    f"pytest: {summary_line} (22 PASSED lines & progress bars omitted)",
]
for name, loc, err in failures:
    compact_lines.append(f"  FAIL {name} @ {loc}")
    compact_lines.append(f"    {err}")

compact_text = "\n".join(compact_lines)
raw_len = len(raw_text)
comp_len = len(compact_text)
saved_pct = (1.0 - comp_len / raw_len) * 100

assert saved_pct > 75.0
assert "SEC-04 cap (60%) violated" in compact_text

print(f"[RTK Verify (Local CLI Denoiser Simulation)]")
print(f"  Raw CLI log:  {len(raw_text.splitlines())} lines / {raw_len} chars (~{raw_len // 4} tokens)")
print(f"  RTK filtered: {len(compact_lines)} lines / {comp_len} chars (~{comp_len // 4} tokens, -{saved_pct:.1f}%)")
print("--- Filtered Output ---")
print(compact_text)
PY
