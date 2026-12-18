#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PROJECT_DIR"

echo "==> [1/5] ruff lint"
uv run ruff check src tests scripts

echo "==> [2/5] ruff format check"
uv run ruff format --check src tests scripts

echo "==> [3/5] mypy strict type check"
uv run mypy

echo "==> [4/5] guard existing tests against tampering"
uv run python scripts/guard_tests.py

echo "==> [5/5] pytest"
uv run pytest

echo "ALL GATES PASSED."
