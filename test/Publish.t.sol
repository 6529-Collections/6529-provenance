// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.37;

import {Vm} from "forge-std/Test.sol";
import {RegistryFixture} from "./utils/RegistryFixture.sol";
import {IProvenanceRegistry} from "../src/IProvenanceRegistry.sol";

/// @dev Rules PUB-1 to PUB-9 and CID-1 in docs/specification.md.
contract PublishTest is RegistryFixture {
    uint32 internal releaseId;

    function setUp() public override {
        super.setUp();
        releaseId = openRelease();
    }

    function expectPublishRevert(IProvenanceRegistry.RecordInput memory r, bytes memory reason) internal {
        vm.prank(owner);
        vm.expectRevert(reason);
        registry.publish(releaseId, one(r));
    }

    // PUB-8, PUB-9
    function test_Publish_StoresEveryFieldAndEmits() public {
        IProvenanceRegistry.RecordInput memory r = record(SUBJECT_A, "a1", 0);
        r.arweaveId = ARWEAVE_ID;
        r.label = "Vera Molnar and Martin Grasser, Themes and Variations #210";

        IProvenanceRegistry.Version memory expected = IProvenanceRegistry.Version({
            version: 1,
            sequence: 1,
            releaseId: releaseId,
            schemaId: r.schemaId,
            contentHash: r.contentHash,
            effectiveAt: r.effectiveAt,
            publishedAt: uint40(block.timestamp),
            publisher: publisher,
            deleted: false,
            deletionId: 0,
            cid: r.cid,
            arweaveId: r.arweaveId,
            label: r.label
        });
        vm.expectEmit(address(registry));
        emit IProvenanceRegistry.RecordPublished(SUBJECT_A, publicEntity, releaseId, expected);
        vm.prank(publisher);
        registry.publish(releaseId, one(r));

        IProvenanceRegistry.Version memory v = registry.latest(SUBJECT_A);
        assertEq(keccak256(abi.encode(v)), keccak256(abi.encode(expected)));
        IProvenanceRegistry.Subject memory s = registry.subject(SUBJECT_A);
        assertEq(s.recordType, publicEntity);
        assertEq(s.versionCount, 1);
        assertEq(s.firstSequence, 1);
        assertFalse(s.deleted);
        assertEq(registry.sequenceCount(), 1);
        assertEq(registry.subjectCount(), 1);
        assertEq(registry.subjectAt(0), SUBJECT_A);
    }

    // PUB-9: the registry reads a calldata struct one field at a time, so it accepts layouts that
    // a strict ABI decoder refuses. State and `RecordPublished` hold the values the registry read
    // (docs/integrators.md#transaction-input).
    function test_Publish_NonstandardCalldataStoresWhatTheRegistryRead() public {
        // The label's offset word: the selector, the release ID, the array's offset and length and
        // the record's offset come first, then the record's head, where the label is word 9.
        uint256 labelWord = 4 + 32 * 4 + 32 * 9;
        uint256 cidWord = 4 + 32 * 4 + 32 * 7;

        // An offset of 2^255 is negative to the bounds check, which compares signed numbers. The
        // label is then read past the end of the calldata, as empty.
        IProvenanceRegistry.RecordInput memory r = record(SUBJECT_A, "a1", 0);
        r.label = "a label";
        bytes memory data = abi.encodeCall(registry.publish, (releaseId, one(r)));
        _setWord(data, labelWord, uint256(1) << 255);
        assertFalse(_decodesStrictly(data));
        IProvenanceRegistry.Version memory v = _publishRaw(data, SUBJECT_A);
        assertEq(v.label, "");
        assertEq(v.cid, r.cid);

        // An offset that points back at the CID's bytes reads them as the label.
        r = record(SUBJECT_B, "b1", 0);
        r.label = "a label";
        data = abi.encodeCall(registry.publish, (releaseId, one(r)));
        _setWord(data, labelWord, _word(data, cidWord));
        v = _publishRaw(data, SUBJECT_B);
        assertEq(bytes(v.label), r.cid);
    }

    /// @dev Publishes raw calldata as the owner, and checks that the version `RecordPublished`
    /// carries is the stored one.
    function _publishRaw(bytes memory data, bytes32 subjectId) internal returns (IProvenanceRegistry.Version memory v) {
        vm.recordLogs();
        vm.prank(owner);
        (bool ok,) = address(registry).call(data);
        assertTrue(ok, "publish reverted");
        Vm.Log[] memory logs = vm.getRecordedLogs();
        assertEq(logs.length, 1);
        assertEq(logs[0].topics[0], IProvenanceRegistry.RecordPublished.selector);
        assertEq(logs[0].topics[1], subjectId);
        v = registry.latest(subjectId);
        assertEq(keccak256(logs[0].data), keccak256(abi.encode(v)));
    }

    /// @dev Whether Solidity's strict `abi.decode` accepts the arguments of `publish` calldata.
    function _decodesStrictly(bytes memory data) internal view returns (bool ok) {
        bytes memory args = new bytes(data.length - 4);
        for (uint256 i; i < args.length; ++i) {
            args[i] = data[i + 4];
        }
        (ok,) = address(this).staticcall(abi.encodeCall(this.decodePublishArgs, (args)));
    }

    function decodePublishArgs(bytes memory args)
        external
        pure
        returns (uint32, IProvenanceRegistry.RecordInput[] memory)
    {
        return abi.decode(args, (uint32, IProvenanceRegistry.RecordInput[]));
    }

    function _word(bytes memory data, uint256 offset) internal pure returns (uint256 value) {
        assembly ("memory-safe") {
            value := mload(add(add(data, 0x20), offset))
        }
    }

    function _setWord(bytes memory data, uint256 offset, uint256 value) internal pure {
        assembly ("memory-safe") {
            mstore(add(add(data, 0x20), offset), value)
        }
    }

    // PUB-8
    function test_Publish_NumbersVersionsPerSubjectAndSequencesGlobally() public {
        IProvenanceRegistry.RecordInput[] memory batch = new IProvenanceRegistry.RecordInput[](3);
        batch[0] = record(SUBJECT_A, "a1", 0);
        batch[1] = record(SUBJECT_B, "b1", 0);
        batch[2] = record(SUBJECT_A, "a2", 1);
        vm.prank(owner);
        registry.publish(releaseId, batch);

        assertEq(registry.getVersion(SUBJECT_A, 1).sequence, 1);
        assertEq(registry.getVersion(SUBJECT_B, 1).sequence, 2);
        assertEq(registry.getVersion(SUBJECT_A, 2).sequence, 3);
        assertEq(registry.latest(SUBJECT_A).version, 2);
        assertEq(registry.subject(SUBJECT_A).versionCount, 2);
        assertEq(registry.subject(SUBJECT_B).firstSequence, 2);
        assertEq(registry.subjectCount(), 2);
        assertEq(registry.sequenceCount(), 3);
    }

    // PUB-1
    function test_Publish_RevertsOnEmptyBatch() public {
        vm.prank(owner);
        vm.expectRevert(IProvenanceRegistry.EmptyBatch.selector);
        registry.publish(releaseId, new IProvenanceRegistry.RecordInput[](0));
    }

    // PUB-1
    function test_Publish_BatchIsAtomic() public {
        IProvenanceRegistry.RecordInput[] memory batch = new IProvenanceRegistry.RecordInput[](2);
        batch[0] = record(SUBJECT_A, "a1", 0);
        batch[1] = record(bytes32(0), "bad", 0);
        vm.prank(owner);
        vm.expectRevert(IProvenanceRegistry.InvalidSubject.selector);
        registry.publish(releaseId, batch);
        assertEq(registry.subjectCount(), 0);
        assertEq(registry.sequenceCount(), 0);
    }

    // PUB-2
    function test_Publish_RevertsOnZeroSubject() public {
        expectPublishRevert(
            record(bytes32(0), "a1", 0), abi.encodeWithSelector(IProvenanceRegistry.InvalidSubject.selector)
        );
    }

    // PUB-2
    function test_Publish_RevertsOnUnregisteredNames() public {
        IProvenanceRegistry.RecordInput memory r = record(SUBJECT_A, "a1", 0);
        r.recordType = keccak256("NOPE");
        expectPublishRevert(r, abi.encodeWithSelector(IProvenanceRegistry.UnknownRecordType.selector, r.recordType));

        r = record(SUBJECT_A, "a1", 0);
        r.schemaId = keccak256("NOPE_V1");
        expectPublishRevert(r, abi.encodeWithSelector(IProvenanceRegistry.UnknownSchema.selector, r.schemaId));

        r = record(SUBJECT_A, "a1", 0);
        r.contentHash.canonicalizationId = keccak256("NOPE");
        expectPublishRevert(
            r, abi.encodeWithSelector(IProvenanceRegistry.UnknownCanonicalization.selector, keccak256("NOPE"))
        );
    }

    // PUB-2
    function test_Publish_RevertsOnInvalidHash() public {
        IProvenanceRegistry.RecordInput memory r = record(SUBJECT_A, "a1", 0);
        r.contentHash.algorithm = 0;
        expectPublishRevert(
            r, abi.encodeWithSelector(IProvenanceRegistry.InvalidHash.selector, uint16(0), r.contentHash.digest)
        );
        r.contentHash.algorithm = 3;
        expectPublishRevert(
            r, abi.encodeWithSelector(IProvenanceRegistry.InvalidHash.selector, uint16(3), r.contentHash.digest)
        );
        r.contentHash.algorithm = 1;
        r.contentHash.digest = bytes32(0);
        expectPublishRevert(r, abi.encodeWithSelector(IProvenanceRegistry.InvalidHash.selector, uint16(1), bytes32(0)));
    }

    // PUB-2
    function test_Publish_AcceptsSha256() public {
        IProvenanceRegistry.RecordInput memory r = record(SUBJECT_A, "a1", 0);
        r.contentHash.algorithm = 2;
        r.contentHash.digest = sha256("a1");
        publishOne(releaseId, r);
        assertEq(registry.latest(SUBJECT_A).contentHash.algorithm, 2);
    }

    // PUB-2
    function test_Publish_RevertsOnZeroEffectiveAt() public {
        IProvenanceRegistry.RecordInput memory r = record(SUBJECT_A, "a1", 0);
        r.effectiveAt = 0;
        expectPublishRevert(r, abi.encodeWithSelector(IProvenanceRegistry.InvalidEffectiveAt.selector, uint64(0)));
    }

    // PUB-2: `effectiveAt` is at most 2^40 - 1 seconds, so a time in milliseconds reverts.
    function test_Publish_EffectiveAtUpToUint40Max() public {
        IProvenanceRegistry.RecordInput memory r = record(SUBJECT_A, "a1", 0);
        r.effectiveAt = type(uint40).max;
        publishOne(releaseId, r);
        assertEq(registry.latest(SUBJECT_A).effectiveAt, type(uint40).max);

        r = record(SUBJECT_B, "b1", 0);
        r.effectiveAt = uint64(type(uint40).max) + 1;
        expectPublishRevert(r, abi.encodeWithSelector(IProvenanceRegistry.InvalidEffectiveAt.selector, r.effectiveAt));
        // EFFECTIVE_AT in milliseconds.
        r.effectiveAt = EFFECTIVE_AT * 1000;
        expectPublishRevert(r, abi.encodeWithSelector(IProvenanceRegistry.InvalidEffectiveAt.selector, r.effectiveAt));
        r.effectiveAt = type(uint64).max;
        expectPublishRevert(r, abi.encodeWithSelector(IProvenanceRegistry.InvalidEffectiveAt.selector, r.effectiveAt));
    }

    // PUB-2: effectiveAt is asserted, not ordered.
    function test_Publish_AllowsBackdatedEffectiveAt() public {
        publishOne(releaseId, record(SUBJECT_A, "a1", 0));
        IProvenanceRegistry.RecordInput memory r = record(SUBJECT_A, "a2", 1);
        r.effectiveAt = 1;
        publishOne(releaseId, r);
        assertEq(registry.latest(SUBJECT_A).effectiveAt, 1);
    }

    // PUB-3
    function test_Publish_AcceptsIpfsOnlyArweaveOnlyAndBoth() public {
        IProvenanceRegistry.RecordInput memory ipfsOnly = record(SUBJECT_A, "a1", 0);
        IProvenanceRegistry.RecordInput memory arweaveOnly = record(SUBJECT_B, "b1", 0);
        arweaveOnly.cid = "";
        arweaveOnly.arweaveId = ARWEAVE_ID;
        IProvenanceRegistry.RecordInput memory both = record(keccak256("subject C"), "c1", 0);
        both.arweaveId = ARWEAVE_ID;
        publishOne(releaseId, ipfsOnly);
        publishOne(releaseId, arweaveOnly);
        publishOne(releaseId, both);

        assertEq(registry.latest(SUBJECT_A).arweaveId, bytes32(0));
        assertEq(registry.latest(SUBJECT_B).cid.length, 0);
        assertEq(registry.latest(SUBJECT_B).arweaveId, ARWEAVE_ID);
        assertEq(registry.latest(keccak256("subject C")).cid, cidOf("c1"));
        assertEq(registry.latest(keccak256("subject C")).arweaveId, ARWEAVE_ID);
    }

    // PUB-3
    function test_Publish_RevertsWithoutStorageLocation() public {
        IProvenanceRegistry.RecordInput memory r = record(SUBJECT_A, "a1", 0);
        r.cid = "";
        expectPublishRevert(r, abi.encodeWithSelector(IProvenanceRegistry.NoStorageLocation.selector));
    }

    // CID-1
    function test_Publish_RevertsOnMalformedCid() public {
        bytes[4] memory bad = [
            bytes(hex"1220aaaa"), // CIDv0 multihash prefix, too short
            abi.encodePacked(hex"00551220", sha256("x")), // version byte 0
            new bytes(33), // too short
            new bytes(65) // too long
        ];
        bad[3][0] = 0x01;
        for (uint256 i; i < bad.length; ++i) {
            IProvenanceRegistry.RecordInput memory r = record(SUBJECT_A, "a1", 0);
            r.cid = bad[i];
            expectPublishRevert(r, abi.encodeWithSelector(IProvenanceRegistry.InvalidCid.selector, bad[i]));
        }
    }

    // CID-1: the bounds are inclusive.
    function test_Publish_AcceptsCidAtBothLengthBounds() public {
        bytes memory shortest = new bytes(34);
        shortest[0] = 0x01;
        bytes memory longest = new bytes(64);
        longest[0] = 0x01;
        IProvenanceRegistry.RecordInput memory r = record(SUBJECT_A, "a1", 0);
        r.cid = shortest;
        publishOne(releaseId, r);
        r = record(SUBJECT_B, "b1", 0);
        r.cid = longest;
        publishOne(releaseId, r);
        assertEq(registry.latest(SUBJECT_B).cid.length, 64);
    }

    // CID-3: a 36-byte CID is stored as a packed prefix and one word, any other length as bytes,
    // and both read back exactly as published.
    function test_Publish_CidFormsRoundTrip() public {
        bytes[4] memory cids = [
            abi.encodePacked(hex"01701220", keccak256("dag-pb")), // 36 bytes, dag-pb codec
            abi.encodePacked(hex"01551220", keccak256("raw")), // 36 bytes, raw codec
            abi.encodePacked(hex"0155", keccak256("35"), hex"aa"), // 35 bytes
            abi.encodePacked(hex"01551220", keccak256("37"), hex"bb") // 37 bytes
        ];
        for (uint256 i; i < cids.length; ++i) {
            IProvenanceRegistry.RecordInput memory r = record(keccak256(abi.encode("cid form", i)), abi.encode(i), 0);
            r.cid = cids[i];
            publishOne(releaseId, r);
            assertEq(registry.latest(r.subjectId).cid, cids[i]);
        }
    }

    // CID-3, PUB-7: the unchanged check compares CIDs across both storage forms.
    function test_Publish_UnchangedCheckAcrossCidForms() public {
        IProvenanceRegistry.RecordInput memory r = record(SUBJECT_A, "a1", 0);
        publishOne(releaseId, r);
        r.expectedVersion = 1;
        expectPublishRevert(r, abi.encodeWithSelector(IProvenanceRegistry.UnchangedRecord.selector, SUBJECT_A));
        // The same digest under a 37-byte CID is a change of location.
        r.cid = abi.encodePacked(r.cid, hex"00");
        publishOne(releaseId, r);
        r.expectedVersion = 2;
        expectPublishRevert(r, abi.encodeWithSelector(IProvenanceRegistry.UnchangedRecord.selector, SUBJECT_A));
        // Back to a 36-byte CID with another prefix is a change too.
        r.cid = abi.encodePacked(hex"01701220", keccak256("a1"));
        publishOne(releaseId, r);
        // So is the same prefix with another digest: the content now lives under another CID.
        r.expectedVersion = 3;
        r.cid = abi.encodePacked(hex"01701220", keccak256("a1 elsewhere"));
        publishOne(releaseId, r);
        assertEq(registry.subject(SUBJECT_A).versionCount, 4);
    }

    // PUB-4
    function test_Publish_LabelUpTo256Bytes() public {
        IProvenanceRegistry.RecordInput memory r = record(SUBJECT_A, "a1", 0);
        r.label = string(new bytes(256));
        publishOne(releaseId, r);
        assertEq(bytes(registry.latest(SUBJECT_A).label).length, 256);
        r = record(SUBJECT_B, "b1", 0);
        r.label = string(new bytes(257));
        expectPublishRevert(r, abi.encodeWithSelector(IProvenanceRegistry.LabelTooLong.selector, uint256(257)));
    }

    // PUB-4: 256 bytes hold 85 characters of three bytes each in UTF-8, such as Chinese,
    // Japanese, Korean or Thai.
    function test_Publish_LabelOf85ThreeByteCharacters() public {
        bytes memory label;
        for (uint256 i; i < 85; ++i) {
            label = abi.encodePacked(label, unicode"字");
        }
        assertEq(label.length, 255);
        IProvenanceRegistry.RecordInput memory r = record(SUBJECT_A, "a1", 0);
        r.label = string(label);
        publishOne(releaseId, r);
        assertEq(registry.latest(SUBJECT_A).label, string(label));
    }

    // PUB-5
    function test_Publish_RevertsOnVersionMismatch() public {
        expectPublishRevert(
            record(SUBJECT_A, "a1", 1),
            abi.encodeWithSelector(IProvenanceRegistry.VersionMismatch.selector, SUBJECT_A, uint32(1), uint32(0))
        );
        publishOne(releaseId, record(SUBJECT_A, "a1", 0));
        // Replaying the same batch fails instead of adding a version.
        expectPublishRevert(
            record(SUBJECT_A, "a1", 0),
            abi.encodeWithSelector(IProvenanceRegistry.VersionMismatch.selector, SUBJECT_A, uint32(0), uint32(1))
        );
    }

    // PUB-6
    function test_Publish_RevertsOnRecordTypeChange() public {
        publishOne(releaseId, record(SUBJECT_A, "a1", 0));
        IProvenanceRegistry.RecordInput memory r = record(SUBJECT_A, "a2", 1);
        r.recordType = publicRelation;
        expectPublishRevert(
            r,
            abi.encodeWithSelector(
                IProvenanceRegistry.RecordTypeMismatch.selector, SUBJECT_A, publicEntity, publicRelation
            )
        );

        // The error names the subject's own type, not the first one registered.
        IProvenanceRegistry.RecordInput memory b = record(SUBJECT_B, "b1", 0);
        b.recordType = publicRelation;
        publishOne(releaseId, b);
        expectPublishRevert(
            record(SUBJECT_B, "b2", 1),
            abi.encodeWithSelector(
                IProvenanceRegistry.RecordTypeMismatch.selector, SUBJECT_B, publicRelation, publicEntity
            )
        );
    }

    // PUB-6: the owner sets a new record type with a version it publishes while the subject has
    // no live version, whether the subject is deleted or only each of its versions is.
    function test_OwnerSetsRecordTypeWhenNoVersionIsLive() public {
        IProvenanceRegistry.RecordInput[] memory batch = new IProvenanceRegistry.RecordInput[](2);
        batch[0] = record(SUBJECT_A, "a1", 0);
        batch[1] = record(SUBJECT_B, "b1", 0);
        vm.prank(publisher);
        registry.publish(releaseId, batch);
        vm.startPrank(owner);
        uint32 deletionId = registry.deleteSubject(SUBJECT_A, bytes32(0));
        registry.deleteVersion(SUBJECT_B, 1, bytes32(0));
        vm.stopPrank();

        // The same content as the deleted version, under the new type. The event carries the new
        // type in topic 2 and every field of version 2.
        IProvenanceRegistry.RecordInput memory a = record(SUBJECT_A, "a1", 1);
        a.recordType = publicRelation;
        IProvenanceRegistry.Version memory expected = IProvenanceRegistry.Version({
            version: 2,
            sequence: 3,
            releaseId: releaseId,
            schemaId: a.schemaId,
            contentHash: a.contentHash,
            effectiveAt: a.effectiveAt,
            publishedAt: uint40(block.timestamp),
            publisher: owner,
            deleted: false,
            deletionId: 0,
            cid: a.cid,
            arweaveId: bytes32(0),
            label: ""
        });
        vm.expectEmit(address(registry));
        emit IProvenanceRegistry.RecordPublished(SUBJECT_A, publicRelation, releaseId, expected);
        publishOne(releaseId, a);
        assertEq(keccak256(abi.encode(registry.latest(SUBJECT_A))), keccak256(abi.encode(expected)));
        IProvenanceRegistry.Subject memory s = registry.subject(SUBJECT_A);
        assertEq(s.recordType, publicRelation);
        assertFalse(s.deleted);
        assertEq(s.deletionId, deletionId);
        assertEq(s.versionCount, 2);
        assertEq(s.liveVersionCount, 1);
        assertEq(s.firstSequence, 1);
        assertTrue(registry.getVersion(SUBJECT_A, 1).deleted);
        assertEq(registry.current(SUBJECT_A).version, 2);
        assertEq(registry.subjectCount(), 2);

        IProvenanceRegistry.RecordInput memory b = record(SUBJECT_B, "b2", 1);
        b.recordType = publicRelation;
        publishOne(releaseId, b);
        assertEq(registry.subject(SUBJECT_B).recordType, publicRelation);

        // The new type holds while a version is live.
        expectPublishRevert(
            record(SUBJECT_A, "a3", 2),
            abi.encodeWithSelector(
                IProvenanceRegistry.RecordTypeMismatch.selector, SUBJECT_A, publicRelation, publicEntity
            )
        );
    }

    // PUB-6: a publisher key cannot set a new record type, even when no version is live. It can
    // still publish under the subject's own type (DEL-6).
    function test_PublisherCannotSetRecordType() public {
        publishOne(releaseId, record(SUBJECT_A, "a1", 0));
        vm.prank(owner);
        registry.deleteVersion(SUBJECT_A, 1, bytes32(0));

        IProvenanceRegistry.RecordInput memory r = record(SUBJECT_A, "a2", 1);
        r.recordType = publicRelation;
        vm.prank(publisher);
        vm.expectRevert(
            abi.encodeWithSelector(
                IProvenanceRegistry.RecordTypeMismatch.selector, SUBJECT_A, publicEntity, publicRelation
            )
        );
        registry.publish(releaseId, one(r));

        // Over a deleted subject too, where the key cannot restore either.
        vm.prank(owner);
        registry.deleteSubject(SUBJECT_A, bytes32(0));
        vm.prank(publisher);
        vm.expectRevert(
            abi.encodeWithSelector(
                IProvenanceRegistry.RecordTypeMismatch.selector, SUBJECT_A, publicEntity, publicRelation
            )
        );
        registry.publish(releaseId, one(r));
        assertEq(registry.subject(SUBJECT_A).recordType, publicEntity);
        assertEq(registry.subject(SUBJECT_A).versionCount, 1);
    }

    // PUB-6: while any version is live, the owner cannot change the record type either, even
    // when the latest version is deleted.
    function test_OwnerCannotSetRecordTypeWhileAVersionIsLive() public {
        publishOne(releaseId, record(SUBJECT_A, "a1", 0));
        publishOne(releaseId, record(SUBJECT_A, "a2", 1));
        IProvenanceRegistry.RecordInput memory r = record(SUBJECT_A, "a3", 2);
        r.recordType = publicRelation;
        bytes memory mismatch = abi.encodeWithSelector(
            IProvenanceRegistry.RecordTypeMismatch.selector, SUBJECT_A, publicEntity, publicRelation
        );
        expectPublishRevert(r, mismatch);

        vm.prank(owner);
        registry.deleteVersion(SUBJECT_A, 2, bytes32(0));
        expectPublishRevert(r, mismatch);
        assertEq(registry.subject(SUBJECT_A).recordType, publicEntity);
    }

    // PUB-6: in one batch, the owner's version that sets the type makes a version live, so the
    // next input for that subject needs the new type.
    function test_RecordTypeSetEarlierInTheBatchHolds() public {
        publishOne(releaseId, record(SUBJECT_A, "a1", 0));
        vm.prank(owner);
        registry.deleteSubject(SUBJECT_A, bytes32(0));

        IProvenanceRegistry.RecordInput[] memory batch = new IProvenanceRegistry.RecordInput[](2);
        batch[0] = record(SUBJECT_A, "a2", 1);
        batch[0].recordType = publicRelation;
        batch[1] = record(SUBJECT_A, "a3", 2);
        vm.prank(owner);
        vm.expectRevert(
            abi.encodeWithSelector(
                IProvenanceRegistry.RecordTypeMismatch.selector, SUBJECT_A, publicRelation, publicEntity
            )
        );
        registry.publish(releaseId, batch);

        batch[1].recordType = publicRelation;
        vm.prank(owner);
        registry.publish(releaseId, batch);
        assertEq(registry.subject(SUBJECT_A).recordType, publicRelation);
        assertEq(registry.subject(SUBJECT_A).liveVersionCount, 2);
    }

    // PUB-7
    function test_Publish_RevertsOnUnchangedRecord() public {
        IProvenanceRegistry.RecordInput memory r = record(SUBJECT_A, "a1", 0);
        r.label = "Label";
        publishOne(releaseId, r);
        r.expectedVersion = 1;
        expectPublishRevert(r, abi.encodeWithSelector(IProvenanceRegistry.UnchangedRecord.selector, SUBJECT_A));
    }

    // PUB-7: a new `effectiveAt` with every other field unchanged is a new version, so a wrong
    // time can be corrected on its own, earlier or later.
    function test_Publish_NewEffectiveAtAloneIsAccepted() public {
        IProvenanceRegistry.RecordInput memory r = record(SUBJECT_A, "a1", 0);
        r.label = "Label";
        publishOne(releaseId, r);

        r.expectedVersion = 1;
        r.effectiveAt = EFFECTIVE_AT + 1;
        publishOne(releaseId, r);

        r.expectedVersion = 2;
        r.effectiveAt = EFFECTIVE_AT - 1;
        publishOne(releaseId, r);
        assertEq(registry.latest(SUBJECT_A).effectiveAt, EFFECTIVE_AT - 1);

        // The corrected version is now the one an identical input repeats.
        r.expectedVersion = 3;
        expectPublishRevert(r, abi.encodeWithSelector(IProvenanceRegistry.UnchangedRecord.selector, SUBJECT_A));
        assertEq(registry.subject(SUBJECT_A).versionCount, 3);
    }

    // PUB-7: the same content with a new location, label or schema is a new version.
    function test_Publish_SameDigestWithAnyOtherChangeIsAccepted() public {
        IProvenanceRegistry.RecordInput memory r = record(SUBJECT_A, "a1", 0);
        publishOne(releaseId, r);

        r.expectedVersion = 1;
        r.arweaveId = ARWEAVE_ID;
        publishOne(releaseId, r);

        r.expectedVersion = 2;
        r.label = "Added label";
        publishOne(releaseId, r);

        r.expectedVersion = 3;
        r.cid = "";
        publishOne(releaseId, r);

        vm.prank(owner);
        bytes32 v2 = registry.registerSchema("PUBLIC_ENTITY_V2", keccakRef("v2"), cidOf("v2"), "");
        r.expectedVersion = 4;
        r.schemaId = v2;
        publishOne(releaseId, r);

        assertEq(registry.subject(SUBJECT_A).versionCount, 5);
    }

    // PUB-7: a new digest with every other field unchanged is a new version, whether the new
    // digest is numerically above or below the old one.
    function test_Publish_NewDigestAloneIsAccepted() public {
        IProvenanceRegistry.RecordInput memory r = record(SUBJECT_A, "a1", 0);
        r.contentHash.digest = bytes32(uint256(2));
        publishOne(releaseId, r);

        r.expectedVersion = 1;
        r.contentHash.digest = bytes32(uint256(1)); // below the previous digest
        publishOne(releaseId, r);

        r.expectedVersion = 2;
        r.contentHash.digest = bytes32(uint256(3)); // above the previous digest
        publishOne(releaseId, r);

        assertEq(registry.subject(SUBJECT_A).versionCount, 3);
    }

    // PUB-7: republishing the content of a deleted latest version is allowed.
    function test_Publish_SameContentAfterDeletionIsAccepted() public {
        IProvenanceRegistry.RecordInput memory r = record(SUBJECT_A, "a1", 0);
        publishOne(releaseId, r);
        vm.prank(owner);
        registry.deleteVersion(SUBJECT_A, 1, bytes32(0));
        r.expectedVersion = 1;
        publishOne(releaseId, r);
        assertEq(registry.current(SUBJECT_A).version, 2);
    }

    // PUB-7: the `deleted` test in the unchanged check decides on its own. Real deletion also
    // clears the locations, so this test sets only the flag, through storage, to keep the rule
    // enforced if deletion ever stops clearing a compared field.
    function test_Publish_UnchangedCheckHonorsDeletedFlag() public {
        IProvenanceRegistry.RecordInput memory r = record(SUBJECT_A, "a1", 0);
        publishOne(releaseId, r);

        // `_versions` is at slot 10 (`forge inspect ProvenanceRegistry storageLayout`). Word 2 of
        // a version packs effective time (bytes 0-7), publish time (8-12), release (13-16),
        // sequence (17-20) and deleted (21). Word 3 holds the CID's digest.
        bytes32 base = keccak256(abi.encode(uint256(1), keccak256(abi.encode(SUBJECT_A, uint256(10)))));
        bytes32 word = bytes32(uint256(base) + 2);
        vm.store(address(registry), word, vm.load(address(registry), word) | bytes32(uint256(1) << 168));
        assertTrue(registry.getVersion(SUBJECT_A, 1).deleted);
        assertTrue(
            vm.load(address(registry), bytes32(uint256(base) + 3)) != bytes32(0),
            "locations kept, so only the flag differs"
        );

        r.expectedVersion = 1;
        publishOne(releaseId, r);
        assertEq(registry.subject(SUBJECT_A).versionCount, 2);
    }

    // PUB-8
    function test_Publish_RecordsPublisherAndTime() public {
        vm.warp(1_800_000_000);
        vm.prank(publisher);
        registry.publish(releaseId, one(record(SUBJECT_A, "a1", 0)));
        IProvenanceRegistry.Version memory v = registry.latest(SUBJECT_A);
        assertEq(v.publisher, publisher);
        assertEq(v.publishedAt, 1_800_000_000);
        assertEq(v.releaseId, releaseId);
    }

    function test_Publish_RevertsForStranger() public {
        vm.prank(stranger);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.NotPublisher.selector, stranger));
        registry.publish(releaseId, one(record(SUBJECT_A, "a1", 0)));
    }
}
