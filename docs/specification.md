# Specification

A `ProvenanceRegistry` holds the public record of one institution. Its **owner**, normally the
institution's Safe, and the **publisher keys** the owner authorizes write **versions** of
**records** about **subjects**. Every version is published inside a **release**: a numbered batch
that is opened, filled by one or more `publish` calls, and sealed. A version commits to its
content by hash and names where the content can be fetched: an IPFS CID, an Arweave transaction,
or both. The owner **registers** schemas, record types and canonicalizations by name before
records use them. The [glossary](glossary.md) defines each term in bold.

The contract has no payable function and no function that moves ether or tokens, makes no call to
another contract and has no upgrade path. The only other accounts it touches are the data
contracts it creates and reads for schema documents, and the SHA-256 precompile when a schema
document is hashed with SHA-256.

Each rule below is a fact about the contract as built. Tests, NatSpec and other pages cite it by
its ID. The Tests column names the tests that check it.
[`tools/check_rules.py`](../tools/check_rules.py) fails when a named test does not exist. It checks
names, not what a test asserts. A test named `check_` is a symbolic proof: Halmos proves it for
every value of its inputs, within the bounds it states ([testing.md](testing.md#symbolic-proofs)).
The other tests run on the inputs they name or on fuzzed samples. Every function, event and error
carries NatSpec in [`IProvenanceRegistry.sol`](../src/IProvenanceRegistry.sol).

## Releases

| ID | Rule | Tests |
| --- | --- | --- |
| REL-1 | `openRelease`, `publish` and `sealRelease` revert with `NotPublisher` unless the caller is the owner or an authorized publisher key. | `Releases.t.sol`, `Publish.t.sol`, `Authority.t.sol`, `check_ReleaseWritesNeedAPublisher` |
| REL-2 | At most one release is open. `openRelease` reverts with `ReleaseStillOpen` while one is. | `test_OpenRelease_RevertsWhileAnotherIsOpen` |
| REL-3 | A release header needs a valid `manifestHash` (rule PUB-2's hash rule), a manifest location (`manifestCid` or `arweaveId`, else `NoStorageLocation`), a well-formed `rootCid` if one is given (CID-1), and a label of at most 256 bytes (`LabelTooLong`). | `test_OpenRelease_*` |
| REL-4 | Release IDs start at 1 and increase by 1. A release's `firstSequence` is the registry's sequence count plus 1 when it opens. | `test_OpenRelease_StoresHeaderAndEmits`, `test_OpenRelease_FirstSequenceFollowsPublishedRecords` |
| REL-5 | `publish` and `sealRelease` revert with `ReleaseNotOpen` unless the release ID they name is the open release. | `test_Publish_RevertsForWrongOrNoRelease`, `check_OnlyTheOpenReleaseTakesWrites` |
| REL-6 | `sealRelease` reverts with `RecordCountMismatch` unless the caller's count equals the number of versions the release holds. A sealed release takes no more versions. An empty release can be sealed. | `test_SealRelease_*`, `check_SealNeedsTheExactCount` |
| REL-7 | Any account allowed to seal can seal the open release, whoever opened it. The release records the account that sealed it as `sealedBy`, in state and in `ReleaseSealed`. | `test_OwnerCanSealAReleaseAPublisherOpened`, `test_SealRelease_RecordsCountAndClosesRelease` |

A release holds exactly the versions with sequences from `firstSequence` to
`firstSequence + recordCount - 1`. While a release is open, `getRelease` reports how many versions
it holds so far.

## Publishing

| ID | Rule | Tests |
| --- | --- | --- |
| PUB-1 | `publish` takes one or more inputs and applies them in order. It reverts with `EmptyBatch` for none. Any invalid input reverts the whole call. | `test_Publish_RevertsOnEmptyBatch`, `test_Publish_BatchIsAtomic`, `test_OneBadInputRevertsTheWholeSafeTransaction` |
| PUB-2 | Each input passes the checks listed under this table. `effectiveAt` can be earlier than an earlier version's. | `test_Publish_RevertsOn*`, `test_Publish_AcceptsSha256`, `test_Publish_AllowsBackdatedEffectiveAt`, `test_Publish_EffectiveAtUpToUint40Max`, `testFuzz_HashRule`, `testFuzz_EffectiveAtRule`, `testFuzz_EffectiveAtNearTheBound`, `check_InvalidInputsRevert`, `check_PublishedFieldsReadBackExactly` |
| PUB-3 | Each input names at least one location: a CID, an Arweave ID, or both (`NoStorageLocation`). | `test_Publish_AcceptsIpfsOnlyArweaveOnlyAndBoth`, `testFuzz_CidRule`, `check_InvalidInputsRevert` |
| PUB-4 | A label is at most 256 bytes (`LabelTooLong`). The contract does not check that it is valid UTF-8. | `test_Publish_LabelUpTo256Bytes`, `test_Publish_LabelOf85ThreeByteCharacters`, `testFuzz_LabelRule` |
| PUB-5 | `expectedVersion` must equal the subject's version count before this input, 0 for a new subject (`VersionMismatch`). A replayed batch reverts, as do one subject's versions out of order. Inputs for different subjects can be reordered. | `test_Publish_RevertsOnVersionMismatch`, `testFuzz_ExpectedVersionRule`, `check_ExpectedVersionMustMatch` |
| PUB-6 | The first version sets a subject's record type. A version with another type reverts with `RecordTypeMismatch` unless the owner sends it while no version of the subject is live; it then sets the type. Publisher keys cannot. | `test_Publish_RevertsOnRecordTypeChange`, `test_OwnerSetsRecordTypeWhenNoVersionIsLive`, `test_PublisherCannotSetRecordType`, `test_OwnerCannotSetRecordTypeWhileAVersionIsLive`, `test_RecordTypeSetEarlierInTheBatchHolds`, `check_OnlyTheOwnerSetsARecordTypeWithNoLiveVersion`, INV-5 |
| PUB-7 | An input identical to the subject's latest version reverts with `UnchangedRecord`. Identical means the same schema, hash algorithm, digest, canonicalization, `effectiveAt`, CID, Arweave ID and label, with the latest version not deleted. | `test_Publish_RevertsOnUnchangedRecord`, `test_Publish_SameDigestWithAnyOtherChangeIsAccepted`, `test_Publish_SameContentAfterDeletionIsAccepted`, `test_Publish_UnchangedCheckHonorsDeletedFlag`, `check_UnchangedRuleIsExact`, `test_Publish_NewDigestAloneIsAccepted`, `test_Publish_NewEffectiveAtAloneIsAccepted` |
| PUB-8 | A version is numbered from 1 per subject and gets the next sequence of the registry. The registry records the caller as `publisher` and the block timestamp as `publishedAt`. A new subject is appended to the subject list. | `test_Publish_NumbersVersionsPerSubjectAndSequencesGlobally`, `test_Publish_RecordsPublisherAndTime`, INV-4, `check_PublishedFieldsReadBackExactly` |
| PUB-9 | `RecordPublished` carries every stored field of the version. | `test_Publish_StoresEveryFieldAndEmits`, `test_Publish_NonstandardCalldataStoresWhatTheRegistryRead`, EVT-1 |

Rule PUB-2 checks these fields of each input and reverts with the error beside each one:

| Field | Requirement | Error |
| --- | --- | --- |
| `subjectId` | Not zero | `InvalidSubject` |
| `recordType` | Registered | `UnknownRecordType` |
| `schemaId` | Registered | `UnknownSchema` |
| `contentHash.algorithm`, `contentHash.digest` | Algorithm 1 (Keccak-256) or 2 (SHA-256), digest not zero | `InvalidHash` |
| `contentHash.canonicalizationId` | Registered | `UnknownCanonicalization` |
| `effectiveAt` | Not zero, and at most 2^40 - 1 | `InvalidEffectiveAt` |

`effectiveAt` is a time in Unix seconds. Its bound, 2^40 - 1 or 1,099,511,627,775, falls in the
year 36812. A time in milliseconds later than 19:53:47.775 UTC on 3 November 2004 is above the bound, so it
reverts.
`RecordInput`, `Version` and the stored version keep `effectiveAt` as a `uint64`.

Under PUB-6, the record type a version sets holds from that version on. The earlier versions are
all deleted, since none was live, and the subject keeps its versions, its place in the subject
list and its `firstSequence`. State holds only the subject's current record type. The
`RecordPublished` event of each earlier version carries the type it was published under, in
topic 2.

## Content identifiers

| ID | Rule | Tests |
| --- | --- | --- |
| CID-1 | A non-empty CID is 34 to 64 bytes and starts with `0x01`, the CIDv1 version byte (`InvalidCid`). | `test_Publish_RevertsOnMalformedCid`, `test_Publish_AcceptsCidAtBothLengthBounds`, `testFuzz_CidLengths`, `check_CidShapeRule` |
| CID-2 | The contract does not check a CID's codec or multihash, or that it matches the content hash. The publisher's tooling and every reader do; [integrators.md](integrators.md#verify-a-record) gives the check. | None on-chain; `test_MuseumRecordsPublishAndVerify` shows the reader's check |
| CID-3 | A 36-byte CID is stored as its 4-byte prefix and a 32-byte word; any other length is stored as bytes. Either form reads back exactly as published. | `test_Publish_CidFormsRoundTrip`, `test_Publish_UnchangedCheckAcrossCidForms`, `check_CidShapeRule` |

## Registration

| ID | Rule | Tests |
| --- | --- | --- |
| REG-1 | Only the owner registers schemas, record types and canonicalizations (`NotOwner`), and not after a freeze (`RegistryFrozen`). | `test_Register_OwnerOnly`, `test_Freeze_BlocksWrites`, `check_OwnerWritesNeedTheOwner` |
| REG-2 | A literal is 1 to 128 bytes, each from 0x21 to 0x7E: printable ASCII without spaces (`InvalidLiteral`). The ID is `keccak256` of the literal's bytes, computed by the contract. | `test_Register_RejectsBadLiterals`, `test_Register_AcceptsPrintableAsciiUpTo128Bytes`, `testFuzz_LiteralRule`, `test_Ids_MatchTheMuseumConstants`, `check_LiteralRule` |
| REG-3 | A registration is permanent. Registering an ID again reverts (`SchemaAlreadyRegistered`, `RecordTypeAlreadyRegistered`, `CanonicalizationAlreadyRegistered`). Each list keeps registration order. | `test_Register_RejectsDuplicates`, `test_Register_StoresAndEnumerates` |
| REG-4 | A schema needs a valid document hash with a registered canonicalization, and a CID or the document bytes or both (`NoStorageLocation`). When bytes are given, their Keccak-256 or SHA-256, per the hash's algorithm, must equal the digest (`DocumentHashMismatch`). | `test_RegisterSchema_*` |
| REG-5 | Schema bytes are stored in data contracts of at most 24,575 bytes each, read back in order by `schemaDocument`. A data contract's code is `0x00` followed by the bytes, so calling it halts at once. | `test_RegisterSchema_SplitsLargeDocument`, `test_RegisterSchema_ExactChunkBoundary`, `SSTORE2.t.sol`, `testFuzz_SchemaDocumentRoundTrip`, `test_RegisterSchema_DocumentOver16BitLength` |
| REG-6 | At most 65,535 canonicalizations can be registered (`RegistryFull`), because versions store a canonicalization's position in 16 bits. Schemas and record types are limited to 2^32 - 1. | `test_CanonicalizationListStopsAt65535`, `test_CanonicalizationPositionAbove255`, `test_PositionsPast16Bits` |

A registered canonicalization has an optional `specCid`: the CID of the document that defines it.

## Deletion

| ID | Rule | Tests |
| --- | --- | --- |
| DEL-1 | Only the owner deletes (`NotOwner`). Deletion works after a freeze. | `test_Delete_OwnerOnly`, `test_Delete_WorksAfterFreeze`, `check_OwnerWritesNeedTheOwner`, `check_DeletionAndTransferSurviveFreeze` |
| DEL-2 | Deleting a version clears its CID, Arweave ID and label and sets `deleted` and `deletionId`. Its lineage stays (see the [glossary](glossary.md)). A 36-byte CID's 4-byte prefix stays in state; reads return no CID. | `test_DeleteVersion_ClearsContentKeepsLineage`, `test_DeleteVersion_ClearsStorageSlots`, INV-3, `test_DeleteVersion_ClearsLongCidBytes` |
| DEL-3 | `deleteVersion` reverts with `UnknownSubject`, `UnknownVersion` or `VersionAlreadyDeleted` when there is nothing to delete. | `test_DeleteVersion_RevertsForUnknownOrDeleted`, `check_RangeDeletionIsExact` |
| DEL-4 | `deleteVersions` deletes the versions in a range that are not deleted yet and leaves the others with their earlier deletion. It reverts with `InvalidVersionRange` for a range outside the versions and `NothingToDelete` when none is live. | `test_DeleteVersions_*`, `check_RangeDeletionIsExact`, `check_RangeOutsideTheVersionsReverts` |
| DEL-5 | `deleteSubject` marks the subject deleted and deletes every live version. It reads versions from the newest down to the oldest live one, so none once every version is deleted. It reverts with `UnknownSubject` or `SubjectIsDeleted`. | `test_DeleteSubject_*`, `check_SubjectDeletionAndRestore` |
| DEL-6 | Only the owner can publish to a deleted subject (`RestoreNeedsOwner` for a key). Deleted versions of a subject that is not deleted do not restrict keys. | `test_PublishRestoresDeletedSubject`, `test_PublisherCannotRestoreDeletedSubject`, `test_PublisherCanPublishOverDeletedVersions`, `check_SubjectDeletionAndRestore` |
| DEL-7 | Every deletion call appends a `Deletion` record to the deletion log in state. Its 1-based ID is in the event, in each version it removed and, for a whole-subject deletion, in the subject. | `test_DeleteVersion_ClearsContentKeepsLineage`, `test_DeleteSubject_ClearsEveryVersion`, `test_Deletion_RevertsForUnknownId`, INV-9, `check_RangeDeletionIsExact`, `check_SubjectDeletionAndRestore`, `test_DeletionIdPast16Bits` |
| DEL-8 | `current` returns the latest version that is not deleted. It reverts with `SubjectIsDeleted` for a deleted subject and `NoCurrentVersion` when no version is live. `latest` returns the latest version, deleted or not. | `test_Current_*`, `check_CurrentIsTheLatestLiveVersion`, `test_Gas_CurrentPerDeletedVersionRead` |
| DEL-9 | `findCurrent(subjectId, fromVersion, maxVersions)` reads at most `maxVersions` versions, from `fromVersion` down, or from the latest when `fromVersion` is 0, and returns the latest live version among them. Paging with it ends at the version `current` returns. | `test_FindCurrent_*`, `testFuzz_FindCurrentPagesToCurrent`, `check_FindCurrentPagesToCurrent`, `test_Gas_FindCurrentWindow` |

Each deletion carries a `reasonDigest`: the hash of the record or document that explains it.
The contract does not interpret it.

Under DEL-6, the version the owner publishes to a deleted subject clears the subject's deleted
flag. The subject keeps its `deletionId` as history, and its earlier versions stay deleted. That
version can also set another record type (PUB-6).

Under DEL-8, `current` reads every deleted version above the one it returns, so its cost grows
with them.

Under DEL-9, `findCurrent` returns the live version it finds with `resumeAt` 0. When the window
holds no live version, it returns version 0 and `resumeAt`: the next version to read, or 0 once it
has read version 1. It reverts as `current` does, and with `UnknownVersion` when `fromVersion` is
past the version count. Paging means calling it from 0 with a window of at least 1, each call
starting at the last `resumeAt`, and every call reading the same block. A window of 0 reads
nothing and returns the start as `resumeAt`.

## Authority

| ID | Rule | Tests |
| --- | --- | --- |
| AUT-1 | The constructor sets the owner and emits `OwnerChanged(0, owner, 0, time)`. A zero owner reverts. | `test_Constructor_*` |
| AUT-2 | The owner calls `transferOwnership(next)`, then `next` calls `acceptOwnership`. Zero cancels a pending transfer. Nomination gives an account no power. Transfer works after a freeze and leaves publisher keys as they are. Ownership cannot be renounced. | `test_TransferOwnership_*`, `test_AcceptOwnership_RevertsWithNoPendingOwner`, `test_AcceptOwnership_KeepsPublisherKeys`, `check_OnlyThePendingOwnerAccepts`, `check_DeletionAndTransferSurviveFreeze` |
| AUT-3 | The owner grants or revokes publisher keys with `setPublisher`. A zero key reverts (`InvalidAddress`), so does a call that changes nothing (`PublisherUnchanged`). Not available after a freeze. A revoked key's versions keep it as their publisher. | `test_SetPublisher_GrantRevokeAndGuards`, `test_RevokedPublisherHistoryRemains`, `check_SetPublisherChangesOrReverts`, `test_SafeAuthorizesAndRevokesAPublisherKey` |
| AUT-4 | `freeze` is owner-only and needs no open release (`ReleaseStillOpen`). After it, at any block time, `openRelease`, `publish`, `sealRelease`, every `register*`, `setPublisher` and `freeze` revert with `RegistryFrozen`. Deletion, ownership transfer and a first `declareSuccessor` still work. It cannot be undone. | `test_Freeze_*`, `test_DeclareSuccessor_FreezesWhenTheTimeCutsToZero`, `testFuzz_FreezeHoldsAtEveryBlockTime`, INV-7, `check_FreezeStopsEveryOtherWrite` |
| AUT-5 | `declareSuccessor` names, once, an address with code other than the registry (`InvalidAddress`; then `SuccessorAlreadyDeclared`), and freezes the registry unless already frozen. It works after `freeze`, and reverts with `ReleaseStillOpen` while a release is open. | `test_DeclareSuccessor_*`, `test_Freeze_RevertsWhileReleaseOpen`, `check_SuccessorIsWrittenOnce` |
| AUT-6 | The owner log, the publisher log, the freeze time and the successor's declaration time are kept in state. `OwnerChanged` and `PublisherSet` carry each entry's log index as `uint256`, the type the logs and their reads use. | `test_TransferOwnership_TwoSteps`, `test_SetPublisher_GrantRevokeAndGuards`, `test_Freeze_BlocksWrites`, INV-1, `test_LogIndexesPast16Bits`, `test_LogIndexesPast32Bits` |

Under AUT-2, a publisher key that is nominated keeps publishing as before, and gains nothing
else. Because a transfer leaves publisher keys as they are, an outgoing owner that was also
granted a publisher key keeps that key until it is revoked.

Under AUT-5, the registry records the successor with its declaration time,
`successorDeclaredAt`. It checks only that the address holds code, which does not make it a
registry.

Under AUT-6, the owner log holds every owner from deployment on, with the time it took
ownership. The publisher log holds every grant and revocation of a publisher key, with its time.
`frozenAt` and `successorDeclaredAt` return the two times.

Every block time the registry stores, such as `publishedAt` or `frozenAt`, is the timestamp cut
to a `uint40`. The cut value returns to 0 at each multiple of 2^40 seconds, the first in the year
36812. The freeze time is the one time the registry reads as a flag, with 0 for not frozen. A
freeze in a block whose time cuts to 0 records 1, and `Frozen` carries the same value. From the
freeze on, at any block time, `frozen` returns true and `frozenAt` is not 0 (AUT-4). Every other
time keeps the cut value, 0 included: a successor is declared when `successor` is not zero,
whatever `successorDeclaredAt` returns.

## Reads

| ID | Rule | Tests |
| --- | --- | --- |
| RD-1 | `subjects` and `getVersions` return the requested window, shorter at the end, and empty past it. Reads of a subject with no versions revert with `UnknownSubject`; reads of version 0 or past the count revert with `UnknownVersion`. | `Reads.t.sol`, `testFuzz_SubjectPaging`, `test_GetVersionsPast16Bits` |
| RD-2 | `supportsInterface` (ERC-165) returns true for `type(IERC165).interfaceId` and `type(IProvenanceRegistry).interfaceId`, and false for every other ID, `0xffffffff` included. It reads no state and answers the same after a freeze. | `test_SupportsInterface_Erc165AndRegistry`, `test_SupportsInterface_RegistryIdIsTheDocumentedValue`, `testFuzz_SupportsInterface_FalseForEveryOtherId`, `test_SupportsInterface_SameAfterFreeze` |
| RD-3 | `subjectAt`, `ownerAt`, `publisherChangeAt`, `schemaAt`, `recordTypeAt` and `canonicalizationAt` revert with `IndexOutOfRange(index, count)` for an index at or past the list's length. | `test_SubjectAt_RevertsPastTheEnd`, `test_IndexReads_RevertPastTheEnd`, `testFuzz_SubjectAt_RevertsForEveryIndexPastTheEnd` |

## Limits

| ID | Rule | Tests |
| --- | --- | --- |
| LIM-1 | The release count, the sequence count and each subject's version count stop at 2^32 - 1 with `RegistryFull`: `openRelease` at either count's limit, a whole `publish` batch that would pass the sequence limit, and a version past a subject's limit. | `test_PublishStopsAtTheSequenceLimit`, `test_OpenReleaseStopsAtTheReleaseLimit`, `test_VersionCountStopsAtItsLimit`, `test_PublishPastHalfTheSequenceRange`, `test_ReleaseIdsPast16Bits` |
| LIM-2 | The release that holds sequence 2^32 - 1 can be sealed, and the registry can then be frozen. An open release's record count is exact at any size. | `test_LastSequenceReleaseCanBeSealed`, `test_OpenReleaseCountPast16Bits` |

The deletion log stops at 2^32 - 1 deletions, also with `RegistryFull`. REG-6 gives the
registration limits. At an assumed rate of one record a second, the sequence count reaches
2^32 - 1 after about 136 years; that is an estimate from the assumed rate. The
canonicalization limit of 65,535 (REG-6) is reached only by that many registrations.

## Events

| ID | Rule | Tests |
| --- | --- | --- |
| EVT-1 | Every log since deployment, applied in order, rebuilds every read function. Once clients adopt rolling history expiry, planned around Glamsterdam, a full replay needs an archive node or a log provider ([integrators.md](integrators.md#rebuild-from-logs)). | `LogReplay.t.sol`, INV-1 |

`getRelease` computes an open release's record count, so no event carries it. An indexer
derives it the same way: the sequence count plus 1, minus the release's `firstSequence`. The
replay test compares `getRelease` while a release is open and after it is sealed. Event
signatures and topic hashes are in [integrators.md](integrators.md#events).

## Invariants

The stateful suite in [`RegistryInvariants.t.sol`](../test/invariant/RegistryInvariants.t.sol)
runs random histories of releases, batches, single and range deletions, subject deletions, key
changes, owner rotations, schema registrations and freezes. About half of its freezes fall in a
block whose time cuts to 0 as a `uint40`. It checks these invariants after every call.

| ID | Invariant |
| --- | --- |
| INV-1 | Replaying the logs reproduces every read. |
| INV-2 | No call by an account without authority changes state, and no forbidden call succeeds after a freeze. |
| INV-3 | A version's lineage never changes. Its CID, Arweave ID and label change only by deletion, which clears all three. A version that is not deleted names at least one location. |
| INV-4 | Sequences are 1 to `sequenceCount`, each used once; version counts add up to `sequenceCount`; versions are numbered 1, 2, 3 per subject. |
| INV-5 | A subject's record type is its first version's until the owner publishes a version with another type while no version of the subject is live. A subject appears once in the subject list. |
| INV-6 | Releases cover the sequences in order without gaps, and only the last release can be open. Each version lies inside its release's range. |
| INV-7 | A freeze is permanent and leaves no release open, and the freeze time of a frozen registry is not 0. A successor, once declared, never changes. |
| INV-8 | The owner is the constructor's owner until a transfer is accepted, then the last account that accepted. The pending owner is the account last proposed, until it accepts or the owner cancels; nomination gives it no power meanwhile (AUT-2). |
| INV-9 | A subject's live version count equals its versions not deleted. Every deleted version names a deletion of the same subject whose range covers it. The deletion log's removal counts add up to the deleted versions. |

## Storage

A version with a 36-byte CID, no label and no Arweave ID takes 4 storage words:

1. the content digest;
2. the publisher, schema position, canonicalization position, hash algorithm and the CID's 4-byte
   prefix;
3. the effective time, publish time, release ID, sequence, deleted flag and deletion ID;
4. the CID's 32-byte digest.

A CID of another length takes its own length word and data words instead of word 4. An Arweave ID
adds 1 word. A label adds 1 word up to 31 bytes, and `1 + ceil(length / 32)` words above. A new
subject adds 2 words: one for its record type position, version count, first sequence, deleted
flag, live version count and deletion ID, and one in the subject list.

Schemas and canonicalizations are stored per version as their 1-based position in the
registration lists. Reads and events return the full IDs.

A sealed release adds 1 word for `sealedBy`, the account that sealed it.

Each version records its publisher and each release its opener and sealer. Deletions,
registrations, key changes, freeze and succession are owner-only. The owner log gives the owner at
each time, so state names who made each of them. The exception is an ownership change in the same
block: both entries then share a timestamp, and only the order of the logs says which came first.
Proposed and cancelled transfers are in logs only
([integrators.md](integrators.md#what-needs-the-logs)).

The deletion, publisher and owner logs keep history in state, because ordinary nodes can stop
serving old event logs
([ethereum-roadmap.md](ethereum-roadmap.md#history-expiry-and-rebuilding-from-logs)). They take 3
words per deletion, 1 word per publisher key change and 1 word per owner. The freeze time,
`_frozenAt`, and the successor's declaration time, `_successorDeclaredAt`, share slot 3, because
the sequence, release and open-release counters fill slot 2 beside the successor address.
[`test/snapshots/ProvenanceRegistry.storage.json`](../test/snapshots/ProvenanceRegistry.storage.json)
holds the layout the compiler produces, and [gas.md](gas.md) has the measured cost.

## Differences from the scope document

The contract departs from [SCOPE.md](history/SCOPE.md), the design record written before the
code, in these points:

| Scope | Contract | Reason |
| --- | --- | --- |
| Schema ID, record type and canonicalization ID stored as 32-byte words per version and subject | Stored as registration positions | Saves 3 words for a new subject (about 66,000 gas) and 2 for a new version; see [gas.md](gas.md) |
| CID always stored as `bytes`, 3 words | A 36-byte CID in a packed prefix and 1 word | Saves 2 words per version; new state costs about 5 times more under EIP-8037 ([ethereum-roadmap.md](ethereum-roadmap.md#state-gas-eip-8037-and-eip-8038)) |
| Deletion reasons, publisher keys and owners in events only | Deletion, publisher and owner logs in state | Ordinary nodes can stop serving old logs (EIP-4444; [status](ethereum-roadmap.md#history-expiry-and-rebuilding-from-logs)) |
| `deleteSubject` loops over every version | `deleteVersions` for ranges, and `deleteSubject` reads no version once every version is deleted | A history of any length can be deleted within the transaction gas cap |
| `retract` flag | `deleteVersion` and `deleteSubject` | An institution has to be able to take content down, for example after a rights claim; a flag left the content's locations readable |
| `bytecode_hash = "none"` | `bytecode_hash = "ipfs"` with CBOR metadata | Sourcify and Etherscan report an exact match only with the metadata hash |
| solc 0.8.30 | solc 0.8.37 | The compiler 6529's other Foundry repositories pin |
| Registration events without times | `registeredAt` in each registration event | Needed to rebuild every read from logs alone (EVT-1) |
| Genesis estimate of 159 million gas, for about 525 records | Gas measured by replaying the Museum's Sepolia transactions under the Osaka rules, for 3,467 records in release 1 | The catalog grew; [gas.md](gas.md#the-network-museums-catalog) owns the figure |
| Publishing restores a deleted subject, for any writer | Only the owner restores a deleted subject (DEL-6) | Deletion is owner-only (DEL-1), so a takedown has to hold against publisher keys too |
| `declareSuccessor` only before a freeze, and no record of who sealed a release | A successor can be named once, also after a freeze; `sealedBy` in each sealed release | A frozen registry can still point to where its record continues, and each release says who opened and who sealed it |
| `current` only, at a cost that grows with deleted versions | `findCurrent` as well, with a window the caller sets (DEL-9) | A contract or reader can get the current version at a bounded cost per call, also after a freeze, when no new version can be published on top |
| A subject's `recordType` fixed for life | The owner can set another record type while the subject has no live version (PUB-6) | A subject published under the wrong type, by mistake or with a stolen key, can be corrected; institutions derive subject IDs publicly, so the next IDs are known in advance |
| `effectiveAt` any non-zero `uint64`; a no-op test that ignores it | At most 2^40 - 1, and a new `effectiveAt` alone makes a new version (PUB-2, PUB-7) | A time in milliseconds later than 3 November 2004, 19:53:47.775 UTC, reverts, and a wrong time can be corrected on its own |
| Labels of up to 128 bytes | Up to 256 bytes, in versions and release headers (PUB-4, REL-3) | 128 bytes hold about 42 characters of Chinese, Japanese, Korean or Thai, and one label over the limit reverts its whole batch |
