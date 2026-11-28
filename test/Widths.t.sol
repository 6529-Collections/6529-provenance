// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.37;

import {IProvenanceRegistry} from "../src/IProvenanceRegistry.sol";
import {RegistryFixture} from "./utils/RegistryFixture.sol";

/// @dev Positions, deletion IDs and log indexes past 16 bits. Reaching 65,536 entries by real
/// calls would take thousands of transactions, so each test writes a list's length into storage
/// first. The slots are those in test/snapshots/ProvenanceRegistry.storage.json; if the layout
/// moves, `tools/check_snapshots.py` fails first.
contract WidthsTest is RegistryFixture {
    uint256 internal constant PUBLISHER_CHANGES_SLOT = 5;
    uint256 internal constant OWNERS_SLOT = 6;
    uint256 internal constant DELETIONS_SLOT = 7;
    uint256 internal constant SCHEMA_IDS_SLOT = 12;
    uint256 internal constant RECORD_TYPE_IDS_SLOT = 14;
    uint256 internal constant PAST_16_BITS = uint256(type(uint16).max) + 1;

    // The counters word: `_successor` in bytes 0 to 19, then `_sequenceCount` at byte 20,
    // `_releaseCount` at 24 and `_openReleaseId` at 28.
    uint256 internal constant COUNTERS_SLOT = 2;
    uint256 internal constant SEQUENCE_COUNT_BYTE = 20;
    uint256 internal constant RELEASE_COUNT_BYTE = 24;
    // A subject's first word: `versionCount` at byte 4.
    uint256 internal constant SUBJECTS_SLOT = 9;
    uint256 internal constant VERSION_COUNT_BYTE = 4;
    // A version's third word: its `deleted` flag at byte 21.
    uint256 internal constant VERSIONS_SLOT = 10;
    uint256 internal constant DELETED_BYTE = 21;

    function _setLength(uint256 slot, uint256 length) internal {
        vm.store(address(registry), bytes32(slot), bytes32(length));
    }

    function _setUint32(bytes32 slot, uint256 byteOffset, uint32 value) internal {
        uint256 word = uint256(vm.load(address(registry), slot));
        uint256 shift = byteOffset * 8;
        word = (word & ~(uint256(type(uint32).max) << shift)) | (uint256(value) << shift);
        vm.store(address(registry), slot, bytes32(word));
    }

    function _expectFull() internal {
        vm.expectRevert(IProvenanceRegistry.RegistryFull.selector);
    }

    // LIM-1: the release that holds sequence 2^32 - 1 is sealed, the registry still freezes, and
    // no further release opens.
    function test_LastSequenceReleaseCanBeSealed() public {
        _setUint32(bytes32(COUNTERS_SLOT), SEQUENCE_COUNT_BYTE, type(uint32).max - 1);
        uint32 releaseId = openRelease();
        publishOne(releaseId, record(SUBJECT_A, "a1", 0));
        assertEq(registry.getRelease(releaseId).recordCount, 1);
        vm.prank(owner);
        registry.sealRelease(releaseId, 1);
        assertTrue(registry.getRelease(releaseId).isSealed);
        assertEq(registry.getVersion(SUBJECT_A, 1).sequence, type(uint32).max);
        // The partition oracle holds at the last sequence: the release's exclusive end is 2^32.
        _assertReleasesPartitionFrom(registry, releaseId);

        vm.prank(owner);
        _expectFull();
        registry.openRelease(header());
        vm.prank(owner);
        registry.freeze();
    }

    // REL-6, LIM-2: an open release's record count is live and exact past 65,535 records, and the
    // release seals with that count. Publishing 70,000 records would take dozens of transactions,
    // so the test moves the sequence count after one real record.
    function test_OpenReleaseCountPast16Bits() public {
        uint32 releaseId = openRelease();
        publishOne(releaseId, record(SUBJECT_A, "a1", 0));
        // The count is the sequence count + 1 - firstSequence, so pin firstSequence first.
        assertEq(registry.getRelease(releaseId).firstSequence, 1);
        uint32 past = uint32(PAST_16_BITS) + 4464;
        _setUint32(bytes32(COUNTERS_SLOT), SEQUENCE_COUNT_BYTE, past);
        assertEq(registry.getRelease(releaseId).recordCount, past);
        vm.prank(owner);
        registry.sealRelease(releaseId, past);
        assertEq(registry.getRelease(releaseId).recordCount, past);
    }

    // LIM-1: past half the sequence range, a batch that stays under the limit publishes. At 2^31
    // the sum 2^31 + 2 is far under 2^32 - 1 while 2^31 * 2 passes it, so a limit check that
    // multiplied instead of adding would reject this batch.
    function test_PublishPastHalfTheSequenceRange() public {
        uint32 half = uint32(1) << 31;
        _setUint32(bytes32(COUNTERS_SLOT), SEQUENCE_COUNT_BYTE, half);
        uint32 releaseId = openRelease();
        IProvenanceRegistry.RecordInput[] memory two = new IProvenanceRegistry.RecordInput[](2);
        two[0] = record(SUBJECT_A, "a1", 0);
        two[1] = record(SUBJECT_B, "b1", 0);
        vm.prank(owner);
        registry.publish(releaseId, two);
        assertEq(registry.sequenceCount(), half + 2);
    }

    // LIM-1: release IDs past 65,535 are issued in full.
    function test_ReleaseIdsPast16Bits() public {
        _setUint32(bytes32(COUNTERS_SLOT), RELEASE_COUNT_BYTE, uint32(PAST_16_BITS));
        uint32 releaseId = openRelease();
        assertEq(releaseId, uint32(PAST_16_BITS) + 1);
        assertEq(registry.releaseCount(), releaseId);
    }

    // LIM-1: a batch that would pass sequence 2^32 - 1 reverts whole; one that reaches it does not.
    function test_PublishStopsAtTheSequenceLimit() public {
        _setUint32(bytes32(COUNTERS_SLOT), SEQUENCE_COUNT_BYTE, type(uint32).max - 1);
        uint32 releaseId = openRelease();
        IProvenanceRegistry.RecordInput[] memory two = new IProvenanceRegistry.RecordInput[](2);
        two[0] = record(SUBJECT_A, "a1", 0);
        two[1] = record(SUBJECT_B, "b1", 0);
        vm.prank(owner);
        _expectFull();
        registry.publish(releaseId, two);
        publishOne(releaseId, two[0]);
        assertEq(registry.getRelease(releaseId).recordCount, 1);
    }

    // LIM-1: the release count stops at 2^32 - 1.
    function test_OpenReleaseStopsAtTheReleaseLimit() public {
        _setUint32(bytes32(COUNTERS_SLOT), RELEASE_COUNT_BYTE, type(uint32).max);
        vm.prank(owner);
        _expectFull();
        registry.openRelease(header());
    }

    // LIM-1: a subject's version count stops at 2^32 - 1.
    function test_VersionCountStopsAtItsLimit() public {
        publishInRelease(record(SUBJECT_A, "a1", 0));
        bytes32 subjectSlot = keccak256(abi.encode(SUBJECT_A, SUBJECTS_SLOT));
        _setUint32(subjectSlot, VERSION_COUNT_BYTE, type(uint32).max);
        assertEq(registry.subject(SUBJECT_A).versionCount, type(uint32).max);
        uint32 releaseId = openRelease();
        vm.prank(owner);
        _expectFull();
        registry.publish(releaseId, one(record(SUBJECT_A, "a2", type(uint32).max)));
    }

    // REG-6: a schema and a record type registered past position 65,535 are found by their IDs
    // and read back from a version.
    function test_PositionsPast16Bits() public {
        _setLength(SCHEMA_IDS_SLOT, type(uint16).max);
        _setLength(RECORD_TYPE_IDS_SLOT, type(uint16).max);
        vm.startPrank(owner);
        bytes32 schemaId = registry.registerSchema("WIDE_V1", keccakRef("wide"), cidOf("wide"), "");
        bytes32 typeId = registry.registerRecordType("WIDE");
        vm.stopPrank();
        assertEq(registry.schemaCount(), PAST_16_BITS);
        assertEq(registry.schemaAt(type(uint16).max), schemaId);
        assertEq(registry.schema(schemaId).literal, "WIDE_V1");
        assertEq(registry.recordType(typeId).literal, "WIDE");

        IProvenanceRegistry.RecordInput memory r = record(SUBJECT_A, "a1", 0);
        r.schemaId = schemaId;
        r.recordType = typeId;
        publishInRelease(r);
        assertEq(registry.getVersion(SUBJECT_A, 1).schemaId, schemaId);
        assertEq(registry.subject(SUBJECT_A).recordType, typeId);
    }

    // RD-1: a page of versions past version 65,535 reads the versions it names.
    function test_GetVersionsPast16Bits() public {
        publishInRelease(record(SUBJECT_A, "a1", 0));
        // Raise SUBJECT_A's version count to 65,535 (bits 32 to 63 of its subject word), so the
        // next publish writes version 65,536.
        bytes32 word = keccak256(abi.encode(SUBJECT_A, uint256(9)));
        uint256 packed = uint256(vm.load(address(registry), word));
        packed = (packed & ~(uint256(type(uint32).max) << 32)) | (uint256(type(uint16).max) << 32);
        vm.store(address(registry), word, bytes32(packed));
        publishInRelease(record(SUBJECT_A, "a2", type(uint16).max));

        IProvenanceRegistry.Version[] memory page = registry.getVersions(SUBJECT_A, uint32(PAST_16_BITS), 1);
        assertEq(page.length, 1);
        assertEq(page[0].version, PAST_16_BITS);
        assertEq(page[0].contentHash.digest, keccak256("a2"));
    }

    // DEL-7: deletion IDs past 65,535 are issued, stored in the version and counted.
    function test_DeletionIdPast16Bits() public {
        publishInRelease(record(SUBJECT_A, "a1", 0));
        _setLength(DELETIONS_SLOT, type(uint16).max);
        vm.prank(owner);
        uint32 id = registry.deleteVersion(SUBJECT_A, 1, bytes32("r"));
        assertEq(id, PAST_16_BITS);
        assertEq(registry.deletionCount(), PAST_16_BITS);
        assertEq(registry.deletion(id).subjectId, SUBJECT_A);
        assertEq(registry.getVersion(SUBJECT_A, 1).deletionId, PAST_16_BITS);
    }

    // AUT-6: owner and publisher log indexes past 65,535 are emitted in full.
    function test_LogIndexesPast16Bits() public {
        _setLength(OWNERS_SLOT, PAST_16_BITS);
        _setLength(PUBLISHER_CHANGES_SLOT, PAST_16_BITS);
        address next = makeAddr("next owner");
        vm.prank(owner);
        registry.transferOwnership(next);
        vm.expectEmit(address(registry));
        emit IProvenanceRegistry.OwnerChanged(owner, next, PAST_16_BITS, uint40(block.timestamp));
        vm.prank(next);
        registry.acceptOwnership();

        vm.expectEmit(address(registry));
        emit IProvenanceRegistry.PublisherSet(stranger, true, PAST_16_BITS, uint40(block.timestamp));
        vm.prank(next);
        registry.setPublisher(stranger, true);
    }

    // AUT-6, EVT-1: indexes past 2^32 are emitted in full, as storage and the reads hold them.
    function test_LogIndexesPast32Bits() public {
        uint256 past32 = uint256(type(uint32).max) + 1;
        _setLength(OWNERS_SLOT, past32);
        _setLength(PUBLISHER_CHANGES_SLOT, past32);
        address next = makeAddr("next owner");
        vm.prank(owner);
        registry.transferOwnership(next);
        vm.expectEmit(address(registry));
        emit IProvenanceRegistry.OwnerChanged(owner, next, past32, uint40(block.timestamp));
        vm.prank(next);
        registry.acceptOwnership();
        assertEq(registry.ownerCount(), past32 + 1);

        vm.expectEmit(address(registry));
        emit IProvenanceRegistry.PublisherSet(stranger, true, past32, uint40(block.timestamp));
        vm.prank(next);
        registry.setPublisher(stranger, true);
        assertEq(registry.publisherChangeCount(), past32 + 1);
    }

    // DEL-9: one `findCurrent` window reads past 65,535 versions. The test marks versions 2 to
    // 70,000 deleted in storage, above one live version, since publishing them would take
    // thousands of transactions.
    function test_FindCurrentReadsPast16Bits() public {
        publishInRelease(record(SUBJECT_A, "a1", 0));
        uint32 n = 70_000;
        bytes32 subjectSlot = keccak256(abi.encode(SUBJECT_A, SUBJECTS_SLOT));
        _setUint32(subjectSlot, VERSION_COUNT_BYTE, n);
        bytes32 versionsOfA = keccak256(abi.encode(SUBJECT_A, VERSIONS_SLOT));
        for (uint256 v = 2; v <= n; ++v) {
            uint256 base = uint256(keccak256(abi.encode(v, versionsOfA)));
            vm.store(address(registry), bytes32(base + 2), bytes32(uint256(1) << (DELETED_BYTE * 8)));
        }
        (uint32 version, uint32 resumeAt) = registry.findCurrent(SUBJECT_A, 0, type(uint32).max);
        assertEq(version, 1);
        assertEq(resumeAt, 0);
        assertEq(registry.current(SUBJECT_A).version, 1);
    }

    // LIM-2, INV-6: with an open release holding the last sequence, the partition still holds;
    // the next sequence is refused.
    function test_PartitionHoldsWithTheLastSequenceOpen() public {
        _setUint32(bytes32(COUNTERS_SLOT), SEQUENCE_COUNT_BYTE, type(uint32).max - 1);
        uint32 releaseId = openRelease();
        publishOne(releaseId, record(SUBJECT_A, "a1", 0));
        _assertReleasesPartitionFrom(registry, releaseId);
        vm.prank(owner);
        _expectFull();
        registry.publish(releaseId, one(record(SUBJECT_B, "b1", 0)));
    }
}
