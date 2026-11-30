#!/usr/bin/env python3
"""Automated SDD Phase Gate Validator (`gate_check.py`).

Blocks transition from Planning -> Coding if:
1. `spec.md` is missing required sections (Goal, Decision Matrix table, Invariants, Acceptance Test Cases)
   or still contains unresolved ambiguity markers (`TODO`, `TBD`, `???`, `待定`).
2. `plan.md` references non-existent `[MODIFY]` files in the repository or fails to map every `TC-*` ID
   from `spec.md`.
3. (Post-implementation `--verify-diff` mode) Actual `git status` file changes diverge from `plan.md`'s
   approved File Change Manifest (Scope Creep detection).
"""

from __future__ import annotations

import argparse
import os
import re
import subprocess
import sys
from pathlib import Path
from typing import Dict, List, Set, Tuple

REQUIRED_SPEC_SECTIONS: List[Tuple[str, re.Pattern[str]]] = [
    ("Goal & Scope (目标与范围)", re.compile(r"^##+\s+.*(Goal|目标)", re.IGNORECASE | re.MULTILINE)),
    ("Decision Matrix (边界决策矩阵)", re.compile(r"^##+\s+.*(Decision Matrix|边界|矩阵)", re.IGNORECASE | re.MULTILINE)),
    ("Formal Invariants (业务不变式)", re.compile(r"^##+\s+.*(Invariants|不变式|不变量)", re.IGNORECASE | re.MULTILINE)),
    ("Acceptance Test Cases (验收单测列表)", re.compile(r"^##+\s+.*(Acceptance Test|验收)", re.IGNORECASE | re.MULTILINE)),
]

UNRESOLVED_PATTERN = re.compile(r"\b(TODO|TBD|FIXME)\b|\?\?\?|待定|待确认")
MANIFEST_LINE_PATTERN = re.compile(r"-\s*`?\[(MODIFY|CREATE)\]`?\s*`?([^`\s]+)`?")
TC_ID_PATTERN = re.compile(r"\bTC-[A-Z0-9]+-\d+\b")
INV_ID_PATTERN = re.compile(r"\bINV-\d+\b")


def parse_manifest(plan_text: str) -> Dict[str, str]:
    manifest: Dict[str, str] = {}
    for match in MANIFEST_LINE_PATTERN.finditer(plan_text):
        action, rel_path = match.group(1), match.group(2).strip()
        manifest[rel_path] = action
    return manifest


def check_gate(spec_path: Path, plan_path: Path, repo_root: Path, verify_diff: bool = False) -> int:
    errors: List[str] = []

    if not spec_path.is_file():
        print(f"[GATE BLOCKED] Spec file not found: {spec_path}")
        return 1
    if not plan_path.is_file():
        print(f"[GATE BLOCKED] Plan file not found: {plan_path}")
        return 1

    spec_text = spec_path.read_text(encoding="utf-8")
    plan_text = plan_path.read_text(encoding="utf-8")

    print("================================================================")
    print(" SDD Phase Gate Validator (Spec -> Plan -> Repo Integrity)")
    print("================================================================")

    # 1. Check required Spec sections
    missing_sections = [
        label for label, pattern in REQUIRED_SPEC_SECTIONS if not pattern.search(spec_text)
    ]
    if missing_sections:
        for sec in missing_sections:
            errors.append(f"[Spec Missing Section] Required section absent: {sec}")
        print(f"[FAIL] Spec structure check (missing {len(missing_sections)} required section(s))")
    else:
        print("[PASS] Spec structure check (all 4 mandatory sections present)")

    # 2. Check Decision Matrix table rows & Formal Invariants count
    table_rows = [
        line for line in spec_text.splitlines()
        if line.strip().startswith("|") and "---" not in line
    ]
    inv_ids = sorted(set(INV_ID_PATTERN.findall(spec_text)))
    if len(table_rows) < 3:
        errors.append(
            f"[Spec Incomplete Matrix] Decision Matrix must contain a Markdown table with header + >=2 rows (found {len(table_rows)} row(s))"
        )
    if len(inv_ids) < 2:
        errors.append(
            f"[Spec Weak Invariants] Spec must declare at least 2 formal invariants `INV-XX` (found {len(inv_ids)})"
        )

    # 3. Check unresolved placeholders in Spec
    unresolved_hits = UNRESOLVED_PATTERN.findall(spec_text)
    for line_no, line in enumerate(spec_text.splitlines(), 1):
        if UNRESOLVED_PATTERN.search(line):
            errors.append(f"[Spec Ambiguity Unresolved] Line {line_no} contains unresolved marker: {line.strip()}")
    if not unresolved_hits and len(table_rows) >= 3 and len(inv_ids) >= 2:
        print(f"[PASS] Spec rigor check ({len(table_rows) - 1} matrix rows, {len(inv_ids)} invariants, 0 unresolved TODO/TBD)")
    else:
        print("[FAIL] Spec rigor check (incomplete matrix/invariants or unresolved TODO/TBD markers)")

    # 4. Check Spec -> Plan Test Case Traceability
    spec_tcs: Set[str] = set(TC_ID_PATTERN.findall(spec_text))
    plan_tcs: Set[str] = set(TC_ID_PATTERN.findall(plan_text))
    if not spec_tcs:
        errors.append("[Spec Missing Test IDs] No `TC-XXX-NN` acceptance test IDs declared in Spec")
        print("[FAIL] Spec -> Plan acceptance test traceability")
    else:
        unmapped_tcs = sorted(spec_tcs - plan_tcs)
        if unmapped_tcs:
            errors.append(
                f"[Traceability Gap] Spec test IDs missing from Plan tasks: {', '.join(unmapped_tcs)}"
            )
            print(f"[FAIL] Spec -> Plan acceptance test traceability (unmapped: {', '.join(unmapped_tcs)})")
        else:
            print(f"[PASS] Spec -> Plan acceptance test traceability ({len(spec_tcs)}/{len(spec_tcs)} TC IDs mapped)")

    # 5. Check Plan File Manifest against real repository files
    manifest = parse_manifest(plan_text)
    if not manifest:
        errors.append("[Plan Missing Manifest] Plan must declare `- [MODIFY] path` or `- [CREATE] path` items")
        print("[FAIL] Plan repository path validation (0 manifest entries)")
    else:
        path_err = False
        for rel_path, action in manifest.items():
            target = repo_root / rel_path
            if action == "MODIFY" and not target.is_file():
                path_err = True
                errors.append(f"[Plan Hallucinated Path] [MODIFY] target does not exist in repo: {rel_path}")
            elif action == "CREATE" and not target.parent.is_dir():
                path_err = True
                errors.append(f"[Plan Invalid Directory] Parent dir for [CREATE] target missing: {rel_path}")
        if path_err:
            print("[FAIL] Plan repository path validation (hallucinated or missing target path)")
        else:
            print(f"[PASS] Plan repository path validation ({len(manifest)} target files verified in repo)")

    # 6. Optional Post-Implementation Scope Creep Verification
    if verify_diff and manifest:
        proc = subprocess.run(
            ["git", "-C", str(repo_root), "status", "--porcelain", "--untracked-files=all"],
            capture_output=True,
            text=True,
            check=True,
        )
        actual_changed: Set[str] = set()
        for raw_line in proc.stdout.splitlines():
            if not raw_line.strip():
                continue
            rel = raw_line[3:].strip()
            if (
                rel.startswith(".sdd/")
                or rel == ".gitignore"
                or "__pycache__/" in rel
                or rel.endswith((".pyc", ".pyo", ".pyd"))
            ):
                continue
            actual_changed.add(rel)

        planned_set = set(manifest.keys())
        unexpected = sorted(actual_changed - planned_set)
        untouched = sorted(planned_set - actual_changed)
        if unexpected or untouched:
            if unexpected:
                errors.append(f"[Scope Creep Detected] Unplanned file modifications: {', '.join(unexpected)}")
            if untouched:
                errors.append(f"[Incomplete Execution] Planned files left untouched: {', '.join(untouched)}")
            print("[FAIL] Post-implementation scope audit (diff diverged from Plan manifest)")
        else:
            print(
                f"[PASS] Post-implementation scope audit "
                f"(exact match: {sorted(actual_changed)}, 0 unplanned Scope Creep)"
            )

    print("----------------------------------------------------------------")
    if errors:
        print(f"GATE STATUS: BLOCKED ({len(errors)} issue(s) prevented advancing)")
        for idx, err in enumerate(errors, 1):
            print(f"  {idx}. {err}")
        return 1

    print("GATE STATUS: PASSED — Cleared to proceed!")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="SDD Spec & Plan Phase Gate Checker")
    parser.add_argument("--spec", required=True, type=Path, help="Path to spec markdown file")
    parser.add_argument("--plan", required=True, type=Path, help="Path to plan markdown file")
    parser.add_argument("--repo", required=True, type=Path, help="Path to target git repository")
    parser.add_argument(
        "--verify-diff",
        action="store_true",
        help="Also verify git working tree changes match Plan manifest exactly",
    )
    args = parser.parse_args()
    return check_gate(args.spec.resolve(), args.plan.resolve(), args.repo.resolve(), args.verify_diff)


if __name__ == "__main__":
    sys.exit(main())
