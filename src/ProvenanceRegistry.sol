// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.37;

import {IERC165} from "./IERC165.sol";
import {IProvenanceRegistry} from "./IProvenanceRegistry.sol";
import {SSTORE2} from "./SSTORE2.sol";

/// @title ProvenanceRegistry
/// @notice One institution's register of public records. The institution's owner account,
/// normally a Safe, and the publisher keys it authorizes publish versioned records in releases.
/// Each version commits to the record's content hash and names where the content is stored: an
/// IPFS CID, an Arweave transaction, or both.
/// @dev The rules, with their IDs, are in docs/specification.md. The contract holds no funds and
/// has no upgrade path. The only other accounts it touches are the data contracts it creates and
/// reads for schema documents, and the SHA-256 precompile, which checks a schema document hashed
/// with SHA-256. Every fact a reader needs is in state with a read function, because ordinary
/// nodes stop serving old logs (EIP-4444). Every write also emits an event carrying every stored
/// field, for indexers.
contract ProvenanceRegistry is IProvenanceRegistry {
    uint16 internal constant HASH_KECCAK256 = 1;
    uint16 internal constant HASH_SHA256 = 2;
    uint256 internal constant MAX_LABEL_BYTES = 256;
    uint256 internal constant MAX_LITERAL_BYTES = 128;
    uint256 internal constant MIN_CID_BYTES = 34;
    uint256 internal constant MAX_CID_BYTES = 64;
    bytes1 internal constant CID_V1 = 0x01;
    /// @dev A CID of this length is a CIDv1 with a 4-byte header (version, codec, hash function,
    /// digest length) and a 32-byte digest, such as a raw or dag-pb block hashed with SHA-256. It
    /// is stored as a packed 4-byte prefix and one 32-byte word.
    uint256 internal constant COMPACT_CID_BYTES = 36;

    /// @dev Four storage words for a version with a 36-byte CID and no label or Arweave ID: the
    /// content digest, two packed words, and the CID's digest. The schema and canonicalization are
    /// stored as their 1-based position in the registration lists; reads and events return the
    /// full IDs. A CID of another length goes in `cid`, and `cidPrefix` stays zero.
    struct VersionSlot {
        bytes32 digest;
        address publisher;
        uint32 schemaPosition;
        uint16 canonicalizationPosition;
        uint16 algorithm;
        bytes4 cidPrefix;
        uint64 effectiveAt;
        uint40 publishedAt;
        uint32 releaseId;
        uint32 sequence;
        bool deleted;
        uint32 deletionId;
        bytes32 cidDigest;
        bytes32 arweaveId;
        bytes cid;
        string label;
    }

    /// @dev One storage word. The record type is its 1-based position in `_recordTypeIds`.
    struct SubjectSlot {
        uint32 recordTypePosition;
        uint32 versionCount;
        uint32 firstSequence;
        bool deleted;
        uint32 liveVersionCount;
        uint32 deletionId;
    }

    struct ReleaseSlot {
        address openedBy;
        uint40 openedAt;
        uint40 sealedAt;
        bool isSealed;
        uint32 firstSequence;
        uint32 recordCount;
        uint16 manifestAlgorithm;
        bytes20 sourceCommit;
        bytes32 manifestDigest;
        bytes32 manifestCanonicalizationId;
        bytes32 arweaveId;
        address sealedBy;
        bytes manifestCid;
        bytes rootCid;
        string label;
    }

    /// @dev `position` is the 1-based index in `_schemaIds`; 0 means not registered.
    struct SchemaSlot {
        uint32 position;
        uint40 registeredAt;
        uint16 algorithm;
        uint32 documentLength;
        string literal;
        bytes32 digest;
        bytes32 canonicalizationId;
        bytes cid;
        address[] chunks;
    }

    address internal _owner;
    address internal _pendingOwner;
    address internal _successor;

    // Read and written by every publish. The three counters share slot 2 with `_successor`;
    // `_frozenAt` and `_successorDeclaredAt` share slot 3. The registry is frozen when
    // `_frozenAt` is not zero, and `_freeze` never stores zero. Each counter stops at 2^32 - 1
    // with `RegistryFull` (rule LIM-1).
    uint32 internal _sequenceCount;
    uint32 internal _releaseCount;
    uint32 internal _openReleaseId;
    uint40 internal _frozenAt;
    uint40 internal _successorDeclaredAt;

    mapping(address account => bool authorized) internal _publishers;
    PublisherChange[] internal _publisherChanges;
    OwnerRecord[] internal _owners;
    Deletion[] internal _deletions;

    bytes32[] internal _subjectList;
    mapping(bytes32 subjectId => SubjectSlot) internal _subjects;
    mapping(bytes32 subjectId => mapping(uint32 version => VersionSlot)) internal _versions;
    mapping(uint32 releaseId => ReleaseSlot) internal _releases;

    /// @dev A registered record type or canonicalization. `position` is the 1-based index in
    /// its ID list; 0 means not registered. `specCid` is used by canonicalizations only.
    struct NameSlot {
        uint32 position;
        uint40 registeredAt;
        string literal;
        bytes specCid;
    }

    bytes32[] internal _schemaIds;
    mapping(bytes32 schemaId => SchemaSlot) internal _schemas;
    bytes32[] internal _recordTypeIds;
    mapping(bytes32 recordTypeId => NameSlot) internal _recordTypes;
    bytes32[] internal _canonicalizationIds;
    mapping(bytes32 canonicalizationId => NameSlot) internal _canonicalizations;

    modifier onlyOwner() {
        if (msg.sender != _owner) revert NotOwner(msg.sender);
        _;
    }

    modifier onlyPublisher() {
        if (msg.sender != _owner && !_publishers[msg.sender]) revert NotPublisher(msg.sender);
        _;
    }

    modifier whenNotFrozen() {
        if (_frozenAt != 0) revert RegistryFrozen();
        _;
    }

    /// @notice Deploys a registry owned by `initialOwner`.
    /// @param initialOwner The owner, normally the institution's Safe.
    constructor(address initialOwner) {
        if (initialOwner == address(0)) revert InvalidAddress(initialOwner);
        _setOwner(address(0), initialOwner);
    }

    // ---------------------------------------------------------------------------------------
    // Releases and records
    // ---------------------------------------------------------------------------------------

    /// @inheritdoc IProvenanceRegistry
    function openRelease(ReleaseInput calldata header) external onlyPublisher whenNotFrozen returns (uint32 releaseId) {
        if (_openReleaseId != 0) revert ReleaseStillOpen(_openReleaseId);
        _checkHash(header.manifestHash);
        _checkLocation(header.manifestCid, header.arweaveId);
        if (header.rootCid.length != 0) _checkCid(header.rootCid);
        _checkLabel(header.label);

        releaseId = _position(uint256(_releaseCount) + 1, type(uint32).max);
        _releaseCount = releaseId;
        _openReleaseId = releaseId;

        // A release opened when the sequence count is full could hold no record (rule LIM-1).
        uint32 firstSequence = _position(uint256(_sequenceCount) + 1, type(uint32).max);
        ReleaseSlot storage r = _releases[releaseId];
        r.openedBy = msg.sender;
        r.openedAt = uint40(block.timestamp);
        r.firstSequence = firstSequence;
        r.manifestAlgorithm = header.manifestHash.algorithm;
        r.sourceCommit = header.sourceCommit;
        r.manifestDigest = header.manifestHash.digest;
        r.manifestCanonicalizationId = header.manifestHash.canonicalizationId;
        if (header.arweaveId != bytes32(0)) r.arweaveId = header.arweaveId;
        if (header.manifestCid.length != 0) r.manifestCid = header.manifestCid;
        if (header.rootCid.length != 0) r.rootCid = header.rootCid;
        if (bytes(header.label).length != 0) r.label = header.label;

        emit ReleaseOpened(releaseId, msg.sender, firstSequence, header, uint40(block.timestamp));
    }

    /// @inheritdoc IProvenanceRegistry
    function publish(uint32 releaseId, RecordInput[] calldata records) external onlyPublisher whenNotFrozen {
        uint32 open = _openReleaseId;
        if (releaseId == 0 || releaseId != open) revert ReleaseNotOpen(releaseId, open);
        uint256 n = records.length;
        if (n == 0) revert EmptyBatch();

        uint32 sequence = _sequenceCount;
        if (uint256(sequence) + n > type(uint32).max) revert RegistryFull();
        for (uint256 i; i < n; ++i) {
            unchecked {
                ++sequence;
            }
            _publishOne(records[i], releaseId, sequence);
        }
        _sequenceCount = sequence;
    }

    /// @inheritdoc IProvenanceRegistry
    function sealRelease(uint32 releaseId, uint32 expectedRecordCount) external onlyPublisher whenNotFrozen {
        uint32 open = _openReleaseId;
        if (releaseId == 0 || releaseId != open) revert ReleaseNotOpen(releaseId, open);
        ReleaseSlot storage r = _releases[releaseId];
        uint32 count = _liveRecordCount(r.firstSequence);
        if (count != expectedRecordCount) revert RecordCountMismatch(expectedRecordCount, count);

        r.isSealed = true;
        r.sealedAt = uint40(block.timestamp);
        r.recordCount = count;
        r.sealedBy = msg.sender;
        _openReleaseId = 0;

        emit ReleaseSealed(releaseId, msg.sender, count, uint40(block.timestamp));
    }

    // ---------------------------------------------------------------------------------------
    // Registries
    // ---------------------------------------------------------------------------------------

    /// @inheritdoc IProvenanceRegistry
    function registerSchema(
        string calldata literal,
        HashRef calldata documentHash,
        bytes calldata cid,
        bytes calldata document
    ) external onlyOwner whenNotFrozen returns (bytes32 schemaId) {
        _checkLiteral(literal);
        schemaId = keccak256(bytes(literal));
        if (_schemas[schemaId].position != 0) revert SchemaAlreadyRegistered(schemaId);
        _checkHash(documentHash);
        if (cid.length != 0) _checkCid(cid);
        else if (document.length == 0) revert NoStorageLocation();

        address[] memory chunks = new address[](0);
        if (document.length != 0) {
            // Defensive: calldata of 2^32 bytes cannot fit in a transaction on any current chain.
            if (document.length > type(uint32).max) revert DocumentTooLarge(document.length);
            bytes32 computed = documentHash.algorithm == HASH_KECCAK256 ? keccak256(document) : sha256(document);
            if (computed != documentHash.digest) {
                revert DocumentHashMismatch(documentHash.digest, computed);
            }
            chunks = _writeChunks(document);
        }

        _schemaIds.push(schemaId);
        SchemaSlot storage s = _schemas[schemaId];
        s.position = _position(_schemaIds.length, type(uint32).max);
        s.literal = literal;
        s.algorithm = documentHash.algorithm;
        s.documentLength = uint32(document.length);
        s.registeredAt = uint40(block.timestamp);
        s.digest = documentHash.digest;
        s.canonicalizationId = documentHash.canonicalizationId;
        if (cid.length != 0) s.cid = cid;
        if (chunks.length != 0) s.chunks = chunks;

        emit SchemaRegistered(schemaId, literal, documentHash, cid, chunks, document, uint40(block.timestamp));
    }

    /// @inheritdoc IProvenanceRegistry
    function registerRecordType(string calldata literal)
        external
        onlyOwner
        whenNotFrozen
        returns (bytes32 recordTypeId)
    {
        _checkLiteral(literal);
        recordTypeId = keccak256(bytes(literal));
        NameSlot storage t = _recordTypes[recordTypeId];
        if (t.position != 0) revert RecordTypeAlreadyRegistered(recordTypeId);
        _recordTypeIds.push(recordTypeId);
        t.position = _position(_recordTypeIds.length, type(uint32).max);
        t.registeredAt = uint40(block.timestamp);
        t.literal = literal;
        emit RecordTypeRegistered(recordTypeId, literal, uint40(block.timestamp));
    }

    /// @inheritdoc IProvenanceRegistry
    function registerCanonicalization(string calldata literal, bytes calldata specCid)
        external
        onlyOwner
        whenNotFrozen
        returns (bytes32 canonicalizationId)
    {
        _checkLiteral(literal);
        canonicalizationId = keccak256(bytes(literal));
        NameSlot storage c = _canonicalizations[canonicalizationId];
        if (c.position != 0) revert CanonicalizationAlreadyRegistered(canonicalizationId);
        if (specCid.length != 0) _checkCid(specCid);
        _canonicalizationIds.push(canonicalizationId);
        // Versions store this position in 16 bits.
        c.position = _position(_canonicalizationIds.length, type(uint16).max);
        c.registeredAt = uint40(block.timestamp);
        c.literal = literal;
        if (specCid.length != 0) c.specCid = specCid;
        emit CanonicalizationRegistered(canonicalizationId, literal, specCid, uint40(block.timestamp));
    }

    // ---------------------------------------------------------------------------------------
    // Deletion
    // ---------------------------------------------------------------------------------------

    /// @inheritdoc IProvenanceRegistry
    /// @dev Available after a freeze, so content can still be taken down.
    function deleteVersion(bytes32 subjectId, uint32 version, bytes32 reasonDigest)
        external
        onlyOwner
        returns (uint32 deletionId)
    {
        uint32 count = _subjects[subjectId].versionCount;
        if (count == 0) revert UnknownSubject(subjectId);
        if (version == 0 || version > count) revert UnknownVersion(subjectId, version);
        if (_versions[subjectId][version].deleted) revert VersionAlreadyDeleted(subjectId, version);
        return _deleteRange(subjectId, version, version, reasonDigest);
    }

    /// @inheritdoc IProvenanceRegistry
    /// @dev Available after a freeze. Reads every version in the range; the caller sizes the range
    /// to fit the transaction gas cap.
    function deleteVersions(bytes32 subjectId, uint32 fromVersion, uint32 toVersion, bytes32 reasonDigest)
        external
        onlyOwner
        returns (uint32 deletionId)
    {
        uint32 count = _subjects[subjectId].versionCount;
        if (count == 0) revert UnknownSubject(subjectId);
        if (fromVersion == 0 || fromVersion > toVersion || toVersion > count) {
            revert InvalidVersionRange(subjectId, fromVersion, toVersion);
        }
        return _deleteRange(subjectId, fromVersion, toVersion, reasonDigest);
    }

    /// @inheritdoc IProvenanceRegistry
    /// @dev Available after a freeze. Reads versions only while some are not deleted, and stops
    /// once the last one is; after `deleteVersions` has removed them all it touches no version.
    function deleteSubject(bytes32 subjectId, bytes32 reasonDigest) external onlyOwner returns (uint32 deletionId) {
        SubjectSlot storage s = _subjects[subjectId];
        uint32 count = s.versionCount;
        if (count == 0) revert UnknownSubject(subjectId);
        if (s.deleted) revert SubjectIsDeleted(subjectId);
        deletionId = _nextDeletionId();
        uint32 live = s.liveVersionCount;
        uint32 removed = live;
        mapping(uint32 => VersionSlot) storage versions = _versions[subjectId];
        for (uint32 i = count; live != 0; --i) {
            VersionSlot storage v = versions[i];
            if (!v.deleted) {
                _clear(v, deletionId);
                --live;
            }
        }
        s.deleted = true;
        s.liveVersionCount = 0;
        s.deletionId = deletionId;
        _deletions.push(
            Deletion({
                subjectId: subjectId,
                reasonDigest: reasonDigest,
                fromVersion: 1,
                toVersion: count,
                deletedCount: removed,
                wholeSubject: true,
                deletedAt: uint40(block.timestamp)
            })
        );
        emit SubjectDeleted(subjectId, deletionId, count, removed, reasonDigest, uint40(block.timestamp));
    }

    // ---------------------------------------------------------------------------------------
    // Authority
    // ---------------------------------------------------------------------------------------

    /// @inheritdoc IProvenanceRegistry
    function setPublisher(address publisher, bool authorized) external onlyOwner whenNotFrozen {
        if (publisher == address(0)) revert InvalidAddress(publisher);
        if (_publishers[publisher] == authorized) revert PublisherUnchanged(publisher, authorized);
        _publishers[publisher] = authorized;
        _publisherChanges.push(
            PublisherChange({publisher: publisher, authorized: authorized, changedAt: uint40(block.timestamp)})
        );
        emit PublisherSet(publisher, authorized, _publisherChanges.length - 1, uint40(block.timestamp));
    }

    /// @inheritdoc IProvenanceRegistry
    /// @dev Available after a freeze, so the power to delete can move to a new owner.
    function transferOwnership(address newOwner) external onlyOwner {
        if (newOwner == _owner) revert InvalidAddress(newOwner);
        _pendingOwner = newOwner;
        emit OwnershipTransferStarted(_owner, newOwner);
    }

    /// @inheritdoc IProvenanceRegistry
    function acceptOwnership() external {
        address pending = _pendingOwner;
        if (msg.sender != pending || pending == address(0)) revert NotPendingOwner(msg.sender);
        _pendingOwner = address(0);
        _setOwner(_owner, pending);
    }

    /// @inheritdoc IProvenanceRegistry
    function freeze() external onlyOwner whenNotFrozen {
        if (_openReleaseId != 0) revert ReleaseStillOpen(_openReleaseId);
        _freeze();
    }

    /// @inheritdoc IProvenanceRegistry
    /// @dev Available after a freeze, so a frozen registry can still point to where its record
    /// continues. The successor is written once.
    function declareSuccessor(address successorRegistry) external onlyOwner {
        if (_successor != address(0)) revert SuccessorAlreadyDeclared(_successor);
        if (successorRegistry == address(0) || successorRegistry == address(this) || successorRegistry.code.length == 0)
        {
            revert InvalidAddress(successorRegistry);
        }
        if (_openReleaseId != 0) revert ReleaseStillOpen(_openReleaseId);
        _successor = successorRegistry;
        _successorDeclaredAt = uint40(block.timestamp);
        emit SuccessorDeclared(successorRegistry, uint40(block.timestamp));
        if (_frozenAt == 0) _freeze();
    }

    // ---------------------------------------------------------------------------------------
    // Reads
    // ---------------------------------------------------------------------------------------

    /// @inheritdoc IProvenanceRegistry
    function owner() external view returns (address) {
        return _owner;
    }

    /// @inheritdoc IProvenanceRegistry
    function pendingOwner() external view returns (address) {
        return _pendingOwner;
    }

    /// @inheritdoc IProvenanceRegistry
    function isPublisher(address account) external view returns (bool) {
        return _publishers[account];
    }

    /// @inheritdoc IProvenanceRegistry
    function frozen() external view returns (bool) {
        return _frozenAt != 0;
    }

    /// @inheritdoc IProvenanceRegistry
    function frozenAt() external view returns (uint40) {
        return _frozenAt;
    }

    /// @inheritdoc IERC165
    /// @dev True for `IERC165` and `IProvenanceRegistry` only (rule RD-2). It reads no state, so it
    /// answers the same after a freeze.
    function supportsInterface(bytes4 interfaceId) external pure returns (bool) {
        return interfaceId == type(IERC165).interfaceId || interfaceId == type(IProvenanceRegistry).interfaceId;
    }

    /// @inheritdoc IProvenanceRegistry
    function ownerCount() external view returns (uint256) {
        return _owners.length;
    }

    /// @inheritdoc IProvenanceRegistry
    function ownerAt(uint256 index) external view returns (OwnerRecord memory) {
        _checkIndex(index, _owners.length);
        return _owners[index];
    }

    /// @inheritdoc IProvenanceRegistry
    function publisherChangeCount() external view returns (uint256) {
        return _publisherChanges.length;
    }

    /// @inheritdoc IProvenanceRegistry
    function publisherChangeAt(uint256 index) external view returns (PublisherChange memory) {
        _checkIndex(index, _publisherChanges.length);
        return _publisherChanges[index];
    }

    /// @inheritdoc IProvenanceRegistry
    function deletionCount() external view returns (uint32) {
        // casting to 'uint32' is safe because _nextDeletionId caps the log at 2^32 - 1 entries
        // forge-lint: disable-next-line(unsafe-typecast)
        return uint32(_deletions.length);
    }

    /// @inheritdoc IProvenanceRegistry
    function deletion(uint32 deletionId) external view returns (Deletion memory) {
        if (deletionId == 0 || deletionId > _deletions.length) revert UnknownDeletion(deletionId);
        return _deletions[deletionId - 1];
    }

    /// @inheritdoc IProvenanceRegistry
    function successor() external view returns (address) {
        return _successor;
    }

    /// @inheritdoc IProvenanceRegistry
    function successorDeclaredAt() external view returns (uint40) {
        return _successorDeclaredAt;
    }

    /// @inheritdoc IProvenanceRegistry
    function subjectCount() external view returns (uint256) {
        return _subjectList.length;
    }

    /// @inheritdoc IProvenanceRegistry
    function subjectAt(uint256 index) external view returns (bytes32) {
        _checkIndex(index, _subjectList.length);
        return _subjectList[index];
    }

    /// @inheritdoc IProvenanceRegistry
    function subjects(uint256 offset, uint256 limit) external view returns (bytes32[] memory ids) {
        return _page(_subjectList, offset, limit);
    }

    /// @inheritdoc IProvenanceRegistry
    function subject(bytes32 subjectId) external view returns (Subject memory) {
        SubjectSlot storage s = _subjects[subjectId];
        if (s.versionCount == 0) revert UnknownSubject(subjectId);
        return Subject({
            recordType: _recordTypeIds[s.recordTypePosition - 1],
            versionCount: s.versionCount,
            firstSequence: s.firstSequence,
            deleted: s.deleted,
            liveVersionCount: s.liveVersionCount,
            deletionId: s.deletionId
        });
    }

    /// @inheritdoc IProvenanceRegistry
    function latest(bytes32 subjectId) external view returns (Version memory) {
        uint32 count = _subjects[subjectId].versionCount;
        if (count == 0) revert UnknownSubject(subjectId);
        return _loadVersion(subjectId, count);
    }

    /// @inheritdoc IProvenanceRegistry
    function current(bytes32 subjectId) external view returns (Version memory) {
        SubjectSlot storage s = _subjects[subjectId];
        uint32 count = s.versionCount;
        if (count == 0) revert UnknownSubject(subjectId);
        if (s.deleted) revert SubjectIsDeleted(subjectId);
        if (s.liveVersionCount == 0) revert NoCurrentVersion(subjectId);
        for (uint32 i = count; i != 0; --i) {
            if (!_versions[subjectId][i].deleted) return _loadVersion(subjectId, i);
        }
        revert NoCurrentVersion(subjectId);
    }

    /// @inheritdoc IProvenanceRegistry
    function findCurrent(bytes32 subjectId, uint32 fromVersion, uint32 maxVersions)
        external
        view
        returns (uint32 version, uint32 resumeAt)
    {
        SubjectSlot storage s = _subjects[subjectId];
        uint32 count = s.versionCount;
        if (count == 0) revert UnknownSubject(subjectId);
        if (s.deleted) revert SubjectIsDeleted(subjectId);
        if (s.liveVersionCount == 0) revert NoCurrentVersion(subjectId);
        if (fromVersion > count) revert UnknownVersion(subjectId, fromVersion);
        uint32 v = fromVersion == 0 ? count : fromVersion;
        mapping(uint32 => VersionSlot) storage versions = _versions[subjectId];
        for (uint32 read; read < maxVersions; ++read) {
            if (!versions[v].deleted) return (v, 0);
            if (v == 1) return (0, 0);
            --v;
        }
        return (0, v);
    }

    /// @inheritdoc IProvenanceRegistry
    function getVersion(bytes32 subjectId, uint32 version) external view returns (Version memory) {
        uint32 count = _subjects[subjectId].versionCount;
        if (count == 0) revert UnknownSubject(subjectId);
        if (version == 0 || version > count) revert UnknownVersion(subjectId, version);
        return _loadVersion(subjectId, version);
    }

    /// @inheritdoc IProvenanceRegistry
    function getVersions(bytes32 subjectId, uint32 fromVersion, uint32 limit)
        external
        view
        returns (Version[] memory page)
    {
        uint256 count = _subjects[subjectId].versionCount;
        if (count == 0) revert UnknownSubject(subjectId);
        if (fromVersion == 0) revert UnknownVersion(subjectId, fromVersion);
        if (fromVersion > count || limit == 0) return page;
        uint256 available = count - fromVersion + 1;
        uint256 size = limit < available ? limit : available;
        page = new Version[](size);
        for (uint256 i; i < size; ++i) {
            // casting to 'uint32' is safe because fromVersion + i <= count, a uint32
            // forge-lint: disable-next-line(unsafe-typecast)
            page[i] = _loadVersion(subjectId, uint32(fromVersion + i));
        }
    }

    /// @inheritdoc IProvenanceRegistry
    function sequenceCount() external view returns (uint32) {
        return _sequenceCount;
    }

    /// @inheritdoc IProvenanceRegistry
    function releaseCount() external view returns (uint32) {
        return _releaseCount;
    }

    /// @inheritdoc IProvenanceRegistry
    function openReleaseId() external view returns (uint32) {
        return _openReleaseId;
    }

    /// @inheritdoc IProvenanceRegistry
    function getRelease(uint32 releaseId) external view returns (Release memory release) {
        if (releaseId == 0 || releaseId > _releaseCount) revert UnknownRelease(releaseId);
        ReleaseSlot storage r = _releases[releaseId];
        release.releaseId = releaseId;
        release.isSealed = r.isSealed;
        release.openedAt = r.openedAt;
        release.sealedAt = r.sealedAt;
        release.firstSequence = r.firstSequence;
        // An open release's count is live: every sequence since its first belongs to it.
        release.recordCount = r.isSealed ? r.recordCount : _liveRecordCount(r.firstSequence);
        release.openedBy = r.openedBy;
        release.sealedBy = r.sealedBy;
        release.manifestCid = r.manifestCid;
        release.manifestHash = HashRef({
            algorithm: r.manifestAlgorithm, digest: r.manifestDigest, canonicalizationId: r.manifestCanonicalizationId
        });
        release.rootCid = r.rootCid;
        release.arweaveId = r.arweaveId;
        release.sourceCommit = r.sourceCommit;
        release.label = r.label;
    }

    /// @inheritdoc IProvenanceRegistry
    function schema(bytes32 schemaId) external view returns (Schema memory) {
        SchemaSlot storage s = _schemas[schemaId];
        if (s.position == 0) revert UnknownSchema(schemaId);
        return Schema({
            literal: s.literal,
            documentHash: HashRef({algorithm: s.algorithm, digest: s.digest, canonicalizationId: s.canonicalizationId}),
            cid: s.cid,
            chunks: s.chunks,
            documentLength: s.documentLength,
            registeredAt: s.registeredAt
        });
    }

    /// @inheritdoc IProvenanceRegistry
    function schemaDocument(bytes32 schemaId) external view returns (bytes memory document) {
        SchemaSlot storage s = _schemas[schemaId];
        if (s.position == 0) revert UnknownSchema(schemaId);
        address[] storage chunks = s.chunks;
        uint256 n = chunks.length;
        if (n == 0) return document;
        // One allocation of the stored length, filled chunk by chunk, so memory grows linearly.
        document = new bytes(s.documentLength);
        uint256 offset = 0;
        for (uint256 i; i < n; ++i) {
            offset = SSTORE2.readInto(chunks[i], document, offset);
        }
    }

    /// @inheritdoc IProvenanceRegistry
    function recordType(bytes32 recordTypeId) external view returns (RecordType memory) {
        NameSlot storage t = _recordTypes[recordTypeId];
        if (t.position == 0) revert UnknownRecordType(recordTypeId);
        return RecordType({literal: t.literal, registeredAt: t.registeredAt});
    }

    /// @inheritdoc IProvenanceRegistry
    function canonicalization(bytes32 canonicalizationId) external view returns (Canonicalization memory) {
        NameSlot storage c = _canonicalizations[canonicalizationId];
        if (c.position == 0) revert UnknownCanonicalization(canonicalizationId);
        return Canonicalization({literal: c.literal, specCid: c.specCid, registeredAt: c.registeredAt});
    }

    /// @inheritdoc IProvenanceRegistry
    function schemaCount() external view returns (uint256) {
        return _schemaIds.length;
    }

    /// @inheritdoc IProvenanceRegistry
    function schemaAt(uint256 index) external view returns (bytes32) {
        _checkIndex(index, _schemaIds.length);
        return _schemaIds[index];
    }

    /// @inheritdoc IProvenanceRegistry
    function recordTypeCount() external view returns (uint256) {
        return _recordTypeIds.length;
    }

    /// @inheritdoc IProvenanceRegistry
    function recordTypeAt(uint256 index) external view returns (bytes32) {
        _checkIndex(index, _recordTypeIds.length);
        return _recordTypeIds[index];
    }

    /// @inheritdoc IProvenanceRegistry
    function canonicalizationCount() external view returns (uint256) {
        return _canonicalizationIds.length;
    }

    /// @inheritdoc IProvenanceRegistry
    function canonicalizationAt(uint256 index) external view returns (bytes32) {
        _checkIndex(index, _canonicalizationIds.length);
        return _canonicalizationIds[index];
    }

    // ---------------------------------------------------------------------------------------
    // Internal
    // ---------------------------------------------------------------------------------------

    function _publishOne(RecordInput calldata input, uint32 releaseId, uint32 sequence) internal {
        (uint32 typePosition, uint32 schemaPosition, uint32 canonicalizationPosition) = _validate(input);
        uint32 version = _advanceSubject(input, typePosition, schemaPosition, canonicalizationPosition, sequence);
        _storeVersion(
            _versions[input.subjectId][version], input, schemaPosition, canonicalizationPosition, releaseId, sequence
        );
        emit RecordPublished(
            input.subjectId, input.recordType, releaseId, _inputToVersion(input, version, sequence, releaseId)
        );
    }

    /// @dev Rules PUB-2 to PUB-4. Returns the registration positions the version stores.
    function _validate(RecordInput calldata input)
        internal
        view
        returns (uint32 typePosition, uint32 schemaPosition, uint32 canonicalizationPosition)
    {
        if (input.subjectId == bytes32(0)) revert InvalidSubject();
        typePosition = _recordTypes[input.recordType].position;
        if (typePosition == 0) revert UnknownRecordType(input.recordType);
        schemaPosition = _schemas[input.schemaId].position;
        if (schemaPosition == 0) revert UnknownSchema(input.schemaId);
        canonicalizationPosition = _checkHash(input.contentHash);
        // Seconds up to the year 36812 (rule PUB-2). Every time in milliseconds after 3 November
        // 2004 is above the bound, so a tool that sends milliseconds is refused.
        uint64 effectiveAt = input.effectiveAt;
        if (effectiveAt == 0 || effectiveAt > type(uint40).max) revert InvalidEffectiveAt(effectiveAt);
        _checkLocation(input.cid, input.arweaveId);
        _checkLabel(input.label);
    }

    /// @dev Rules PUB-5 to PUB-7 and DEL-6. Returns the new version number.
    function _advanceSubject(
        RecordInput calldata input,
        uint32 typePosition,
        uint32 schemaPosition,
        uint32 canonicalizationPosition,
        uint32 sequence
    ) internal returns (uint32 version) {
        bytes32 subjectId = input.subjectId;
        SubjectSlot storage s = _subjects[subjectId];
        uint32 count = s.versionCount;
        if (input.expectedVersion != count) revert VersionMismatch(subjectId, input.expectedVersion, count);
        if (count == 0) {
            s.recordTypePosition = typePosition;
            s.firstSequence = sequence;
            _subjectList.push(subjectId);
        } else {
            if (s.recordTypePosition != typePosition) {
                // Only the owner sets a new record type, and only while no version is live, so a
                // subject published under the wrong type can be corrected (rule PUB-6).
                if (msg.sender != _owner || s.liveVersionCount != 0) {
                    revert RecordTypeMismatch(subjectId, _recordTypeIds[s.recordTypePosition - 1], input.recordType);
                }
                s.recordTypePosition = typePosition;
            }
            _checkChanged(_versions[subjectId][count], input, schemaPosition, canonicalizationPosition);
        }
        if (count == type(uint32).max) revert RegistryFull();
        version = count + 1;
        s.versionCount = version;
        s.liveVersionCount += 1;
        // Publishing to a deleted subject restores it; its deletionId stays as history. Only the
        // owner, who deletes, can restore, so a publisher key cannot undo a takedown (DEL-6).
        if (s.deleted) {
            if (msg.sender != _owner) revert RestoreNeedsOwner(subjectId, msg.sender);
            s.deleted = false;
        }
    }

    function _storeVersion(
        VersionSlot storage v,
        RecordInput calldata input,
        uint32 schemaPosition,
        uint32 canonicalizationPosition,
        uint32 releaseId,
        uint32 sequence
    ) internal {
        v.digest = input.contentHash.digest;
        v.publisher = msg.sender;
        v.schemaPosition = schemaPosition;
        // casting to 'uint16' is safe because registerCanonicalization caps positions at 2^16 - 1
        // forge-lint: disable-next-line(unsafe-typecast)
        v.canonicalizationPosition = uint16(canonicalizationPosition);
        v.algorithm = input.contentHash.algorithm;
        v.effectiveAt = input.effectiveAt;
        v.publishedAt = uint40(block.timestamp);
        v.releaseId = releaseId;
        v.sequence = sequence;
        if (input.cid.length == COMPACT_CID_BYTES) {
            v.cidPrefix = bytes4(input.cid[:4]);
            v.cidDigest = bytes32(input.cid[4:]);
        } else if (input.cid.length != 0) {
            v.cid = input.cid;
        }
        if (input.arweaveId != bytes32(0)) v.arweaveId = input.arweaveId;
        if (bytes(input.label).length != 0) v.label = input.label;
    }

    /// @dev Rejects a version identical to the latest one. Only the digest is read unless it
    /// matches, so an ordinary update pays for one storage read.
    function _checkChanged(
        VersionSlot storage previous,
        RecordInput calldata input,
        uint32 schemaPosition,
        uint32 canonicalizationPosition
    ) internal view {
        // A deleted version has no CID or Arweave ID and every input has one, so the location
        // comparison below already tells them apart; the `deleted` test states the rule outright.
        if (previous.digest != input.contentHash.digest || previous.deleted) return;
        if (
            previous.schemaPosition == schemaPosition && previous.algorithm == input.contentHash.algorithm
                && previous.canonicalizationPosition == canonicalizationPosition
                && previous.effectiveAt == input.effectiveAt && previous.arweaveId == input.arweaveId
                && _sameCid(previous, input.cid) && keccak256(bytes(previous.label)) == keccak256(bytes(input.label))
        ) revert UnchangedRecord(input.subjectId);
    }

    /// @dev Whether `v` stores exactly `cid`, in whichever of its two forms.
    function _sameCid(VersionSlot storage v, bytes calldata cid) internal view returns (bool) {
        if (cid.length == COMPACT_CID_BYTES) {
            return v.cidPrefix == bytes4(cid[:4]) && v.cidDigest == bytes32(cid[4:]);
        }
        return v.cidPrefix == bytes4(0) && keccak256(v.cid) == keccak256(cid);
    }

    function _inputToVersion(RecordInput calldata input, uint32 version, uint32 sequence, uint32 releaseId)
        internal
        view
        returns (Version memory out)
    {
        out.version = version;
        out.sequence = sequence;
        out.releaseId = releaseId;
        out.schemaId = input.schemaId;
        out.contentHash = input.contentHash;
        out.effectiveAt = input.effectiveAt;
        out.publishedAt = uint40(block.timestamp);
        out.publisher = msg.sender;
        out.cid = input.cid;
        out.arweaveId = input.arweaveId;
        out.label = input.label;
    }

    function _loadVersion(bytes32 subjectId, uint32 version) internal view returns (Version memory out) {
        VersionSlot storage v = _versions[subjectId][version];
        out.version = version;
        out.sequence = v.sequence;
        out.releaseId = v.releaseId;
        out.schemaId = _schemaIds[v.schemaPosition - 1];
        out.contentHash = HashRef({
            algorithm: v.algorithm,
            digest: v.digest,
            canonicalizationId: _canonicalizationIds[v.canonicalizationPosition - 1]
        });
        out.effectiveAt = v.effectiveAt;
        out.publishedAt = v.publishedAt;
        out.publisher = v.publisher;
        out.deleted = v.deleted;
        out.deletionId = v.deletionId;
        // A deleted compact CID keeps its 4-byte prefix in state, which names only the CID's
        // version, codec and hash function; the version reads back with no CID.
        if (!v.deleted) out.cid = v.cidPrefix != bytes4(0) ? abi.encodePacked(v.cidPrefix, v.cidDigest) : v.cid;
        out.arweaveId = v.arweaveId;
        out.label = v.label;
    }

    /// @dev Deletes every version of `subjectId` from `fromVersion` to `toVersion` not yet
    /// deleted, and records the deletion. The caller has checked the subject and the range.
    function _deleteRange(bytes32 subjectId, uint32 fromVersion, uint32 toVersion, bytes32 reasonDigest)
        internal
        returns (uint32 deletionId)
    {
        deletionId = _nextDeletionId();
        uint32 removed = 0;
        mapping(uint32 => VersionSlot) storage versions = _versions[subjectId];
        // A uint256 counter, so a range ending at version 2^32 - 1 does not overflow on the last step.
        for (uint256 i = fromVersion; i <= toVersion; ++i) {
            // casting to 'uint32' is safe because i <= toVersion, a uint32
            // forge-lint: disable-next-line(unsafe-typecast)
            VersionSlot storage v = versions[uint32(i)];
            if (!v.deleted) {
                _clear(v, deletionId);
                ++removed;
            }
        }
        if (removed == 0) revert NothingToDelete(subjectId, fromVersion, toVersion);
        _subjects[subjectId].liveVersionCount -= removed;
        _deletions.push(
            Deletion({
                subjectId: subjectId,
                reasonDigest: reasonDigest,
                fromVersion: fromVersion,
                toVersion: toVersion,
                deletedCount: removed,
                wholeSubject: false,
                deletedAt: uint40(block.timestamp)
            })
        );
        emit VersionsDeleted(
            subjectId, deletionId, fromVersion, toVersion, removed, reasonDigest, uint40(block.timestamp)
        );
    }

    function _clear(VersionSlot storage v, uint32 deletionId) internal {
        v.deleted = true;
        v.deletionId = deletionId;
        if (v.cidDigest != bytes32(0)) v.cidDigest = bytes32(0);
        if (v.arweaveId != bytes32(0)) v.arweaveId = bytes32(0);
        delete v.cid;
        delete v.label;
    }

    /// @dev The ID the next deletion receives, bounded by the 32 bits versions store it in.
    function _nextDeletionId() internal view returns (uint32) {
        return _position(_deletions.length + 1, type(uint32).max);
    }

    function _setOwner(address previousOwner, address newOwner) internal {
        _owner = newOwner;
        _owners.push(OwnerRecord({owner: newOwner, since: uint40(block.timestamp)}));
        emit OwnerChanged(previousOwner, newOwner, _owners.length - 1, uint40(block.timestamp));
    }

    /// @dev Stores 1 when the block time cuts to 0 as a `uint40`, at each multiple of 2^40
    /// seconds, the first in the year 36812. `frozen` and `whenNotFrozen` read a freeze time of 0
    /// as not frozen, so a freeze in such a block would leave the registry open (rule AUT-4).
    function _freeze() internal {
        uint40 time = uint40(block.timestamp);
        if (time == 0) time = 1;
        _frozenAt = time;
        emit Frozen(time);
    }

    function _writeChunks(bytes calldata document) internal returns (address[] memory chunks) {
        uint256 length = document.length;
        uint256 size = SSTORE2.MAX_CHUNK_BYTES;
        chunks = new address[]((length + size - 1) / size);
        for (uint256 i; i < chunks.length; ++i) {
            uint256 start = i * size;
            uint256 end = start + size < length ? start + size : length;
            chunks[i] = SSTORE2.write(document[start:end]);
        }
    }

    function _page(bytes32[] storage list, uint256 offset, uint256 limit) internal view returns (bytes32[] memory out) {
        uint256 length = list.length;
        if (offset >= length || limit == 0) return out;
        uint256 available = length - offset;
        uint256 size = limit < available ? limit : available;
        out = new bytes32[](size);
        for (uint256 i; i < size; ++i) {
            out[i] = list[offset + i];
        }
    }

    /// @return position The canonicalization's 1-based position in `_canonicalizationIds`.
    function _checkHash(HashRef calldata hashRef) internal view returns (uint32 position) {
        if ((hashRef.algorithm != HASH_KECCAK256 && hashRef.algorithm != HASH_SHA256) || hashRef.digest == bytes32(0)) {
            revert InvalidHash(hashRef.algorithm, hashRef.digest);
        }
        position = _canonicalizations[hashRef.canonicalizationId].position;
        if (position == 0) revert UnknownCanonicalization(hashRef.canonicalizationId);
    }

    /// @dev The records an open release holds: every sequence from its first to the count.
    /// Computed in 256 bits, so the release that holds sequence 2^32 - 1 can be sealed (rule LIM-2).
    function _liveRecordCount(uint32 firstSequence) internal view returns (uint32) {
        // casting to 'uint32' is safe because firstSequence >= 1, so the count is at most 2^32 - 1
        // forge-lint: disable-next-line(unsafe-typecast)
        return uint32(uint256(_sequenceCount) + 1 - firstSequence);
    }

    function _checkIndex(uint256 index, uint256 count) internal pure {
        if (index >= count) revert IndexOutOfRange(index, count);
    }

    /// @dev The 1-based position of a newly pushed list entry, bounded by the width it is
    /// stored in.
    function _position(uint256 length, uint256 max) internal pure returns (uint32) {
        if (length > max) revert RegistryFull();
        // casting to 'uint32' is safe because max <= type(uint32).max
        // forge-lint: disable-next-line(unsafe-typecast)
        return uint32(length);
    }

    /// @dev At least one location: a CID, an Arweave ID, or both.
    function _checkLocation(bytes calldata cid, bytes32 arweaveId) internal pure {
        if (cid.length != 0) _checkCid(cid);
        else if (arweaveId == bytes32(0)) revert NoStorageLocation();
    }

    /// @dev A structural check only: CIDv1 version byte and length. The codec and multihash are
    /// the publisher's tooling's responsibility (docs/specification.md, rule CID-2).
    function _checkCid(bytes calldata cid) internal pure {
        uint256 length = cid.length;
        if (length < MIN_CID_BYTES || length > MAX_CID_BYTES || cid[0] != CID_V1) revert InvalidCid(cid);
    }

    function _checkLabel(string calldata label) internal pure {
        uint256 length = bytes(label).length;
        if (length > MAX_LABEL_BYTES) revert LabelTooLong(length);
    }

    /// @dev Literals are printable ASCII without spaces, so `keccak256(bytes(literal))` has one
    /// unambiguous preimage that every reader can type.
    function _checkLiteral(string calldata literal) internal pure {
        bytes calldata b = bytes(literal);
        uint256 length = b.length;
        if (length == 0 || length > MAX_LITERAL_BYTES) revert InvalidLiteral(literal);
        for (uint256 i; i < length; ++i) {
            bytes1 c = b[i];
            if (c < 0x21 || c > 0x7E) revert InvalidLiteral(literal);
        }
    }
}
