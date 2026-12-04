// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.4;

import {IERC165} from "./IERC165.sol";

/// @title IProvenanceRegistry
/// @notice The external surface of `ProvenanceRegistry`: an institution's versioned register of
/// public records, each anchored by content hash and stored on IPFS, Arweave or both.
/// @dev The rules are in docs/specification.md, by rule ID. Every fact a reader needs has a
/// read function, because ordinary nodes stop serving old logs (EIP-4444). Every write also emits
/// an event that carries every stored field, so an indexer can rebuild the registry from logs.
/// The registry answers ERC-165 for `IERC165` and for this interface, whose ID is the XOR of the
/// selectors declared here, not those inherited from `IERC165` (rule RD-2).
interface IProvenanceRegistry is IERC165 {
    // ---------------------------------------------------------------------------------------
    // Types
    // ---------------------------------------------------------------------------------------

    /// @notice A content hash: the algorithm, the 32-byte digest and the canonicalization the
    /// bytes went through before hashing.
    /// @dev `algorithm` 1 is Keccak-256 and 2 is SHA-256. `canonicalizationId` is
    /// `keccak256` of a registered ASCII literal, for example `keccak256("RFC8785_JCS")`.
    struct HashRef {
        uint16 algorithm;
        bytes32 digest;
        bytes32 canonicalizationId;
    }

    /// @notice One record version to publish.
    /// @dev At least one of `cid` and `arweaveId` is present. `effectiveAt` is in seconds, from 1
    /// to 2^40 - 1. `expectedVersion` is the subject's version count before this publish (0 for a
    /// new subject), which makes a replayed or reordered batch revert instead of adding versions.
    struct RecordInput {
        bytes32 subjectId;
        bytes32 recordType;
        bytes32 schemaId;
        HashRef contentHash;
        uint64 effectiveAt;
        bytes cid;
        bytes32 arweaveId;
        string label;
        uint32 expectedVersion;
    }

    /// @notice A stored record version, as returned by reads and carried by `RecordPublished`.
    /// @dev `version` is 1-based per subject. `sequence` is 1-based across the registry and gives
    /// the publish order. A deleted version keeps its hashes and lineage; its `cid`, `arweaveId`
    /// and `label` are cleared, and `deletionId` names the deletion that removed them.
    struct Version {
        uint32 version;
        uint32 sequence;
        uint32 releaseId;
        bytes32 schemaId;
        HashRef contentHash;
        uint64 effectiveAt;
        uint40 publishedAt;
        address publisher;
        bool deleted;
        uint32 deletionId;
        bytes cid;
        bytes32 arweaveId;
        string label;
    }

    /// @notice A subject's summary.
    /// @dev `recordType` is set by the subject's first version. The owner can set another one
    /// with a version it publishes while the subject has no live version (rule PUB-6).
    /// `firstSequence` is the sequence of the first version.
    /// `liveVersionCount` is the number of versions not deleted. `deletionId` is the most recent
    /// deletion of the whole subject, or 0; it stays after a new version restores the subject.
    struct Subject {
        bytes32 recordType;
        uint32 versionCount;
        uint32 firstSequence;
        bool deleted;
        uint32 liveVersionCount;
        uint32 deletionId;
    }

    /// @notice One deletion, kept in state so its reason and time stay readable after old logs
    /// stop being served.
    /// @dev Deletion IDs start at 1. A whole-subject deletion covers versions 1 to `toVersion`.
    /// `deletedCount` is the number of versions this deletion removed; versions in the range
    /// already deleted keep their earlier deletion ID.
    struct Deletion {
        bytes32 subjectId;
        bytes32 reasonDigest;
        uint32 fromVersion;
        uint32 toVersion;
        uint32 deletedCount;
        bool wholeSubject;
        uint40 deletedAt;
    }

    /// @notice One grant or revocation of a publisher key.
    struct PublisherChange {
        address publisher;
        bool authorized;
        uint40 changedAt;
    }

    /// @notice One owner of the registry, from the time it took ownership.
    struct OwnerRecord {
        address owner;
        uint40 since;
    }

    /// @notice The header the publisher supplies when opening a release.
    /// @dev The release manifest must be reachable: `manifestCid` or `arweaveId` (the release
    /// archive) is present. `rootCid` is optional.
    struct ReleaseInput {
        bytes manifestCid;
        HashRef manifestHash;
        bytes rootCid;
        bytes32 arweaveId;
        bytes20 sourceCommit;
        string label;
    }

    /// @notice A stored release.
    /// @dev `firstSequence` is the sequence the release's first record received, or would
    /// receive if it has none. Records of a release are the sequences
    /// `[firstSequence, firstSequence + recordCount)`.
    struct Release {
        uint32 releaseId;
        bool isSealed;
        uint40 openedAt;
        uint40 sealedAt;
        uint32 firstSequence;
        uint32 recordCount;
        address openedBy;
        address sealedBy;
        bytes manifestCid;
        HashRef manifestHash;
        bytes rootCid;
        bytes32 arweaveId;
        bytes20 sourceCommit;
        string label;
    }

    /// @notice A registered schema.
    /// @dev `chunks` are the data contracts holding the schema document, in order, when the
    /// document was stored on-chain; empty otherwise. `documentLength` is 0 when not stored.
    struct Schema {
        string literal;
        HashRef documentHash;
        bytes cid;
        address[] chunks;
        uint32 documentLength;
        uint40 registeredAt;
    }

    /// @notice A registered record type.
    struct RecordType {
        string literal;
        uint40 registeredAt;
    }

    /// @notice A registered canonicalization.
    /// @dev `specCid` points to the document that defines the canonicalization; it may be empty.
    struct Canonicalization {
        string literal;
        bytes specCid;
        uint40 registeredAt;
    }

    // ---------------------------------------------------------------------------------------
    // Events
    // ---------------------------------------------------------------------------------------

    /// @notice A record version was published.
    /// @param subjectId The subject the version belongs to.
    /// @param recordType The subject's record type.
    /// @param releaseId The release the version was published in.
    /// @param record Every stored field of the version.
    event RecordPublished(
        bytes32 indexed subjectId, bytes32 indexed recordType, uint32 indexed releaseId, Version record
    );

    /// @notice The owner deleted the versions `fromVersion` to `toVersion` of a subject that were
    /// not deleted yet.
    /// @param subjectId The subject.
    /// @param deletionId The deletion's ID in the deletion log.
    /// @param fromVersion The first version of the range.
    /// @param toVersion The last version of the range.
    /// @param deletedCount The number of versions this deletion removed.
    /// @param reasonDigest Hash of the record or document that explains the deletion.
    /// @param deletedAt The block timestamp.
    event VersionsDeleted(
        bytes32 indexed subjectId,
        uint32 indexed deletionId,
        uint32 fromVersion,
        uint32 toVersion,
        uint32 deletedCount,
        bytes32 reasonDigest,
        uint40 deletedAt
    );

    /// @notice The owner deleted a subject and every version it had that was not deleted yet.
    /// @param subjectId The subject.
    /// @param deletionId The deletion's ID in the deletion log.
    /// @param versionCount The subject's version count at deletion.
    /// @param deletedCount The number of versions this deletion removed.
    /// @param reasonDigest Hash of the record or document that explains the deletion.
    /// @param deletedAt The block timestamp.
    event SubjectDeleted(
        bytes32 indexed subjectId,
        uint32 indexed deletionId,
        uint32 versionCount,
        uint32 deletedCount,
        bytes32 reasonDigest,
        uint40 deletedAt
    );

    /// @notice A release was opened.
    /// @param releaseId The new release's ID.
    /// @param openedBy The account that opened it.
    /// @param firstSequence The sequence its first record receives.
    /// @param header The release header as supplied.
    /// @param openedAt The block timestamp.
    event ReleaseOpened(
        uint32 indexed releaseId, address indexed openedBy, uint32 firstSequence, ReleaseInput header, uint40 openedAt
    );

    /// @notice A release was sealed; no record can join it afterwards.
    /// @param releaseId The release.
    /// @param sealedBy The account that sealed it: the owner or a publisher key (rule REL-7).
    /// @param recordCount The number of records it holds.
    /// @param sealedAt The block timestamp.
    event ReleaseSealed(uint32 indexed releaseId, address indexed sealedBy, uint32 recordCount, uint40 sealedAt);

    /// @notice A schema was registered.
    /// @param schemaId `keccak256(bytes(literal))`.
    /// @param literal The schema's name.
    /// @param documentHash The hash of the schema document.
    /// @param cid The document's CID; may be empty.
    /// @param chunks The data contracts holding the document; empty when not stored on-chain.
    /// @param document The document bytes when stored on-chain; empty otherwise.
    /// @param registeredAt The block timestamp.
    event SchemaRegistered(
        bytes32 indexed schemaId,
        string literal,
        HashRef documentHash,
        bytes cid,
        address[] chunks,
        bytes document,
        uint40 registeredAt
    );

    /// @notice A record type was registered.
    /// @param recordTypeId `keccak256(bytes(literal))`.
    /// @param literal The record type's name.
    /// @param registeredAt The block timestamp.
    event RecordTypeRegistered(bytes32 indexed recordTypeId, string literal, uint40 registeredAt);

    /// @notice A canonicalization was registered.
    /// @param canonicalizationId `keccak256(bytes(literal))`.
    /// @param literal The canonicalization's name.
    /// @param specCid The CID of the document that defines it; may be empty.
    /// @param registeredAt The block timestamp.
    event CanonicalizationRegistered(
        bytes32 indexed canonicalizationId, string literal, bytes specCid, uint40 registeredAt
    );

    /// @notice The owner granted or revoked a publisher key.
    /// @param publisher The key.
    /// @param authorized Whether the key can publish from now on.
    /// @param changeIndex The change's 0-based index in the publisher log.
    /// @param changedAt The block timestamp.
    event PublisherSet(address indexed publisher, bool authorized, uint256 changeIndex, uint40 changedAt);

    /// @notice The owner started a two-step ownership transfer, or cancelled one.
    /// @param owner The current owner.
    /// @param pendingOwner The account that can accept; zero when a transfer was cancelled.
    event OwnershipTransferStarted(address indexed owner, address indexed pendingOwner);

    /// @notice Ownership changed.
    /// @param previousOwner The old owner; zero at deployment.
    /// @param newOwner The new owner.
    /// @param ownerIndex The new owner's 0-based index in the owner log.
    /// @param since The block timestamp.
    event OwnerChanged(address indexed previousOwner, address indexed newOwner, uint256 ownerIndex, uint40 since);

    /// @notice The registry was frozen: no release, record, registration or key change can follow.
    /// @dev Deletion and ownership transfer stay available after a freeze.
    /// @param frozenAt The block timestamp, or 1 when the timestamp cut to 40 bits is 0 (rule AUT-4).
    event Frozen(uint40 frozenAt);

    /// @notice The owner named a successor registry. The registry is frozen with it, or was
    /// frozen before.
    /// @param successor The successor registry's address.
    /// @param declaredAt The block timestamp.
    event SuccessorDeclared(address indexed successor, uint40 declaredAt);

    // ---------------------------------------------------------------------------------------
    // Errors
    // ---------------------------------------------------------------------------------------

    /// @notice The caller is not the owner.
    /// @param caller The caller.
    error NotOwner(address caller);

    /// @notice The caller is neither the owner nor an authorized publisher.
    /// @param caller The caller.
    error NotPublisher(address caller);

    /// @notice The caller is not the pending owner.
    /// @param caller The caller.
    error NotPendingOwner(address caller);

    /// @notice An address argument is zero, or otherwise not usable for this call.
    /// @param account The address.
    error InvalidAddress(address account);

    /// @notice A publisher key already has the requested authorization.
    /// @param publisher The key.
    /// @param authorized The requested and current value.
    error PublisherUnchanged(address publisher, bool authorized);

    /// @notice The registry is frozen.
    error RegistryFrozen();

    /// @notice A release is open, and this call needs none to be.
    /// @param releaseId The open release.
    error ReleaseStillOpen(uint32 releaseId);

    /// @notice The named release is not the open release.
    /// @param releaseId The release named in the call.
    /// @param openReleaseId The open release, or 0 when none is open.
    error ReleaseNotOpen(uint32 releaseId, uint32 openReleaseId);

    /// @notice `sealRelease` was called with a record count that does not match.
    /// @param expected The count the caller gave.
    /// @param actual The count the release holds.
    error RecordCountMismatch(uint32 expected, uint32 actual);

    /// @notice `publish` was called with no records.
    error EmptyBatch();

    /// @notice A literal is empty, longer than 128 bytes, or has a byte outside 0x21 to 0x7E.
    /// @param literal The literal.
    error InvalidLiteral(string literal);

    /// @notice The schema is already registered.
    /// @param schemaId The schema ID.
    error SchemaAlreadyRegistered(bytes32 schemaId);

    /// @notice The record type is already registered.
    /// @param recordTypeId The record type ID.
    error RecordTypeAlreadyRegistered(bytes32 recordTypeId);

    /// @notice The canonicalization is already registered.
    /// @param canonicalizationId The canonicalization ID.
    error CanonicalizationAlreadyRegistered(bytes32 canonicalizationId);

    /// @notice The schema is not registered.
    /// @param schemaId The schema ID.
    error UnknownSchema(bytes32 schemaId);

    /// @notice The record type is not registered.
    /// @param recordTypeId The record type ID.
    error UnknownRecordType(bytes32 recordTypeId);

    /// @notice The canonicalization is not registered.
    /// @param canonicalizationId The canonicalization ID.
    error UnknownCanonicalization(bytes32 canonicalizationId);

    /// @notice A hash's algorithm is not 1 (Keccak-256) or 2 (SHA-256), or its digest is zero.
    /// @param algorithm The algorithm.
    /// @param digest The digest.
    error InvalidHash(uint16 algorithm, bytes32 digest);

    /// @notice A schema document's bytes do not hash to the declared digest.
    /// @param declared The declared digest.
    /// @param computed The digest of the supplied bytes.
    error DocumentHashMismatch(bytes32 declared, bytes32 computed);

    /// @notice A CID is not a binary CIDv1 of 34 to 64 bytes.
    /// @param cid The CID.
    error InvalidCid(bytes cid);

    /// @notice A record or release names no storage location: no CID and no Arweave ID.
    error NoStorageLocation();

    /// @notice A label is longer than 256 bytes.
    /// @param length The label's length in bytes.
    error LabelTooLong(uint256 length);

    /// @notice The subject ID is zero.
    error InvalidSubject();

    /// @notice `effectiveAt` is zero or above 2^40 - 1. A time in milliseconds is above that
    /// bound.
    /// @param effectiveAt The value given.
    error InvalidEffectiveAt(uint64 effectiveAt);

    /// @notice The record's type differs from the subject's. Only the owner can set another
    /// type, and only while the subject has no live version (rule PUB-6).
    /// @param subjectId The subject.
    /// @param expected The subject's record type.
    /// @param actual The record type in the input.
    error RecordTypeMismatch(bytes32 subjectId, bytes32 expected, bytes32 actual);

    /// @notice `expectedVersion` does not match the subject's version count.
    /// @param subjectId The subject.
    /// @param expected The count the input expected.
    /// @param actual The subject's count.
    error VersionMismatch(bytes32 subjectId, uint32 expected, uint32 actual);

    /// @notice The version would repeat the latest version, which is not deleted: the same
    /// schema, content hash, `effectiveAt`, locations and label (rule PUB-7).
    /// @param subjectId The subject.
    error UnchangedRecord(bytes32 subjectId);

    /// @notice The subject has no versions.
    /// @param subjectId The subject.
    error UnknownSubject(bytes32 subjectId);

    /// @notice The version does not exist.
    /// @param subjectId The subject.
    /// @param version The version.
    error UnknownVersion(bytes32 subjectId, uint32 version);

    /// @notice A version range is empty or outside the subject's versions.
    /// @param subjectId The subject.
    /// @param fromVersion The first version of the range.
    /// @param toVersion The last version of the range.
    error InvalidVersionRange(bytes32 subjectId, uint32 fromVersion, uint32 toVersion);

    /// @notice Every version in the range is already deleted.
    /// @param subjectId The subject.
    /// @param fromVersion The first version of the range.
    /// @param toVersion The last version of the range.
    error NothingToDelete(bytes32 subjectId, uint32 fromVersion, uint32 toVersion);

    /// @notice The deletion ID is 0 or past the last deletion.
    /// @param deletionId The deletion ID.
    error UnknownDeletion(uint32 deletionId);

    /// @notice The version is already deleted.
    /// @param subjectId The subject.
    /// @param version The version.
    error VersionAlreadyDeleted(bytes32 subjectId, uint32 version);

    /// @notice The subject is deleted.
    /// @param subjectId The subject.
    error SubjectIsDeleted(bytes32 subjectId);

    /// @notice Only the owner can publish a new version of a deleted subject (rule DEL-6).
    /// @param subjectId The deleted subject.
    /// @param caller The publisher key that tried.
    error RestoreNeedsOwner(bytes32 subjectId, address caller);

    /// @notice A successor has already been declared; it cannot change.
    /// @param successor The successor already declared.
    error SuccessorAlreadyDeclared(address successor);

    /// @notice Every version of the subject is deleted.
    /// @param subjectId The subject.
    error NoCurrentVersion(bytes32 subjectId);

    /// @notice A schema document is longer than 2^32 - 1 bytes.
    /// @param length The document's length.
    error DocumentTooLarge(uint256 length);

    /// @notice A list or counter is full: 65,535 canonicalizations; 2^32 - 1 schemas, record types,
    /// deletions, releases or records in all; or 2^32 - 1 versions of one subject (rule LIM-1).
    error RegistryFull();

    /// @notice An index read past the end of its list.
    /// @param index The index asked for.
    /// @param count The list's length; valid indexes are 0 to `count - 1`.
    error IndexOutOfRange(uint256 index, uint256 count);

    /// @notice The release does not exist.
    /// @param releaseId The release.
    error UnknownRelease(uint32 releaseId);

    // ---------------------------------------------------------------------------------------
    // Releases and records
    // ---------------------------------------------------------------------------------------

    /// @notice Opens the next release. At most one release is open at a time.
    /// @param header The release header.
    /// @return releaseId The new release's ID, starting at 1.
    function openRelease(ReleaseInput calldata header) external returns (uint32 releaseId);

    /// @notice Publishes one version per input into the open release. Reverts as a whole on any
    /// invalid input.
    /// @param releaseId The open release.
    /// @param records The versions to publish, in order.
    function publish(uint32 releaseId, RecordInput[] calldata records) external;

    /// @notice Seals the open release.
    /// @param releaseId The open release.
    /// @param expectedRecordCount The number of records the caller believes the release holds.
    function sealRelease(uint32 releaseId, uint32 expectedRecordCount) external;

    // ---------------------------------------------------------------------------------------
    // Registries (owner only)
    // ---------------------------------------------------------------------------------------

    /// @notice Registers a schema under `keccak256(bytes(literal))`. A registration is permanent.
    /// @param literal The schema's name, for example `PUBLIC_ENTITY_V1`.
    /// @param documentHash The hash of the schema document. Its canonicalization must be
    /// registered.
    /// @param cid The document's CID; may be empty.
    /// @param document The document bytes to store on-chain; may be empty. When present, their
    /// hash must equal `documentHash.digest`.
    /// @return schemaId The schema ID.
    function registerSchema(
        string calldata literal,
        HashRef calldata documentHash,
        bytes calldata cid,
        bytes calldata document
    ) external returns (bytes32 schemaId);

    /// @notice Registers a record type under `keccak256(bytes(literal))`.
    /// @param literal The record type's name, for example `PUBLIC_ENTITY`.
    /// @return recordTypeId The record type ID.
    function registerRecordType(string calldata literal) external returns (bytes32 recordTypeId);

    /// @notice Registers a canonicalization under `keccak256(bytes(literal))`.
    /// @param literal The canonicalization's name, for example `RFC8785_JCS`.
    /// @param specCid The CID of the document that defines it; may be empty.
    /// @return canonicalizationId The canonicalization ID.
    function registerCanonicalization(string calldata literal, bytes calldata specCid)
        external
        returns (bytes32 canonicalizationId);

    // ---------------------------------------------------------------------------------------
    // Deletion (owner only)
    // ---------------------------------------------------------------------------------------

    /// @notice Deletes one version: clears its CID, Arweave ID and label and marks it deleted.
    /// @param subjectId The subject.
    /// @param version The version.
    /// @param reasonDigest Hash of the record or document that explains the deletion.
    /// @return deletionId The deletion's ID in the deletion log.
    function deleteVersion(bytes32 subjectId, uint32 version, bytes32 reasonDigest) external returns (uint32 deletionId);

    /// @notice Deletes the versions `fromVersion` to `toVersion` that are not deleted yet. A long
    /// history can be deleted in ranges, each within the transaction gas cap.
    /// @param subjectId The subject.
    /// @param fromVersion The first version of the range, from 1.
    /// @param toVersion The last version of the range, at most the version count.
    /// @param reasonDigest Hash of the record or document that explains the deletion.
    /// @return deletionId The deletion's ID in the deletion log.
    function deleteVersions(bytes32 subjectId, uint32 fromVersion, uint32 toVersion, bytes32 reasonDigest)
        external
        returns (uint32 deletionId);

    /// @notice Deletes a subject and every version it has that is not deleted yet. When every
    /// version is already deleted, the call does not read them, so a subject of any length can be
    /// deleted after `deleteVersions`. Publishing a later version restores the subject.
    /// @param subjectId The subject.
    /// @param reasonDigest Hash of the record or document that explains the deletion.
    /// @return deletionId The deletion's ID in the deletion log.
    function deleteSubject(bytes32 subjectId, bytes32 reasonDigest) external returns (uint32 deletionId);

    // ---------------------------------------------------------------------------------------
    // Authority (owner only, except `acceptOwnership`)
    // ---------------------------------------------------------------------------------------

    /// @notice Grants or revokes a publisher key.
    /// @param publisher The key.
    /// @param authorized Whether the key can publish.
    function setPublisher(address publisher, bool authorized) external;

    /// @notice Starts a two-step ownership transfer. Passing zero cancels a pending transfer.
    /// @param newOwner The account that can accept.
    function transferOwnership(address newOwner) external;

    /// @notice Completes a pending ownership transfer. Only the pending owner can call it.
    function acceptOwnership() external;

    /// @notice Freezes the registry permanently. Reverts with `ReleaseStillOpen` while a release
    /// is open.
    function freeze() external;

    /// @notice Names a successor registry, once, and freezes this one if it is not frozen yet.
    /// Works after `freeze`. Reverts with `ReleaseStillOpen` while a release is open and with
    /// `SuccessorAlreadyDeclared` after the first declaration.
    /// @param successorRegistry The successor registry; must be a deployed contract.
    function declareSuccessor(address successorRegistry) external;

    // ---------------------------------------------------------------------------------------
    // Reads
    // ---------------------------------------------------------------------------------------

    /// @notice The owner.
    /// @return The owner.
    function owner() external view returns (address);

    /// @notice The account that can accept ownership, or zero.
    /// @return The pending owner.
    function pendingOwner() external view returns (address);

    /// @notice Whether `account` is an authorized publisher key. The owner can always publish
    /// and is not listed here.
    /// @param account The account.
    /// @return Whether the key is authorized.
    function isPublisher(address account) external view returns (bool);

    /// @notice Whether the registry is frozen.
    /// @return Whether the registry is frozen.
    function frozen() external view returns (bool);

    /// @notice The successor registry, or zero.
    /// @return The successor.
    function successor() external view returns (address);

    /// @notice When the successor was declared, or 0.
    /// @return The block timestamp of the declaration.
    function successorDeclaredAt() external view returns (uint40);

    /// @notice When the registry was frozen, or 0 when it is not frozen.
    /// @return The block timestamp of the freeze, or 1 when the timestamp cut to 40 bits is 0, so
    /// a frozen registry never returns 0 (rule AUT-4).
    function frozenAt() external view returns (uint40);

    /// @notice The number of owners the registry has had, the current one included.
    /// @return The count.
    function ownerCount() external view returns (uint256);

    /// @notice An owner from the owner log, oldest first; index 0 is the deployment's owner.
    /// @param index The 0-based index; reverts with `IndexOutOfRange` past the end.
    /// @return The owner and the time it took ownership.
    function ownerAt(uint256 index) external view returns (OwnerRecord memory);

    /// @notice The number of publisher key grants and revocations.
    /// @return The count.
    function publisherChangeCount() external view returns (uint256);

    /// @notice A grant or revocation from the publisher log, oldest first.
    /// @param index The 0-based index; reverts with `IndexOutOfRange` past the end.
    /// @return The change.
    function publisherChangeAt(uint256 index) external view returns (PublisherChange memory);

    /// @notice The number of deletions.
    /// @return The count, which is also the last deletion ID.
    function deletionCount() external view returns (uint32);

    /// @notice One deletion from the deletion log.
    /// @param deletionId The 1-based deletion ID.
    /// @return The deletion; reverts with `UnknownDeletion` for an unknown ID.
    function deletion(uint32 deletionId) external view returns (Deletion memory);

    /// @notice The number of subjects ever published.
    /// @return The count.
    function subjectCount() external view returns (uint256);

    /// @notice The subject at `index` in first-publish order.
    /// @param index The 0-based index; reverts with `IndexOutOfRange` past the end.
    /// @return The subject ID.
    function subjectAt(uint256 index) external view returns (bytes32);

    /// @notice A page of subject IDs in first-publish order. Returns fewer than `limit` at the end.
    /// @param offset The 0-based index to start at.
    /// @param limit The largest number of IDs to return.
    /// @return ids The subject IDs.
    function subjects(uint256 offset, uint256 limit) external view returns (bytes32[] memory ids);

    /// @notice A subject's summary.
    /// @param subjectId The subject.
    /// @return The summary; reverts with `UnknownSubject` if it has no versions.
    function subject(bytes32 subjectId) external view returns (Subject memory);

    /// @notice The subject's latest version, deleted or not.
    /// @param subjectId The subject.
    /// @return The version.
    function latest(bytes32 subjectId) external view returns (Version memory);

    /// @notice The subject's latest version that is not deleted.
    /// @dev Reads every deleted version above the one it returns, so its cost grows with them;
    /// `findCurrent` gives the same answer within a bound you set.
    /// @param subjectId The subject.
    /// @return The version; reverts with `SubjectIsDeleted` or `NoCurrentVersion` if none.
    function current(bytes32 subjectId) external view returns (Version memory);

    /// @notice A bounded search for the latest version that is not deleted, at or below
    /// `fromVersion`. It reads at most `maxVersions` versions, so its cost has a bound.
    /// @dev Start with `fromVersion` 0, the latest version, and a window of at least 1. When the
    /// window holds no live version, call again with `fromVersion` set to `resumeAt`, reading the same
    /// block, or a version published or deleted between calls can change the answer. A window of 0
    /// reads nothing and returns the start as `resumeAt`. Reverts as `current` does
    /// (`UnknownSubject`, `SubjectIsDeleted`, `NoCurrentVersion`), and with `UnknownVersion` when
    /// `fromVersion` is past the subject's version count.
    /// @param subjectId The subject.
    /// @param fromVersion The version to start at; 0 for the latest.
    /// @param maxVersions The largest number of versions to read.
    /// @return version The latest live version at or below `fromVersion`; 0 when this window holds
    /// none.
    /// @return resumeAt Where the next call starts when `version` is 0; 0 when the search found a
    /// version or reached version 1.
    function findCurrent(bytes32 subjectId, uint32 fromVersion, uint32 maxVersions)
        external
        view
        returns (uint32 version, uint32 resumeAt);

    /// @notice One version.
    /// @param subjectId The subject.
    /// @param version The 1-based version.
    /// @return The version.
    function getVersion(bytes32 subjectId, uint32 version) external view returns (Version memory);

    /// @notice A page of a subject's versions, oldest first. Returns fewer than `limit` at the end.
    /// @param subjectId The subject.
    /// @param fromVersion The 1-based version to start at.
    /// @param limit The largest number of versions to return.
    /// @return page The versions.
    function getVersions(bytes32 subjectId, uint32 fromVersion, uint32 limit)
        external
        view
        returns (Version[] memory page);

    /// @notice The number of versions ever published, across all subjects.
    /// @return The count.
    function sequenceCount() external view returns (uint32);

    /// @notice The number of releases ever opened.
    /// @return The count.
    function releaseCount() external view returns (uint32);

    /// @notice The open release, or 0 when none is open.
    /// @return The release ID.
    function openReleaseId() external view returns (uint32);

    /// @notice One release.
    /// @param releaseId The 1-based release ID.
    /// @return The release.
    function getRelease(uint32 releaseId) external view returns (Release memory);

    /// @notice A registered schema.
    /// @param schemaId The schema ID.
    /// @return The schema; reverts with `UnknownSchema` if not registered.
    function schema(bytes32 schemaId) external view returns (Schema memory);

    /// @notice A registered schema's document, read back from its data contracts.
    /// @param schemaId The schema ID.
    /// @return The document bytes; empty when the document was not stored on-chain.
    function schemaDocument(bytes32 schemaId) external view returns (bytes memory);

    /// @notice A registered record type.
    /// @param recordTypeId The record type ID.
    /// @return The record type; reverts with `UnknownRecordType` if not registered.
    function recordType(bytes32 recordTypeId) external view returns (RecordType memory);

    /// @notice A registered canonicalization.
    /// @param canonicalizationId The canonicalization ID.
    /// @return The canonicalization; reverts with `UnknownCanonicalization` if not registered.
    function canonicalization(bytes32 canonicalizationId) external view returns (Canonicalization memory);

    /// @notice The number of registered schemas.
    /// @return The count.
    function schemaCount() external view returns (uint256);

    /// @notice The schema ID at `index` in registration order.
    /// @param index The 0-based index; reverts with `IndexOutOfRange` past the end.
    /// @return The schema ID.
    function schemaAt(uint256 index) external view returns (bytes32);

    /// @notice The number of registered record types.
    /// @return The count.
    function recordTypeCount() external view returns (uint256);

    /// @notice The record type ID at `index` in registration order.
    /// @param index The 0-based index; reverts with `IndexOutOfRange` past the end.
    /// @return The record type ID.
    function recordTypeAt(uint256 index) external view returns (bytes32);

    /// @notice The number of registered canonicalizations.
    /// @return The count.
    function canonicalizationCount() external view returns (uint256);

    /// @notice The canonicalization ID at `index` in registration order.
    /// @param index The 0-based index; reverts with `IndexOutOfRange` past the end.
    /// @return The canonicalization ID.
    function canonicalizationAt(uint256 index) external view returns (bytes32);
}
