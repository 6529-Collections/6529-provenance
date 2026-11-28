# Audit scope

An external audit of `ProvenanceRegistry` covers five files: the contract, its two interfaces,
the `SSTORE2` library and the deployment script. At release `v1.0.0-beta.1` they hold 1,169
lines of code. The audit request names a tag, and every path below is read at that tag.

## In scope

| File | Lines | Code lines |
| --- | ---: | ---: |
| [`src/ProvenanceRegistry.sol`](../../src/ProvenanceRegistry.sol) | 1,032 | 779 |
| [`src/IProvenanceRegistry.sol`](../../src/IProvenanceRegistry.sol) | 774 | 250 |
| [`src/SSTORE2.sol`](../../src/SSTORE2.sol) | 62 | 30 |
| [`src/IERC165.sol`](../../src/IERC165.sol) | 12 | 4 |
| [`script/Deploy.s.sol`](../../script/Deploy.s.sol) | 170 | 106 |

Code lines leave out blank lines and comment lines, NatSpec included; no file uses `/* */`
comments. The counts are for release `v1.0.0-beta.1`, from this command:

```bash
for f in src/ProvenanceRegistry.sol src/IProvenanceRegistry.sol src/SSTORE2.sol src/IERC165.sol script/Deploy.s.sol; do echo "$f $(wc -l < $f) $(grep -cvE '^\s*($|//)' $f)"; done
```

Recount them at the tag the audit request names. The registry has no proxy, no `delegatecall`, no
`selfdestruct` and calls no other contract; its only call is to the SHA-256 precompile. It has no
payable function and no function that moves ether or tokens. `SSTORE2` creates data
contracts for schema documents; the deploy script calls the canonical CREATE2 deployer.

## Out of scope

- Tests, the checkers in `tools/`, the workflows and the docs, except where a finding shows a
  test or a doc states something the code does not do.
- Safe, the CREATE2 deployer, IPFS, Arweave, and the content that records point to.
- The TypeScript package and the draft record profile in
  [6529-provenance-app](https://github.com/6529-Collections/6529-provenance-app). They decide what a
  reader sees as verified and how signers see a transaction, so an institution should have them
  reviewed too, in their own engagement.
- How an institution runs its owner Safe and publisher keys. SECURITY.md states what the registry
  assumes about them.

## What the code must do

- [specification.md](../specification.md): every rule, with an ID and the tests that check it,
  and the storage layout word by word.
- [SECURITY.md](../../SECURITY.md#what-the-registry-protects-and-how): the threat model and the
  trust placed in the owner and publisher keys.
- [SCOPE.md](../history/SCOPE.md): the design record written before the code, and
  [where the contract departs from it](../specification.md#differences-from-the-scope-document).

## Known issues

Do not report these again unless you show they are worse than stated:

- [SECURITY.md's known limits](../../SECURITY.md#known-limits).
- Every Slither finding in [slither-triage.md](slither-triage.md) and every surviving mutant in
  [mutation-triage.md](mutation-triage.md), each with its reason.
- Errors without arguments: `RegistryFrozen`, `EmptyBatch`, `NoStorageLocation`,
  `InvalidSubject`, `InvalidEffectiveAt` and `RegistryFull`. The first five name the one fact
  that failed. `RegistryFull` does not say which of its seven counters is full: the release,
  sequence, version, schema, record type, canonicalization or deletion count. Changing it
  changes the ABI.
- Findings of automated reviews by LLM agents, in November 2026, were fixed or recorded as known
  issues on these pages. They are not an audit, and they are not listed below as assurance.
- Open issues labelled
  [rule-change](https://github.com/6529-Collections/6529-provenance/issues?q=is%3Aissue+is%3Aopen+label%3Arule-change),
  which propose changes the maintainers have not yet built.

## Assurance already in place

The repository already tests the contract in these ways; [testing.md](../testing.md) has the
details and the current figures:

- unit tests named by rule, property tests, and a stateful invariant suite with the invariants
  the specification lists;
- a reference indexer that rebuilds every read from the events, checked after every handler
  action;
- Halmos proofs of the authority, freeze, unchanged-record, CID, literal and deletion rules;
- a second fuzzer, Medusa, with its own model of the rules;
- a fork test that publishes a release through a real Safe and `MultiSendCallOnly`;
- a slither-mutate campaign with every survivor triaged, and committed snapshots of the ABI,
  storage layout and runtime code hash.

## Where to look first

These parts have the most logic per line. Each item says what a mistake there would do:

- Storage packing: a version's words pack positions, times, part of the CID and a deletion
  ID ([specification.md](../specification.md#storage)). A truncation or overlap would
  make a read disagree with the published input.
- Deletion accounting: `deleteVersion`, `deleteVersions` and `deleteSubject` keep a live
  count and a deletion log, and `deleteSubject` stops at the oldest live version. An error would
  leave content readable after deletion or lock a subject.
- Restore by publishing: only the owner can publish a new version of a deleted subject, which
  clears its deleted flag (rule DEL-6) while earlier versions stay deleted. A publisher key
  reverts with `RestoreNeedsOwner`.
- Successor: `declareSuccessor` works before or after `freeze`, once (AUT-5). An error would let a
  successor change or a declaration skip the freeze.
- SSTORE2 chunking: a schema document too large for one data contract is split across
  several ([`SSTORE2.sol`](../../src/SSTORE2.sol), rule REG-5).
- Events and reads: every read must be rebuildable from the events (rule EVT-1).

The Halmos proofs bound histories at four versions per subject. Two loops carry the unbounded
case, and this is the argument for each:

- `deleteSubject` (`ProvenanceRegistry.sol`, the loop over `i` from `versionCount` down). INV-9
  says `liveVersionCount` equals the versions of the subject not deleted. The loop runs while
  `live != 0` and decrements `live` once per version it clears, so it clears exactly the live
  versions and stops at the oldest one. Since at least `live` versions at or below `i` are not
  deleted while `live != 0`, `i` stays at or above `live` and never reaches 0 inside the loop, so
  `--i` cannot underflow.
- `current`. It reverts before the loop when `liveVersionCount` is 0. Otherwise at least one version
  from `versionCount` down to 1 is not deleted, by INV-9, so the loop returns before `i` reaches 0,
  at the highest such version. The final `revert` is unreachable while INV-9 holds, which
  [mutation-triage.md](mutation-triage.md) records.

INV-9 holds because every change to a version's `deleted` flag goes through `_clear`, whose callers
subtract what they cleared, and every new version adds 1 in `_advanceSubject`.
- Deployment: the script predicts the CREATE2 address, refuses an owner without code, and
  accepts an existing deployment only with the same owner.

## Build and run

[development.md](../development.md#checks) lists the toolchain and every check.
[testing.md](../testing.md#run-it) gives the suite's run time and how to skip the invariants.
