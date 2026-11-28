# ProvenanceRegistry: scope

Status: design record, written on 2026-11-15 and 2026-11-16 before the contract. It is kept as
written, except that its source citations now point at public copies, and a source with no
public copy is marked as such (28 November 2026). Where it and the contract differ, [specification.md](../specification.md#differences-from-the-scope-document)
lists the difference and the reason, and the specification describes the contract as built.

This document scopes `ProvenanceRegistry`, the contract that anchors an
institution's public records on-chain. The 6529 Network Museum is the first
and main deployment. Everything here is grounded in the Museum's actual
records as of `6529-Collections/6529networkmuseum` at commit
[`3926d78f`](https://github.com/6529-Collections/6529networkmuseum/tree/3926d78faacf67a62b8d9b48e15d26c43b52eae9) (2026-08-23), plus an accession then in
preparation that was not public, and in the live site at
<https://6529.io/museum/network>.

Decisions already made by the owner, and not reopened here:

- One registry contract per institution. Only that institution (its Safe, or
  keys the Safe authorizes) can publish. No factory, no ERC, no
  multi-publisher design.
- Vandal and spam defence is out of scope, because nobody else can write.
- Records are versioned. A new version supersedes an old one and never
  erases it.
- The owner can also delete a version or a whole subject (decided
  2026-11-16). Deletion is defined in §2.6. A blockchain cannot truly erase:
  deletion removes the content from contract state and from reads, while the
  original transaction logs stay on archive nodes.
- Rich text and media live on IPFS and are referenced by hash.
- This repository holds Solidity only (contracts, tests, deploy scripts), is
  Apache-2.0, and stays private until built.

Section 12 lists the questions the owner still has to decide, each with a
recommendation.

---

## 0. What the data looks like today

The figures below were measured from the Museum repository, not estimated.

### 0.1 Records with an envelope

Every anchorable record is a JSON file of the form
`{ "$schema", "envelope", "payload" }`
([`schemas/record-envelope.schema.json`](https://github.com/6529-Collections/6529networkmuseum/blob/3926d78faacf67a62b8d9b48e15d26c43b52eae9/schemas/record-envelope.schema.json)).
For example, `records/entities/6529NM-W-0029.json` (Vera Molnár and Martin
Grasser, *Themes and Variations #210*):

| Envelope field | Example value | Meaning |
|---|---|---|
| `recordType` | `PUBLIC_ENTITY` | ASCII literal; on-chain form is `keccak256(literal)` (the Museum's Stream adapter already maps it this way) |
| `subjectId` | `0x679e5d…b34c` | `keccak256("6529networkmuseum.subject." + lower(recordType) + ".v1:" + record_id)` |
| `schemaId` | `0xd8aef6…e1a9` | `keccak256("PUBLIC_ENTITY_V1")`: a **name**, not a hash of the schema bytes |
| `contentHash` | `{algorithm: 1, canonicalizationId: 0x886c7c…9044, digest: 0x1fef3d…9757}` | Keccak-256 over RFC 8785 JCS bytes of `payload`; `0x886c…` is `keccak256("RFC8785_JCS")` |
| `effectiveAt` | `1787478417` | Unix seconds |
| `signatureScheme`, `signatureHash` | all zeros (`algorithm: 2`, zero digest) | Unsigned placeholder |
| `uri` | `https://6529networkmuseum.org/records/entities/6529NM-W-0029.json` | Logical URL; today it resolves only through GitHub |

Envelope-bearing records in the working tree (test fixtures excluded):

| Location | recordType | Count |
|---|---|---:|
| `records/entities` | `PUBLIC_ENTITY` | 152 |
| `records/relations` | `PUBLIC_RELATION` | 271 |
| `records/accessions` | `WORK_DESCRIPTION`, `RIGHTS_STATEMENT`, `CONDITION_REPORT` (19 each) | 57 |
| `records/accessions` | `ACCESSION`, `ACCESSION_LOT`, `GIFT_ACCEPTANCE_AUTHORIZATION` (4 each) | 12 |
| `records/accessions` | `MEDIA_PRESENTATION_AMENDMENT` 2, `VISUAL_OBSERVATION` 1 | 3 |
| `records/proposed-gifts` | `WAVE_STATUS_OBSERVATION` 3, `WAVE_PUBLICATION_OBSERVATION` 1, `MEDIA_DESCRIPTION_AMENDMENT` 1 | 5 |
| **Total** | 11 record types in use | **500** |

The 152 entities break down as: 35 `WORK`, 24 `ARTIST`, 21 `AGENT`,
46 `MEDIA_REFERENCE`, 8 `PROJECT_OR_SERIES`, 5 `CURATED_ACQUISITION`,
4 `ACCESSION`, 3 `RESEARCH_PUBLICATION`, 2 `ACQUISITION_PROGRAM`,
2 `ORGANIZATION`, 1 `COLLECTION`, 1 `INSTITUTION`. These map directly onto
the site's sections: Collection (works), Artists, Projects, Acquisitions,
Research and About.

Payload sizes: entity and relation records average 5.0 KB (largest 21.8 KB).
The largest envelope-bearing file is 73 KB. Every record payload therefore
fits in a single IPFS block (limit 1 MiB).

Records **without** an envelope still have to be covered: governance
(`records/governance`, `governance/`, `policies/`), programs (`records/programs`,
73 files), institutional practice (33 files) and collections. The Museum
vocabulary already defines `MUSEUM_POLICY`, `GOVERNANCE_DECISION`,
`APPROVED_COLLECTION`, `ACCESSION_PROGRAM` and `PROGRAM_OUTCOME` schemas for
them, so they need envelopes before migration (see §10.1). We allow about
25 further records for them.

### 0.2 What the live site publishes

The site reads the active publication catalog
(`release-artifacts/catalog/6529NM-PUBCAT-92966f28….json`, state
`immutable_binding`) through `api.6529.io`, and states "Showing the last verified
release". That catalog binds:

| Item | Files | Bytes |
|---|---:|---:|
| Assembly documents (446 JSON, 186 Markdown, 7 text) | 639 | 4,542,640 |
| Approved public media (62 WebP, 1 PNG) | 63 | 20,036,605 |
| Visitor corpus bundle | 1 | 5,017,331 |
| Release manifest | 1 | 360,467 |
| **Live total** | **704** | **≈ 29.96 MB** |

Its inventory counts are 136 entities, 233 relations, 134 curatorial
manuscripts, 131 assembly control documents, 63 media, 4 media source
manifests and 1 wave observation.

### 0.3 Everything that has to leave GitHub

The records link to their supporting material with URLs, so the anchored
set is larger than the live set:

| Set | Files | Bytes |
|---|---:|---:|
| Governed release inventory (`record-manifest.json` v1.1.0: records, media, schemas, docs, specs, scripts…) | 1,091 | 44,805,308 |
| `evidence/` (cited by `evidence_refs`, **not** in the governed inventory today) | 671 | 113,943,448 |
| **Total to pin** | **≈ 1,762** | **≈ 159 MB** |

Media in `media/` is 81 files and 29.7 MB. The 46 `MEDIA_REFERENCE` entities
record 26.7 MB of source media between them (22 WebP, 9 PNG, 5 JPEG, 8 HTML,
2 JSON).

URL references inside `records/**` (4,048 in total):

| Host | Refs | Treatment in migration |
|---|---:|---|
| `github.com`, `api.github.com` | 2,397 | Rewrite to CIDs or registry references (§10.3) |
| `6529networkmuseum.org` | 946 | Logical IDs (`$schema`, `uri`); resolve through the registry |
| `6529.io` | 218 | Presentation routes; keep, never evidence |
| `d3lqz0a4bldqgf.cloudfront.net` | 211 | 6529-controlled CDN; copy to IPFS and rewrite |
| `arweave.net`, `gateway.arweave.net`, `*.ar.io` | 115 | Already permanent; keep, and optionally add CIDs |
| Art Blocks hosts, `creativecommons.org` | 154 | Third-party sources; keep, and cite the Museum's retained copy by CID |

### 0.4 Finding that drives cost: every release rewrites every record

Recent releases changed far more records than their subject matter:

| Release | Records added | Existing records modified |
|---|---:|---:|
| `2545700a` Vera Molnár accession | 26 | 351 |
| `a5b64f7e` Conflict at Its Edges accession | 29 | 340 |
| `8a2918b2` Research editorial corpus | 0 | 350 |

The cause is that each payload embeds release-review metadata (reviewer id,
`reviewed_at`, `reviewed_commit`, `reviewed_manifest_keccak/sha256`). When
that block changes, every `contentHash` changes with it. On-chain, every
release would then add about 350 new versions that nobody would see as
changes. That roughly multiplies the steady-state gas by 7 (§3.4) and
fills every version history with noise. **Recommendation:** before migration,
move release-scoped review data out of record payloads and into the release
header (§2.4), so that a record gets a new version only when its content
changes (Q3).

---

## 1. Goals and non-goals

### 1.1 Goals

- **G1 Independence.** A third party can rebuild the Museum's full public
  record from Ethereum plus IPFS (or Arweave) alone. That means every subject,
  every version, every schema and every release, with all hashes verifiable,
  and no dependency on 6529.io, `api.6529.io`, GitHub, or any 6529 operator.
- **G2 Versioned history with owner deletion.** Each version is stored once
  and never edited. Supersession and corrections add a version. The only other
  change is owner deletion (§2.6), which clears a version's content fields
  but leaves a tombstone, so the history has no gaps and every deletion is
  visible.
- **G3 Rebuild from either source.** The full registry can be rebuilt from
  event logs alone *and* from contract state alone, and the two must agree.
  This restates requirement R1 of an earlier 6529 design note that is not public.
- **G4 Self-describing meaning.** Every `schemaId`, `recordType` and
  `canonicalizationId` used by a record resolves on-chain to its literal name
  and to the exact schema bytes, or their hash and CID (requirement R2 of the same note).
- **G5 One Safe transaction per release** for ordinary releases. The genesis
  migration is the exception and takes several (§3.3).
- **G6 Institution-neutral contract.** The contract contains no Museum
  constants. Museum specifics (subject derivation, schema names, JCS profile)
  live in data and tooling, so another institution can deploy the same
  bytecode.
- **G7 Prestige and permanence.** Ethereum mainnet, an immutable contract,
  verified source, a deterministic and recognizable address, and an audit.

### 1.2 Non-goals

- Writers other than the institution: no artist signatures, no
  EIP-712 relayed writes, no per-family authority lanes, no HTTPS attestors.
  These were in `specs/onchain/contract-migration-v1.md`, which this scope
  supersedes in favour of a single-publisher design.
- Spam, vandalism, fees, or rate limits.
- Storing rich payloads or media on-chain. The only exception is optional
  schema bytes (Q5).
- On-chain validation of JSON against its schema, or parsing of CIDs beyond a
  structural check.
- Custody, title, or token operations. The registry never touches artwork
  tokens; on-chain ownership stays authoritative for custody.
- A factory, a standard ERC, or cross-institution discovery.
- Stream owner-record write compatibility. The envelope field *shapes* stay
  Stream-compatible (§4), but the registry is not a Stream module.
- Upgradeability via proxy (§8).
- Exporter, viewer, pinning and record tooling. These live outside this
  repository; this document only states what they must do.

---

## 2. Contract interface

An interface sketch for review. Names and types are intended to be final,
but the Solidity has not been written.

### 2.1 Types

```solidity
struct HashRef {
    uint16  algorithm;          // 1 = keccak256, 2 = sha256 (Museum controlled vocabulary)
    bytes32 digest;             // 32-byte digests only in v1
    bytes32 canonicalizationId; // keccak256(ASCII literal), e.g. keccak256("RFC8785_JCS")
}

struct RecordInput {
    bytes32 subjectId;        // opaque, nonzero; derivation is institution policy
    bytes32 recordType;       // keccak256(ASCII literal); must be registered
    bytes32 schemaId;         // must be registered
    HashRef contentHash;      // over canonical payload bytes
    uint64  effectiveAt;      // asserted effective time, unix seconds, nonzero
    bytes   cid;              // CIDv1, binary form (§4.2); empty = no IPFS copy
    bytes32 arweaveId;        // Arweave tx ID (§4.3); 0 = no Arweave copy
                              // at least one of cid / arweaveId is required
    string  label;            // optional short UTF-8 label, <= 128 bytes (§4.4)
    uint32  expectedVersion;  // must equal the current version count (0 for a new subject)
}

struct Version {               // as stored and returned
    HashRef contentHash;
    bytes32 schemaId;
    uint64  effectiveAt;
    uint40  publishedAt;       // block.timestamp
    uint32  releaseId;
    uint32  sequence;          // global, strictly increasing publish order
    address publisher;         // msg.sender: the Safe or an authorized key
    bool    deleted;           // set by owner deletion (§2.6); clears cid, arweaveId, label
    bytes   cid;
    bytes32 arweaveId;
    string  label;
}
```

### 2.2 Writes

| Function | Caller | Effect |
|---|---|---|
| `openRelease(ReleaseInput r) returns (uint32 releaseId)` | owner, publisher | Starts release `n+1`. At most one release is open at a time. |
| `publish(uint32 releaseId, RecordInput[] records)` | owner, publisher | Appends one version per input to the open release. The whole batch reverts on any error. |
| `sealRelease(uint32 releaseId, uint32 expectedRecordCount)` | owner, publisher | Closes the release. The count must match. |
| `registerSchema(string literal, HashRef documentHash, bytes cid, bytes documentBytes)` | **owner** | `schemaId = keccak256(bytes(literal))` is computed on-chain. Immutable once registered. `documentBytes` may be empty (Q5). |
| `registerRecordType(string literal)` | **owner** | `id = keccak256(bytes(literal))`. Immutable. |
| `registerCanonicalization(string literal, bytes specCid)` | **owner** | `id = keccak256(bytes(literal))`. Immutable. |
| `setPublisher(address key, bool authorized)` | **owner** | Grants or revokes a publisher key. History stays in events. |
| `deleteVersion(bytes32 subjectId, uint32 version, bytes32 reasonDigest)` | **owner** | Tombstones one version (§2.6) |
| `deleteSubject(bytes32 subjectId, bytes32 reasonDigest)` | **owner** | Tombstones every version of the subject and marks the subject deleted (§2.6) |
| `transferOwnership(address)`, `acceptOwnership()`, `cancelOwnershipTransfer()` | owner, pending owner | Two-step transfer. |
| `freeze()` | **owner** | Permanently ends all writes. |
| `declareSuccessor(address)` | **owner** | Records a pointer to a successor registry and freezes (§8.1). |

An ordinary release is **one Safe transaction**: a `MultiSendCallOnly` batch of
`openRelease`, any `register*`, one or more `publish` calls, and `sealRelease`.
`expectedVersion` makes the batch idempotent. If someone replays a batch or
reorders it in the Safe UI, it reverts instead of creating duplicate versions.

`publish` validation, per input:

1. A release is open, its id matches, and the registry is not frozen.
2. `subjectId != 0`. `recordType`, `schemaId` and
   `contentHash.canonicalizationId` are registered.
3. `contentHash.algorithm ∈ {1, 2}` and `digest != 0`.
4. Storage locators: at least one of `cid` and `arweaveId` is present, so a
   record can be IPFS-only, Arweave-only, or both (Q8). A non-empty `cid` is
   34–64 bytes with `cid[0] == 0x01` (CIDv1); no deeper parsing.
5. `bytes(label).length <= 128`. UTF-8 is not validated on-chain; tooling
   validates it.
6. For a new subject, `expectedVersion == 0`, and the subject is appended to
   the subject list with its `recordType` fixed for life. For an existing
   subject, `recordType` must equal the subject's type and `expectedVersion`
   must equal its current count.
7. Reject a no-op version, where `digest`, `cid` and `arweaveId` all equal
   the latest version's. Adding a storage copy later (for example an Arweave
   ID for a record first published IPFS-only) is therefore a new version with
   the same digest.

`effectiveAt` does not have to increase, so backdated corrections are allowed.
"Latest" means the last accepted write, not the greatest `effectiveAt`. This
matches the semantics in the Museum's migration spec.

### 2.3 Reads

| Function | Returns |
|---|---|
| `subjectCount()`, `subjectAt(uint256 i)`, `subjects(uint256 offset, uint256 limit)` | Paged listing in first-publish order |
| `subjectInfo(bytes32 subjectId)` | `recordType`, `versionCount`, `firstSequence` |
| `latest(bytes32 subjectId)` | Latest `Version` (may be a tombstone) |
| `current(bytes32 subjectId)` | Latest non-deleted `Version`, or a revert if none or if the subject is deleted. A view loop, gas-free off-chain. |
| `getVersion(bytes32 subjectId, uint32 version)` | One `Version` (1-based) |
| `getVersions(bytes32 subjectId, uint32 offset, uint32 limit)` | Paged version history |
| `releaseCount()`, `getRelease(uint32 releaseId)` | Release header, status, record range |
| `schema(bytes32)`, `recordType(bytes32)`, `canonicalization(bytes32)` | Literal, document hash, CID, registration release; schema bytes when stored |
| `schemaCount()`, `schemaAt(i)` (likewise for the other two registries) | Enumerate the registries |
| `owner()`, `pendingOwner()`, `isPublisher(address)`, `frozen()`, `successor()` | Authority state |
| `sequenceCount()` | Total versions ever published |

There is no per-type subject index. With fewer than a few thousand subjects,
reading the full list off-chain is cheap, and an index would add ~22k gas per
subject.

### 2.4 Release header

```solidity
struct ReleaseInput {
    bytes   manifestCid;      // CID of the JCS release manifest
    HashRef manifestHash;     // keccak256 over the same JCS bytes (existing manifest_commitment)
    bytes   rootCid;          // UnixFS directory root of the full release tree (optional)
    bytes32 arweaveId;        // Arweave tx of the release CAR (optional)
                              // the manifest must be reachable via manifestCid or the CAR (at least one)
    bytes20 sourceCommit;     // git commit the release was cut from (provenance only)
    string  label;            // e.g. "Accession 6529NM.2026.003"
}
```

Stored alongside the input: `openedAt`, `sealedAt`, `firstSequence`, `recordCount`, `status`.
The release-review metadata that payloads carry today (reviewer, reviewed
commit, reviewed manifest hash) belongs in the release manifest that
`manifestCid` points to (§0.4, Q3).

### 2.5 Events: every field, so logs alone rebuild the registry

```solidity
event RecordPublished(
    bytes32 indexed subjectId, bytes32 indexed recordType, uint32 indexed releaseId,
    uint32 version, uint32 sequence, bytes32 schemaId,
    uint16 hashAlgorithm, bytes32 digest, bytes32 canonicalizationId,
    uint64 effectiveAt, uint40 publishedAt, address publisher,
    bytes cid, bytes32 arweaveId, string label);
event VersionDeleted(bytes32 indexed subjectId, uint32 indexed version, bytes32 reasonDigest);
event SubjectDeleted(bytes32 indexed subjectId, uint32 versionCount, bytes32 reasonDigest);
event ReleaseOpened(uint32 indexed releaseId, bytes manifestCid, uint16 manifestHashAlgorithm,
    bytes32 manifestDigest, bytes32 manifestCanonicalizationId, bytes rootCid,
    bytes32 arweaveId, bytes20 sourceCommit, string label, uint40 openedAt);
event ReleaseSealed(uint32 indexed releaseId, uint32 firstSequence, uint32 recordCount, uint40 sealedAt);
event SchemaRegistered(bytes32 indexed schemaId, string literal, uint16 hashAlgorithm,
    bytes32 documentDigest, bytes32 canonicalizationId, bytes cid, address documentPointer);
event RecordTypeRegistered(bytes32 indexed id, string literal);
event CanonicalizationRegistered(bytes32 indexed id, string literal, bytes specCid);
event PublisherSet(address indexed key, bool authorized);
event OwnershipTransferStarted(address indexed from, address indexed to);
event OwnershipTransferred(address indexed from, address indexed to);
event Frozen();
event SuccessorDeclared(address indexed successor);
```

`publishedAt` duplicates the block timestamp on purpose, so a log-only
rebuild needs no block headers. A conformance test (§9) checks that replaying
the logs reproduces every read function exactly.

### 2.6 Deletion (owner decision, 2026-11-16)

The owner can delete a single version or a whole subject. Both are
owner-only (the Safe), never available to publisher keys, and each carries
a `reasonDigest` that points to an explanatory record. Typical reasons are a
rights takedown, a record published in error, or cleanup after a compromised
key.

| | `deleteVersion` | `deleteSubject` |
|---|---|---|
| State | Zeroes that version's `cid`, `arweaveId` and `label` (the cleared slots earn the EIP-3529 gas refund) and sets `deleted` | Same for every version, and sets the subject's `deleted` flag |
| Kept as a tombstone | `contentHash`, `schemaId`, `effectiveAt`, `publishedAt`, `releaseId`, `sequence`, `publisher` | Same, plus the subject's slot in `subjectList` (indexes stay stable) |
| Reads | `getVersion` returns the tombstone; `current()` skips it | `current()` reverts; listings return the subject with its deleted flag |
| Afterwards | Later versions are unaffected | Publishing a new version revives the subject as version `n+1` |

What deletion cannot do, stated plainly so nobody overclaims:

- **Transaction logs are permanent.** The original `RecordPublished` event,
  label and locators included, stays readable from any archive node and
  block explorer. Deletion removes content from *current contract state* and
  from every read the contract answers. It does not remove it from chain
  history. Anything that must never be public should never be published.
- **Content removal happens off-chain.** The Museum unpins the bytes from its
  IPFS node and both pinning services, which makes removal possible in
  practice for IPFS-only items. **Arweave cannot delete**, so content that
  might need takedown should be IPFS-only (Q8).
- Hashes stay, so the gap in the history is visible and auditable. A reader
  can always tell that something was published and later deleted, by whom,
  and why.

Rebuilding from logs still matches state exactly, because replaying the
`VersionDeleted` and `SubjectDeleted` events applies the same clearing.

---

## 3. Storage layout and gas

### 3.1 Layout

```
mapping(bytes32 subjectId => Subject)                         // 2 slots
    Subject { bytes32 recordType; uint32 versionCount; uint32 firstSequence; }
bytes32[] subjectList                                           // 1 slot per subject
mapping(bytes32 subjectId => mapping(uint32 version => Version))
    Version slots:
      [0] contentHash.digest
      [1] schemaId
      [2] contentHash.canonicalizationId
      [3] effectiveAt u64 | publishedAt u40 | releaseId u32 | sequence u32 | algorithm u16 | deleted u8
      [4] publisher address
      [5..7] cid   (bytes, 36 bytes = length slot + 2 data slots; 0 slots if empty)
      [8] arweaveId   (written only if nonzero)
    An Arweave-only record therefore costs 2 slots (~44k) less than an IPFS-only one.
      [9..] label  (0 slots if empty; 1 if <= 31 bytes; else 1 + ceil(len/32))
mapping(uint32 => Release), mapping(bytes32 => Schema|RecordType|Canonicalization) + id arrays
address owner, pendingOwner; mapping(address => bool) publisher; bool frozen; address successor;
uint32 sequenceCount, releaseCount, openReleaseId
```

Alternatives considered and rejected: storing only a hash of each version
and leaving the fields to events (about 5× cheaper, but state could no longer
answer reads, which breaks G3); and packing CIDs into `bytes4` + `bytes32`
(saves one slot, but only works for one CID shape).

### 3.2 Per-record gas (Ethereum L1, cold slots at 22,100 gas each)

| Operation | Storage | Event + calldata + execution | **Total** |
|---|---:|---:|---:|
| New subject, first version, no label | 8 version slots + 2 subject + 1 list ≈ 246k | ≈ 23k | **≈ 269k** |
| New subject with a typical 55-byte label (+3 slots) | ≈ 312k | ≈ 25k | **≈ 337k** |
| New version of an existing subject, no label | 8 slots + count update ≈ 182k | ≈ 23k | **≈ 205k** |
| New version with label | ≈ 248k | ≈ 25k | **≈ 273k** |
| Optional Arweave ID | +22k | | |

Measured label lengths across all 152 entities:
90th percentile 55 bytes, maximum 113. The 128-byte cap fits all of them.

### 3.3 Genesis migration

| Item | Gas |
|---|---:|
| 152 entities with label × 337k | 51.2M |
| 348 other records (relations, accession family, observations) × 269k | 93.6M |
| ~25 governance, policy and program records once enveloped (§0.1) × 269k | 6.7M |
| 18 schemas, 18 record types, 1 canonicalization (hash and CID only) | 3.8M |
| Deployment (CREATE2, about 10 KB runtime) | 2.5M |
| Release open/seal, Safe and MultiSend overhead across ~11 transactions | 1.0M |
| **Total, schema hashes only** | **≈ 159M** |
| Optional: all 18 schema documents stored on-chain (114.7 KB JCS as SSTORE2 data contracts) | +≈ 28M |
| **Total, schema bytes on-chain** | **≈ 187M** |

**Binding constraint:** EIP-7825 (live since Fusaka) caps a single transaction
at 16,777,216 gas. Allowing for Safe overhead and a margin, one transaction
carries about **50 new subjects or 65 new versions**. Genesis therefore needs
about 11–13 Safe transactions within one open release, sealed in the last
one. Ordinary releases fit in a single transaction (§3.4).

Cost in ETH (gas × base fee); no ETH price is assumed:

| Base fee | 159M gas | 187M gas |
|---:|---:|---:|
| 0.5 gwei | 0.080 ETH | 0.094 ETH |
| 1 gwei | 0.159 ETH | 0.187 ETH |
| 3 gwei | 0.48 ETH | 0.56 ETH |
| 10 gwei | 1.59 ETH | 1.87 ETH |
| 30 gwei | 4.77 ETH | 5.61 ETH |

L1 base fees have mostly sat at the low end of this range since the 2025 gas
limit increases. Run genesis behind a base-fee ceiling in the tooling (Q12).

### 3.4 Steady-state releases

| Release shape | Gas | Transactions | At 1 gwei |
|---|---:|---:|---:|
| A typical accession (~28 new subjects + ~15 changed records) **after** moving review metadata out of payloads (Q3) | ≈ 12M | 1 | ≈ 0.012 ETH |
| The same release **as records are built today** (~28 new + ~350 rewritten) | ≈ 89M | 6–7 | ≈ 0.089 ETH |

Without Q3, G5 (one Safe transaction per release) is unachievable.

### 3.5 Off-chain storage cost

About 159 MB (≈ 1,762 files) to pin at genesis, growing by roughly 5–30 MB
per acquisition. On IPFS this is trivial for any pinning service. On Arweave,
a one-time payment for 159 MB is in the low tens of US dollars at most at
recent prices; confirm it at upload time.

---

## 4. On-chain record envelope

| Envelope field | On-chain form | Size | Notes |
|---|---|---|---|
| `subjectId` | `bytes32` | 32 | Opaque to the contract. The Museum keeps its derivation (§0.1). |
| `recordType` | `bytes32 = keccak256(literal)` | 32 | Registered with its literal. Fixed per subject. |
| `schemaId` | `bytes32` | 32 | Registered (§6). |
| `contentHash` | `HashRef {uint16, bytes32, bytes32}` | 66 | Same shape as Stream `HashRef`, except the digest is fixed at `bytes32` (Stream allows variable digests for algorithms 4 and 5) |
| `effectiveAt` | `uint64` | 8 | Nonzero |
| `uri` | **not stored**; derived as `ipfs://<cid>` when a CID is present, else `ar://<arweaveId>` | – | The HTTPS URI becomes a presentation mirror, not part of the record. |
| `signatureScheme`, `signatureHash` | **not stored** | – | Always zero today. The publishing transaction from the Safe or an authorized key is the institution's signature (Q9). |
| new: `cid` | `bytes` (CIDv1 binary) | 0, or 34–64 (36 typical) | §4.2; at least one of `cid` / `arweaveId` |
| new: `arweaveId` | `bytes32` | 32 | §4.3; 0 = none |
| new: `label` | `string` | 0–128 | Optional, §4.4 |
| new: `version`, `sequence`, `releaseId`, `publishedAt`, `publisher`, `deleted` | written by the contract | – | Lineage and attribution |

### 4.1 Off-chain envelope after migration

The off-chain envelope JSON keeps its current shape and is fully derivable
from chain state. During migration `uri` becomes `ipfs://<cid>`. That is
already allowed by the envelope schema pattern `^(https://|ipfs://|ar://)`.

### 4.2 CID encoding

- **Store binary CIDv1 as `bytes`, not a string.** A 36-byte binary CID
  costs the same three storage slots as a 59-character base32 string, but
  it is canonical: a string has many valid multibase spellings. Tools render
  it as base32 (`bafk…`, `bafy…`).
- **Record payloads** are stored on IPFS as a single **raw-codec block of the
  exact JCS bytes**:
  `cid = 0x01 ‖ 0x55 ‖ 0x12 ‖ 0x20 ‖ sha256(JCS(payload))`.
  The CID's SHA-256 and the `contentHash` Keccak-256 then cover the **same
  bytes**. A verifier fetches by CID (IPFS checks SHA-256), computes Keccak
  over the same bytes, and compares it with `digest`. No UnixFS chunking
  variation can occur, because every payload is under 1 MiB (largest 73 KB).
- **Files** (media, manuscripts, evidence, release trees) use UnixFS CIDv1
  with raw leaves and **one pinned, named import profile**, for example the
  IPIP-499 `unixfs-v1-2025` profile (1 MiB chunks). The profile is recorded
  in each release manifest. Anyone re-importing with the same profile gets
  the same CIDs. Payloads keep the existing SHA-256 fixity next to each file
  CID, so a file can be verified even after re-chunking.
- The contract only checks `cid[0] == 0x01` and the length. The profile is
  enforced by tooling and by the conformance tests.

### 4.3 Arweave ID

Arweave transaction IDs are 32 bytes (43 base64url characters), stored raw as
`bytes32`, with 0 meaning absent. The main Arweave copy is per release: a CAR
file of the whole release tree, whose ID goes in the release header.
Re-importing that CAR into IPFS reproduces every CID.

**Both storage layers are allowed per record** (owner decision, Q8). A
record may carry a CID, an Arweave ID, or both, and at least one is
required. The default for Museum records is both. A record whose rights do
not permit permanent replication is IPFS-only. A record may also be
Arweave-only if that is ever preferred. Verification is the same either way:
fetch the bytes from whichever layer the record names, then check them against
`contentHash`. For an Arweave-only record the payload is stored as the exact
JCS bytes in a single Arweave transaction, so the bytes are identical to what
an IPFS raw block would hold. Its CID can still be computed and added in a
later version.

### 4.4 Label

An optional UTF-8 string of at most 128 bytes, taken from the record's
`preferred_label` (for example "Vera Molnár and Martin Grasser, Themes and
Variations #210"). It lets Etherscan users and simple indexers make sense of
the registry without IPFS. Recommendation: set it for `WORK`, `ARTIST`,
`PROJECT_OR_SERIES`, `CURATED_ACQUISITION`, `ACCESSION`, `COLLECTION`,
`INSTITUTION` and `RESEARCH_PUBLICATION` entities, and leave it empty for
relations and accession sub-records. A label is part of its version: a
title correction is a new version.

---

## 5. Hash and canonicalization rules

These reuse the Museum's existing scheme unchanged.

1. **Identifiers.** Every named ID (`recordType`, `schemaId`,
   `canonicalizationId`) is `keccak256` of an exact ASCII literal. The
   contract computes the ID from the literal at registration, so the preimage
   is proven on-chain.
2. **JSON canonicalization.** `RFC8785_JCS`
   (`0x886c7c89c308c459ca8a626e0ef36a5ea9f4c7a7b56aaf86c71a2ddf3b4f9044`)
   under the Museum's `museum-i-json-v1` profile (`scripts/canonical.py`):
   I-JSON, integers within ±2⁵³−1, finite numbers only, no lone surrogates,
   no duplicate keys, UTF-8.
3. **Content hash.** `algorithm = 1` (Keccak-256) over the JCS bytes of the
   `payload` object only, never the envelope. This is what the Museum
   generates today.
4. **Hash algorithms.** Only `1 = keccak256` and `2 = sha256` (the Museum's
   `hash_algorithms` vocabulary). Both are 32 bytes. Adding an algorithm
   would need a successor registry, which is acceptable given how rarely it
   would happen.
5. **Non-JSON content** (Markdown manuscripts, text) is referenced from
   payloads by file CID plus SHA-256 over **LF-normalized bytes**, matching the
   manifest's `byte_mode: lf-normalized`. The bytes published to IPFS must be
   the LF-normalized bytes. If a non-JSON document ever needs to be its own
   record, register a `RAW_BYTES_LF` canonicalization literal.
6. **Release manifest.** The existing `6529NM_RECORD_MANIFEST` format: JCS
   body, SHA-256 and Keccak-256 over the same bytes. Its Keccak goes into
   `ReleaseInput.manifestHash`, and its raw-block CID into `manifestCid`.
7. **Canonicalization registry.** `registerCanonicalization` stores the
   literal and the CID of a short spec document describing the profile, so
   the rule can be found without GitHub. IDs are never reused.

---

## 6. Schema-ID registration

Today `schemaId = keccak256("PUBLIC_ENTITY_V1")` names a schema. It does not
hash the schema's bytes. `schemas/public-entity.schema.json` has already been
edited under the same ID. Something therefore has to bind each name to fixed
bytes.

**Recommendation (Q4): keep the name-derived IDs**, which existing records
and the Stream adapter already use, and **bind the bytes immutably on-chain
at first registration**:

- `registerSchema(literal, documentHash, cid, documentBytes)`:
  - `schemaId = keccak256(bytes(literal))`. Reverts if already registered.
  - `documentHash` = Keccak-256 over the JCS bytes of the schema document
    with all `$ref`s **bundled** (`common.schema.json` inlined), so a single
    document resolves alone.
  - `cid` = raw-block CID of those same bytes.
  - `documentBytes`, if supplied: the contract writes them to SSTORE2 data
    contracts (chunks of up to 24,575 bytes) and checks that
    `keccak256(documentBytes) == documentHash.digest` on-chain. Recommended
    (Q5): the 18 schemas total 114.7 KB, which adds about 28M gas, and in
    return the meaning of every record can be read from Ethereum alone.
- Owner-only. A compromised publisher key must not be able to squat a
  future name such as `PUBLIC_ENTITY_V2` with wrong bytes.
- Tooling rule in the Museum repo: once a schema literal is registered, its
  bundled bytes are frozen. Any edit requires a new literal (`…_V2`). CI
  compares each schema file against the on-chain digest.
- `publish` requires the `schemaId` to be registered.

Resolution: `schema(schemaId)` returns the literal, document hash, CID,
SSTORE2 pointer(s) and registering release. A verifier reads the bytes from
the pointer or from IPFS, checks the hash, and validates the payload.

The schemas in use are the 18 IDs in `controlled-vocabularies.json`
(`MUSEUM_POLICY` … `MEDIA_PRESENTATION_AMENDMENT`). Migration probably
registers `…_V2` literals for schemas whose `uri`/`evidence_refs` shape
changes (§10).

---

## 7. Publisher authorization

| Actor | Can | Cannot |
|---|---|---|
| **Owner** (the Museum Safe) | Everything: publish, register, set publishers, delete versions or subjects, transfer, freeze, declare a successor | Edit a version in place, unregister anything, renounce to `address(0)` |
| **Publisher key** (authorized by the owner) | `openRelease`, `publish`, `sealRelease` | Register schemas, types or canonicalizations; delete; manage keys or ownership |
| Anyone else | Read | Write |

- **Recommendation (Q6): launch with no publisher keys.** All releases go
  through the Safe, which already meets "one Safe transaction per release".
  Add a key only if CI automation is wanted later.
- **Compromised key.** The owner calls `setPublisher(key, false)`. Every
  version that key published stays in the history with its `publisher`
  address. The owner then publishes corrective versions and deletes the bad
  ones (or whole bogus subjects), each with a `reasonDigest` that points to an
  explanatory record. `current()` skips deleted versions. Readers can always
  see when the
  key was revoked (`PublisherSet` event) and what it wrote.
- **Compromised owner.** This is outside the contract's power to prevent. The
  mitigations are the Safe's threshold and signer hygiene. `freeze()` exists
  so that a successor can be declared while the Safe still holds.
- **Ownership transfer.** Two-step (`transferOwnership` then
  `acceptOwnership`, cancellable), so ownership cannot be sent to a typo.
  Records are untouched, and `publisher` on each version keeps attribution
  exact across owners.
- No `renounceOwnership`. A permanent end is `freeze()`, which is explicit
  and emits an event.
- Ownership code is in-house, about 40 lines, with no OpenZeppelin dependency
  (Q10).

---

## 8. Upgradeability, compiler, chain, address

### 8.0 Deployment footprint: one contract

Each institution deploys **one contract, `ProvenanceRegistry`**. All records,
versions, releases, registries and authority live in it. There is no proxy,
factory, library or second logic contract. The only other on-chain objects
are:

- **Schema data contracts:** byte-only SSTORE2 blobs that the registry itself
  creates when `registerSchema` is called with schema bytes (Q5). They hold
  data, no logic, and nobody deploys them separately.
- **Existing infrastructure the registry uses but does not ship:** the
  institution's Safe (owner) and the canonical CREATE2 deployer
  (`0x4e59…956C`).

### 8.1 Immutable

There is no proxy, no `delegatecall` and no self-destruct path. If v2 is ever
needed, deploy a new registry and have the old one's owner call
`declareSuccessor(new)`. That freezes v1 and leaves a permanent, on-chain
pointer forward. v1 stays readable forever, and readers follow the chain of
successors.

### 8.2 Toolchain (`foundry.toml`)

Based on the conventions of the `foundry.toml` in 6529's Stream repository, which is not
public, with versions updated:

| Setting | Value | Reason |
|---|---|---|
| `solc_version` | `0.8.30` (pinned, `auto_detect_solc = false`) | Mature, widely audited. Stream pins 0.8.19, which predates `cancun`. |
| `evm_version` | `cancun` | PUSH0, MCOPY and transient storage are all available on mainnet and on the major L2s, so the same bytecode can deploy at the same address anywhere (Q1) |
| `optimizer` / `optimizer_runs` | `true` / `200` | Same as Stream |
| `via_ir` | `false` unless stack depth forces it | Simpler audit |
| `bytecode_hash` / `cbor_metadata` | `"none"` / `false` | Same as Stream. Bytecode is reproducible, so the CREATE2 address is stable across builds. |
| `[fmt] line_length` | 120 (as scaffolded; Stream uses 100) | Keep the scaffold |
| invariant `runs` / `depth` / `fail_on_revert` | 256 / 128 / true in CI; a deeper `ci-deep` profile | Stream uses 32/64; this contract is small enough for more |

### 8.3 Chain

**Recommendation (Q1): Ethereum mainnet only.** That gives the most
permanence and prestige, the cost is under 0.2 ETH at typical fees, and
keeping a single canonical chain avoids "which copy is authoritative?". An
L2 mirror can be added later at the same address if wanted.

### 8.4 Deterministic address

Deploy with CREATE2 through the canonical deterministic-deployment proxy
(`0x4e59b44847b379578588920cA78FbF26c0B4956C`). The init code includes the
constructor argument `owner` (the Museum Safe). **Recommendation (Q11):** mine
a salt for a `0x6529…` prefix, about 65k attempts. The deploy script asserts
the predicted address before broadcasting, and the source is verified on
Etherscan and Sourcify.

---

## 9. Test plan and audit plan

### 9.1 Tests (Foundry)

- **Unit tests:** every function, every revert (custom errors), every event's
  fields, two-step ownership, publisher grant and revoke, version and
  subject deletion (including republishing after subject deletion),
  freeze, successor, release open/publish/seal ordering, registry
  immutability, and SSTORE2 chunked schema round-trip.
- **Fuzz tests:** all `RecordInput` fields (zero and nonzero IDs, CID lengths
  0–80, first byte ≠ 0x01, empty CID with and without an Arweave ID, labels 0–200 bytes, `expectedVersion` off by ±1,
  duplicate digest/CID, algorithm 0/1/2/3); batch sizes 1–80; schema bytes
  0–60 KB.
- **Invariant tests** (handler-based, random actors including non-owners and
  revoked keys):
  1. A stored version's fields never change, except through owner deletion.
     Deletion sets `deleted` (false→true, never back) and zeroes only `cid`,
     `arweaveId` and `label`. The digest, schema, publisher, sequence and
     release are unchanged. Only the owner can cause a deletion.
  2. `versionCount` never decreases. `sequenceCount == Σ versionCount`.
     Sequences are unique and strictly increasing.
  3. `subjectList` has no duplicates, and its length equals the number of
     subjects with `versionCount > 0`. A subject's `recordType` never
     changes.
  4. Every stored version references a schema, record type and
     canonicalization that were registered before it.
  5. Only the owner or a then-authorized publisher ever caused a write. A
     pending owner has no powers.
  6. At most one release is open. Sealed releases are immutable, and their
     `recordCount` equals the versions carrying their id.
  7. After `freeze()` or `declareSuccessor()`, no state changes are
     possible.
  8. **Logs = state:** replaying `vm.getRecordedLogs()` through a reference
     indexer in the test reproduces every read function exactly (G3).
- **Golden vectors from real data:** fixtures generated by the Museum's own
  tooling for `6529NM-W-0029` and a relation and accession record, covering
  JCS bytes, Keccak digest, raw-block CID, subjectId and schemaId. The tests
  check that the contract and the reference indexer agree with them. The
  repository stays Solidity-only: fixtures are JSON, and nothing uses `ffi`.
- **Gas tests:** `forge snapshot` budgets per operation (§3.2), and a test
  that a 50-new-subject batch plus Safe overhead stays under 16,777,216 gas.
- **Fork test:** a mainnet fork with a real Safe v1.4.1 and
  `MultiSendCallOnly` executing open + register + publish + seal as a single
  Safe transaction.
- **Deployment test:** the CREATE2 address prediction matches, and the
  constructor owner is set.
- **Static analysis:** Slither and Aderyn clean, or each finding justified in
  `docs/`. 100% line and branch coverage.
- **Dress rehearsal on Sepolia:** the full genesis migration with real data
  through a test Safe, followed by an independent rebuild from chain + IPFS
  only, diffed against the GitHub release.

### 9.2 Audit

- Code freeze, then an internal review that includes an adversarial pass by a
  second reviewer who did not write the code.
- **One external audit by a reputable firm.** The expected size is about
  400–600 nSLOC, so roughly a one-week engagement. Fix, re-review, and freeze
  the audited commit.
- The deployed bytecode must match the audited commit, verified on Etherscan
  and Sourcify. The audit report is published in this repository when it
  goes public.
- After launch, a modest bug bounty. The impact is limited: the only assets
  at risk are the record's integrity and its availability for writes, not
  funds.

---

## 10. From GitHub-hosted records to IPFS-anchored records

The Museum repository and its tooling own the data work; this repository only
consumes it. Order:

### 10.1 Freeze and prepare (Museum repo)

1. Move release-scoped review metadata out of record payloads into the
   release manifest (Q3, §0.4).
2. Add `evidence/` to the governed inventory, since records cite it but the
   manifest does not cover it today.
3. Add envelopes to governance, policy, program and collection records (§0.1).
4. Bundle `$ref`s and freeze schema bytes. New literals for changed schemas.

### 10.2 Rewrite links (Museum repo tooling)

| Link today | After migration |
|---|---|
| `github.com/…/blob/main/evidence/**`, `media/**`, manuscripts, `api.github.com` | `ipfs://<fileCid>`, keeping the existing `sha256` fixity next to it, plus `legacy_uri` (the old GitHub URL) in the **first** migrated version only, for traceability |
| `github.com/…/records/**` (a citation of another record) | A **registry reference**, `{ "subject_id": "0x…", "record_id": "6529NM-…" }`, resolved to the latest version as of the citing release. Pinning by subject avoids hash cycles (A cites B and B cites A) and stops a change in B from forcing a new version of A. The release manifest pins exact versions for anyone who needs them. |
| envelope `uri` `https://6529networkmuseum.org/records/…` | `ipfs://<payloadCid>` (derived, not stored) |
| `$schema` / `$id` `https://6529networkmuseum.org/schemas/…` | Unchanged as names. Resolved through `schema(schemaId)` on-chain. |
| `d3lqz0a4bldqgf.cloudfront.net` (6529 CDN) | Copy to IPFS, rewrite to `ipfs://` + sha256 |
| `6529.io` routes | Unchanged. Presentation only, never cited as evidence. |
| Third-party hosts (Art Blocks, Arweave, Creative Commons) | Unchanged as the source locator. Add the CID of the Museum's retained copy where one exists. |

Each rewrite changes payload bytes, so the migrated record is the
**first on-chain version**, and its payload records the GitHub
`contentHash` it supersedes (`supersedes_github_digest`). Lineage back to the
GitHub era is preserved without anchoring the GitHub versions themselves
(Q2).

### 10.3 Pin

| Layer | What | Who |
|---|---|---|
| Museum IPFS node (Kubo, or IPFS Cluster with 2 peers) | Everything, about 159 MB | 6529 operations |
| Pinning service #1 and #2 (IPFS Pinning Service API, e.g. Pinata and Filebase) | Everything; two providers, so neither is a single point of failure | Paid accounts held by the Museum |
| Arweave | One CAR per release (all blocks), with its ID in the release header; optionally standalone media masters | One-time payment per release |
| Optional | Filecoin deals via the pinning provider | – |

Checks before sealing each release: every CID in the release is retrievable
from at least three independent public gateways, and every Arweave ID (and
every item placed in the release CAR) is retrievable from Arweave. Tooling
refuses to `sealRelease` until the checks pass.

**Storage choice per item (Q8, decided: allow both).** IPFS and Arweave are
both supported per record, per file and per release. The default is both.
Where Arweave is not suitable, the item goes to IPFS only. The main case is
rights: Arweave cannot take content down, so token-source images of
third-party artworks (for example the CC BY-NC Art Blocks preview) stay
IPFS-only unless their rights statement permits permanent replication. Those
items are left out of the release's Arweave CAR, and the release manifest
records each item's storage layers.

### 10.4 Anchor and switch

1. Deploy, register canonicalization, record types and schemas (owner).
2. Genesis release: `openRelease`, then about 11–13 Safe transactions of
   `publish`, then `sealRelease`.
3. An independent rebuild from chain + IPFS reproduces the release manifest
   byte for byte. Publish the verification report as a record.
4. The site switches its source from the GitHub catalog to chain + IPFS,
   with the same routes and identities. GitHub becomes the editorial
   workspace, and the chain becomes the publication of record.

---

## 11. Phased build plan

| Phase | Where | Output | Gate |
|---|---|---|---|
| 0 Decide | Owner | Answers to Q1–Q12 (done 2026-11-16); this doc becomes `docs/SPEC.md` | Owner sign-off |
| 1 Data prep | Museum repo | §10.1–10.2: review metadata moved, evidence governed, envelopes added, schemas frozen, raw-block CIDs and golden vectors generated | CI green; vectors committed |
| 2 Contract | This repo | `ProvenanceRegistry.sol`, full test suite (§9.1), deploy script | Coverage 100%, invariants green, gas budgets met |
| 3 Rebuild tool | Separate repo | Indexer/exporter that rebuilds from logs and from state | Logs = state = GitHub release |
| 4 Testnet rehearsal | Sepolia | Full genesis with a test Safe, then pinning and rebuild | Independent rebuild matches |
| 5 Audit | External | Report, fixes, frozen commit | No open high or medium findings |
| 6 Pinning infrastructure | Ops | Node, two pinning services, Arweave wallet, gateway checks | All genesis CIDs retrievable 3 ways |
| 7 Mainnet | Ethereum | CREATE2 deploy, registrations, genesis release, verified source | Rebuild report published |
| 8 Switch | Site | 6529.io reads chain + IPFS; repository made public | – |

---

## 12. Owner decisions

On 2026-11-16 the owner accepted every recommendation below, and in
addition asked for deletion (Q7, §2.6) and for IPFS and Arweave both to be
allowed (Q8). The owner Safe address is a deploy-time parameter supplied
by the owner.

| # | Question | Decision |
|---|---|---|
| Q1 | Which chain(s)? | **Ethereum mainnet only.** Same bytecode, so an L2 mirror at the same address stays possible later. |
| Q2 | What gets anchored: all 500 envelope-bearing records (entities, relations, accession family, observations) plus ~25 governance records, or entities only? And are the GitHub-era versions anchored? | **All records, including relations**, because relations carry provenance (who made what, what entered when). GitHub-era versions are not anchored; each first on-chain version cites the GitHub digest it supersedes. |
| Q3 | Move release-review metadata (reviewer, reviewed commit, manifest hash) out of every record payload into the release manifest? | **Yes; this is required.** Otherwise each release rewrites about 350 records, steady-state gas rises about 7×, and one Safe transaction per release is impossible. |
| Q4 | Schema IDs: keep name-derived (`keccak256("PUBLIC_ENTITY_V1")`) and bind bytes at registration, or switch to content-derived IDs? | **Keep name-derived IDs**, compatible with existing records and Stream. Bytes are bound immutably on-chain; any edit means a new `_V2` literal. |
| Q5 | Store schema documents on-chain (SSTORE2, +≈28M gas), or only their hash and CID? | **On-chain.** The meaning of every record is then readable from Ethereum alone, for about 0.03 ETH at 1 gwei. |
| Q6 | Publisher keys at launch? | **None; Safe-only.** Add a key later only for automation. |
| Q7 | Owner powers: delete, freeze, declare successor; no renounce. | **Decided (2026-11-16):** the owner can version and delete. Deletion is a tombstone (§2.6) that clears content from state and reads. Freeze and successor as recommended. |
| Q8 | ~~Arweave policy for third-party artwork images?~~ **Decided (2026-11-16): allow both.** | The contract accepts IPFS, Arweave or both per record, with at least one required. Default: both. Items Arweave is not suitable for, mainly third-party media whose rights do not allow permanent replication, go to IPFS only. |
| Q9 | Drop the always-zero `signatureScheme`/`signatureHash` from on-chain records? | **Drop.** The Safe transaction is the institution's signature. Future artist or third-party signatures belong in payloads, or in a different contract. |
| Q10 | OpenZeppelin `Ownable2Step`, or in-house two-step ownership? | **In-house**, about 40 lines. No renounce path to override, and no dependency beyond forge-std. Either is fine for audit. |
| Q11 | Vanity `0x6529…` CREATE2 address? | **Yes.** Cheap to mine and adds recognizability. |
| Q12 | Gas policy for genesis? | Run genesis behind a base-fee ceiling (for example ≤ 3 gwei); total budget ≤ 0.6 ETH. |
---

## Appendix A: Sources examined

Public, in `6529-Collections/6529networkmuseum` at commit [`3926d78f`](https://github.com/6529-Collections/6529networkmuseum/tree/3926d78faacf67a62b8d9b48e15d26c43b52eae9):

- [`schemas/record-envelope.schema.json`](https://github.com/6529-Collections/6529networkmuseum/blob/3926d78faacf67a62b8d9b48e15d26c43b52eae9/schemas/record-envelope.schema.json)
- [`schemas/controlled-vocabularies.json`](https://github.com/6529-Collections/6529networkmuseum/blob/3926d78faacf67a62b8d9b48e15d26c43b52eae9/schemas/controlled-vocabularies.json)
- [`records/`](https://github.com/6529-Collections/6529networkmuseum/tree/3926d78faacf67a62b8d9b48e15d26c43b52eae9/records)
- [`release-artifacts/latest/record-manifest.json`](https://github.com/6529-Collections/6529networkmuseum/blob/3926d78faacf67a62b8d9b48e15d26c43b52eae9/release-artifacts/latest/record-manifest.json)
  (v1.1.0, 1,091 entries)
- [`release-artifacts/catalog/6529NM-PUBCAT-92966f2836ebf2af06edfe0fe2cff25041307c92.json`](https://github.com/6529-Collections/6529networkmuseum/blob/3926d78faacf67a62b8d9b48e15d26c43b52eae9/release-artifacts/catalog/6529NM-PUBCAT-92966f2836ebf2af06edfe0fe2cff25041307c92.json)
- [`scripts/canonical.py`](https://github.com/6529-Collections/6529networkmuseum/blob/3926d78faacf67a62b8d9b48e15d26c43b52eae9/scripts/canonical.py)
- [`scripts/stream_adapter.py`](https://github.com/6529-Collections/6529networkmuseum/blob/3926d78faacf67a62b8d9b48e15d26c43b52eae9/scripts/stream_adapter.py)
- [`scripts/migrate_public_entities.py`](https://github.com/6529-Collections/6529networkmuseum/blob/3926d78faacf67a62b8d9b48e15d26c43b52eae9/scripts/migrate_public_entities.py)
- [`docs/onchain-design.md`](https://github.com/6529-Collections/6529networkmuseum/blob/3926d78faacf67a62b8d9b48e15d26c43b52eae9/docs/onchain-design.md) and
  [`docs/onchain-transition.md`](https://github.com/6529-Collections/6529networkmuseum/blob/3926d78faacf67a62b8d9b48e15d26c43b52eae9/docs/onchain-transition.md)
- [`specs/onchain/contract-migration-v1.md`](https://github.com/6529-Collections/6529networkmuseum/blob/3926d78faacf67a62b8d9b48e15d26c43b52eae9/specs/onchain/contract-migration-v1.md)
  (superseded by this scope for contract design)

Public on the web: <https://6529.io/museum/network> (Collection, Artists, Acquisitions, Research,
About), checked 2026-11-15.

Three sources are not public. None is needed to follow the design:

- the Museum accession that was in preparation in November 2026;
- the `foundry.toml` conventions of 6529's Stream repository;
- an earlier 6529 design note, whose requirements R1 and R2 the goals G3 and G4 restate.
