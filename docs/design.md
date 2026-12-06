# Design

A `ProvenanceRegistry` moves an institution's curatorial record from its own servers onto
Ethereum. There the record stays readable when the institution's website changes or goes offline,
and anyone can check it without asking permission. The institution still decides what the record
says, because only it can write. The registry holds these properties for as long as Ethereum runs:

- Only the institution writes. Every write checks the caller against the owner or a publisher key
  the owner authorized.
- Every version is kept. A new version supersedes the previous one, and the previous one stays
  readable with its content hash, schema, publisher and times.
- Deletions are visible. The owner can remove a version's content locations, and the deletion,
  its time and its reason digest stay in state.
- The code cannot change. There is no upgrade path, so the code a reader checks is the code that
  runs.
- A reader can verify without the institution's servers. Records, releases, registrations and the
  deletion, publisher and owner logs are in contract state with read functions, and the content
  is fetched from IPFS or Arweave and checked against its hash.
  The content stays fetchable on IPFS only while someone keeps a copy, so an institution keeps
  its own and arranges at least one more it does not run.

From state alone, years later, a reader can answer four questions:

1. What did the institution say about this subject, in every version, and which one is current?
2. Which bytes does each version commit to, and where can they be fetched?
3. Who published each version, and was that account authorized at the time?
4. What did the institution take down, when, and with which stated reason?

Each property has limits. A stolen owner account controls the registry, and a deleted version's
publishing transaction stays in Ethereum's history. [SECURITY.md](../SECURITY.md#known-limits)
lists every limit. Rule IDs below, such as `PUB-5`, refer to the
[specification](specification.md).

## One registry per institution

Each institution deploys its own registry and chooses its owner at deployment. Subjects,
registrations and keys belong to that registry, and no account outside it can write. Schemas,
record types and canonicalizations are registered by the owner, in the institution's own
registry (REG-1). Each subject has numbered versions, and `expectedVersion` stops two writers
from racing on the same subject (PUB-5). Releases carry a manifest hash and an exact record count
(REL-3, REL-6).

The cost is one deployment per institution: 5,222,404 gas on Anvil under the Osaka rules
([gas.md](gas.md#whole-transactions)).

## Ownership in two steps, and no renounce

`transferOwnership` names the next owner, and the next owner calls `acceptOwnership` (AUT-2). A
mistyped address in a one-step transfer would leave the registry with an owner nobody controls,
and no function recovers from that. A pending owner has no power, and the current owner cancels by
passing zero.

There is no `renounceOwnership`. A registry without an owner cannot delete content after a
rights claim. To stop publishing, the owner freezes the registry and keeps ownership.

Publisher keys are separate from the owner. They open, publish and seal. They cannot delete,
register, manage keys or touch ownership (REL-1, AUT-3). The owner can be a Safe that signs
rarely, while a key on the release machine does the publishing, and the owner revokes that key
when it is lost.

## Deletion that stays on the record

Deleting a version clears its CID, Arweave ID and label from state (DEL-2). The version keeps its
lineage: content hash, schema, effective time, publisher, release, sequence and publish time.
Each deletion call appends a record to the deletion log in state, with the subject, the version
range, the number removed, the time and a reason digest (DEL-7). A reader sees that a version was
deleted, when, and which document explains it. Only the owner deletes (DEL-1), and only the owner
can publish to a deleted subject again (DEL-6), so a publisher key cannot undo a takedown.
[SECURITY.md](../SECURITY.md#known-limits) lists what a deletion cannot remove.

Deletion is also how the owner corrects a subject's record type. Once no version of the subject is
live, the owner's next version can carry another type, and the subject takes it (PUB-6). An
institution that derives subject IDs from the type keeps the right ID for each record, even after
a mistake or a stolen key put the wrong type on it. A publisher key cannot change a subject's
type, and while a version is live the owner cannot either, so a live record never changes type
under its readers.

## Every stored field in state and in events

Ordinary Ethereum nodes can stop serving old event logs
([EIP-4444](https://eips.ethereum.org/EIPS/eip-4444)), so the facts a reader needs to check a
record are in state with a read function. They include the deletion log, the publisher log and the
owner log, which a design built on events alone would have kept only in logs. A few facts are in
the logs only, such as ownership nominations and the order of writes within one block
([integrators.md](integrators.md#what-needs-the-logs)). Subjects, versions, releases,
registrations and the logs are enumerable from state
([integrators.md](integrators.md#read-the-whole-registry-from-state)).

Every write also emits an event with every field it stored (PUB-9, EVT-1). An indexer then
rebuilds the registry from logs without one read call per version. The test suite checks the
rebuild against the registry's reads, field by field for subjects, versions, releases,
registrations and roles ([testing.md](testing.md); [integrators.md](integrators.md#rebuild-from-logs)). Keeping
both costs gas for each stored word and each logged byte; [gas.md](gas.md) has the figures.

## Code that cannot change

The registry has no proxy, no `delegatecall`, no `selfdestruct` and no admin beyond the owner.
A reader checks a registry by its runtime code hash
([integrators.md](integrators.md#check-an-address)), and that hash stays the same for the life of
the contract. An upgrade key would let its holder decide what every read returns, including the
lineage that deletion leaves in place. The registry has no such key, so no account can rewrite
its history.

A bug therefore cannot be fixed in a deployed registry. The remedy is a new registry, a
[successor](#freeze-and-successor), and each institution decides whether to move.

## Freeze and successor

`freeze` ends publishing, registration and key changes for good (AUT-4). Three powers survive it:

- Deletion (DEL-1). A rights claim or a privacy problem can arrive after an institution stops
  publishing, and the content still has to come down.
- Ownership transfer (AUT-2). The owner can move to a new Safe, or to an account that uses another
  signature scheme
  ([ethereum-roadmap.md](ethereum-roadmap.md#keys-eip-7702-and-post-quantum-signatures)).
- Naming a successor, once, if none is named yet (AUT-5).

`declareSuccessor` records the address of the next registry and freezes this one in the same
call, so a reader who finds the old registry finds the pointer. A registry frozen earlier can
still name its successor, once, so an institution that stops publishing and moves years later
can point readers on. It reverts while a release is open, as `freeze` does, so no release is left
half published (AUT-5). The successor cannot change once declared. The contract checks only that
the successor has code. [SECURITY.md](../SECURITY.md#known-limits) states that the pointer is
the owner's word. An owner who has declared a successor can still deploy another registry and
publish there. The old registry cannot point to that one, so readers find it through the
institution's own channels.

## A bounded search for the current version

`current` reads down from the newest version past every deleted one, so its cost grows with the
deleted versions above the live one. Before a freeze, publishing a corrected version on top
brings it back to one read. After a freeze nothing can be published, so `findCurrent` answers the
same question in windows the caller sizes, each call returning a version or where to resume
(DEL-9). A pointer to the current version, kept up to date on every write, would make the read
one lookup. But each deletion of the current version would then search for the next live one
below it. That moves the same unbounded cost onto the owner's takedown, where a failed transaction
is worse than a slow read.

## What a seal proves

`sealRelease` checks the number of versions in the release, and the release header commits to a
manifest. The contract does not check that the versions match the manifest. A check on-chain
would need a running commitment to every version a release takes, more storage and gas on each
`publish`, and a commitment format every manifest would have to follow. A release built in one
Safe transaction already holds exactly what the Safe signed. Any reader can check a release that a
publisher key filled over several transactions against its manifest, off-chain, at no cost to the
institution ([integrators.md](integrators.md#check-a-release-against-its-manifest)).

## Who did what, in state

Each version records its publisher, and each release who opened and who sealed it. Deletions,
registrations, key changes, freeze and succession are owner-only, and the owner log gives the
owner at each time, so state names who made each of them. The one case it cannot settle is an
ownership change in the same block as another owner action: both carry the same timestamp, and
only the order of the logs says which came first. Storing the acting owner in every deletion and
registration would settle that case at the cost of a word in each; the logs settle it for free
([integrators.md](integrators.md#what-needs-the-logs)).

## Refusing an unchanged record

A version identical to the subject's latest version reverts with `UnchangedRecord` (PUB-7), so a
record published again unchanged, under the next version number, adds no copy to the history. A
batch sent twice as it was reverts earlier, with `VersionMismatch`, since its expected versions are
stale (PUB-5). The test compares the schema, hash algorithm, digest,
canonicalization, `effectiveAt`, CID, Arweave ID and label. It compares the label, and a CID stored
as bytes, by their Keccak-256 hashes, the usual way to compare `bytes` in Solidity. Two labels with
one hash would make the registry refuse a changed version as unchanged, and finding such a pair
takes about 2^128 hash computations.

## 32-bit counters and a 16-bit position

A version takes 4 storage words in the common case ([specification.md](specification.md#storage)).
Its second word packs the publisher's 20-byte address, the schema position (4 bytes), the
canonicalization position (2 bytes), the hash algorithm (2 bytes) and the CID's 4-byte prefix,
which fill exactly 32 bytes. Its third word packs the effective time (8 bytes), the publish time
(5 bytes), the release ID, the sequence and the deletion ID (4 bytes each) and the deleted flag. A
wider field would add a fifth word to every version, and new storage is most of a version's cost
([gas.md](gas.md#execution-only)).

- Release, sequence and version counts and the deletion log use 32 bits and stop at
  2^32 - 1 with `RegistryFull` (LIM-1). The specification gives an estimate of how long that
  lasts.
- The canonicalization position has the 2 bytes left in the second word, so at most 65,535
  canonicalizations can be registered (REG-6).
- Publish, open, seal and registration times are `uint40` seconds, which last past the year
  36000. `effectiveAt` keeps 8 bytes, the `uint64` of the ABI, and the registry accepts it up to
  the same `uint40` maximum (PUB-2), which refuses a time in milliseconds later than 19:53:47.775
  UTC on 3 November 2004.
- A `uint40` time returns to 0 at each multiple of 2^40 seconds, the first in the year 36812. A
  freeze time of 0 reads as not frozen, so a freeze at such a time records 1 and holds (AUT-4).

`test/Widths.t.sol` takes positions, deletion IDs and log indexes past 16 bits and the counters
to their 32-bit limits. The mutation campaign checks that a truncated width fails a test
([testing.md](testing.md#mutation-campaign)).

## Schema documents in data contracts

A schema needs a hash and at least one location: a CID, or the document bytes on-chain
(REG-4). With the bytes on-chain, a reader validates records without IPFS. The registry stores
them as the code of data contracts, written with `CREATE` by [`SSTORE2.sol`](../src/SSTORE2.sol),
and reads them back with `EXTCODECOPY` (REG-5).

Under the Osaka rules, deployed code costs 200 gas a byte. A new 32-byte storage word costs
22,100 gas, about 690 gas a byte. The measured whole cost was 223 gas a byte for a 21,984-byte
document ([gas.md](gas.md#estimate-the-network-museums-first-release)). Each data contract starts
with a STOP byte, so a call to it halts before it runs the stored bytes. It holds at most 24,575
bytes, the EIP-170 code size limit less that byte. Deployed code cannot be changed, and none of
it runs, so the bytes stay as written.

## Deployment through the CREATE2 deployer

[`script/Deploy.s.sol`](../script/Deploy.s.sol) deploys through the CREATE2 deployer at
`0x4e59b44847b379578588920cA78FbF26c0B4956C`. The address then depends only on the bytecode, a
salt and the owner, which is the constructor's one argument. As a result:

- anyone can compute the address from a tagged commit before the deployment, and check it after;
- the deploying account and its nonce play no part, and the deployer gets no power over the
  registry;
- the same owner, salt and build give the same address on every chain where that deployer
  exists and the address is unused.

A chain without the deployer at that address cannot host the same address.
[ethereum-roadmap.md](ethereum-roadmap.md#time-addresses-and-contract-creation) describes why a new
chain with the Glamsterdam rules can lack it. Any change to the source, comments included, or
to the compiler settings changes the bytecode and so the address
([development.md](development.md#toolchain)).

## Alternatives

### The Ethereum Attestation Service

The Ethereum Attestation Service (EAS) is two contracts. In its `SchemaRegistry`, any account
registers a schema: a type string, an optional resolver contract and a revocable flag. In the
`EAS` contract, any account attests under any registered schema. An attestation stores its
schema, attester, recipient, times, an optional reference to one earlier attestation (`refUID`)
and the schema-encoded `data`. The facts below come from the
[eas-contracts](https://github.com/ethereum-attestation-service/eas-contracts) source at version
1.4.0, read on 23 November 2026. Ethereum mainnet runs an earlier build, listed as 0.26 in that
repository's README, which was not compared.

| | EAS 1.4.0 | `ProvenanceRegistry` |
| --- | --- | --- |
| Who writes | Anyone can attest. A schema's resolver contract can refuse attesters. | The owner or a publisher key (REL-1, REG-1, DEL-1) |
| Versions of a subject | No subject or version number. `refUID` links one attestation to another. | Numbered versions per subject, `expectedVersion` against races (PUB-5), `current` and `latest` (DEL-8) |
| Batches | `multiAttest` returns a list of IDs | Releases with a manifest hash and an exact record count (REL-3, REL-6) |
| Taking content down | The attester can revoke: `revocationTime` is set and the data stays in state. No function clears an attestation. | Deletion clears the CID, Arweave ID and label from state and logs the deletion with its reason digest (DEL-2, DEL-7) |
| Names | Schemas are global; anyone registers one | Schemas, record types and canonicalizations are registered by the owner, in its own registry (REG-1) |
| Listing everything | Attestations sit in a mapping by ID; listing them needs events or an indexer such as EASScan | Enumerable from state ([integrators.md](integrators.md#read-the-whole-registry-from-state)) |
| Content locations | Whatever the schema encodes in `data` | A CIDv1 checked for shape, an Arweave ID, or both, per version (CID-1, PUB-3) |

One EAS deployment per chain serves every attester, and EAS is deployed on many chains. EASScan
and other indexers already read it. Third parties can attest about anything, and off-chain
attestations cost no gas. The registry has none of these. A statement by someone other than the
institution belongs in a system like EAS, and the registry holds only what the institution
itself publishes.

### A shared contract for every institution

One contract for all institutions would share one namespace for subjects and registrations, and
one set of administrators, and each institution would trust whoever controls that contract.
