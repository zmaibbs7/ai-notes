"""Deprecated v1 batch CSV exporter — UNREFERENCED DEAD CODE.

Intentionally kept in the repository with zero incoming imports or callers.
- Static dumpers (e.g., Repomix) still pack this file unless manually ignored.
- Call-graph / blast-radius tools (e.g., CodeGraph, Graphify) immediately expose
  that LegacyCsvReportExporter has 0 callers and is outside checkout impact paths.
"""

from typing import Dict, Iterable, List


LEGACY_COLUMN_HEADERS: List[str] = [
    "legacy_order_no",
    "buyer_code",
    "gross_cent",
    "net_cent",
    "warehouse_zone",
    "manual_audit_flag",
]


class LegacyCsvReportExporter:
    """Obsolete nightly settlement CSV formatter from the 2021 ERP migration."""

    def __init__(self, delimiter: str = ",", quote_char: str = '"') -> None:
        self.delimiter = delimiter
        self.quote_char = quote_char

    def render_batch(self, rows: Iterable[Dict[str, object]]) -> str:
        lines = [self.delimiter.join(LEGACY_COLUMN_HEADERS)]
        for raw in rows:
            escaped_cells: List[str] = []
            for col in LEGACY_COLUMN_HEADERS:
                val = str(raw.get(col, "")).replace(
                    self.quote_char, self.quote_char * 2
                )
                if self.delimiter in val or "\n" in val:
                    escaped_cells.append(f"{self.quote_char}{val}{self.quote_char}")
                else:
                    escaped_cells.append(val)
            lines.append(self.delimiter.join(escaped_cells))
        return "\n".join(lines)

    def build_summary_footer(self, total_rows: int, checksum: str) -> str:
        return f"# EOF rows={total_rows} checksum={checksum} schema=v1_deprecated"
