// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.37;

import {IProvenanceRegistry} from "../../src/IProvenanceRegistry.sol";
import {ProvenanceRegistry} from "../../src/ProvenanceRegistry.sol";
import {RegistryFixture} from "../utils/RegistryFixture.sol";

/// @dev Symbolic proofs, run by Halmos (docs/testing.md#symbolic-proofs). Each `check_`
/// function's arguments are symbolic: Halmos proves the assertions for every value of them, not
/// for a sample. Forge does not run these functions; `forge test` ignores the `check_` prefix.
///
/// Byte strings cannot have a symbolic length, so the CID and literal proofs branch over a fixed
/// set of lengths, and prove every content of each length.
contract RegistrySymbolicTest is RegistryFixture {
    /// @dev The fields of a record input that a symbolic test varies. All static, so Halmos can
    /// take the struct as a symbolic argument.
    struct Fields {
        bytes32 digest;
        bool sha256;
        bool altSchema;
        bool altCanonicalization;
        uint8 cidKind; // 0: no CID, 1: a 36-byte CID, 2: a 34-byte CID
        bytes3 cidHead; // the bytes after the 0x01 version byte; a 34-byte CID uses the first
        bytes32 cidWord;
        bytes32 arweaveId;
        uint8 label; // 0: "", 1: "a", 2: "b"
        uint64 effectiveAt;
    }

    bytes32 internal altSchema;
    bytes32 internal altCanonicalization;

    function setUp() public override {
        super.setUp();
        vm.startPrank(owner);
        altCanonicalization = registry.registerCanonicalization("ALT_CANON", "");
        altSchema = registry.registerSchema("ALT_SCHEMA_V1", keccakRef("alt"), cidOf("alt"), "");
        vm.stopPrank();
    }

    // ---------------------------------------------------------------------------------------
    // Authority: REL-1, REG-1, DEL-1, AUT-2 to AUT-5
    // ---------------------------------------------------------------------------------------

    /// REL-1: no account but the owner and a publisher key opens, fills or seals a release, and
    /// the refused call changes no counter.
    function check_ReleaseWritesNeedAPublisher(address caller, uint8 action) public {
        vm.assume(caller != owner && caller != publisher);
        uint32 releaseId = openRelease();
        bytes memory data;
        if (action == 0) data = abi.encodeCall(registry.openRelease, (header()));
        else if (action == 1) data = abi.encodeCall(registry.publish, (releaseId, one(record(SUBJECT_A, "a", 0))));
        else data = abi.encodeCall(registry.sealRelease, (releaseId, 0));

        (bool ok, bytes4 err) = _call(caller, data);
        assert(!ok && err == IProvenanceRegistry.NotPublisher.selector);
        assert(registry.sequenceCount() == 0 && registry.releaseCount() == 1 && registry.openReleaseId() == 1);
    }

    /// REG-1, DEL-1, AUT-2 to AUT-5: every owner-only write reverts with `NotOwner` for any other
    /// caller, publisher keys and the pending owner included.
    function check_OwnerWritesNeedTheOwner(address caller, address pending, uint8 action) public {
        vm.assume(caller != owner && pending != owner);
        publishInRelease(record(SUBJECT_A, "a", 0));
        vm.prank(owner);
        registry.transferOwnership(pending);

        (bool ok, bytes4 err) = _call(caller, _ownerCall(action));
        assert(!ok && err == IProvenanceRegistry.NotOwner.selector);
        assert(registry.owner() == owner && registry.subject(SUBJECT_A).liveVersionCount == 1);
        assert(!registry.frozen() && registry.schemaCount() == 2);
    }

    /// AUT-4: after a freeze at any block time, by `freeze` or by a first `declareSuccessor`,
    /// `frozen` is true, `frozenAt` is not 0, and every write but deletion, ownership transfer and
    /// a first `declareSuccessor` reverts with `RegistryFrozen`, for the owner and for publisher
    /// keys.
    function check_FreezeStopsEveryOtherWrite(bool asPublisher, uint8 action, uint256 time, bool viaSuccessor) public {
        publishInRelease(record(SUBJECT_A, "a", 0));
        address next = address(new ProvenanceRegistry(owner));
        vm.warp(time);
        vm.prank(owner);
        if (viaSuccessor) registry.declareSuccessor(next);
        else registry.freeze();
        assert(_and(registry.frozen(), registry.frozenAt() != 0));

        address caller = asPublisher && action < 3 ? publisher : owner;
        bytes memory data;
        if (action == 0) data = abi.encodeCall(registry.openRelease, (header()));
        else if (action == 1) data = abi.encodeCall(registry.publish, (1, one(record(SUBJECT_A, "b", 1))));
        else if (action == 2) data = abi.encodeCall(registry.sealRelease, (1, 1));
        else if (action == 3) data = abi.encodeCall(registry.registerRecordType, ("NEW_TYPE"));
        else if (action == 4) data = abi.encodeCall(registry.registerCanonicalization, ("NEW_CANON", ""));
        else if (action == 5) data = abi.encodeCall(registry.registerSchema, ("NEW_V1", keccakRef("n"), cidOf("n"), ""));
        else if (action == 6) data = abi.encodeCall(registry.setPublisher, (stranger, true));
        else data = abi.encodeCall(registry.freeze, ());

        (bool ok, bytes4 err) = _call(caller, data);
        assert(!ok && err == IProvenanceRegistry.RegistryFrozen.selector);
    }

    /// AUT-5: the successor is written once, before or after a freeze, and a declaration freezes
    /// a registry that is not frozen yet without moving an earlier freeze time.
    function check_SuccessorIsWrittenOnce(bool freezeFirst, bool secondToOther) public {
        address first = address(new ProvenanceRegistry(owner));
        address other = address(new ProvenanceRegistry(owner));
        vm.startPrank(owner);
        if (freezeFirst) registry.freeze();
        uint40 frozenAt = registry.frozenAt();
        vm.warp(block.timestamp + 1);
        registry.declareSuccessor(first);
        vm.stopPrank();
        assert(registry.successor() == first && registry.frozen());
        assert(registry.successorDeclaredAt() == block.timestamp);
        assert(_pickBool(freezeFirst, registry.frozenAt() == frozenAt, registry.frozenAt() == block.timestamp));

        (bool ok, bytes4 err) =
            _call(owner, abi.encodeCall(registry.declareSuccessor, (_pickAddress(secondToOther, other, first))));
        assert(!ok && err == IProvenanceRegistry.SuccessorAlreadyDeclared.selector);
        assert(registry.successor() == first);
    }

    /// DEL-1, AUT-2: deletion and ownership transfer still work after a freeze.
    function check_DeletionAndTransferSurviveFreeze(address next) public {
        vm.assume(next != owner && next != address(0));
        publishInRelease(record(SUBJECT_A, "a", 0));
        vm.startPrank(owner);
        registry.freeze();
        registry.deleteVersion(SUBJECT_A, 1, bytes32(0));
        registry.transferOwnership(next);
        vm.stopPrank();
        vm.prank(next);
        registry.acceptOwnership();
        assert(registry.owner() == next && registry.getVersion(SUBJECT_A, 1).deleted);
    }

    /// AUT-2: only the pending owner accepts, a zero pending owner accepts nothing, and an
    /// accepted transfer records the new owner and clears the pending one.
    function check_OnlyThePendingOwnerAccepts(address next, address caller) public {
        vm.assume(next != owner);
        vm.prank(owner);
        registry.transferOwnership(next);

        (bool ok, bytes4 err) = _call(caller, abi.encodeCall(registry.acceptOwnership, ()));
        assert(ok == (caller == next && next != address(0)));
        if (ok) {
            assert(registry.owner() == next && registry.pendingOwner() == address(0));
            assert(registry.ownerCount() == 2 && registry.ownerAt(1).owner == next);
        } else {
            assert(err == IProvenanceRegistry.NotPendingOwner.selector && registry.owner() == owner);
        }
    }

    /// AUT-3: `setPublisher` succeeds exactly when the key is not zero and the call changes it,
    /// and every success is logged.
    function check_SetPublisherChangesOrReverts(address key, bool authorized) public {
        bool before = registry.isPublisher(key);
        uint256 changes = registry.publisherChangeCount();
        (bool ok, bytes4 err) = _call(owner, abi.encodeCall(registry.setPublisher, (key, authorized)));
        assert(ok == (key != address(0) && before != authorized));
        if (ok) {
            assert(registry.isPublisher(key) == authorized && registry.publisherChangeCount() == changes + 1);
            IProvenanceRegistry.PublisherChange memory c = registry.publisherChangeAt(changes);
            assert(c.publisher == key && c.authorized == authorized);
        } else {
            assert(
                err
                    == (key == address(0)
                            ? IProvenanceRegistry.InvalidAddress.selector
                            : IProvenanceRegistry.PublisherUnchanged.selector)
            );
            assert(registry.publisherChangeCount() == changes);
        }
    }

    // ---------------------------------------------------------------------------------------
    // Releases: REL-5, REL-6
    // ---------------------------------------------------------------------------------------

    /// REL-5: `publish` and `sealRelease` accept only the open release's ID.
    function check_OnlyTheOpenReleaseTakesWrites(uint32 releaseId, bool seal) public {
        publishInRelease(record(SUBJECT_A, "a", 0));
        uint32 open = openRelease();
        bytes memory data = seal
            ? abi.encodeCall(registry.sealRelease, (releaseId, 0))
            : abi.encodeCall(registry.publish, (releaseId, one(record(SUBJECT_B, "b", 0))));
        (bool ok, bytes4 err) = _call(owner, data);
        assert(ok == (releaseId == open));
        if (!ok) assert(err == IProvenanceRegistry.ReleaseNotOpen.selector);
    }

    /// REL-6: a release seals only with its exact count, then takes no more versions.
    function check_SealNeedsTheExactCount(uint8 published, uint32 expected) public {
        vm.assume(published <= 3);
        uint32 releaseId = openRelease();
        for (uint8 i; i < published; ++i) {
            publishOne(releaseId, record(bytes32(uint256(i) + 1), "a", 0));
        }
        (bool ok, bytes4 err) = _call(owner, abi.encodeCall(registry.sealRelease, (releaseId, expected)));
        assert(ok == (expected == published));
        if (!ok) {
            assert(err == IProvenanceRegistry.RecordCountMismatch.selector && registry.openReleaseId() == releaseId);
            return;
        }
        IProvenanceRegistry.Release memory r = registry.getRelease(releaseId);
        assert(r.isSealed && r.recordCount == published && registry.openReleaseId() == 0);
        (ok, err) = _call(owner, abi.encodeCall(registry.publish, (releaseId, one(record(SUBJECT_A, "z", 0)))));
        assert(!ok && err == IProvenanceRegistry.ReleaseNotOpen.selector);
    }

    // ---------------------------------------------------------------------------------------
    // Publishing: PUB-2 to PUB-8, CID-1, CID-3
    // ---------------------------------------------------------------------------------------

    /// PUB-2, PUB-3, PUB-8, CID-3: a valid input publishes, and every field reads back exactly as
    /// given, with the version, sequence, release, publisher and time the registry assigns.
    function check_PublishedFieldsReadBackExactly(Fields memory f, bytes32 subjectId, bool asPublisher) public {
        _assumeShape(f);
        vm.assume(subjectId != bytes32(0) && f.digest != bytes32(0) && f.effectiveAt != 0);
        vm.assume(f.effectiveAt <= type(uint40).max);
        vm.assume(f.cidKind != 0 || f.arweaveId != bytes32(0));
        IProvenanceRegistry.RecordInput memory input = _input(f, subjectId, 0);
        address caller = asPublisher ? publisher : owner;

        uint32 releaseId = openRelease();
        vm.prank(caller);
        registry.publish(releaseId, one(input));

        IProvenanceRegistry.Version memory v = registry.getVersion(subjectId, 1);
        assert(v.version == 1 && v.sequence == 1 && v.releaseId == releaseId);
        assert(v.schemaId == input.schemaId && v.effectiveAt == input.effectiveAt);
        assert(v.contentHash.algorithm == input.contentHash.algorithm && v.contentHash.digest == f.digest);
        assert(v.contentHash.canonicalizationId == input.contentHash.canonicalizationId);
        assert(v.publisher == caller && v.publishedAt == block.timestamp && !v.deleted && v.deletionId == 0);
        assert(keccak256(v.cid) == keccak256(input.cid) && v.cid.length == input.cid.length);
        assert(v.arweaveId == f.arweaveId && keccak256(bytes(v.label)) == keccak256(bytes(input.label)));

        IProvenanceRegistry.Subject memory s = registry.subject(subjectId);
        assert(s.recordType == publicEntity && s.versionCount == 1 && s.liveVersionCount == 1);
        assert(registry.subjectCount() == 1 && registry.subjectAt(0) == subjectId);
    }

    /// PUB-2, PUB-3: an input with a zero subject, an unknown hash algorithm, a zero digest, an
    /// `effectiveAt` of zero or above 2^40 - 1, or no location reverts, with the error for the
    /// first check it fails.
    function check_InvalidInputsRevert(Fields memory f, bytes32 subjectId, uint16 algorithm) public {
        _assumeShape(f);
        IProvenanceRegistry.RecordInput memory input = _input(f, subjectId, 0);
        input.contentHash.algorithm = algorithm;
        uint32 releaseId = openRelease();
        (bool ok, bytes4 err) = _call(owner, abi.encodeCall(registry.publish, (releaseId, one(input))));

        bool hashOk = _and(_or(algorithm == 1, algorithm == 2), f.digest != bytes32(0));
        bool located = _or(f.cidKind != 0, f.arweaveId != bytes32(0));
        bool timeOk = _and(f.effectiveAt != 0, f.effectiveAt <= type(uint40).max);
        assert(ok == _and(_and(subjectId != bytes32(0), hashOk), _and(timeOk, located)));
        if (subjectId == bytes32(0)) assert(err == IProvenanceRegistry.InvalidSubject.selector);
        else if (!hashOk) assert(err == IProvenanceRegistry.InvalidHash.selector);
        else if (!timeOk) assert(err == IProvenanceRegistry.InvalidEffectiveAt.selector);
        else if (!located) assert(err == IProvenanceRegistry.NoStorageLocation.selector);
    }

    /// PUB-5: an input publishes only when `expectedVersion` is the subject's version count.
    function check_ExpectedVersionMustMatch(uint32 expectedVersion) public {
        publishInRelease(record(SUBJECT_A, "a", 0));
        publishInRelease(record(SUBJECT_A, "b", 1));
        uint32 releaseId = openRelease();
        IProvenanceRegistry.RecordInput memory input = record(SUBJECT_A, "c", expectedVersion);
        (bool ok, bytes4 err) = _call(owner, abi.encodeCall(registry.publish, (releaseId, one(input))));
        assert(ok == (expectedVersion == 2));
        if (!ok) assert(err == IProvenanceRegistry.VersionMismatch.selector);
    }

    /// PUB-7: a second version reverts with `UnchangedRecord` exactly when it matches the latest
    /// version in schema, algorithm, digest, canonicalization, `effectiveAt`, CID, Arweave ID and
    /// label, and the latest version is not deleted. Proved for every pair of inputs, across both
    /// stored CID forms.
    function check_UnchangedRuleIsExact(Fields memory a, Fields memory b, bool deleteFirst) public {
        _assumeValid(a);
        _assumeValid(b);
        publishInRelease(_input(a, SUBJECT_A, 0));
        if (deleteFirst) {
            vm.prank(owner);
            registry.deleteVersion(SUBJECT_A, 1, bytes32(0));
        }
        uint32 releaseId = openRelease();
        (bool ok, bytes4 err) =
            _call(owner, abi.encodeCall(registry.publish, (releaseId, one(_input(b, SUBJECT_A, 1)))));

        // Computed without branches: each `&&` or `?:` on a symbolic value would split the paths.
        bool headSame = _pickBool(a.cidKind == 1, a.cidHead == b.cidHead, bytes1(a.cidHead) == bytes1(b.cidHead));
        bool sameCid = _and(a.cidKind == b.cidKind, _or(a.cidKind == 0, _and(a.cidWord == b.cidWord, headSame)));
        bool sameHash =
            _and(_and(a.digest == b.digest, a.sha256 == b.sha256), a.altCanonicalization == b.altCanonicalization);
        bool sameRest = _and(
            _and(a.altSchema == b.altSchema, a.arweaveId == b.arweaveId),
            _and(a.label == b.label, a.effectiveAt == b.effectiveAt)
        );
        bool same = _and(_and(!deleteFirst, sameHash), _and(sameRest, sameCid));
        assert(ok == !same);
        assert(_or(ok, err == IProvenanceRegistry.UnchangedRecord.selector));
    }

    /// CID-1, CID-3: a CID publishes exactly when it is 34 to 64 bytes and starts with 0x01, and
    /// reads back byte for byte. Proved for every content of each length from 30 to 66 bytes.
    function check_CidShapeRule(uint8 length, bytes1 first, bytes32 w1, bytes32 w2) public {
        vm.assume(length >= 30 && length <= 66);
        for (uint256 n = 30; n <= 66; ++n) {
            if (n == length) return _checkCidOfLength(n, first, w1, w2);
        }
    }

    // ---------------------------------------------------------------------------------------
    // Registration: REG-2
    // ---------------------------------------------------------------------------------------

    /// REG-2: a literal registers exactly when it is 1 to 128 bytes, each from 0x21 to 0x7E, and
    /// its ID is `keccak256` of its bytes. Proved for every content at the lengths below.
    function check_LiteralRule(uint8 choice, bytes32 w0, bytes32 w1, bytes32 w2, bytes32 w3, bytes32 w4) public {
        uint256 length;
        if (choice == 0) length = 0;
        else if (choice == 1) length = 1;
        else if (choice == 2) length = 2;
        else if (choice == 3) length = 32;
        else if (choice == 4) length = 33;
        else if (choice == 5) length = 128;
        else length = 129;
        bytes memory literal = abi.encodePacked(w0, w1, w2, w3, w4);
        assembly ("memory-safe") {
            mstore(literal, length)
        }
        // Length 13 and 15 could collide with the fixture's registered names; no length here does.
        uint256 bad;
        for (uint256 i; i < length; ++i) {
            bytes1 c = literal[i];
            assembly ("memory-safe") {
                let v := shr(248, c)
                bad := or(bad, or(lt(v, 0x21), gt(v, 0x7e)))
            }
        }
        (bool ok, bytes4 err) = _call(owner, abi.encodeCall(registry.registerRecordType, (string(literal))));
        assert(ok == (length >= 1 && length <= 128 && bad == 0));
        if (ok) {
            assert(registry.recordTypeAt(registry.recordTypeCount() - 1) == keccak256(literal));
            assert(keccak256(bytes(registry.recordType(keccak256(literal)).literal)) == keccak256(literal));
        } else {
            assert(err == IProvenanceRegistry.InvalidLiteral.selector);
        }
    }

    // ---------------------------------------------------------------------------------------
    // Deletion: DEL-2 to DEL-8
    // ---------------------------------------------------------------------------------------

    /// DEL-4: every range that does not lie inside a subject's versions reverts with
    /// `InvalidVersionRange`, for any `uint32` bounds.
    function check_RangeOutsideTheVersionsReverts(uint32 fromVersion, uint32 toVersion) public {
        vm.assume(fromVersion == 0 || fromVersion > toVersion || toVersion > 4);
        _publishFour();
        bytes memory data = abi.encodeCall(registry.deleteVersions, (SUBJECT_A, fromVersion, toVersion, bytes32(0)));
        (bool ok, bytes4 err) = _call(owner, data);
        assert(!ok && err == IProvenanceRegistry.InvalidVersionRange.selector);
    }

    /// DEL-3, DEL-4, DEL-7: over a subject of four versions with any of them already deleted,
    /// `deleteVersions` succeeds exactly for a range inside the versions that holds a live one;
    /// it deletes exactly the live versions in the range, leaves every other version as it was,
    /// keeps the live count right and logs the count it removed. Bounds run from 0 to 5, each
    /// pair its own case, so the registry's loop reads storage at concrete version numbers.
    function check_RangeDeletionIsExact(uint8 mask, uint8 fromChoice, uint8 toChoice) public {
        vm.assume(fromChoice <= 5 && toChoice <= 5);
        for (uint32 f; f <= 5; ++f) {
            for (uint32 t; t <= 5; ++t) {
                if (f == fromChoice && t == toChoice) return _checkRange(mask, f, t);
            }
        }
    }

    function _checkRange(uint8 mask, uint32 fromVersion, uint32 toVersion) internal {
        _publishFour();
        _deleteMask(mask);
        uint32 deletionsBefore = registry.deletionCount();

        (bool ok, bytes4 err) =
            _call(owner, abi.encodeCall(registry.deleteVersions, (SUBJECT_A, fromVersion, toVersion, bytes32("r"))));

        // Expectations are computed without branches, so the paths split only where the
        // registry's own code does.
        bool validRange = _and(_and(fromVersion >= 1, fromVersion <= toVersion), toVersion <= 4);
        uint256 removable;
        for (uint32 v = 1; v <= 4; ++v) {
            removable += _toUint(_and(_and(validRange, _inRange(v, fromVersion, toVersion)), !_masked(mask, v)));
        }
        assert(ok == _and(validRange, removable != 0));
        if (!ok) {
            bytes4 expected = validRange
                ? IProvenanceRegistry.NothingToDelete.selector
                : IProvenanceRegistry.InvalidVersionRange.selector;
            assert(err == expected && registry.deletionCount() == deletionsBefore);
            return;
        }

        uint32 id = registry.deletionCount();
        assert(id == deletionsBefore + 1);
        IProvenanceRegistry.Deletion memory d = registry.deletion(id);
        assert(d.deletedCount == removable && d.fromVersion == fromVersion && d.toVersion == toVersion);
        assert(d.subjectId == SUBJECT_A && !d.wholeSubject && d.reasonDigest == bytes32("r"));

        uint256 live;
        for (uint32 v = 1; v <= 4; ++v) {
            IProvenanceRegistry.Version memory version = registry.getVersion(SUBJECT_A, v);
            bool inRange = _inRange(v, fromVersion, toVersion);
            bool masked = _masked(mask, v);
            assert(version.deleted == _or(masked, inRange));
            assert(_or(!_and(inRange, !masked), version.deletionId == id));
            live += _toUint(!version.deleted);
            bool cleared =
                _and(_and(version.cid.length == 0, version.arweaveId == bytes32(0)), bytes(version.label).length == 0);
            bool intact = keccak256(version.cid) == keccak256(cidOf(abi.encode(v)));
            assert(_pickBool(version.deleted, cleared, intact));
            assert(_and(version.sequence == v, version.contentHash.digest == keccak256(abi.encode(v))));
        }
        assert(registry.subject(SUBJECT_A).liveVersionCount == live);
    }

    /// DEL-5, DEL-6, DEL-7: `deleteSubject` deletes every live version, keeps earlier deletions,
    /// and logs the count; a new version then restores the subject and keeps its deletion ID.
    function check_SubjectDeletionAndRestore(uint8 mask) public {
        _publishFour();
        uint32[5] memory earlier;
        _deleteMask(mask);
        for (uint32 v = 1; v <= 4; ++v) {
            earlier[v] = registry.getVersion(SUBJECT_A, v).deletionId;
        }
        uint32 liveBefore = registry.subject(SUBJECT_A).liveVersionCount;

        vm.prank(owner);
        uint32 id = registry.deleteSubject(SUBJECT_A, bytes32("r"));

        IProvenanceRegistry.Subject memory s = registry.subject(SUBJECT_A);
        assert(s.deleted && s.liveVersionCount == 0 && s.deletionId == id);
        IProvenanceRegistry.Deletion memory d = registry.deletion(id);
        assert(d.wholeSubject && d.deletedCount == liveBefore && d.fromVersion == 1 && d.toVersion == 4);
        for (uint32 v = 1; v <= 4; ++v) {
            IProvenanceRegistry.Version memory version = registry.getVersion(SUBJECT_A, v);
            assert(version.deleted && version.deletionId == (_masked(mask, v) ? earlier[v] : id));
        }
        (bool ok, bytes4 err) = _call(owner, abi.encodeCall(registry.current, (SUBJECT_A)));
        assert(!ok && err == IProvenanceRegistry.SubjectIsDeleted.selector);
        (ok, err) = _call(owner, abi.encodeCall(registry.deleteSubject, (SUBJECT_A, bytes32(0))));
        assert(!ok && err == IProvenanceRegistry.SubjectIsDeleted.selector);

        // A publisher key cannot restore it.
        uint32 release = openRelease();
        (ok, err) = _call(
            publisher, abi.encodeCall(registry.publish, (release, one(record(SUBJECT_A, abi.encode(uint256(1)), 4))))
        );
        assert(!ok && err == IProvenanceRegistry.RestoreNeedsOwner.selector);
        vm.prank(owner);
        registry.sealRelease(release, 0);

        publishInRelease(record(SUBJECT_A, abi.encode(uint256(1)), 4));
        s = registry.subject(SUBJECT_A);
        assert(!s.deleted && s.deletionId == id && s.liveVersionCount == 1 && s.versionCount == 5);
        assert(registry.current(SUBJECT_A).version == 5);
    }

    /// PUB-6: a version with another record type publishes exactly when the owner sends it while
    /// the subject has no live version, whether the subject is deleted as a whole or each of its
    /// versions is. It then sets the subject's type; otherwise it reverts with
    /// `RecordTypeMismatch` and the type stays.
    function check_OnlyTheOwnerSetsARecordTypeWithNoLiveVersion(uint8 mask, bool wholeSubject, bool asPublisher)
        public
    {
        _publishFour();
        _deleteMask(mask);
        if (wholeSubject) {
            vm.prank(owner);
            registry.deleteSubject(SUBJECT_A, bytes32("r"));
        }
        IProvenanceRegistry.RecordInput memory input = record(SUBJECT_A, "retyped", 4);
        input.recordType = publicRelation;
        uint32 releaseId = openRelease();
        (bool ok, bytes4 err) = _call(
            _pickAddress(asPublisher, publisher, owner), abi.encodeCall(registry.publish, (releaseId, one(input)))
        );

        bool noneLive = _or(wholeSubject, mask & 15 == 15);
        assert(ok == _and(!asPublisher, noneLive));
        assert(_or(ok, err == IProvenanceRegistry.RecordTypeMismatch.selector));
        assert(registry.subject(SUBJECT_A).recordType == _pick(ok, publicRelation, publicEntity));
        assert(registry.subject(SUBJECT_A).versionCount == 4 + _toUint(ok));
    }

    /// DEL-8: `current` is the highest version not deleted, and reverts when none is live.
    function check_CurrentIsTheLatestLiveVersion(uint8 mask) public {
        _publishFour();
        _deleteMask(mask);
        uint32 expected;
        for (uint32 v = 1; v <= 4; ++v) {
            if (!_masked(mask, v)) expected = v;
        }
        (bool ok, bytes4 err) = _call(owner, abi.encodeCall(registry.current, (SUBJECT_A)));
        assert(ok == (expected != 0));
        if (ok) assert(registry.current(SUBJECT_A).version == expected);
        else assert(err == IProvenanceRegistry.NoCurrentVersion.selector);
        assert(registry.latest(SUBJECT_A).version == 4);
    }

    /// DEL-9: paging `findCurrent` with any window from 1 to 4 ends at `current`'s answer, and it
    /// reverts as `current` does when no version is live.
    function check_FindCurrentPagesToCurrent(uint8 mask, uint8 window) public {
        vm.assume(window >= 1 && window <= 4);
        _publishFour();
        _deleteMask(mask);
        uint32 expected;
        for (uint32 v = 1; v <= 4; ++v) {
            if (!_masked(mask, v)) expected = v;
        }
        (bool ok, bytes4 err) = _call(owner, abi.encodeCall(registry.findCurrent, (SUBJECT_A, 0, window)));
        if (expected == 0) {
            assert(!ok && err == IProvenanceRegistry.NoCurrentVersion.selector);
            return;
        }
        uint32 from;
        uint32 found;
        for (uint256 i; i < 4; ++i) {
            (uint32 v, uint32 resumeAt) = registry.findCurrent(SUBJECT_A, from, window);
            if (v != 0) {
                found = v;
                break;
            }
            assert(resumeAt != 0);
            from = resumeAt;
        }
        assert(found == expected);
    }

    // ---------------------------------------------------------------------------------------
    // Helpers
    // ---------------------------------------------------------------------------------------

    function _call(address caller, bytes memory data) internal returns (bool ok, bytes4 err) {
        bytes memory ret;
        vm.prank(caller);
        (ok, ret) = address(registry).call(data);
        if (!ok && ret.length >= 4) err = bytes4(ret);
    }

    function _ownerCall(uint8 action) internal view returns (bytes memory) {
        if (action == 0) return abi.encodeCall(registry.registerRecordType, ("NEW_TYPE"));
        if (action == 1) return abi.encodeCall(registry.registerCanonicalization, ("NEW_CANON", ""));
        if (action == 2) return abi.encodeCall(registry.registerSchema, ("NEW_V1", keccakRef("n"), cidOf("n"), ""));
        if (action == 3) return abi.encodeCall(registry.deleteVersion, (SUBJECT_A, 1, bytes32(0)));
        if (action == 4) return abi.encodeCall(registry.deleteVersions, (SUBJECT_A, 1, 1, bytes32(0)));
        if (action == 5) return abi.encodeCall(registry.deleteSubject, (SUBJECT_A, bytes32(0)));
        if (action == 6) return abi.encodeCall(registry.setPublisher, (stranger, true));
        if (action == 7) return abi.encodeCall(registry.transferOwnership, (stranger));
        if (action == 8) return abi.encodeCall(registry.freeze, ());
        return abi.encodeCall(registry.declareSuccessor, (address(this)));
    }

    // Branch-free Boolean helpers. Solidity compiles `&&`, `||` and `?:` to jumps, and Halmos
    // splits the paths at each jump on a symbolic value; these compile to single opcodes.

    function _and(bool a, bool b) internal pure returns (bool r) {
        assembly ("memory-safe") {
            r := and(a, b)
        }
    }

    function _or(bool a, bool b) internal pure returns (bool r) {
        assembly ("memory-safe") {
            r := or(a, b)
        }
    }

    function _toUint(bool a) internal pure returns (uint256 r) {
        assembly ("memory-safe") {
            r := a
        }
    }

    function _pickBool(bool flag, bool whenTrue, bool whenFalse) internal pure returns (bool r) {
        assembly ("memory-safe") {
            r := or(and(flag, whenTrue), and(iszero(flag), whenFalse))
        }
    }

    function _pickAddress(bool flag, address whenTrue, address whenFalse) internal pure returns (address r) {
        assembly ("memory-safe") {
            r := or(mul(flag, whenTrue), mul(iszero(flag), whenFalse))
        }
    }

    function _pick(bool flag, bytes32 whenTrue, bytes32 whenFalse) internal pure returns (bytes32 r) {
        assembly ("memory-safe") {
            r := xor(whenFalse, mul(xor(whenTrue, whenFalse), flag))
        }
    }

    function _inRange(uint32 v, uint32 from, uint32 to) internal pure returns (bool r) {
        assembly ("memory-safe") {
            r := and(iszero(lt(v, from)), iszero(gt(v, to)))
        }
    }

    function _assumeShape(Fields memory f) internal pure {
        vm.assume(f.cidKind <= 2 && f.label <= 2);
    }

    function _assumeValid(Fields memory f) internal pure {
        _assumeShape(f);
        vm.assume(f.digest != bytes32(0) && f.effectiveAt != 0 && f.effectiveAt <= type(uint40).max);
        vm.assume(f.cidKind != 0 || f.arweaveId != bytes32(0));
    }

    function _input(Fields memory f, bytes32 subjectId, uint32 expectedVersion)
        internal
        view
        returns (IProvenanceRegistry.RecordInput memory r)
    {
        r.subjectId = subjectId;
        r.recordType = publicEntity;
        r.schemaId = _pick(f.altSchema, altSchema, entitySchema);
        r.contentHash = IProvenanceRegistry.HashRef({
            algorithm: uint16(1 + _toUint(f.sha256)),
            digest: f.digest,
            canonicalizationId: _pick(f.altCanonicalization, altCanonicalization, jcs)
        });
        r.effectiveAt = f.effectiveAt;
        if (f.cidKind == 1) r.cid = abi.encodePacked(bytes1(0x01), f.cidHead, f.cidWord);
        else if (f.cidKind == 2) r.cid = abi.encodePacked(bytes1(0x01), bytes1(f.cidHead), f.cidWord);
        r.arweaveId = f.arweaveId;
        if (f.label == 1) r.label = "a";
        else if (f.label == 2) r.label = "b";
        r.expectedVersion = expectedVersion;
    }

    function _checkCidOfLength(uint256 length, bytes1 first, bytes32 w1, bytes32 w2) internal {
        bytes memory cid = abi.encodePacked(first, w1, w2, bytes1(0x00));
        assembly ("memory-safe") {
            mstore(cid, length)
        }
        IProvenanceRegistry.RecordInput memory input = record(SUBJECT_A, "a", 0);
        input.cid = cid;
        uint32 releaseId = openRelease();
        (bool ok, bytes4 err) = _call(owner, abi.encodeCall(registry.publish, (releaseId, one(input))));
        assert(ok == (length >= 34 && length <= 64 && first == 0x01));
        if (ok) {
            bytes memory stored = registry.getVersion(SUBJECT_A, 1).cid;
            assert(stored.length == length && keccak256(stored) == keccak256(cid));
        } else {
            assert(err == IProvenanceRegistry.InvalidCid.selector);
        }
    }

    /// @dev Publishes versions 1 to 4 of SUBJECT_A in one release, each with a label and an
    /// Arweave ID so deletion has every field to clear.
    function _publishFour() internal {
        uint32 releaseId = openRelease();
        for (uint32 v = 1; v <= 4; ++v) {
            IProvenanceRegistry.RecordInput memory r = record(SUBJECT_A, abi.encode(v), v - 1);
            r.arweaveId = bytes32(uint256(v));
            r.label = "label";
            publishOne(releaseId, r);
        }
        vm.prank(owner);
        registry.sealRelease(releaseId, 4);
    }

    function _masked(uint8 mask, uint32 version) internal pure returns (bool) {
        return (mask >> (version - 1)) & 1 == 1;
    }

    /// @dev Deletes, one call each, the versions whose bit is set in the low 4 bits of `mask`.
    function _deleteMask(uint8 mask) internal {
        for (uint32 v = 1; v <= 4; ++v) {
            if (_masked(mask, v)) {
                vm.prank(owner);
                registry.deleteVersion(SUBJECT_A, v, bytes32(uint256(v)));
            }
        }
    }
}
