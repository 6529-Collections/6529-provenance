#!/usr/bin/env python3
"""Checks the registry's ABI, storage layout, runtime code and creation code against the
committed snapshots.

Usage (Python 3.10 or later, standard library only; needs Foundry's `forge` and `cast` on PATH):

    python tools/check_snapshots.py            # compare
    python tools/check_snapshots.py --update   # rewrite the snapshots after an agreed change

The snapshots are test/snapshots/ProvenanceRegistry.abi.json,
test/snapshots/ProvenanceRegistry.storage.json and test/snapshots/ProvenanceRegistry.code.json.
The ABI snapshot holds every function, event and error with its selector or topic hash, so a renamed parameter, a changed event or a new error
shows in review as a one-line diff. The storage snapshot holds the slot, offset and type of every
state variable and of every member of every stored struct, with the compiler's AST IDs removed,
so it changes only when the layout does. The code snapshot holds the Keccak-256 hash and size of
the runtime code and of the creation code, and the ERC-165 interface IDs the registry answers. A
registry has no immutables, so every registry deployed from this build has this runtime code
hash, which anyone can read with `extcodehash`; any change to the source or the compiler settings
changes it. The creation code is what a deployment sends before the constructor's argument, the
owner. With the owner and the salt it fixes the CREATE2 address. The runtime hash does not pin
it: a constructor that also writes other state can return the same runtime code.

It also fails when the runtime code is larger than CODE_SIZE_CEILING, 24,000 bytes, which is
CODE_SIZE_MARGIN (576 bytes) under the 24,576-byte EIP-170 limit. Exits 0 when all three
snapshots match and the code is within the ceiling, 1 otherwise. With --update it writes the
snapshots, and still exits 1 when the code is over the ceiling.
"""

from __future__ import annotations

import argparse
import difflib
import json
import pathlib
import re
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
SNAPSHOTS = ROOT / "test" / "snapshots"
CONTRACT = "ProvenanceRegistry"
AST_ID = re.compile(r"\)\d+_")


IERC165_FUNCTION = "supportsInterface(bytes4)"

# EIP-170: a chain without EIP-7954 refuses to deploy runtime code over this many bytes. The
# registry builds for Cancun, so it has to deploy on such chains.
EIP170_LIMIT = 24_576
# The room kept for a fix found late. Adding `findCurrent` grew the code by
# 462 bytes, and a ceiling of 24,000 keeps room for one more change of that size. A change that
# eats into the margin fails here, in review, and not at deployment.
CODE_SIZE_MARGIN = 576
CODE_SIZE_CEILING = EIP170_LIMIT - CODE_SIZE_MARGIN


def run(cmd: list[str], stdin: str | None = None) -> str:
    """Runs a Foundry command in the repository and returns its standard output, stripped."""
    try:
        out = subprocess.run(cmd, input=stdin, cwd=ROOT, check=True, capture_output=True, text=True)
    except FileNotFoundError:
        raise SystemExit(f"check_snapshots.py needs `{cmd[0]}` on PATH: install Foundry (docs/development.md)")
    return out.stdout.strip()


def forge_inspect_contract(contract: str, field: str) -> dict:
    cmd = ["forge", "inspect", contract, field, "--json"]
    try:
        return json.loads(run(cmd))
    except subprocess.CalledProcessError as err:
        # An artifact written by an earlier `forge test` can lack the storage layout
        # ("storage layout missing from artifact"); a forced build writes it again.
        try:
            return json.loads(run(cmd + ["--force"]))
        except subprocess.CalledProcessError:
            raise SystemExit(f"`{' '.join(cmd)}` failed; run `forge clean` and try again: {err.stderr.strip()}")


def forge_inspect(field: str) -> object:
    return forge_inspect_contract(CONTRACT, field)


def _type_string(param: dict) -> str:
    t = param["type"]
    if t.startswith("tuple"):
        return "(" + ",".join(_type_string(c) for c in param["components"]) + ")" + t[len("tuple") :]
    return t


def _signature(item: dict) -> str:
    return f"{item['name']}({','.join(_type_string(p) for p in item.get('inputs', []))})"


def _by_name(name: str, selectors: dict[str, str]) -> str:
    """The ID of the one entry called `name`. Forge keys events with struct parameters by the
    struct's name, such as `RecordPublished(bytes32,bytes32,uint32,IProvenanceRegistry.Version)`,
    not by the canonical tuple signature."""
    matches = [i for sig, i in selectors.items() if sig.startswith(name + "(")]
    if len(matches) != 1:
        raise SystemExit(f"cannot find one selector for {name}: {len(matches)} candidates")
    return matches[0]


def abi_snapshot(abi: list[dict], selectors: dict[str, str]) -> list[dict]:
    """The ABI sorted by kind and signature, each entry with its selector or topic hash."""
    entries = []
    for item in abi:
        entry = dict(item)
        if item["type"] in ("function", "error", "event"):
            entry["signature"] = _signature(item)
            entry["id"] = selectors.get(entry["signature"]) or _by_name(item["name"], selectors)
        entries.append(entry)
    return sorted(entries, key=lambda e: (e["type"], e.get("signature", "")))


def storage_snapshot(layout: dict) -> dict:
    """Slots, offsets and type labels of the state variables and of each stored struct's members."""
    types = layout["types"]

    def row(var: dict) -> dict:
        return {
            "label": var["label"],
            "slot": int(var["slot"]),
            "offset": var["offset"],
            "type": types[var["type"]]["label"],
        }

    structs = {}
    for type_id, t in sorted(types.items()):
        if "members" in t:
            structs[AST_ID.sub(")_", type_id)] = [row(m) for m in t["members"]]
    return {"variables": [row(v) for v in layout["storage"]], "structs": structs}


def interface_id(selectors: dict[str, str]) -> str:
    """The ERC-165 interface ID: the XOR of the selectors, as 0x-prefixed hex."""
    value = 0
    for sel in selectors.values():
        value ^= int(sel, 16)
    return f"0x{value:08x}"


def keccak(hex_data: str) -> str:
    """Keccak-256 of hex bytes, computed by `cast`; Python's standard library has only SHA3-256."""
    # The data goes on stdin: a contract's code is too long for a Windows command line.
    return run(["cast", "keccak"], stdin=hex_data)


def _hex_body(code: str, name: str) -> str:
    """The hex digits of 0x-prefixed code, which must be whole bytes and not empty."""
    body = code.removeprefix("0x")
    if not body or len(body) % 2:
        raise ValueError(f"{name} code is not whole bytes: {len(body)} hex digits")
    return body


def code_record(code: str, creation: str, registry_selectors: dict[str, str], hasher=keccak) -> dict:
    """The code snapshot for runtime code `code` and creation code `creation` (0x-prefixed hex),
    and the selectors Forge lists for `IProvenanceRegistry`."""
    body = _hex_body(code, "runtime")
    creation_body = _hex_body(creation, "creation")
    # Forge lists inherited functions too. `supportsInterface` is inherited from IERC165, and
    # ERC-165, like Solidity's type(IProvenanceRegistry).interfaceId, leaves inherited functions
    # out of an interface's ID.
    declared = {
        sig: "0x" + sel.removeprefix("0x") for sig, sel in registry_selectors.items() if sig != IERC165_FUNCTION
    }
    return {
        "creationCodeHash": hasher("0x" + creation_body),
        "creationCodeBytes": len(creation_body) // 2,
        "runtimeCodeHash": hasher("0x" + body),
        "runtimeCodeBytes": len(body) // 2,
        "interfaceIds": {
            "IERC165": interface_id({IERC165_FUNCTION: "0x01ffc9a7"}),
            "IProvenanceRegistry": interface_id(declared),
        },
    }


def code_snapshot() -> dict:
    """The runtime and creation code hashes and sizes, and the interface IDs `supportsInterface`
    answers."""
    code = run(["forge", "inspect", CONTRACT, "deployedBytecode"])
    creation = run(["forge", "inspect", CONTRACT, "bytecode"])
    return code_record(code, creation, forge_inspect_contract("IProvenanceRegistry", "methodIdentifiers"))


def code_size_problem(record: dict) -> str | None:
    """Why the runtime code in a code record is too large, or None when it is within the ceiling."""
    size = record["runtimeCodeBytes"]
    if size <= CODE_SIZE_CEILING:
        return None
    return (
        f"The runtime code is {size:,} bytes, over the ceiling of {CODE_SIZE_CEILING:,}: "
        f"{EIP170_LIMIT - size:,} bytes under the EIP-170 limit of {EIP170_LIMIT:,}, where "
        f"{CODE_SIZE_MARGIN:,} are kept for late fixes. Make the change smaller, or raise "
        "CODE_SIZE_CEILING in tools/check_snapshots.py with the reason in the pull request."
    )


def render(data: object) -> str:
    return json.dumps(data, indent=2, sort_keys=True) + "\n"


def current() -> dict[str, str]:
    """The snapshot files as the current build would write them."""
    identifiers = forge_inspect("methodIdentifiers")
    selectors = dict(identifiers)
    for field in ("events", "errors"):
        selectors.update(forge_inspect(field))
    selectors = {sig: "0x" + sel.removeprefix("0x") for sig, sel in selectors.items()}
    return {
        f"{CONTRACT}.abi.json": render(abi_snapshot(forge_inspect("abi"), selectors)),
        f"{CONTRACT}.storage.json": render(storage_snapshot(forge_inspect("storageLayout"))),
        f"{CONTRACT}.code.json": render(code_snapshot()),
    }


def compare(expected: dict[str, str], directory: pathlib.Path) -> list[str]:
    """Unified diffs of each snapshot that differs from `expected`; empty when all match."""
    diffs = []
    for name, text in expected.items():
        path = directory / name
        committed = path.read_text(encoding="utf-8") if path.exists() else ""
        if committed != text:
            diff = difflib.unified_diff(
                committed.splitlines(keepends=True), text.splitlines(keepends=True), f"committed/{name}", f"build/{name}"
            )
            diffs.append("".join(diff))
    return diffs


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("--update", action="store_true", help="rewrite the snapshots from the current build")
    args = ap.parse_args(argv)
    expected = current()
    record = json.loads(expected[f"{CONTRACT}.code.json"])
    too_large = code_size_problem(record)
    if args.update:
        SNAPSHOTS.mkdir(parents=True, exist_ok=True)
        for name, text in expected.items():
            (SNAPSHOTS / name).write_text(text, encoding="utf-8", newline="\n")
        print(f"wrote {len(expected)} snapshots to {SNAPSHOTS.relative_to(ROOT).as_posix()}")
        if too_large:
            print(too_large)
            return 1
        return 0
    diffs = compare(expected, SNAPSHOTS)
    for d in diffs:
        print(d)
    if diffs:
        print(
            "The ABI, storage layout, runtime code or creation code changed. If the change is agreed, run "
            "`python tools/check_snapshots.py --update` and commit the snapshots with it."
        )
    if too_large:
        print(too_large)
    if diffs or too_large:
        return 1
    print("ABI, storage layout, runtime code and creation code match the snapshots")
    print(
        f"runtime code {record['runtimeCodeBytes']:,} bytes, "
        f"{CODE_SIZE_CEILING - record['runtimeCodeBytes']:,} under the ceiling of {CODE_SIZE_CEILING:,}"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
