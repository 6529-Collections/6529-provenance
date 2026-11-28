// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.37;

import {RegistryFixture} from "./utils/RegistryFixture.sol";
import {IProvenanceRegistry} from "../src/IProvenanceRegistry.sol";

/// @dev Rules DEL-1 to DEL-9 in docs/specification.md.
contract DeletionTest is RegistryFixture {
    bytes32 internal constant REASON = keccak256("takedown record");

    function setUp() public override {
        super.setUp();
        uint32 id = openRelease();
        IProvenanceRegistry.RecordInput[] memory batch = new IProvenanceRegistry.RecordInput[](3);
        batch[0] = record(SUBJECT_A, "a1", 0);
        batch[0].arweaveId = ARWEAVE_ID;
        batch[0].label = "First";
        batch[1] = record(SUBJECT_A, "a2", 1);
        batch[1].label = "Second";
        batch[2] = record(SUBJECT_B, "b1", 0);
        vm.prank(owner);
        registry.publish(id, batch);
        vm.prank(owner);
        registry.sealRelease(id, 3);
    }

    /// @dev Publishes `n` more versions of `subjectId`, after the ones it has.
    function publishHistory(bytes32 subjectId, uint32 n) internal {
        uint32 id = openRelease();
        uint32 have = registry.subject(subjectId).versionCount;
        for (uint32 v = have; v < have + n; ++v) {
            publishOne(id, record(subjectId, abi.encode("history", v), v));
        }
        vm.prank(owner);
        registry.sealRelease(id, n);
    }

    // DEL-1
    function test_Delete_OwnerOnly() public {
        vm.startPrank(publisher);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.NotOwner.selector, publisher));
        registry.deleteVersion(SUBJECT_A, 1, REASON);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.NotOwner.selector, publisher));
        registry.deleteVersions(SUBJECT_A, 1, 2, REASON);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.NotOwner.selector, publisher));
        registry.deleteSubject(SUBJECT_A, REASON);
        vm.stopPrank();
    }

    // DEL-2, DEL-7
    function test_DeleteVersion_ClearsContentKeepsLineage() public {
        IProvenanceRegistry.Version memory before = registry.getVersion(SUBJECT_A, 1);
        vm.warp(block.timestamp + 1 days);
        vm.expectEmit(address(registry));
        emit IProvenanceRegistry.VersionsDeleted(SUBJECT_A, 1, 1, 1, 1, REASON, uint40(block.timestamp));
        vm.prank(owner);
        uint32 deletionId = registry.deleteVersion(SUBJECT_A, 1, REASON);
        assertEq(deletionId, 1);

        IProvenanceRegistry.Version memory v = registry.getVersion(SUBJECT_A, 1);
        assertTrue(v.deleted);
        assertEq(v.deletionId, 1);
        assertEq(v.cid.length, 0);
        assertEq(v.arweaveId, bytes32(0));
        assertEq(bytes(v.label).length, 0);
        assertEq(v.contentHash.digest, before.contentHash.digest);
        assertEq(v.contentHash.algorithm, before.contentHash.algorithm);
        assertEq(v.contentHash.canonicalizationId, before.contentHash.canonicalizationId);
        assertEq(v.schemaId, before.schemaId);
        assertEq(v.sequence, before.sequence);
        assertEq(v.releaseId, before.releaseId);
        assertEq(v.publisher, before.publisher);
        assertEq(v.publishedAt, before.publishedAt);
        assertEq(v.effectiveAt, before.effectiveAt);
        // The other version and the subject are untouched; the live count drops by one.
        assertFalse(registry.getVersion(SUBJECT_A, 2).deleted);
        IProvenanceRegistry.Subject memory s = registry.subject(SUBJECT_A);
        assertFalse(s.deleted);
        assertEq(s.liveVersionCount, 1);

        // The deletion log keeps the reason and the time in state.
        IProvenanceRegistry.Deletion memory d = registry.deletion(1);
        assertEq(d.subjectId, SUBJECT_A);
        assertEq(d.reasonDigest, REASON);
        assertEq(d.fromVersion, 1);
        assertEq(d.toVersion, 1);
        assertEq(d.deletedCount, 1);
        assertFalse(d.wholeSubject);
        assertEq(d.deletedAt, block.timestamp);
        assertEq(registry.deletionCount(), 1);
    }

    // DEL-3
    function test_DeleteVersion_RevertsForUnknownOrDeleted() public {
        vm.startPrank(owner);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.UnknownSubject.selector, keccak256("none")));
        registry.deleteVersion(keccak256("none"), 1, REASON);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.UnknownVersion.selector, SUBJECT_A, uint32(0)));
        registry.deleteVersion(SUBJECT_A, 0, REASON);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.UnknownVersion.selector, SUBJECT_A, uint32(3)));
        registry.deleteVersion(SUBJECT_A, 3, REASON);
        registry.deleteVersion(SUBJECT_A, 1, REASON);
        vm.expectRevert(
            abi.encodeWithSelector(IProvenanceRegistry.VersionAlreadyDeleted.selector, SUBJECT_A, uint32(1))
        );
        registry.deleteVersion(SUBJECT_A, 1, REASON);
        vm.stopPrank();
    }

    // DEL-4
    function test_DeleteVersions_DeletesRangeSkippingDeleted() public {
        publishHistory(SUBJECT_B, 4); // SUBJECT_B now has versions 1 to 5.
        vm.startPrank(owner);
        registry.deleteVersion(SUBJECT_B, 3, REASON);
        vm.expectEmit(address(registry));
        emit IProvenanceRegistry.VersionsDeleted(SUBJECT_B, 2, 2, 4, 2, REASON, uint40(block.timestamp));
        uint32 deletionId = registry.deleteVersions(SUBJECT_B, 2, 4, REASON);
        vm.stopPrank();

        assertEq(deletionId, 2);
        assertEq(registry.getVersion(SUBJECT_B, 2).deletionId, 2);
        assertEq(registry.getVersion(SUBJECT_B, 3).deletionId, 1, "an earlier deletion keeps its ID");
        assertEq(registry.getVersion(SUBJECT_B, 4).deletionId, 2);
        assertFalse(registry.getVersion(SUBJECT_B, 1).deleted);
        assertFalse(registry.getVersion(SUBJECT_B, 5).deleted);
        assertEq(registry.subject(SUBJECT_B).liveVersionCount, 2);
        assertEq(registry.deletion(2).deletedCount, 2);
    }

    // DEL-4
    function test_DeleteVersions_RevertsOnBadRangeOrNothingToDelete() public {
        vm.startPrank(owner);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.UnknownSubject.selector, keccak256("none")));
        registry.deleteVersions(keccak256("none"), 1, 1, REASON);
        bytes4 bad = IProvenanceRegistry.InvalidVersionRange.selector;
        vm.expectRevert(abi.encodeWithSelector(bad, SUBJECT_A, uint32(0), uint32(1)));
        registry.deleteVersions(SUBJECT_A, 0, 1, REASON);
        vm.expectRevert(abi.encodeWithSelector(bad, SUBJECT_A, uint32(2), uint32(1)));
        registry.deleteVersions(SUBJECT_A, 2, 1, REASON);
        vm.expectRevert(abi.encodeWithSelector(bad, SUBJECT_A, uint32(1), uint32(3)));
        registry.deleteVersions(SUBJECT_A, 1, 3, REASON);
        registry.deleteVersions(SUBJECT_A, 1, 2, REASON);
        vm.expectRevert(
            abi.encodeWithSelector(IProvenanceRegistry.NothingToDelete.selector, SUBJECT_A, uint32(1), uint32(2))
        );
        registry.deleteVersions(SUBJECT_A, 1, 2, REASON);
        vm.stopPrank();
    }

    // DEL-4: a range can end at the largest version number. A subject cannot reach it by
    // publishing, so the test writes the subject's word directly: `_subjects` is at slot 9, and
    // the word packs record type position (bytes 0-3), version count (4-7), first sequence
    // (8-11), deleted (12), live version count (13-16) and deletion ID (17-20).
    function test_DeleteVersions_RangeEndingAtMaxVersion() public {
        bytes32 word = keccak256(abi.encode(SUBJECT_B, uint256(9)));
        uint256 packed = uint256(vm.load(address(registry), word));
        uint256 max = type(uint32).max;
        packed = (packed & ~(uint256(type(uint32).max) << 32)) | (max << 32); // version count
        packed = (packed & ~(uint256(type(uint32).max) << 104)) | (uint256(2) << 104); // live count
        vm.store(address(registry), word, bytes32(packed));
        assertEq(registry.subject(SUBJECT_B).versionCount, type(uint32).max);

        vm.prank(owner);
        registry.deleteVersions(SUBJECT_B, type(uint32).max - 1, type(uint32).max, REASON);
        assertEq(registry.subject(SUBJECT_B).liveVersionCount, 0);
        assertEq(registry.deletion(1).deletedCount, 2);
        // The deleted flags land on versions 2^32 - 2 and 2^32 - 1, not on truncated numbers.
        assertTrue(_versionDeleted(SUBJECT_B, type(uint32).max));
        assertTrue(_versionDeleted(SUBJECT_B, type(uint32).max - 1));
        assertFalse(_versionDeleted(SUBJECT_B, type(uint16).max));
    }

    /// @dev Reads the `deleted` flag from storage: `_versions` is slot 10, and the flag is byte
    /// 21 of a version's third word (test/snapshots/ProvenanceRegistry.storage.json).
    function _versionDeleted(bytes32 subjectId, uint32 version) internal view returns (bool) {
        bytes32 base = keccak256(abi.encode(uint256(version), keccak256(abi.encode(subjectId, uint256(10)))));
        uint256 word = uint256(vm.load(address(registry), bytes32(uint256(base) + 2)));
        return (word >> (21 * 8)) & 1 == 1;
    }

    // DEL-5
    function test_DeleteSubject_ClearsEveryVersion() public {
        vm.prank(owner);
        registry.deleteVersion(SUBJECT_A, 2, REASON);
        vm.expectEmit(address(registry));
        emit IProvenanceRegistry.SubjectDeleted(SUBJECT_A, 2, 2, 1, REASON, uint40(block.timestamp));
        vm.prank(owner);
        uint32 deletionId = registry.deleteSubject(SUBJECT_A, REASON);

        IProvenanceRegistry.Subject memory s = registry.subject(SUBJECT_A);
        assertTrue(s.deleted);
        assertEq(s.deletionId, deletionId);
        assertEq(s.liveVersionCount, 0);
        for (uint32 i = 1; i <= 2; ++i) {
            IProvenanceRegistry.Version memory v = registry.getVersion(SUBJECT_A, i);
            assertTrue(v.deleted);
            assertEq(v.cid.length, 0);
            assertEq(v.arweaveId, bytes32(0));
            assertEq(bytes(v.label).length, 0);
        }
        assertEq(registry.getVersion(SUBJECT_A, 1).deletionId, 2);
        assertEq(registry.getVersion(SUBJECT_A, 2).deletionId, 1);
        IProvenanceRegistry.Deletion memory d = registry.deletion(2);
        assertTrue(d.wholeSubject);
        assertEq(d.fromVersion, 1);
        assertEq(d.toVersion, 2);
        assertEq(d.deletedCount, 1);
        // The subject keeps its place in the list.
        assertEq(registry.subjectCount(), 2);
        assertEq(registry.subjectAt(0), SUBJECT_A);
        assertFalse(registry.subject(SUBJECT_B).deleted);
    }

    // DEL-5
    function test_DeleteSubject_RevertsForUnknownOrDeleted() public {
        vm.startPrank(owner);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.UnknownSubject.selector, keccak256("none")));
        registry.deleteSubject(keccak256("none"), REASON);
        registry.deleteSubject(SUBJECT_A, REASON);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.SubjectIsDeleted.selector, SUBJECT_A));
        registry.deleteSubject(SUBJECT_A, REASON);
        vm.stopPrank();
    }

    // DEL-5: after every version is deleted in ranges, deleteSubject reads no version, so a
    // history of any length can be marked deleted.
    function test_DeleteSubject_AfterRangesTouchesNoVersion() public {
        publishHistory(SUBJECT_B, 40);
        vm.startPrank(owner);
        registry.deleteVersions(SUBJECT_B, 1, 20, REASON);
        registry.deleteVersions(SUBJECT_B, 21, 41, REASON);
        assertEq(registry.subject(SUBJECT_B).liveVersionCount, 0);

        vm.record();
        registry.deleteSubject(SUBJECT_B, REASON);
        vm.stopPrank();
        (bytes32[] memory reads,) = vm.accesses(address(registry));
        // No read touches any word of any of the 41 versions. `_versions` is at slot 10, and a
        // version has at most 7 words.
        bytes32 subjectBase = keccak256(abi.encode(SUBJECT_B, uint256(10)));
        for (uint256 v = 1; v <= 41; ++v) {
            uint256 base = uint256(keccak256(abi.encode(v, subjectBase)));
            for (uint256 r; r < reads.length; ++r) {
                assertFalse(uint256(reads[r]) >= base && uint256(reads[r]) < base + 7, "read a version");
            }
        }
        assertTrue(registry.subject(SUBJECT_B).deleted);
        assertEq(registry.deletion(3).deletedCount, 0);
    }

    // DEL-6
    function test_PublishRestoresDeletedSubject() public {
        vm.prank(owner);
        uint32 deletionId = registry.deleteSubject(SUBJECT_A, REASON);
        publishInRelease(record(SUBJECT_A, "a3", 2));

        IProvenanceRegistry.Subject memory s = registry.subject(SUBJECT_A);
        assertFalse(s.deleted);
        assertEq(s.versionCount, 3);
        assertEq(s.liveVersionCount, 1);
        assertEq(s.deletionId, deletionId, "the subject keeps its last deletion as history");
        assertEq(registry.current(SUBJECT_A).version, 3);
        assertTrue(registry.getVersion(SUBJECT_A, 1).deleted);
        assertTrue(registry.getVersion(SUBJECT_A, 2).deleted);
    }

    // DEL-6: a publisher key cannot restore a subject the owner deleted, so it cannot undo a
    // takedown, not even by publishing the removed content again.
    function test_PublisherCannotRestoreDeletedSubject() public {
        vm.prank(owner);
        registry.deleteSubject(SUBJECT_A, REASON);
        uint32 id = openRelease();
        IProvenanceRegistry.RecordInput memory again = record(SUBJECT_A, "a2", 2);
        vm.prank(publisher);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.RestoreNeedsOwner.selector, SUBJECT_A, publisher));
        registry.publish(id, one(again));
        assertTrue(registry.subject(SUBJECT_A).deleted);

        // The owner can restore it.
        vm.prank(owner);
        registry.publish(id, one(again));
        assertFalse(registry.subject(SUBJECT_A).deleted);
    }

    // DEL-6: deleting versions without deleting the subject leaves it open to publisher keys.
    function test_PublisherCanPublishOverDeletedVersions() public {
        vm.prank(owner);
        registry.deleteVersions(SUBJECT_A, 1, 2, REASON);
        uint32 id = openRelease();
        vm.prank(publisher);
        registry.publish(id, one(record(SUBJECT_A, "a3", 2)));
        assertEq(registry.current(SUBJECT_A).version, 3);
    }

    // DEL-8
    function test_Current_SkipsDeletedVersions() public {
        assertEq(registry.current(SUBJECT_A).version, 2);
        vm.prank(owner);
        registry.deleteVersion(SUBJECT_A, 2, REASON);
        assertEq(registry.current(SUBJECT_A).version, 1);
        assertEq(registry.latest(SUBJECT_A).version, 2);
        assertTrue(registry.latest(SUBJECT_A).deleted);

        vm.prank(owner);
        registry.deleteVersion(SUBJECT_A, 1, REASON);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.NoCurrentVersion.selector, SUBJECT_A));
        registry.current(SUBJECT_A);
    }

    // DEL-8
    function test_Current_RevertsForDeletedSubject() public {
        vm.prank(owner);
        registry.deleteSubject(SUBJECT_A, REASON);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.SubjectIsDeleted.selector, SUBJECT_A));
        registry.current(SUBJECT_A);
    }

    // DEL-9: `findCurrent` pages down to the same version as `current`, one window at a time.
    function test_FindCurrent_PagesToTheCurrentVersion() public {
        publishInRelease(record(SUBJECT_A, "a3", 2));
        publishInRelease(record(SUBJECT_A, "a4", 3));
        publishInRelease(record(SUBJECT_A, "a5", 4));
        vm.prank(owner);
        registry.deleteVersions(SUBJECT_A, 3, 5, REASON);
        assertEq(registry.current(SUBJECT_A).version, 2);

        (uint32 version, uint32 resumeAt) = registry.findCurrent(SUBJECT_A, 0, 1);
        assertEq(version, 0);
        assertEq(resumeAt, 4);
        (version, resumeAt) = registry.findCurrent(SUBJECT_A, resumeAt, 2);
        assertEq(version, 0);
        assertEq(resumeAt, 2);
        (version, resumeAt) = registry.findCurrent(SUBJECT_A, resumeAt, 1);
        assertEq(version, 2);
        assertEq(resumeAt, 0);

        (version, resumeAt) = registry.findCurrent(SUBJECT_A, 0, type(uint32).max);
        assertEq(version, 2);
        assertEq(resumeAt, 0);
    }

    // DEL-9: a search can start at the latest version by its number as well as by 0.
    function test_FindCurrent_StartsAtTheLatestVersionByNumber() public {
        (uint32 version, uint32 resumeAt) = registry.findCurrent(SUBJECT_A, 2, 1);
        assertEq(version, 2);
        assertEq(resumeAt, 0);
        vm.prank(owner);
        registry.deleteVersion(SUBJECT_A, 2, REASON);
        (version, resumeAt) = registry.findCurrent(SUBJECT_A, 2, 1);
        assertEq(version, 0);
        assertEq(resumeAt, 1);
    }

    // DEL-9: a window of 0 reads nothing and resumes where it started; a start below every live
    // version ends at version 1 with nothing found.
    function test_FindCurrent_EmptyWindowAndNothingBelow() public {
        (uint32 version, uint32 resumeAt) = registry.findCurrent(SUBJECT_A, 0, 0);
        assertEq(version, 0);
        assertEq(resumeAt, 2);

        vm.prank(owner);
        registry.deleteVersion(SUBJECT_A, 1, REASON);
        (version, resumeAt) = registry.findCurrent(SUBJECT_A, 1, 5);
        assertEq(version, 0);
        assertEq(resumeAt, 0);
        (version, resumeAt) = registry.findCurrent(SUBJECT_A, 0, 5);
        assertEq(version, 2);
    }

    // DEL-9: `findCurrent` reverts where `current` does, and for a start past the version count.
    function test_FindCurrent_RevertsAsCurrentDoes() public {
        bytes32 none = keccak256("no such subject");
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.UnknownSubject.selector, none));
        registry.findCurrent(none, 0, 1);

        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.UnknownVersion.selector, SUBJECT_A, uint32(3)));
        registry.findCurrent(SUBJECT_A, 3, 1);

        vm.prank(owner);
        registry.deleteVersions(SUBJECT_A, 1, 2, REASON);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.NoCurrentVersion.selector, SUBJECT_A));
        registry.findCurrent(SUBJECT_A, 0, 10);

        publishInRelease(record(SUBJECT_A, "a3", 2));
        vm.prank(owner);
        registry.deleteSubject(SUBJECT_A, REASON);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.SubjectIsDeleted.selector, SUBJECT_A));
        registry.findCurrent(SUBJECT_A, 0, 10);
    }

    // DEL-1: deletion works after a freeze.
    function test_Delete_WorksAfterFreeze() public {
        vm.startPrank(owner);
        registry.freeze();
        registry.deleteVersion(SUBJECT_A, 1, REASON);
        registry.deleteSubject(SUBJECT_B, REASON);
        vm.stopPrank();
        assertTrue(registry.getVersion(SUBJECT_A, 1).deleted);
        assertTrue(registry.subject(SUBJECT_B).deleted);
    }

    // DEL-7
    function test_Deletion_RevertsForUnknownId() public {
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.UnknownDeletion.selector, uint32(0)));
        registry.deletion(0);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.UnknownDeletion.selector, uint32(1)));
        registry.deletion(1);
    }

    // DEL-2: the CID's digest, the Arweave ID and the label leave state. The CID's 4-byte prefix
    // stays: it names only the CID's version, codec and hash function.
    function test_DeleteVersion_ClearsStorageSlots() public {
        vm.record();
        vm.prank(owner);
        registry.deleteVersion(SUBJECT_A, 1, REASON);
        (, bytes32[] memory writes) = vm.accesses(address(registry));
        // `_versions` is at slot 10; version 1's words start at its mapping slot.
        bytes32 base = keccak256(abi.encode(uint256(1), keccak256(abi.encode(SUBJECT_A, uint256(10)))));
        assertEq(vm.load(address(registry), bytes32(uint256(base) + 3)), bytes32(0), "CID digest");
        assertEq(vm.load(address(registry), bytes32(uint256(base) + 4)), bytes32(0), "Arweave ID");
        assertEq(vm.load(address(registry), bytes32(uint256(base) + 6)), bytes32(0), "label");
        assertGe(writes.length, 4);
    }

    // DEL-2: a CID of another length than 36 bytes is stored as bytes, and deletion clears its
    // length word and its data words.
    function test_DeleteVersion_ClearsLongCidBytes() public {
        IProvenanceRegistry.RecordInput memory r = record(SUBJECT_A, "long cid", 2);
        r.cid = abi.encodePacked(hex"01", keccak256("a"), bytes31(keccak256("b"))); // 64 bytes
        publishInRelease(r);
        bytes32 base = keccak256(abi.encode(uint256(3), keccak256(abi.encode(SUBJECT_A, uint256(10)))));
        bytes32 cidSlot = bytes32(uint256(base) + 5);
        bytes32 data = keccak256(abi.encode(cidSlot));
        assertTrue(vm.load(address(registry), cidSlot) != bytes32(0), "length word before");

        vm.prank(owner);
        registry.deleteVersion(SUBJECT_A, 3, REASON);
        assertEq(vm.load(address(registry), cidSlot), bytes32(0), "length word");
        assertEq(vm.load(address(registry), data), bytes32(0), "first data word");
        assertEq(vm.load(address(registry), bytes32(uint256(data) + 1)), bytes32(0), "second data word");
    }
}
