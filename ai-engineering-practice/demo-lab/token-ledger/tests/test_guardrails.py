"""Unit tests for 0-Token AST architecture guardrails."""

from __future__ import annotations

import importlib.util
from pathlib import Path

PROJECT_DIR = Path(__file__).resolve().parent.parent
ARCH_LINT_PATH = PROJECT_DIR / "scripts" / "arch_lint.py"


def _load_arch_lint():  # type: ignore[no-untyped-def]
    spec = importlib.util.spec_from_file_location("arch_lint", ARCH_LINT_PATH)
    assert spec is not None and spec.loader is not None
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def test_arch_lint_blocks_cross_layer_sqlite_and_float() -> None:
    """[0-Token 守卫] AST 静态拦截跨层 import sqlite3 与计费层 float() 调用"""
    mod = _load_arch_lint()
    v_sql = mod.check_no_sqlite_import("import sqlite3\n", "src/token_ledger/cli/main.py")
    v_float = mod.check_no_float_call("price = float('1.2')\n", "src/token_ledger/core/pricing.py")
    assert len(v_sql) == 1
    assert "ARCH-01" in v_sql[0]
    assert len(v_float) == 1
    assert "ARCH-02" in v_float[0]


def test_arch_lint_passes_clean_project() -> None:
    """[架构合规] 当前项目源码 100% 通过 0-Token AST 架构守卫检查"""
    mod = _load_arch_lint()
    assert mod.audit_project(PROJECT_DIR) == []
