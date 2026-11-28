"""Fail when a line or branch of src/ goes untested that docs/testing.md#coverage does not list.

Runs `forge coverage` with the lite profile over src/, writes lcov.info and the summary, and
compares every line and branch not taken in src/ with ALLOWED: each entry names the file, whether
it is a line or a branch, and the source line's text. The text, not the line number, pins the
place, so an edit above it does not move the entry, and a new miss elsewhere, even of the same
kind, fails the check. Each entry also says how many places carry that text, so a second line with
the same text that goes untested fails the check too. An entry that is now covered fails it, so the
list stays exact. Change ALLOWED only together with docs/testing.md#coverage. Every function must
be covered.

    python tools/check_coverage.py                    # run forge coverage and check it
    python tools/check_coverage.py LCOV SUMMARY       # check a saved lcov.info and summary
"""

from __future__ import annotations

import collections
import os
import pathlib
import re
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent

# Each untested place docs/testing.md#coverage explains, as (file, "line" or "branch", source text),
# with the number of such places.
ALLOWED = {
    # The loop in `current` returns the newest live version whenever the live count is above 0,
    # which the line above checks; the revert after the loop cannot run.
    ("src/ProvenanceRegistry.sol", "line", "revert NoCurrentVersion(subjectId);"): 1,
    # A schema document of 2^32 bytes, which no transaction can carry.
    (
        "src/ProvenanceRegistry.sol",
        "branch",
        "if (document.length > type(uint32).max) revert DocumentTooLarge(document.length);",
    ): 1,
}

COMMAND = [
    "forge",
    "coverage",
    "--report",
    "lcov",
    "--report",
    "summary",
    "--no-match-coverage",
    "(test|script)/",
    "--no-match-contract",
    "^Gas",
]

# | Total | 99.79% (466/467) | 99.47% (563/566) | 98.06% (101/103) | 100.00% (80/80) |
TOTAL = re.compile(r"^\|\s*Total\s*\|(?P<cells>.*)\|\s*$", re.MULTILINE)
CELL = re.compile(r"\((\d+)/(\d+)\)")


def parse_total(report: str) -> dict[str, tuple[int, int]]:
    """The (covered, total) pairs of the Total row: lines, statements, branches, functions."""
    match = TOTAL.search(report)
    if not match:
        raise ValueError("no Total row in the coverage summary")
    pairs = [(int(a), int(b)) for a, b in CELL.findall(match.group("cells"))]
    if len(pairs) != 4:
        raise ValueError(f"expected 4 cells in the Total row, found {len(pairs)}")
    return dict(zip(("lines", "statements", "branches", "functions"), pairs))


def misses(lcov: str, root: pathlib.Path = ROOT) -> collections.Counter:
    """How many lines and branches in src/ lcov reports as not taken, by (file, kind, source text)."""
    out: collections.Counter = collections.Counter()
    path = None
    source: list[str] = []
    for line in lcov.splitlines():
        if line.startswith("SF:"):
            path = line[3:].replace("\\", "/")
            source = (root / path).read_text(encoding="utf-8").splitlines() if path.startswith("src/") else []
        elif not path or not path.startswith("src/"):
            continue
        elif line.startswith("DA:"):
            number, hits = line[3:].split(",")[:2]
            if hits == "0":
                out[(path, "line", source[int(number) - 1].strip())] += 1
        elif line.startswith("BRDA:"):
            number, _, _, hits = line[5:].split(",")
            if hits in ("0", "-"):
                out[(path, "branch", source[int(number) - 1].strip())] += 1
    return out


def problems(found: collections.Counter, total: dict[str, tuple[int, int]]) -> list[str]:
    out = []
    for path, kind, text in sorted(set(found) | set(ALLOWED)):
        n, allowed = found.get((path, kind, text), 0), ALLOWED.get((path, kind, text), 0)
        if n > allowed:
            out.append(f"not covered and not listed: {kind} in {path}: `{text}` ({n} places, {allowed} listed)")
        elif n < allowed:
            out.append(f"listed but now covered: {kind} in {path}: `{text}` ({n} places, {allowed} listed)")
    covered, count = total["functions"]
    if covered != count:
        out.append(f"{count - covered} functions not covered")
    return out


def main(argv: list[str]) -> int:
    if len(argv) > 2:
        lcov = pathlib.Path(argv[1]).read_text(encoding="utf-8")
        report = pathlib.Path(argv[2]).read_text(encoding="utf-8")
    else:
        env = {**os.environ, "FOUNDRY_PROFILE": "lite"}
        result = subprocess.run(COMMAND, capture_output=True, text=True, env=env, cwd=ROOT)
        report = result.stdout
        if result.returncode != 0:
            print(result.stdout[-4000:] + result.stderr[-4000:])
            return 1
        lcov = (ROOT / "lcov.info").read_text(encoding="utf-8")
    total = parse_total(report)
    found = problems(misses(lcov), total)
    lines, branches = total["lines"], total["branches"]
    print(f"src/ coverage: lines {lines[0]}/{lines[1]}, branches {branches[0]}/{branches[1]}")
    for p in found:
        print(p)
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
