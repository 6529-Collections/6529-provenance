#!/usr/bin/env python3
"""Writes test/fixtures/museum-vectors.json from real 6529 Network Museum records.

The vectors let the Solidity tests check that the registry accepts the Museum's records
exactly as the Museum's own tooling hashes them: RFC 8785 canonical JSON, Keccak-256 content
hashes, raw-block CIDv1, and the subject, record type and schema IDs derived from literals.

Usage (Python 3.10 or later, with the packages in requirements-tools.in):

    python tools/make_vectors.py --museum PATH_TO_MUSEUM_CHECKOUT [--commit REF]

The script reads every file with `git show REF:PATH`, so the vectors depend only on the commit,
not on the checkout's working tree. It checks each content hash against the digest in the
record's own envelope and stops if one differs.
"""

from __future__ import annotations

import argparse
import base64
import hashlib
import json
import subprocess
import sys
from pathlib import Path

import rfc8785
from Crypto.Hash import keccak

DEFAULT_COMMIT = "3926d78faacf67a62b8d9b48e15d26c43b52eae9"
MUSEUM_REPOSITORY = "https://github.com/6529-Collections/6529networkmuseum"
SUBJECT_PREFIX = "6529networkmuseum.subject."

# (path in the Museum repository, record_id, schema literal)
RECORDS = [
    ("records/entities/6529NM-W-0029.json", "6529NM-W-0029", "PUBLIC_ENTITY_V1"),
    ("records/relations/6529NM-REL-0001.json", "6529NM-REL-0001", "PUBLIC_RELATION_V1"),
    (
        "records/accessions/6529NM.2026.001/objects/6529NM.2026.001.01.json",
        "6529NM.2026.001.01",
        "STREAM_WORK_DESCRIPTION_V1",
    ),
]
SCHEMA = ("schemas/public-entity.schema.json", "PUBLIC_ENTITY_V1")
RAW_CODEC = b"\x55"
SHA2_256 = b"\x12\x20"


def keccak256(data: bytes) -> bytes:
    h = keccak.new(digest_bits=256)
    h.update(data)
    return h.digest()


def raw_cid(data: bytes) -> bytes:
    """CIDv1, raw codec, SHA-256 multihash: the CID of `data` stored as one IPFS block."""
    return b"\x01" + RAW_CODEC + SHA2_256 + hashlib.sha256(data).digest()


def cid_text(cid: bytes) -> str:
    """The multibase base32 form IPFS tools print (`bafk...`)."""
    return "b" + base64.b32encode(cid).decode("ascii").lower().rstrip("=")


def hex0x(data: bytes) -> str:
    return "0x" + data.hex()


def git_show(museum: Path, commit: str, path: str) -> bytes:
    return subprocess.run(
        ["git", "-C", str(museum), "show", f"{commit}:{path}"], check=True, capture_output=True
    ).stdout


def record_vector(museum: Path, commit: str, path: str, record_id: str, schema_literal: str) -> dict:
    record = json.loads(git_show(museum, commit, path))
    envelope = record["envelope"]
    record_type = envelope["recordType"]
    jcs = rfc8785.dumps(record["payload"])
    digest = keccak256(jcs)
    if hex0x(digest) != envelope["contentHash"]["digest"]:
        sys.exit(f"{path}: Keccak-256 of the JCS payload does not match the envelope digest")
    subject_preimage = f"{SUBJECT_PREFIX}{record_type.lower()}.v1:{record_id}"
    subject_id = keccak256(subject_preimage.encode("utf-8"))
    if hex0x(subject_id) != envelope["subjectId"]:
        sys.exit(f"{path}: subject preimage does not reproduce the envelope subjectId")
    schema_id = keccak256(schema_literal.encode("ascii"))
    if hex0x(schema_id) != envelope["schemaId"]:
        sys.exit(f"{path}: schema literal does not reproduce the envelope schemaId")
    cid = raw_cid(jcs)
    return {
        "path": path,
        "recordTypeLiteral": record_type,
        "recordTypeId": hex0x(keccak256(record_type.encode("ascii"))),
        "schemaLiteral": schema_literal,
        "schemaId": hex0x(schema_id),
        "subjectPreimage": subject_preimage,
        "subjectId": hex0x(subject_id),
        "effectiveAt": envelope["effectiveAt"],
        "label": record["payload"].get("preferred_label") or "",
        "payloadJcs": hex0x(jcs),
        "keccak256": hex0x(digest),
        "sha256": hex0x(hashlib.sha256(jcs).digest()),
        "cid": hex0x(cid),
        "cidText": cid_text(cid),
    }


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--museum", type=Path, required=True, help="a clone of the Museum repository")
    parser.add_argument("--commit", default=DEFAULT_COMMIT, help="the Museum commit to read")
    parser.add_argument(
        "--out", type=Path, default=Path(__file__).resolve().parent.parent / "test/fixtures/museum-vectors.json"
    )
    args = parser.parse_args()

    commit = subprocess.run(
        ["git", "-C", str(args.museum), "rev-parse", args.commit], check=True, capture_output=True, text=True
    ).stdout.strip()
    schema_path, schema_literal = SCHEMA
    schema_jcs = rfc8785.dumps(json.loads(git_show(args.museum, commit, schema_path)))
    vectors = {
        "source": {"repository": MUSEUM_REPOSITORY, "commit": commit, "license": "CC0-1.0"},
        "canonicalization": {
            "literal": "RFC8785_JCS",
            "id": hex0x(keccak256(b"RFC8785_JCS")),
        },
        "records": [record_vector(args.museum, commit, *r) for r in RECORDS],
        "schema": {
            "path": schema_path,
            "literal": schema_literal,
            "schemaId": hex0x(keccak256(schema_literal.encode("ascii"))),
            "documentJcs": hex0x(schema_jcs),
            "keccak256": hex0x(keccak256(schema_jcs)),
            "cid": hex0x(raw_cid(schema_jcs)),
            "cidText": cid_text(raw_cid(schema_jcs)),
        },
    }
    args.out.write_text(json.dumps(vectors, indent=2, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")
    print(f"wrote {args.out} from {commit}")


if __name__ == "__main__":
    main()
