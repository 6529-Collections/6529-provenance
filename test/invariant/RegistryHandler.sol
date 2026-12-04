// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.37;

import {Test} from "forge-std/Test.sol";
import {IProvenanceRegistry} from "../../src/IProvenanceRegistry.sol";
import {ProvenanceRegistry} from "../../src/ProvenanceRegistry.sol";
import {RegistryIndexer} from "../utils/RegistryIndexer.sol";

/// @dev Drives the registry through random histories. Every action is valid for the actor it
/// uses, except `strangerWrites`, which must always revert. After each action the handler feeds
/// the new logs to the indexer and records ghost values the invariants check.
contract RegistryHandler is Test {
    ProvenanceRegistry public immutable registry;
    RegistryIndexer public immutable indexer;

    address public owner;
    address public immutable publisher;
    address public immutable stranger;
    address[2] internal owners;

    bytes32 public immutable jcs;
    bytes32[2] internal recordTypes;
    bytes32[2] internal schemas;

    uint256 internal constant SUBJECT_POOL = 12;
    bytes32[SUBJECT_POOL] internal pool;

    // Ghost state.
    uint256 internal nonce;
    bool public ghostUnauthorizedWrite;
    bool public ghostFrozen;
    /// The successor, once declared; it never changes afterwards (AUT-5).
    address public ghostSuccessor;
    /// The pending owner the handler proposed and has not yet accepted or cancelled.
    address public pendingOwner;
    /// Hash of the fields a version keeps forever, recorded when it was published.
    mapping(bytes32 => mapping(uint32 => bytes32)) public ghostLineage;
    /// Hash of the fields deletion clears, recorded when it was published.
    mapping(bytes32 => mapping(uint32 => bytes32)) public ghostContent;
    /// The record type of each subject: set by its first version, and changed only by
    /// `setRecordType`, where the owner publishes while no version is live (PUB-6).
    mapping(bytes32 => bytes32) public ghostRecordType;

    uint256 public calls;
    uint256 public publishedVersions;
    uint256 public deletions;
    uint256 public sealedReleases;
    uint256 public refusedRestores;
    uint256 public recordTypeChanges;
    uint256 public refusedRecordTypeChanges;
    /// Freezes, by `freeze` or `declareSuccessor`, at a block time that cuts to 0 as a `uint40`.
    uint256 public cutTimeFreezes;

    constructor(ProvenanceRegistry registry_, RegistryIndexer indexer_, address owner_, address publisher_) {
        registry = registry_;
        indexer = indexer_;
        owner = owner_;
        owners = [owner_, makeAddr("second owner")];
        publisher = publisher_;
        stranger = makeAddr("stranger");
        jcs = keccak256("RFC8785_JCS");
        recordTypes = [keccak256("PUBLIC_ENTITY"), keccak256("PUBLIC_RELATION")];
        schemas = [keccak256("PUBLIC_ENTITY_V1"), keccak256("PUBLIC_RELATION_V1")];
        for (uint256 i; i < SUBJECT_POOL; ++i) {
            pool[i] = keccak256(abi.encode("pool subject", i));
        }
    }

    modifier syncLogs() {
        ++calls;
        vm.recordLogs();
        _;
        indexer.ingest(vm.getRecordedLogs());
    }

    // ---------------------------------------------------------------------------------------
    // Actions
    // ---------------------------------------------------------------------------------------

    function openRelease(uint256 seed) external syncLogs {
        if (ghostFrozen || registry.openReleaseId() != 0) return;
        IProvenanceRegistry.ReleaseInput memory h;
        h.manifestHash = IProvenanceRegistry.HashRef(uint16(1 + seed % 2), keccak256(abi.encode(seed)), jcs);
        if (seed % 3 == 0) h.arweaveId = keccak256(abi.encode("ar", seed));
        else h.manifestCid = _cid(seed);
        if (seed % 5 == 0) h.rootCid = _cid(seed ^ 1);
        h.label = string(new bytes(seed % 257));
        vm.prank(_writer(seed));
        registry.openRelease(h);
    }

    function publishBatch(uint256 seed, uint8 size) external syncLogs {
        uint32 releaseId = registry.openReleaseId();
        if (ghostFrozen || releaseId == 0) return;
        uint256 n = 1 + size % 6;
        IProvenanceRegistry.RecordInput[] memory batch = new IProvenanceRegistry.RecordInput[](n);
        uint32[SUBJECT_POOL] memory pending;
        for (uint256 i; i < n; ++i) {
            uint256 pick = uint256(keccak256(abi.encode(seed, i))) % SUBJECT_POOL;
            bytes32 subjectId = pool[pick];
            uint32 count = _versionCount(subjectId) + pending[pick];
            pending[pick] += 1;
            batch[i] = _record(subjectId, pick % 2, count, uint256(keccak256(abi.encode(seed, i, "r"))));
        }
        address writer = _writer(seed);
        // A publisher key cannot restore a deleted subject (DEL-6): the batch must revert for
        // it, and the owner publishes it instead.
        if (writer != owner && _touchesDeletedSubject(batch)) {
            vm.prank(writer);
            try registry.publish(releaseId, batch) {
                ghostUnauthorizedWrite = true;
            } catch {}
            // Forge records the logs of the inputs applied before the revert; drop them.
            vm.getRecordedLogs();
            ++refusedRestores;
            writer = owner;
        }
        vm.prank(writer);
        registry.publish(releaseId, batch);
        publishedVersions += n;
        _recordGhosts(batch, releaseId, writer);
    }

    /// The owner gives a subject with no live version another registered record type (PUB-6).
    /// The same input from a publisher key must revert first.
    function setRecordType(uint256 seed) external syncLogs {
        uint32 releaseId = registry.openReleaseId();
        if (ghostFrozen || releaseId == 0) return;
        // The first subject from the seed on that has versions and none live.
        bytes32 subjectId;
        uint32 count;
        for (uint256 i; i < SUBJECT_POOL && count == 0; ++i) {
            bytes32 candidate = pool[(seed % SUBJECT_POOL + i) % SUBJECT_POOL];
            uint32 n = _versionCount(candidate);
            if (n != 0 && registry.subject(candidate).liveVersionCount == 0) (subjectId, count) = (candidate, n);
        }
        if (count == 0) return;
        uint256 typeCount = registry.recordTypeCount();
        bytes32 newType = registry.recordTypeAt(seed % typeCount);
        if (newType == ghostRecordType[subjectId]) newType = registry.recordTypeAt((seed % typeCount + 1) % typeCount);
        // setUp registers two types and registrations are distinct, so the type always changes.
        assertTrue(newType != ghostRecordType[subjectId], "setRecordType picked the same type");

        IProvenanceRegistry.RecordInput[] memory batch = new IProvenanceRegistry.RecordInput[](1);
        batch[0] = _record(subjectId, 0, count, seed);
        batch[0].recordType = newType;
        if (registry.isPublisher(publisher)) {
            vm.prank(publisher);
            try registry.publish(releaseId, batch) {
                ghostUnauthorizedWrite = true;
            } catch (bytes memory reason) {
                // The type check runs before the restore check (DEL-6), so a deleted subject
                // refuses the key with `RecordTypeMismatch` too, and only that error counts.
                assertEq(
                    bytes4(reason), IProvenanceRegistry.RecordTypeMismatch.selector, "key refused for another reason"
                );
            }
            vm.getRecordedLogs();
            ++refusedRecordTypeChanges;
        }
        vm.prank(owner);
        registry.publish(releaseId, batch);
        publishedVersions += 1;
        ++recordTypeChanges;
        _recordGhosts(batch, releaseId, owner);
    }

    /// Records each published version's ghost hashes, and its subject's type, from what was sent.
    function _recordGhosts(IProvenanceRegistry.RecordInput[] memory batch, uint32 releaseId, address writer) internal {
        for (uint256 i; i < batch.length; ++i) {
            IProvenanceRegistry.RecordInput memory r = batch[i];
            uint32 version = r.expectedVersion + 1;
            ghostRecordType[r.subjectId] = r.recordType;
            IProvenanceRegistry.Version memory v = registry.getVersion(r.subjectId, version);
            assertEq(v.publisher, writer);
            ghostLineage[r.subjectId][version] = keccak256(
                abi.encode(v.sequence, releaseId, r.schemaId, r.contentHash, r.effectiveAt, v.publishedAt, writer)
            );
            ghostContent[r.subjectId][version] = keccak256(abi.encode(r.cid, r.arweaveId, r.label));
        }
    }

    function sealRelease(uint256 seed) external syncLogs {
        uint32 releaseId = registry.openReleaseId();
        if (ghostFrozen || releaseId == 0) return;
        uint32 count = registry.getRelease(releaseId).recordCount;
        vm.prank(_writer(seed));
        registry.sealRelease(releaseId, count);
        ++sealedReleases;
    }

    function deleteVersion(uint256 seed) external syncLogs {
        bytes32 subjectId = pool[seed % SUBJECT_POOL];
        uint32 count = _versionCount(subjectId);
        if (count == 0) return;
        uint32 version = uint32(1 + (seed >> 8) % count);
        if (registry.getVersion(subjectId, version).deleted) return;
        vm.prank(owner);
        registry.deleteVersion(subjectId, version, keccak256(abi.encode(seed)));
        ++deletions;
    }

    function deleteVersions(uint256 seed) external syncLogs {
        bytes32 subjectId = pool[seed % SUBJECT_POOL];
        uint32 count = _versionCount(subjectId);
        if (count == 0 || registry.subject(subjectId).liveVersionCount == 0) return;
        // A range that may hold deleted versions; it reverts only when it holds no live one.
        uint32 from = uint32(1 + (seed >> 8) % count);
        uint32 to = uint32(from + (seed >> 16) % (count - from + 1));
        bool anyLive;
        for (uint32 v = from; v <= to && !anyLive; ++v) {
            anyLive = !registry.getVersion(subjectId, v).deleted;
        }
        if (!anyLive) return;
        vm.prank(owner);
        registry.deleteVersions(subjectId, from, to, keccak256(abi.encode(seed)));
        ++deletions;
    }

    function deleteSubject(uint256 seed) external syncLogs {
        bytes32 subjectId = pool[seed % SUBJECT_POOL];
        if (_versionCount(subjectId) == 0 || registry.subject(subjectId).deleted) return;
        vm.prank(owner);
        registry.deleteSubject(subjectId, keccak256(abi.encode(seed)));
        ++deletions;
    }

    function togglePublisher() external syncLogs {
        if (ghostFrozen) return;
        bool authorized = registry.isPublisher(publisher);
        vm.prank(owner);
        registry.setPublisher(publisher, !authorized);
    }

    function rotateOwner() external syncLogs {
        address next = owner == owners[0] ? owners[1] : owners[0];
        vm.prank(owner);
        registry.transferOwnership(next);
        vm.prank(next);
        registry.acceptOwnership();
        owner = next;
        pendingOwner = address(0);
    }

    /// Starts a transfer and leaves it pending across later actions (AUT-2).
    function proposeOwner() external syncLogs {
        address next = owner == owners[0] ? owners[1] : owners[0];
        vm.prank(owner);
        registry.transferOwnership(next);
        pendingOwner = next;
    }

    function acceptPendingOwner() external syncLogs {
        if (pendingOwner == address(0)) return;
        vm.prank(pendingOwner);
        registry.acceptOwnership();
        owner = pendingOwner;
        pendingOwner = address(0);
    }

    function cancelPendingOwner() external syncLogs {
        if (pendingOwner == address(0)) return;
        vm.prank(owner);
        registry.transferOwnership(address(0));
        pendingOwner = address(0);
    }

    function registerNames(uint256 seed) external syncLogs {
        if (ghostFrozen) return;
        string memory n = vm.toString(++nonce);
        vm.startPrank(owner);
        registry.registerRecordType(string(abi.encodePacked("TYPE_", n)));
        registry.registerCanonicalization(string(abi.encodePacked("CANON_", n)), seed % 2 == 0 ? _cid(seed) : bytes(""));
        vm.stopPrank();
    }

    /// Names a successor late in a run, before or after a freeze; the successor is written once.
    function declareSuccessor(uint256 seed) external syncLogs {
        if (ghostSuccessor != address(0) || calls <= 96 || seed % 4 != 3 || registry.openReleaseId() != 0) return;
        address next = address(new ProvenanceRegistry(owner));
        _maybeWarpToACutTime(seed);
        vm.prank(owner);
        registry.declareSuccessor(next);
        ghostSuccessor = next;
        ghostFrozen = true;
    }

    function registerSchema(uint256 seed) external syncLogs {
        if (ghostFrozen) return;
        string memory literal = string(abi.encodePacked("SCHEMA_", vm.toString(++nonce), "_V1"));
        bytes memory doc = seed % 4 == 0 ? abi.encode(seed, literal) : bytes("");
        IProvenanceRegistry.HashRef memory h =
            IProvenanceRegistry.HashRef(1, doc.length == 0 ? keccak256(abi.encode(seed)) : keccak256(doc), jcs);
        bytes memory cid = doc.length == 0 || seed % 3 == 0 ? _cid(seed) : bytes("");
        vm.prank(owner);
        registry.registerSchema(literal, h, cid, doc);
    }

    /// @dev Only late in a run (after 96 calls), so a run spends most of its calls unfrozen
    /// even when the fuzzer feeds a seed of 0, and some runs end frozen.
    function freeze(uint256 seed) external syncLogs {
        if (ghostFrozen || calls <= 96 || seed % 4 != 1 || registry.openReleaseId() != 0) return;
        _maybeWarpToACutTime(seed);
        vm.prank(owner);
        registry.freeze();
        ghostFrozen = true;
    }

    /// @dev For one seed in two, moves the clock to the next multiple of 2^40 seconds, where the
    /// block time cuts to 0 as a `uint40`, before a call that can freeze the registry (AUT-4).
    function _maybeWarpToACutTime(uint256 seed) internal {
        if ((seed >> 2) % 2 != 0) return;
        vm.warp(((block.timestamp >> 40) + 1) << 40);
        if (!ghostFrozen) ++cutTimeFreezes;
    }

    /// @dev Every write by an account without authority, and every write after a freeze that the
    /// specification forbids, must revert.
    function strangerWrites(uint256 seed) external syncLogs {
        bytes32 subjectId = pool[seed % SUBJECT_POOL];
        uint32 releaseId = registry.openReleaseId();
        IProvenanceRegistry.RecordInput[] memory batch = new IProvenanceRegistry.RecordInput[](1);
        batch[0] = _record(subjectId, (seed % SUBJECT_POOL) % 2, _versionCount(subjectId), seed);
        // The real count, so that only the missing authority can make the seal fail.
        uint32 openCount = releaseId == 0 ? 0 : registry.getRelease(releaseId).recordCount;
        bytes[] memory publisherCalls = _publisherCalls(releaseId, batch, openCount);
        bytes[] memory ownerCalls = _ownerCalls(subjectId, seed);

        // A stranger can make no write at all.
        vm.startPrank(stranger);
        _expectFailures(publisherCalls);
        _expectFailures(ownerCalls);
        _expectFailure(address(registry), abi.encodeCall(registry.acceptOwnership, ()));
        vm.stopPrank();

        // A publisher key never deletes, registers, manages keys, freezes or moves ownership.
        vm.startPrank(publisher);
        _expectFailures(ownerCalls);
        _expectFailure(address(registry), abi.encodeCall(registry.acceptOwnership, ()));
        vm.stopPrank();

        // A pending owner has no powers until it accepts (AUT-2).
        if (pendingOwner != address(0)) {
            vm.startPrank(pendingOwner);
            _expectFailures(publisherCalls);
            _expectFailures(ownerCalls);
            vm.stopPrank();
        }

        // After a freeze every write but deletion, transfer and a first successor reverts (AUT-4).
        if (ghostFrozen) {
            vm.startPrank(owner);
            _expectFailures(publisherCalls);
            _expectFailure(address(registry), abi.encodeCall(registry.registerRecordType, ("AFTER_FREEZE")));
            _expectFailure(address(registry), abi.encodeCall(registry.registerCanonicalization, ("AFTER_FREEZE", "")));
            _expectFailure(
                address(registry),
                abi.encodeCall(
                    registry.registerSchema,
                    ("AFTER_FREEZE_V1", IProvenanceRegistry.HashRef(1, keccak256("x"), jcs), _cid(seed), "")
                )
            );
            _expectFailure(address(registry), abi.encodeCall(registry.setPublisher, (stranger, true)));
            _expectFailure(address(registry), abi.encodeCall(registry.freeze, ()));
            vm.stopPrank();
            vm.startPrank(publisher);
            _expectFailures(publisherCalls);
            vm.stopPrank();
        }
        if (ghostSuccessor != address(0)) {
            vm.prank(owner);
            _expectFailure(address(registry), abi.encodeCall(registry.declareSuccessor, (address(registry.owner()))));
        }
    }

    function _publisherCalls(uint32 releaseId, IProvenanceRegistry.RecordInput[] memory batch, uint32 openCount)
        internal
        view
        returns (bytes[] memory c)
    {
        IProvenanceRegistry.ReleaseInput memory h;
        h.manifestHash = IProvenanceRegistry.HashRef(1, keccak256("stranger manifest"), jcs);
        h.manifestCid = _cid(1);
        c = new bytes[](3);
        c[0] = abi.encodeCall(registry.openRelease, (h));
        c[1] = abi.encodeCall(registry.publish, (releaseId, batch));
        c[2] = abi.encodeCall(registry.sealRelease, (releaseId, openCount));
    }

    function _ownerCalls(bytes32 subjectId, uint256 seed) internal view returns (bytes[] memory c) {
        c = new bytes[](11);
        c[0] = abi.encodeCall(registry.registerRecordType, ("STRANGER"));
        c[1] = abi.encodeCall(registry.registerCanonicalization, ("STRANGER", ""));
        c[2] = abi.encodeCall(
            registry.registerSchema,
            ("STRANGER_V1", IProvenanceRegistry.HashRef(1, keccak256("s"), jcs), _cid(seed), "")
        );
        c[3] = abi.encodeCall(registry.deleteVersion, (subjectId, 1, bytes32(0)));
        c[4] = abi.encodeCall(registry.deleteVersions, (subjectId, 1, 1, bytes32(0)));
        c[5] = abi.encodeCall(registry.deleteSubject, (subjectId, bytes32(0)));
        c[6] = abi.encodeCall(registry.setPublisher, (stranger, true));
        c[7] = abi.encodeCall(registry.transferOwnership, (stranger));
        c[8] = abi.encodeCall(registry.freeze, ());
        c[9] = abi.encodeCall(registry.declareSuccessor, (address(registry.owner())));
        c[10] = abi.encodeCall(registry.setPublisher, (publisher, !registry.isPublisher(publisher)));
    }

    function _expectFailures(bytes[] memory calls_) internal {
        for (uint256 i; i < calls_.length; ++i) {
            _expectFailure(address(registry), calls_[i]);
        }
    }

    function _touchesDeletedSubject(IProvenanceRegistry.RecordInput[] memory batch) internal view returns (bool) {
        for (uint256 i; i < batch.length; ++i) {
            try registry.subject(batch[i].subjectId) returns (IProvenanceRegistry.Subject memory s) {
                if (s.deleted) return true;
            } catch {}
        }
        return false;
    }

    // ---------------------------------------------------------------------------------------
    // Helpers
    // ---------------------------------------------------------------------------------------

    function subjectPool() external view returns (bytes32[SUBJECT_POOL] memory) {
        return pool;
    }

    function _expectFailure(address target, bytes memory data) internal {
        (bool ok,) = target.call(data);
        if (ok) ghostUnauthorizedWrite = true;
    }

    function _writer(uint256 seed) internal view returns (address) {
        return seed % 2 == 0 && registry.isPublisher(publisher) ? publisher : owner;
    }

    function _versionCount(bytes32 subjectId) internal view returns (uint32) {
        // subject() reverts for an unknown subject; versionCount is then 0.
        try registry.subject(subjectId) returns (IProvenanceRegistry.Subject memory s) {
            return s.versionCount;
        } catch {
            return 0;
        }
    }

    /// @dev A valid input for `subjectId`, under the subject's own record type once it has one.
    /// The content nonce makes every digest unique, so no version repeats its predecessor (rule
    /// PUB-7). `effectiveAt` spans 1 to 2^40 - 1 (PUB-2), and labels 0 to 256 bytes (PUB-4).
    function _record(bytes32 subjectId, uint256 kind, uint32 expectedVersion, uint256 seed)
        internal
        returns (IProvenanceRegistry.RecordInput memory r)
    {
        bytes32 digest = keccak256(abi.encode("content", ++nonce, seed));
        bytes32 subjectType = ghostRecordType[subjectId];
        r.subjectId = subjectId;
        r.recordType = subjectType != bytes32(0) ? subjectType : recordTypes[kind];
        r.schemaId = schemas[kind];
        r.contentHash = IProvenanceRegistry.HashRef(uint16(1 + seed % 2), digest, jcs);
        r.effectiveAt = uint64(1 + seed % type(uint40).max);
        uint256 location = seed % 3;
        if (location != 1) r.cid = _cid(uint256(digest));
        if (location != 0) r.arweaveId = keccak256(abi.encode("arweave", digest));
        r.label = string(new bytes((seed >> 16) % 257));
        r.expectedVersion = expectedVersion;
    }

    /// @dev A CID of 34 to 64 bytes starting with 0x01 (rule CID-1): half are 36 bytes, the
    /// compact form, and the rest take any allowed length, so both stored forms run (CID-3).
    function _cid(uint256 seed) internal pure returns (bytes memory c) {
        bytes32 a = keccak256(abi.encode(seed));
        if (seed % 2 == 0) return abi.encodePacked(hex"01551220", a);
        uint256 length = 34 + (seed >> 1) % 31;
        c = abi.encodePacked(hex"01", a, keccak256(abi.encode(a)));
        assembly ("memory-safe") {
            mstore(c, length)
        }
    }
}
