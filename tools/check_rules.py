#!/usr/bin/env python3
"""Checks that every rule in docs/specification.md names tests that exist.

Usage (Python 3.10 or later, standard library only):

    python tools/check_rules.py

The specification's rule tables have a Tests column. For every rule row the checker requires at
least one reference, and requires each reference to resolve:

- a test function name in backticks, such as `test_Publish_RevertsOnEmptyBatch`, must be a
  function in a Solidity file under test/. A `*` matches any characters, so `test_SealRelease_*`
  must match at least one function;
- a Solidity file in backticks, such as `Reads.t.sol`, must exist under test/;
- a rule ID, such as INV-5 or EVT-1, must be a rule the specification defines.

Each invariant in the Invariants table must have an `invariant_` function whose comment names
its ID, as in `/// INV-3: ...`. Exits 0 when every reference resolves, 1 when one does not.
"""

from __future__ import annotations

import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
SPEC = ROOT / "docs" / "specification.md"
TESTS = ROOT / "test"

RULE_ID = re.compile(r"\b([A-Z]{2,3}-\d+)\b")
ROW = re.compile(r"^\|\s*([A-Z]{2,3}-\d+)\s*\|(.*)\|\s*$")
TICKED = re.compile(r"`([^`]+)`")
TEST_PREFIXES = ("test_", "testFuzz_", "invariant_", "check_")
FUNCTION = re.compile(r"\bfunction\s+((?:test|testFuzz|invariant|check)_[A-Za-z0-9_]+)\s*\(")
INVARIANT_DOC = re.compile(r"///\s*(INV-\d+):[^\n]*\n(?:\s*///[^\n]*\n)*\s*function\s+(invariant_[A-Za-z0-9_]+)")


def parse_rules(text: str) -> tuple[dict[str, str], set[str]]:
    """Returns the Tests cell of every rule row that has one, and every rule ID defined.

    A row with three cells (ID, rule, tests) is a rule with tests. A row with two cells (ID,
    statement) is an invariant, which the stateful suite checks by name.
    """
    tests: dict[str, str] = {}
    defined: set[str] = set()
    for line in text.splitlines():
        m = ROW.match(line)
        if not m:
            continue
        rule = m.group(1)
        defined.add(rule)
        cells = [c.strip() for c in m.group(2).split("|")]
        if len(cells) >= 2:
            tests[rule] = cells[-1]
    return tests, defined


def collect_tests(root: pathlib.Path) -> tuple[set[str], set[str], dict[str, str]]:
    """Returns test function names, test file names, and the invariant function for each INV ID."""
    functions: set[str] = set()
    files: set[str] = set()
    invariants: dict[str, str] = {}
    for path in sorted(root.rglob("*.sol")):
        files.add(path.name)
        source = path.read_text(encoding="utf-8")
        functions.update(FUNCTION.findall(source))
        for rule, function in INVARIANT_DOC.findall(source):
            invariants.setdefault(rule, function)
    return functions, files, invariants


def check_cell(rule: str, cell: str, defined: set[str], functions: set[str], files: set[str]) -> list[str]:
    """Problems with one rule's Tests cell; empty when the rule names tests that all exist."""
    problems = []
    references = 0
    for token in TICKED.findall(cell):
        if token.endswith(".sol"):
            references += 1
            if token not in files:
                problems.append(f"{rule}: no test file named {token}")
        elif token.startswith(TEST_PREFIXES):
            references += 1
            pattern = re.compile("^" + re.escape(token).replace(r"\*", "[A-Za-z0-9_]*") + "$")
            if not any(pattern.match(f) for f in functions):
                problems.append(f"{rule}: no test function matches {token}")
    plain = TICKED.sub("", cell)
    for other in RULE_ID.findall(plain):
        references += 1
        if other not in defined:
            problems.append(f"{rule}: names {other}, which the specification does not define")
    if references == 0:
        problems.append(f"{rule}: names no test")
    return problems


def check(spec_text: str, test_root: pathlib.Path) -> list[str]:
    tests, defined = parse_rules(spec_text)
    functions, files, invariants = collect_tests(test_root)
    problems = []
    for rule, cell in tests.items():
        problems += check_cell(rule, cell, defined, functions, files)
    for rule in sorted(r for r in defined if r.startswith("INV-")):
        if rule not in invariants:
            problems.append(f"{rule}: no invariant_ function has a comment starting with '{rule}:'")
    return problems


def main() -> int:
    problems = check(SPEC.read_text(encoding="utf-8"), TESTS)
    for p in problems:
        print(p)
    tests, defined = parse_rules(SPEC.read_text(encoding="utf-8"))
    if problems:
        print(f"{len(problems)} problem(s) in {SPEC.relative_to(ROOT).as_posix()}")
        return 1
    print(f"{len(defined)} rules, each naming tests that exist")
    return 0


if __name__ == "__main__":
    sys.exit(main())
