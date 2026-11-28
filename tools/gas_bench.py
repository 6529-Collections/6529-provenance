#!/usr/bin/env python3
"""Measures whole-transaction gas for a realistic release on a local Anvil node.

Starts Anvil with the hardfork Ethereum mainnet runs, broadcasts script/GasBench.s.sol, and
prints one line per transaction from the receipts: gasUsed, and the calldata size. The figures
in docs/gas.md come from this tool.

Usage (Foundry on the PATH, Python 3.10 or later, standard library only):

    python tools/gas_bench.py [--hardfork osaka]

Anvil's default first account sends the transactions; its private key is the well-known Anvil
test key and holds nothing outside a local node.
"""

from __future__ import annotations

import argparse
import json
import socket
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
# Anvil's first default account. A public test key: it controls nothing on any real network.
ANVIL_KEY = "0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80"
LABELS = [
    "deploy ProvenanceRegistry",
    "registerCanonicalization",
    "registerRecordType",
    "registerSchema (hash and CID only)",
    "openRelease",
    "publish: 1 new subject",
    "publish: 40 new subjects, 55-byte labels",
    "publish: 60 new subjects, no labels",
    "publish: 60 new versions, no labels",
    "sealRelease",
]


def free_port() -> int:
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--hardfork", default="osaka")
    args = parser.parse_args()

    port = free_port()
    anvil = subprocess.Popen(
        ["anvil", "--hardfork", args.hardfork, "--port", str(port), "--gas-limit", "60000000"],
        stdin=subprocess.DEVNULL,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    try:
        time.sleep(2)
        rpc = f"http://127.0.0.1:{port}"
        subprocess.run(
            [
                "forge", "script", "script/GasBench.s.sol:GasBench",
                "--rpc-url", rpc, "--private-key", ANVIL_KEY, "--broadcast", "--slow",
                "--non-interactive",
            ],
            cwd=ROOT, check=True, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
        )
        chain = json.loads(subprocess.run(
            ["cast", "chain-id", "--rpc-url", rpc], capture_output=True, text=True, check=True
        ).stdout)
        run = json.loads((ROOT / "broadcast/GasBench.s.sol" / str(chain) / "run-latest.json").read_text())
    finally:
        anvil.terminate()

    receipts = run["receipts"]
    txs = run["transactions"]
    if len(receipts) != len(LABELS):
        sys.exit(f"expected {len(LABELS)} transactions, got {len(receipts)}")
    print(f"hardfork: {args.hardfork}")
    print(f"{'transaction':45} {'gasUsed':>12} {'calldata bytes':>15}")
    for label, receipt, tx in zip(LABELS, receipts, txs):
        data = tx["transaction"].get("input") or tx["transaction"].get("data") or "0x"
        print(f"{label:45} {int(receipt['gasUsed'], 16):>12,} {(len(data) - 2) // 2:>15,}")


if __name__ == "__main__":
    main()
