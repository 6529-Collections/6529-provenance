#!/usr/bin/env python3
"""Runs Slither and fails on any High or Medium finding in src/ without a triage row.

Usage (Python 3.10 or later, Slither from requirements-tools.in, Foundry on the PATH):

    python tools/check_slither.py

Only findings with an element in a source file under src/ count; the check reads each element's
repository-relative path, so the checkout's own location cannot hide or add findings. The triage
rows are the table in docs/security/slither-triage.md. A row matches a finding by detector, by the
function the finding is in and by the expression it flags, each as the row writes it, so a new
finding of the same detector in the same function needs a row of its own. Rows that match no
finding are reported as stale. Exits 0 when every High and Medium finding has a row, 1 when one
does not, and 2 when Slither cannot run or its output cannot be read.
"""

from __future__ import annotations

import json
import pathlib
import re
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
TRIAGE = ROOT / "docs/security/slither-triage.md"
GATED = {"High", "Medium"}


def _norm(code: str) -> str:
    return " ".join(code.replace("\\|", "|").split())


ROW = re.compile(r"^\|\s*([a-z0-9-]+)\s*\|\s*`([A-Za-z0-9_]+)`\s*\|\s*`(.*)`\s*\|(.*)\|\s*$")


def triage_rows(text: str) -> set[tuple[str, str, str]]:
    """(detector, function, expression) keys from the triage table."""
    rows = set()
    for line in text.splitlines():
        m = ROW.match(line.strip())
        if m:
            rows.add((m.group(1), m.group(2), _norm(m.group(3))))
    return rows


def in_src(result: dict) -> bool:
    """Whether any element of a finding is in a source file under src/."""
    for element in result.get("elements", []):
        path = element.get("source_mapping", {}).get("filename_relative", "").replace("\\", "/")
        if path.startswith("src/"):
            return True
    return False


def findings(report: dict) -> list[tuple[str, str, str, str]]:
    """(impact, detector, function, expression) for each expression a finding in src/ flags; a
    finding with no expression gives one entry with an empty expression."""
    out = []
    for r in report.get("results", {}).get("detectors", []):
        if not in_src(r):
            continue
        elements = r.get("elements", [])
        functions = [e["name"] for e in elements if e.get("type") == "function"]
        where = functions[0] if functions else elements[0]["name"] if elements else ""
        nodes = [_norm(e["name"]) for e in elements if e.get("type") == "node"] or [""]
        out.extend((r["impact"], r["check"], where, node) for node in nodes)
    return out


def untriaged(found: list[tuple[str, str, str, str]], rows: set[tuple[str, str, str]]) -> list[tuple[str, str, str, str]]:
    return [f for f in found if f[0] in GATED and (f[1], f[2], f[3]) not in rows]


def stale(found: list[tuple[str, str, str, str]], rows: set[tuple[str, str, str]]) -> set[tuple[str, str, str]]:
    return rows - {(f[1], f[2], f[3]) for f in found}


def main() -> int:
    proc = subprocess.run(
        ["slither", ".", "--json", "-"], cwd=ROOT, capture_output=True, text=True, stdin=subprocess.DEVNULL
    )
    try:
        report = json.loads(proc.stdout)
    except json.JSONDecodeError:
        print("check_slither: Slither produced no JSON report", file=sys.stderr)
        print(proc.stderr[-4000:], file=sys.stderr)
        return 2
    if not report.get("success", False):
        print(f"check_slither: Slither failed: {report.get('error')}", file=sys.stderr)
        return 2
    found = findings(report)
    rows = triage_rows(TRIAGE.read_text(encoding="utf-8"))
    missing = untriaged(found, rows)
    for impact, check, where, expression in found:
        print(f"{impact:<13} {check:<22} {where:<20} {expression[:100]}")
    for detector, function, expression in sorted(stale(found, rows)):
        print(f"stale triage row: {detector} in {function}: `{expression}`")
    if missing:
        print(f"\n{len(missing)} High or Medium findings without a row in {TRIAGE.relative_to(ROOT)}:")
        for impact, check, where, expression in missing:
            print(f"  {impact} {check} in {where}: `{expression}`")
        return 1
    print(f"\n{len(found)} findings; every High and Medium finding is triaged")
    return 0


if __name__ == "__main__":
    sys.exit(main())
