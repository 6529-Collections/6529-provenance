# Security

`ProvenanceRegistry` has no function that receives or moves ether or tokens. Ether or tokens can still reach its address without a call to it, by a token transfer or a `SELFDESTRUCT`, and nothing can move them out. It protects the integrity of an institution's
record: every version shown was published by the institution, no function rewrites history, and
a reader can check content against its hash.

The contract has not been audited, and no audit is planned. What it is keeps the risk small:

- It has no function that receives or moves ether or tokens. Release `v1.0.0` has the build of
  `v1.0.0-beta.3`. In that build, none of its 51 functions is payable, it has no `receive` or
  `fallback` function, and the runtime code has no `CALL`, `CALLCODE`, `DELEGATECALL` or `SELFDESTRUCT`. Two
  instructions reach another address, both run by `registerSchema`. A `STATICCALL` to the SHA-256
  precompile at `0x02` checks a stored schema document hashed with SHA-256. A `CREATE` with a value
  of zero, in [`SSTORE2.sol`](src/SSTORE2.sol), writes a stored schema document as data contracts.
  It runs once per chunk of up to 24,575 bytes, so a longer document makes several. Neither
  carries ether, so a flaw in the registry cannot move value.
- Each registry has one owner and holds only that owner's record. A flaw is the same in every
  registry of this build, but no registry can reach another.
- An owner who finds a flaw deploys a fixed registry and publishes the record there. The old
  registry can name the new one once, with `declareSuccessor`. An owner who has used that one
  declaration can still move, and readers then find the new registry through another source, such
  as the institution's website. The old registry's history stays readable either way.

A flaw can still let someone write to, block or misreport a registry they do not own, until its
owner moves to a successor. Against that stand the tests, the symbolic proofs, the mutation
campaign and static analysis in [testing.md](docs/testing.md). The 6529 Network Museum's registry
runs release `v1.0.0` on Ethereum mainnet; the other deployments are Sepolia test registries
([deployments.md](docs/deployments.md)).
[docs/security/review-scope.md](docs/security/review-scope.md) gives what a security review
covers. Static analysis findings and their reasons are in
[docs/security/slither-triage.md](docs/security/slither-triage.md). Surviving mutants of the
mutation campaign and their reasons are in
[docs/security/mutation-triage.md](docs/security/mutation-triage.md).

## Report a vulnerability

Do not open a public issue for a vulnerability.

Report it privately, by either route:

- GitHub's private vulnerability reporting: the repository's Security tab, then
  [Report a vulnerability](https://github.com/6529-Collections/6529-provenance/security/advisories/new).
  GitHub offers the form on public repositories only.
- A direct message to the owner, `@punk6529`, on 6529.io. It works whether or not the form does,
  and it is the route 6529 Desktop uses too.

Keep the details out of public channels, waves included.

Include the affected file and function, the impact and its preconditions, a proof of concept
where you can, and the commit you tested. Never include private keys or other secrets.

In scope: Solidity under `src/`, the deployment script under `script/`, and the CI workflow.

## What the registry protects, and how

| Threat | What stops it | Limit |
| --- | --- | --- |
| An outsider publishes, deletes or registers | Every write checks the caller: owner, or owner and publisher keys (rules REL-1, REG-1, DEL-1, AUT-3). The invariant suite tries every write as an unauthorized account. | None known inside the contract. |
| A stolen publisher key publishes false records | The owner revokes the key with `setPublisher(key, false)`. Every version keeps its `publisher`, and the publisher log keeps each grant and revocation with its time. The owner can delete those versions. A key cannot restore a subject the owner deleted (DEL-6). | The key publishes freely until revoked, including new versions over deleted versions of a subject that is not itself deleted. Versions it wrote stay in the chain's history even after deletion. |
| A stolen publisher key takes the next subject IDs under the wrong record type | The owner deletes the subject's versions, then publishes its next version with the right type (PUB-6). A key cannot change an existing subject's record type. | The deleted versions keep their numbers, and their `RecordPublished` events keep the wrong type. |
| A stolen publisher key opens a release with a false header | The owner revokes the key with `setPublisher(key, false)` and seals the release (REL-7). Each release records the key that opened it as `openedBy` and the one that sealed it as `sealedBy`. | No function changes or clears a release header. Its label, manifest CID and hash, root CID, Arweave ID and source commit stay as the key wrote them, also after the key is revoked. |
| A stolen publisher key gets in the way of the owner's releases | The owner can seal any open release (REL-7) and revoke the key with `setPublisher(key, false)`. | Until the key is revoked, it can open a release again as soon as the owner seals one. It can also add to or seal the owner's open release. The owner has to notice and act. |
| A stolen or misused owner account | Nothing in the contract. The owner can publish, delete, register names, manage keys, freeze and hand over ownership. | Whoever controls the owner account controls the registry. Use a Safe with a threshold and independent signers. |
| A registered name is taken with the wrong schema | Only the owner registers (REG-1); registrations are permanent (REG-3). | A wrong registration by the owner cannot be corrected; register a new literal, such as `_V2`. |
| History is rewritten | No function edits a version. Lineage survives deletion (DEL-2, INV-3). There is no upgrade path, proxy or self-destruct. | Deletion clears a version's CID, Arweave ID and label from state. |
| A replayed or reordered batch adds versions | `expectedVersion` must equal the subject's version count (PUB-5). | A batch built from a stale count reverts; tooling must rebuild it. |
| A reader is shown altered content | The reader hashes the bytes and compares them with the version's digest ([integrators.md](docs/integrators.md#verify-a-record)). | The contract does not check that a CID matches the digest (CID-2). |

## Known limits

- Deletion is not erasure. `deleteVersion`, `deleteVersions` and `deleteSubject` remove a
  version's CID, Arweave ID and label from contract state. A 36-byte CID's 4-byte prefix stays;
  it names only the CID's version, codec and hash function. The publishing transaction, its
  event and its calldata stay in Ethereum's history on archive nodes. Content on Arweave cannot
  be removed, and copies pinned by others stay where they are. Take a version hashed with SHA-256
  over the same bytes as its raw CID, whose multihash is SHA-256 too. Its CID is `0x01551220`
  followed by the retained digest, so state alone gives it back. A deletion also leaves the
  version's release unchanged, so its manifest and file index can still list the CID and label
  ([publishing.md](docs/publishing.md#delete-a-version-or-a-subject)).
- Ordinary nodes can stop serving old logs. Execution clients can already drop pre-Merge history,
  and history expiry ([EIP-4444](https://eips.ethereum.org/EIPS/eip-4444)) lets them stop serving
  older receipts, and so event logs. When and how far is client policy, not a protocol rule;
  [ethereum-roadmap.md](docs/ethereum-roadmap.md#history-expiry-and-rebuilding-from-logs) records
  its status when it was written. The registry keeps the facts a reader needs to check a record in
  state, including the deletion, publisher and owner logs, so those reads do not depend on old
  logs. Ownership nominations and the order of writes within one block are in the logs only
  ([integrators.md](docs/integrators.md#what-needs-the-logs)). Rebuilding from logs
  does, and needs an archive node or a log provider.
- The contract checks form and authority only. It checks who calls and the form of each input. It
  does not check that a CID names the content with the given digest, that content is pinned, that
  JSON follows its schema, or that what a record says is true.
- Labels are not checked as UTF-8. A label is any bytes up to 256 long; display code must
  handle invalid UTF-8.
- `effectiveAt` is the institution's assertion. The registry checks only that it is 1 to
  2^40 - 1 seconds (PUB-2). That refuses a time in milliseconds later than 19:53:47.775 UTC on
  3 November 2004. An earlier time in milliseconds passes, and reads as a later time in seconds. It is not checked against
  block time, and a version can state an earlier time than the version before it.
- A subject's record type can change. The owner can publish a version with another type while
  none of the subject's versions is live (PUB-6). State keeps only the current type; each
  earlier version's type is in its `RecordPublished` event
  ([integrators.md](docs/integrators.md#what-needs-the-logs)).
- `deleteSubject` reads versions from the newest down to the oldest live one. Its cost grows
  with the live versions and with the deleted versions above the oldest live one. One call
  handles a bounded history under the transaction gas cap. A longer or sparse history is deleted
  in ranges with `deleteVersions`, sized by the caller; once every version is deleted,
  `deleteSubject` reads none. [gas.md](docs/gas.md#execution-only) gives the measured costs and
  the history sizes they allow.
- Deleting every version is not deleting the subject. Until `deleteSubject` is called, the
  content is gone but `subject(subjectId).deleted` stays false and no `SubjectDeleted` event is
  emitted. `current` reverts with `NoCurrentVersion`, not `SubjectIsDeleted`.
- Publisher keys survive an ownership transfer. `acceptOwnership` changes the owner and
  nothing else, so every key the previous owner authorized can still open releases, publish and
  seal. Revoke each key with `setPublisher(key, false)` before the handover, or have the new
  owner do it at once; [publishing.md](docs/publishing.md#move-ownership-to-another-safe) gives
  the steps. After a freeze no key can be revoked, and none can publish: `isPublisher` can
  still answer true for a key that has no remaining power.
- `current` reads every deleted version above the newest live one. The owner can delete a
  run of versions at the top of a subject's history. Every call to `current` then reads each of
  them, about 2,562 gas a version ([gas.md](docs/gas.md#execution-only)). A contract that calls
  `current` on-chain pays that on every call. Publishing a corrected version on top brings the
  cost back to one read; after a freeze that is not possible. `findCurrent` gives the same answer
  in windows whose size the caller sets, so each call has a bounded cost (DEL-9).
- A sealed release proves its count, not its contents. `sealRelease` checks the number of
  versions, and any publisher key can add to an open release, so a sealed release can differ from
  its manifest. A reader who needs the release to match its manifest checks it
  ([integrators.md](docs/integrators.md#check-a-release-against-its-manifest)).
- Releases are serial, and every publisher key can act on the open release. While a release is
  open no other can open, so a key that opens one first makes the owner's `openRelease` revert
  with `ReleaseStillOpen`. Any key can also add versions to the owner's open release, or seal it
  before the owner's last `publish` (REL-7). The release then records the key as `sealedBy` and
  holds fewer versions than its manifest lists. The owner seals a release a key holds open, and
  `setPublisher(key, false)` ends all of it. A release sent in one Safe transaction runs open,
  publish and seal in one transaction, so no key can act between its calls. A key that acts
  before the transaction lands, such as by opening a release first, makes it revert whole, with
  nothing published. For a release over several transactions,
  [publishing.md](docs/publishing.md#batch-size) gives the steps.
- Freezing is permanent. `freeze` and `declareSuccessor` cannot be undone. Deletion, ownership
  transfer and a first `declareSuccessor` still work afterwards.
- A takedown holds against publisher keys only at the subject level. After `deleteSubject`, only
  the owner can publish to the subject again (DEL-6). After `deleteVersion` or `deleteVersions`
  on a subject that is not deleted, a publisher key can publish a new version, including the
  removed content. For a takedown, use `deleteSubject`, or revoke the keys first.
- A successor is the owner's word, and it is written once. `declareSuccessor` checks only that
  the address holds code and is not the registry itself. It does not check that the successor is
  a registry, who owns it, or that it continues the same record. Check the successor's owner and
  history before following it. Once the successor is written, the owner can still move the record
  to a later registry, which this one cannot name. A reader learns of that registry from another
  source, such as the institution's website.
- The contract has not been audited. One registry runs on Ethereum mainnet, the 6529 Network
  Museum's; the other deployments are Sepolia test registries
  ([docs/deployments.md](docs/deployments.md)). The Museum registry's owner is a 1-of-1 Safe, so one
  signer controls it, and the key that deployed it is its publisher. On 12 December 2026
  `isPublisher` returned true for that key. [docs/testing.md](docs/testing.md#what-is-not-tested)
  lists what the tests do not cover.
