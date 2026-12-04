# src

`src/` holds the registry contract, its interface, the ERC-165 interface it implements, and a
library that stores schema documents as contract code. Rule IDs below, such as `REL-1`, refer to the
[specification](../docs/specification.md).

## Files

| File | What it is |
| --- | --- |
| [`IProvenanceRegistry.sol`](IProvenanceRegistry.sol) | Types, events, errors and the external functions, with NatSpec for each. Integrators build against this file. |
| [`ProvenanceRegistry.sol`](ProvenanceRegistry.sol) | The registry. No payable function and no upgrade path. Its only call is a `STATICCALL` to the SHA-256 precompile. Its one `CREATE`, in `SSTORE2`, carries no value and runs once per 24,575-byte chunk of a stored schema document. |
| [`IERC165.sol`](IERC165.sol) | The ERC-165 interface, `supportsInterface`. Declares `^0.8.4`, as `IProvenanceRegistry.sol` does, so other projects can import both. |
| [`SSTORE2.sol`](SSTORE2.sol) | Stores bytes as the code of a data contract and reads them back; used for schema documents (REG-5). |

## Entry points

| Caller | Functions | Rules |
| --- | --- | --- |
| Owner or publisher key | `openRelease`, `publish`, `sealRelease` | REL-1 to REL-7, PUB-1 to PUB-9 |
| Owner | `registerSchema`, `registerRecordType`, `registerCanonicalization` | REG-1 to REG-6 |
| Owner | `deleteVersion`, `deleteVersions`, `deleteSubject` | DEL-1 to DEL-7 |
| Owner | `setPublisher`, `transferOwnership`, `freeze`, `declareSuccessor` | AUT-2 to AUT-6 |
| Pending owner | `acceptOwnership` | AUT-2 |
| Anyone | every `view` function | RD-1, DEL-7, DEL-8, AUT-6 |

## Developer notes

- Storage per version is 4 words for the common case; the
  [specification](../docs/specification.md#storage) lists them. Schemas, canonicalizations and
  record types are stored as 1-based positions in their registration lists, and a position of 0
  means "not registered". Reads and events convert positions back to IDs.
- A 36-byte CID is split into `cidPrefix`, packed in the version's second word, and `cidDigest`; any
  other length goes in `cid`. `cidPrefix` is never zero for a stored compact CID, because a CIDv1
  starts with `0x01`, so a zero prefix means the `bytes` form. `_sameCid` and `_loadVersion` are the
  only places that know both forms.
- `_deletions`, `_publisherChanges` and `_owners` are append-only arrays with read functions,
  because ordinary nodes stop serving old logs. `liveVersionCount` in the subject word lets
  `deleteSubject` stop as soon as the last live version is cleared, and skip the loop when there is
  none.
- `_publishOne` is split in three (`_validate`, `_advanceSubject`, `_storeVersion`) to stay
  within the legacy code generator's stack limit without `via_ir`.
- `publish` reads and writes the counters word once per batch. `_sequenceCount`,
  `_releaseCount` and `_openReleaseId` share slot 2 with `_successor`, and the loop keeps the
  sequence in a local variable. The freeze time and the successor's declaration time share
  slot 3; a registry is frozen when the freeze time is not 0. `_freeze` stores 1 when the block
  time cuts to 0 as a `uint40`, so a freeze holds at any block time (AUT-4).
- `_checkChanged` reads only the digest unless it matches the latest version's, so an ordinary
  update pays for one storage read on top of its writes.
- `_advanceSubject` checks who may set a record type only when the input's type differs from the
  subject's: the owner, while `liveVersionCount` is 0 (PUB-6). A version under the subject's own
  type pays nothing for the rule.
- An open release's record count is not stored; `getRelease` computes it from the sequence
  count. `sealRelease` stores it.
- [`ProvenanceRegistry.code.json`](../test/snapshots/ProvenanceRegistry.code.json) records the
  runtime code's size. The EIP-170 limit is 24,576 bytes, and `check_snapshots.py` fails above
  24,000 ([development.md](../docs/development.md#code-size)).
- Gas per operation is gated by [`test/Gas.t.sol`](../test/Gas.t.sol); the figures are in
  [gas.md](../docs/gas.md).
