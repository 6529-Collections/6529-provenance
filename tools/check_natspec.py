#!/usr/bin/env python3
"""Checks that every external item under src/ is documented with NatSpec.

Reads the compiler's own user and developer documentation from the build artifacts, so
`@inheritdoc` is resolved exactly as solc resolves it. For every function, constructor, event
and error in the ABI of a contract under src/, it requires a `@notice`, a `@param` for every
named parameter and a `@return` for every return value.

Usage (Python 3.10 or later, standard library only), after `forge build`:

    python tools/check_natspec.py [--out out]

Exits 0 when everything is documented, 1 when something is missing, 2 when the artifacts are
missing.
"""

from __future__ import annotations

import argparse
import json
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent


def signature(item: dict) -> str:
    def kind(p: dict) -> str:
        t = p["type"]
        if t.startswith("tuple"):
            return "(" + ",".join(kind(c) for c in p["components"]) + ")" + t[len("tuple"):]
        return t

    return f"{item['name']}({','.join(kind(p) for p in item['inputs'])})"


def load(out: pathlib.Path) -> list[tuple[str, dict]]:
    """(contract name, metadata output) for each contract whose source is under src/."""
    found = []
    for path in sorted(out.glob("*.sol/*.json")):
        artifact = json.loads(path.read_text(encoding="utf-8"))
        # rawMetadata is solc's own metadata. Forge's parsed `metadata` field drops the events and
        # errors from userdoc and devdoc.
        raw = artifact.get("rawMetadata")
        if not raw:
            continue
        meta = json.loads(raw)
        target = meta["settings"]["compilationTarget"]
        source = next(iter(target))
        if source.startswith("src/"):
            found.append((target[source], meta["output"]))
    return found


def missing_docs(name: str, output: dict, event_docs: dict, error_docs: dict) -> list[str]:
    problems = []
    userdoc, devdoc = output["userdoc"], output["devdoc"]
    for item in output["abi"]:
        kind = item["type"]
        if kind in ("function", "constructor"):
            sig = "constructor" if kind == "constructor" else signature(item)
            user = userdoc.get("methods", {}).get(sig, {})
            dev = devdoc.get("methods", {}).get(sig, {})
        elif kind == "event":
            sig = signature(item)
            user, dev = event_docs.get(sig, ({}, {}))
        elif kind == "error":
            sig = signature(item)
            user, dev = error_docs.get(sig, ({}, {}))
        else:
            continue
        where = f"{name}: {kind} {sig}"
        if not user.get("notice"):
            problems.append(f"{where}: no @notice")
        params = dev.get("params", {})
        for p in item.get("inputs", []):
            if p["name"] and p["name"] not in params:
                problems.append(f"{where}: no @param {p['name']}")
        returns = dev.get("returns", {})
        for i, p in enumerate(item.get("outputs", [])):
            if (p["name"] or f"_{i}") not in returns:
                problems.append(f"{where}: no @return for output {i}")
    return problems


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("--out", type=pathlib.Path, default=ROOT / "out", help="Forge's artifact directory")
    a = ap.parse_args(argv)
    contracts = load(a.out)
    if not contracts:
        print(f"check_natspec: no artifacts for src/ in {a.out}; run forge build", file=sys.stderr)
        return 2
    # Events and errors are documented where they are declared; collect them from every contract.
    event_docs: dict = {}
    error_docs: dict = {}
    for _, output in contracts:
        for sig, doc in output["userdoc"].get("events", {}).items():
            event_docs.setdefault(sig, ({}, {}))
            event_docs[sig] = (doc, event_docs[sig][1])
        for sig, doc in output["devdoc"].get("events", {}).items():
            event_docs[sig] = (event_docs.get(sig, ({}, {}))[0], doc)
        for sig, docs in output["userdoc"].get("errors", {}).items():
            error_docs[sig] = (docs[0], error_docs.get(sig, ({}, {}))[1])
        for sig, docs in output["devdoc"].get("errors", {}).items():
            error_docs[sig] = (error_docs.get(sig, ({}, {}))[0], docs[0])
    problems = []
    for name, output in contracts:
        problems += missing_docs(name, output, event_docs, error_docs)
    for p in problems:
        print(p)
    print(f"{len(problems)} missing NatSpec items in {len(contracts)} contracts")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
