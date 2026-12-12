# Reading and verifying a registry

With an Ethereum RPC endpoint you can read every record an institution has published to its
`ProvenanceRegistry`. You can check that content you fetched is the content the institution
published, and rebuild the whole registry for an index. To fetch content you also need an IPFS
gateway or node, or an Arweave gateway. You need nothing from the institution: no website, API or
repository.

The commands below use `$REGISTRY` and `$RPC_URL`. To try them, use the Museum's mainnet registry in
[deployments.md](deployments.md#ethereum-mainnet-museum-registry) with a mainnet endpoint, or its
Sepolia registry with a Sepolia endpoint. A read at an old block needs an endpoint that keeps that
block's state ([sepolia-registries.md](sepolia-registries.md#how-to-check-it) names one for
Sepolia). On 12 December 2026 the mainnet endpoint in deployments.md refused reads at old blocks, so
a mainnet read at an old block needs an archive node, your own or a provider's. The ABI is in
[`IProvenanceRegistry.sol`](../src/IProvenanceRegistry.sol), and after `forge build` the JSON ABI is
`out/IProvenanceRegistry.sol/IProvenanceRegistry.json`. The [glossary](glossary.md) defines the
terms.

## Check an address

An address is an institution's registry when the institution publishes it and its `owner` is
the institution's Safe. Two checks then confirm that the address holds the registry code, and
which build of it.

The runtime code hash identifies the build. The registry has no immutables, so every registry
deployed from one build has the same runtime code, and its hash names the exact code that runs.
[CHANGELOG.md](../CHANGELOG.md) gives the hash of each release, and
[`ProvenanceRegistry.code.json`](../test/snapshots/ProvenanceRegistry.code.json) at the release's
tag records it:

```bash
cast codehash $REGISTRY --rpc-url $RPC_URL
```

`supportsInterface` (ERC-165) returns true for `0x01ffc9a7`, ERC-165 itself, and for the interface
ID of `IProvenanceRegistry` in the registry's own build (rule RD-2). The ID is the XOR of the
interface's function selectors, so it identifies one ABI. A build that adds a function has a new
ID, and a registry answers false for the IDs of every other ABI:

| Build (runtime code hash) | Interface ID | ABI |
| --- | --- | --- |
| `v1.0.0-beta.3` (`0x8db79d74b0818f766048928187d7d186a7688f0e1c3494bc6db122830207b958`) | `0xbaf53c64` | This release |
| `v1.0.0-beta.2` (`0x46f68fc80d2e8bb2c7581aea3418a6e1c8d5a3f5dd0a2fc123ff16154cd429c9`) | `0xbaf53c64` | The same functions and events |
| `v1.0.0-beta.1` (`0xcb3d55665a7e9385d97c0bcbf69f0b0b8f8aaa0285aeadb19dfaa5f2705a1bd5`) | `0xbaf53c64` | The same functions and events; its `InvalidEffectiveAt()` error carries no value |
| Earlier test build (`0x289d0f912d04c9f31bc285e1a8683dd03a4de46e4ab649d906309722aa78e957`) | `0x6b8147c2` | Without `findCurrent` |
| Earlier test builds (`0x82c7eb55636df0586e996047eb6d92cb49de2181258b49eddad199d261af4842`, `0xcda6420e706dcdcea09342b20168921b35f50ca3d87413665b700370f9fc50a9`) | `0x5d79f565` | Without `findCurrent` and `successorDeclaredAt` |

```bash
cast call $REGISTRY "supportsInterface(bytes4)(bool)" 0xbaf53c64 --rpc-url $RPC_URL
```

In Solidity, `type(IProvenanceRegistry).interfaceId` is the ID of the interface you compiled
against, which matches only registries of that ABI. Two builds with one ABI share an ID, as the
two oldest test builds above do, so to identify a build, compare its code hash.

Neither check says who runs a registry. Anyone can deploy the same bytecode, and any contract
can answer `supportsInterface` with true. Identify a registry by a known code hash at a chain and
address you took from the institution's own record, not from the registry itself.

## Find a record

A subject ID is 32 bytes. The institution decides how it is derived and documents it. The
6529 Network Museum derives it from the record type and the record's ID:

```bash
SUBJECT_ID=$(cast keccak "6529networkmuseum.subject.public_entity.v1:6529NM-W-0029")
echo $SUBJECT_ID
```

That prints `0x679e5d5d3ba5319ec829712587487f2be970587d62e5fb25275d3b484fa7b34c`, the subject ID
in the Museum's own record for that work.

Read the subject's current version. The return type after the signature makes `cast` decode
the `Version` struct:

```bash
cast call $REGISTRY "current(bytes32)((uint32,uint32,uint32,bytes32,(uint16,bytes32,bytes32),uint64,uint40,address,bool,uint32,bytes,bytes32,string))" $SUBJECT_ID --rpc-url $RPC_URL
```

On a local Anvil node with this work's real record published, it printed:

```text
(1, 1, 1, 0xd8aef6592fe156c4c3c10e59de540f5cdf8b130eedca322e0e22b30764bee1a9, (1, 0x1fef3d9ed642c0e89522b3c6f9fc0bf18e2815249bbd0ad2b1427861da2a9757, 0x886c7c89c308c459ca8a626e0ef36a5ea9f4c7a7b56aaf86c71a2ddf3b4f9044), 1787478417 [1.787e9], 1794846923 [1.794e9], 0x000000000000000000000000000000000000dEaD, false, 0, 0x01551220348eccad390a3cd3e211a73541923b9b2556deeeb88d93ada566fa496400c747, 0x0000000000000000000000000000000000000000000000000000000000000000, "Vera Molnar and Martin Grasser, Themes and Variations #210")
```

The fields are, in order: version, sequence, release ID, schema ID, content hash (algorithm,
digest, canonicalization ID), effective time, publish time, publisher, deleted, deletion ID, CID,
Arweave ID and label. The digest is the one in the Museum's own envelope for the record.

`current` returns the latest version that is not deleted. `latest` returns the latest version
whatever its state. `current` reads every deleted version above the one it returns, about 2,560
gas each ([gas.md](gas.md#what-deleted-versions-add-to-current)). A subject with thousands of
deleted versions above its live one can pass an RPC node's gas cap for `eth_call`. `findCurrent`
gives the same answer within a bound you set: call `findCurrent(subjectId, 0, maxVersions)`, and
while it returns version 0 with a `resumeAt` other than 0, call it again from `resumeAt`. Pin
every call to one block number, so a version published or deleted between calls cannot change the
answer:

```bash
BLOCK=$(cast block-number --rpc-url $RPC_URL)
cast call $REGISTRY "findCurrent(bytes32,uint32,uint32)(uint32,uint32)" $SUBJECT_ID 0 1000 --block $BLOCK --rpc-url $RPC_URL
```

Registries of the earlier test builds have no `findCurrent`; page through `getVersions` at a
fixed block and take the highest version that is not deleted.

`getVersions(subjectId, fromVersion, limit)` returns up to `limit`
versions from `fromVersion`, oldest first. To read the whole history, call it with `fromVersion`
1, then `1 + limit`, and so on, until `fromVersion` exceeds `subject(subjectId).versionCount`.
To list every subject, page through `subjects(offset, limit)` up to `subjectCount()`.

## Verify a record

A version gives you a content hash and one or two locations. First confirm that the registry is
the institution's, on the chain you expect ([Check an address](#check-an-address)). These steps
then check that bytes you fetched are the bytes the institution published:

1. Fetch the bytes. With a CID, ask any IPFS gateway or node for it. With an Arweave ID,
   base64url-encode the 32 bytes to get the 43-character transaction ID and fetch it from an
   Arweave gateway.
2. Hash the bytes with the version's algorithm: 1 is Keccak-256, 2 is SHA-256. Compare the
   result with `contentHash.digest`. If they differ, the bytes are not the published record,
   whoever served them.
3. Check that the bytes are in canonical form for `contentHash.canonicalizationId`. Read the
   canonicalization's literal with `canonicalization(id)`. For `RFC8785_JCS`, parse the bytes as
   JSON, re-encode them under RFC 8785 and compare byte for byte.
4. Validate the JSON against the schema. `schema(schemaId)` returns the schema's literal,
   its document hash and CID. Get the document's bytes from `schemaDocument(schemaId)` if they
   are stored on-chain, or from IPFS by the CID. Wherever they came from, hash them with the
   schema's own `documentHash.algorithm`, which can differ from the record's, and compare the
   result with `documentHash.digest` before you validate with them. A substituted schema changes
   what passes validation.

For the Network Museum's records, the CID of a record is a single raw IPFS block of the exact
canonical bytes: `0x01 0x55 0x12 0x20` followed by the SHA-256 of the bytes. The CID and the
Keccak-256 digest then cover the same bytes. A gateway that serves the block proves nothing to you:
hash the bytes you received yourself, with SHA-256 against the CID's digest and with the version's
algorithm against `contentHash.digest`. For the work above, Kubo 0.43.1 computes the same CID
(`bafkreibur3gk2oikhtj6eenhgvazeo43evln53vyrwj23jlg7jewiaghi4`) from the canonical bytes as
[`tools/make_vectors.py`](../tools/make_vectors.py) does. Other institutions choose their own CID
form; the registry checks only that a CID is a CIDv1 of 34 to 64 bytes.

A verified record shows that the owner, or a key the owner authorized at the time, published
those bytes. It does not show that what the record says is true. The `publisher` field names the
account that published, and the publisher log in state (`publisherChangeAt`) shows which keys
were authorized when.

## Deleted versions

The owner can delete a version, a range of versions or a whole subject. A deleted version keeps
its content hash, schema, effective time, publisher, release and sequence, and loses its CID,
Arweave ID and label. Its `deleted` field is true and `deletionId` names the deletion. For a
36-byte CID, the 4-byte prefix that names its version, codec and hash function stays in contract
state, and reads return no CID. A deleted subject has `deleted` true in `subject(subjectId)`, and
`current` reverts for it with `SubjectIsDeleted`.

`deletion(deletionId)` returns the deletion from the deletion log in state: the subject, the
reason digest, the version range, how many versions it removed, whether it covered the whole
subject, and when. The reason digest is the Keccak-256 hash of the document that explains the
deletion. The registry does not say where that document is. The institution either published it
as a version, whose content hash is then the reason digest, or put it at a location it publishes
outside the registry, as it must after a freeze. Find it there, hash the bytes, and accept it
only when the hash equals the reason digest.

Deletion changes contract state only. The transaction that published the version, with its
locations and label, stays in Ethereum's history on archive nodes, and the content stays on IPFS
for as long as someone pins it. For a version hashed with SHA-256 (algorithm 2) over the same
bytes its raw CID names, where the CID's multihash is SHA-256 too, the CID is `0x01551220`
followed by that digest. Anyone can rebuild such a deleted CID from state alone, with no logs.
A deletion also leaves the version's release as it was: the release's manifest and `rootCid` file
index can still list the deleted version's CID and label. Unpinning the content is what takes it
down. Show deleted versions as deleted; do not re-publish their content from old logs or
manifests.

## Check a release against its manifest

A sealed release proves a count, not a list: `sealRelease` checks that the release holds the
number of versions its sealer expected. Any publisher key can add to an open release, and any can
seal it, so a sealed release can hold a different set of records from the one its manifest
describes. To check that a release holds what its manifest says:

1. Read `getRelease(releaseId)`: `firstSequence` and `recordCount` give its versions' sequences.
2. Fetch the manifest by `manifestCid` or `arweaveId`, and check it against `manifestHash` as you
   check a record.
3. For each sequence, find its version and compare the subject, version and content hash with
   the manifest's entry. A deleted version still has its subject, version and hash.
4. Show the release as reconciled only when every entry matches, in order, with nothing extra.

The registry does not define the manifest's format; the institution does. The core package
defines one, "6529-provenance release manifest v1"
([release-manifest.md](https://github.com/6529-Collections/6529-provenance-app/blob/main/docs/release-manifest.md)),
and its `reconcileRelease` runs these steps. The Sepolia Museum registry's release 1 was checked
this way ([sepolia-registries.md](sepolia-registries.md#how-to-check-it)).

## Frozen registries and successors

When `frozen()` returns true, no version, release, registration or key change can follow, and
`frozenAt()` is not 0. The owner can still delete, transfer ownership and, if none is named yet,
name a successor once. A `successor()` other than zero is the registry the owner named to continue
the institution's record, from `successorDeclaredAt()` on; it never changes. The registry checks
only that the address holds code, so check the successor's owner and history before you follow
it, and read both registries. The owner can still move the record to a later registry that the
old one cannot name. To find it, read the successor's own `successor()` and the institution's
announcements. `isPublisher` can still return true for a key after a freeze, because
`setPublisher` no longer works. No key can publish once the registry is frozen.

Registries of `v1.0.0-beta.2` and earlier builds record a freeze in a block whose time cuts to 0
as a `uint40`, the first in the year 36812, as 0. `frozen()` then returns false, and the registry
stays open ([specification](specification.md#authority)).

## Read the whole registry from state

Every fact the registry holds has a read function, and an ordinary node serves all of them. Use
state to build or check a full copy:

| To list | Read |
| --- | --- |
| Subjects | `subjectCount`, then `subjects(offset, limit)` |
| A subject's versions | `subject(subjectId).versionCount`, then `getVersions(subjectId, fromVersion, limit)` from 1, `limit` at a time |
| Releases | `releaseCount`, then `getRelease(releaseId)` from 1 |
| Schemas, record types, canonicalizations | `schemaCount` and `schemaAt`, and the same for the others |
| Deletions | `deletionCount`, then `deletion(deletionId)` from 1 |
| Publisher key grants and revocations | `publisherChangeCount`, then `publisherChangeAt(index)` from 0 |
| Owners | `ownerCount`, then `ownerAt(index)` from 0 |
| Freeze and successor | `frozen`, `frozenAt`, `successor`, `successorDeclaredAt` |

Ordinary Ethereum nodes can stop serving old block receipts, and so event logs, under history
expiry ([EIP-4444](https://eips.ethereum.org/EIPS/eip-4444);
[status](ethereum-roadmap.md#history-expiry-and-rebuilding-from-logs)). Reading from state does
not depend on them.

### What needs the logs

State answers every question above. A few historical questions need the ordered logs:

- Who made a deletion, a registration, a key change, a freeze or a succession. Each is
  owner-only, and the owner log gives the owner at each time, so state answers it. The exception
  is an ownership change in the same block: both then share a timestamp, and only the order of the
  logs says which came first.
- Ownership transfers that were proposed and then cancelled or replaced. State holds only the
  pending owner now; `OwnershipTransferStarted` records each proposal.
- A deleted version's CID, Arweave ID and label, which only the `RecordPublished` event keeps.
- The record type a subject had before the owner set another (rule PUB-6). `subject(subjectId)`
  returns the current type; topic 2 of each version's `RecordPublished` event is the type it was
  published under.

## Rebuild from logs

An indexer can also rebuild every read from the registry's events (rule EVT-1 in the
[specification](specification.md)). It needs every log since deployment, so after history expiry
it needs an archive node, a log provider or its own copy kept from the start. Apply the events in
log order:

| Event | Apply |
| --- | --- |
| `RecordPublished` | Append the subject to the list on its first version. On every version, set its record type to topic 2 (PUB-6), store the version, add 1 to its live count, clear its deleted flag, and take the counts from `record`. |
| `VersionsDeleted` | For each version from `fromVersion` to `toVersion` not deleted yet: set `deleted`, set `deletionId` to topic 2, and clear its CID, Arweave ID and label. Subtract `deletedCount` from the subject's live count. Append the deletion to the log. |
| `SubjectDeleted` | Do the same for versions 1 to `versionCount`. Set the subject's deleted flag and `deletionId`, and its live count to 0. Append the deletion, with `wholeSubject` true. |
| `ReleaseOpened` | Store the release header; it is the open release. |
| `ReleaseSealed` | Store the sealer (topic 2), the count and the time; no release is open. |
| `SchemaRegistered`, `RecordTypeRegistered`, `CanonicalizationRegistered` | Append to the matching list. |
| `PublisherSet` | Set the key's authorization, and append the change to the publisher log. Its `changeIndex` is the change's position in that log. |
| `OwnershipTransferStarted` | Set the pending owner. A pending owner of zero means the owner cancelled the transfer. |
| `OwnerChanged` | Set the owner and append it to the owner log; no transfer is pending. Its `ownerIndex` is the owner's position in that log. |
| `Frozen` | Store the freeze time, and mark the registry frozen. In `v1.0.0-beta.2` and earlier builds, a `Frozen` time of 0 leaves the registry open, so do not mark it frozen ([Frozen registries](#frozen-registries-and-successors)). |
| `SuccessorDeclared` | Store the successor and its declaration time. |

An open release's record count is the sequence count plus 1, minus its `firstSequence`.
[`RegistryIndexer.sol`](../test/utils/RegistryIndexer.sol) is a reference implementation in
Solidity. The test suite checks that it reproduces every read function, after a scripted history
that emits every event and after random histories.

Wait for finality before you treat a release as published. A reorganization can drop a
transaction that is not final.

## Transaction input

State and events are the source of truth for what a registry holds. The input of the transaction
that published a version is not, and it can say something else. The registry reads each field of a
calldata struct at the offset the input gives, when the code uses it, and does not decode the whole
input first. So it accepts encodings that some ABI decoders refuse or read differently: a `bytes`
or `string` field of a struct whose offset points back at bytes another field uses, or whose
offset is 2^255. The bounds check compares offsets as signed numbers, so 2^255 passes as a
negative number and the field reads as empty. Solidity's own `abi.decode` refuses that input.
What the registry stores and emits is always what it read, so state and events agree. A wallet or
an explorer that decodes the transaction input can show an error, or other values, for a call that
did publish. [`Publish.t.sol`](../test/Publish.t.sol) publishes both encodings in
`test_Publish_NonstandardCalldataStoresWhatTheRegistryRead`.

## Events

Topic 0 of each event is the `keccak256` of its signature.

| Event | Topic 0 |
| --- | --- |
| `RecordPublished(bytes32,bytes32,uint32,(uint32,uint32,uint32,bytes32,(uint16,bytes32,bytes32),uint64,uint40,address,bool,uint32,bytes,bytes32,string))` | `0x8c67a539fd2066fe85f373583a05656f6637985a40fb3a928e981117c85f17e1` |
| `VersionsDeleted(bytes32,uint32,uint32,uint32,uint32,bytes32,uint40)` | `0x643cd960f7a71acc5d414923895f08574d89b0741ed8900474ac7bc481e99273` |
| `SubjectDeleted(bytes32,uint32,uint32,uint32,bytes32,uint40)` | `0xd44256bf2ea295a4559639854a9fa14846f40e453cc8cd4ced6959922e55da1b` |
| `ReleaseOpened(uint32,address,uint32,(bytes,(uint16,bytes32,bytes32),bytes,bytes32,bytes20,string),uint40)` | `0xfd6201dee5282e70715666746caf898a991eb5c5db6696e9bc68c72f9cb84d45` |
| `ReleaseSealed(uint32,address,uint32,uint40)` | `0xf03fd782140c8e1dfab0f305603bc8796287e88ba0e5ebf5ffac41d43386c898` |
| `SchemaRegistered(bytes32,string,(uint16,bytes32,bytes32),bytes,address[],bytes,uint40)` | `0x19625925af1a1b6ec9e1202d2d0301a1175a43151f03d8e431489e54afde7b5b` |
| `RecordTypeRegistered(bytes32,string,uint40)` | `0x18a83688d20ba488b057cff565bb3bbd57349049e6159543eacdb8897348309e` |
| `CanonicalizationRegistered(bytes32,string,bytes,uint40)` | `0x069b0daed79a1d48380e5ce7b87f216face373e4a3a2a02df8ce036857bc4925` |
| `PublisherSet(address,bool,uint256,uint40)` | `0x87ff5e5a75056e92d98c6420ad154a6d3c25cdcc97bf456dd16c4e865251b7fd` |
| `OwnershipTransferStarted(address,address)` | `0x38d16b8cac22d99fc7c124b9cd0de2d3fa1faef420bfe791d8c362d765e22700` |
| `OwnerChanged(address,address,uint256,uint40)` | `0xb081ca5284530ac38c56ad96c8246308183d80e6414933f9dcfb9d468995bc44` |
| `Frozen(uint40)` | `0x761c6025e88b29e1538d1e7ed666eba8505ae08aa3fce07834ac53d51f3734a6` |
| `SuccessorDeclared(address,uint40)` | `0x2f1ec56c6266e382132f57129cb2f56c078c94043432ad620729f9c26487b248` |

`forge inspect ProvenanceRegistry events` prints the same table from the build. These are the
events of release `v1.0.0-beta.1`. The earlier test builds differ in these events:

| Earlier test builds | Event | Topic 0 |
| --- | --- | --- |
| All | `PublisherSet(address,bool,uint32,uint40)` | `0x0e23ee231e4019104caa584486890914b3296926e2395adc89e0ebc7c601e2df` |
| All | `OwnerChanged(address,address,uint32,uint40)` | `0x648949aa6ef134f2af2f94e8ad5e891b0eb4ace35ce9c5d92bd1699c1508cb43` |
| `0x82c7eb55…`, `0xcda6420e…` | `ReleaseSealed(uint32,uint32,uint40)` | `0x24c6c0b0784634b47c1369adc8e812075c2d766a5bcc601d65c9916a3c080e2b` |
| `0x82c7eb55…`, `0xcda6420e…` | `SuccessorDeclared(address)` | `0xdd321306ca6df6bb811a98d8553907cc13d8b854fd64c8fbe5f3237a16b55090` |

The earlier test builds emit a shorter index. In their `PublisherSet` and `OwnerChanged`, the
index is the log position cut to 32 bits, while storage and the reads hold it in 256 bits; past
2^32 entries the event's index wraps to 0. No registry comes near that many key changes or
owners. An indexer for those builds takes each entry's position from the order of the logs, not
from the event.

## Use from Solidity

A Solidity contract can check a registry and read its records through `IProvenanceRegistry`.
Install the repository as a Foundry dependency, pinned to a release tag, and map its `src/`
directory. The tag's
[`ProvenanceRegistry.code.json`](../test/snapshots/ProvenanceRegistry.code.json) gives the code
hash of registries built from it, and [CHANGELOG.md](../CHANGELOG.md) lists the releases,
`v1.0.0-beta.1` the first.

```bash
forge install 6529-Collections/6529-provenance
```

```text
6529-provenance/=lib/6529-provenance/src/
```

Add the second line to `remappings.txt`, then import the interface:

```solidity
import {IProvenanceRegistry} from "6529-provenance/IProvenanceRegistry.sol";
```

[`test/examples/ProvenanceCheck.sol`](../test/examples/ProvenanceCheck.sol) is a complete
example to copy. Its constructor takes the registry address, a list of runtime code hashes and a
list of interface IDs, and accepts the address when one of two checks passes:

- the code at the address has one of the code hashes;
- ERC-165 detection as the ERC specifies it passes: true for ERC-165, false for `0xffffffff`, and
  true for one of the interface IDs. Each answer must come from a call that succeeds and returns a
  word of 0 or 1. A revert, a short answer or any other value fails detection; for `0xffffffff`
  only a successful false passes.

List the code hashes of the builds you have reviewed. A code hash names the exact code that runs;
an interface ID accepts any contract that answers for it, so use it only when you accept every
build of that ABI. Neither check tells you which registry is the institution's. Take the chain and
the address from a record you trust independently of the chain, such as the institution's
published release record, and check the address's `owner` before you rely on it. The example
calls `findCurrent`, which this release has and the earlier test builds do not, so list only
`v1.0.0-beta.1` and later builds.

The example's `isCurrent` says whether a content hash is a subject's current version, using
`findCurrent` with a window of 64 versions, so its cost has a bound. It returns false when the
current version has another content hash, and when the registry answers that there is no current
version: an unknown subject, a deleted one, or one with no live version. Any other failure, such
as running out of gas, reverts, so false never stands for a call that failed. When 64 or more
deleted versions sit above the current one, the window holds no live version, and it reverts
with where to resume. [`test/Examples.t.sol`](../test/Examples.t.sol) runs it against a registry.

A contract that reads a registry pays for every read. `current` returns the whole version, CID
and label included, so read it in a view call, or off-chain, when you can.
