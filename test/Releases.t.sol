// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.37;

import {RegistryFixture} from "./utils/RegistryFixture.sol";
import {IProvenanceRegistry} from "../src/IProvenanceRegistry.sol";

/// @dev Rules REL-1 to REL-7 in docs/specification.md.
contract ReleasesTest is RegistryFixture {
    // REL-1
    function test_OpenRelease_OwnerAndPublisherCanOpen() public {
        vm.prank(publisher);
        uint32 first = registry.openRelease(header());
        vm.prank(publisher);
        registry.sealRelease(first, 0);
        vm.prank(owner);
        uint32 second = registry.openRelease(header());
        assertEq(first, 1);
        assertEq(second, 2);
    }

    // REL-1
    function test_OpenRelease_RevertsForStranger() public {
        vm.prank(stranger);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.NotPublisher.selector, stranger));
        registry.openRelease(header());
    }

    // REL-1
    function test_OpenRelease_RevertsForRevokedPublisher() public {
        vm.prank(owner);
        registry.setPublisher(publisher, false);
        vm.prank(publisher);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.NotPublisher.selector, publisher));
        registry.openRelease(header());
    }

    // REL-2
    function test_OpenRelease_RevertsWhileAnotherIsOpen() public {
        uint32 id = openRelease();
        vm.prank(owner);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.ReleaseStillOpen.selector, id));
        registry.openRelease(header());
    }

    // REL-3
    function test_OpenRelease_AcceptsArweaveOnlyManifest() public {
        IProvenanceRegistry.ReleaseInput memory h = header();
        h.manifestCid = "";
        h.arweaveId = ARWEAVE_ID;
        vm.prank(owner);
        uint32 id = registry.openRelease(h);
        IProvenanceRegistry.Release memory r = registry.getRelease(id);
        assertEq(r.manifestCid.length, 0);
        assertEq(r.arweaveId, ARWEAVE_ID);
    }

    // REL-3
    function test_OpenRelease_RevertsWithoutManifestLocation() public {
        IProvenanceRegistry.ReleaseInput memory h = header();
        h.manifestCid = "";
        vm.prank(owner);
        vm.expectRevert(IProvenanceRegistry.NoStorageLocation.selector);
        registry.openRelease(h);
    }

    // REL-3
    function test_OpenRelease_RevertsOnInvalidManifestHash() public {
        IProvenanceRegistry.ReleaseInput memory h = header();
        h.manifestHash.algorithm = 3;
        vm.prank(owner);
        vm.expectRevert(
            abi.encodeWithSelector(IProvenanceRegistry.InvalidHash.selector, uint16(3), h.manifestHash.digest)
        );
        registry.openRelease(h);

        h = header();
        h.manifestHash.canonicalizationId = keccak256("UNREGISTERED");
        vm.prank(owner);
        vm.expectRevert(
            abi.encodeWithSelector(IProvenanceRegistry.UnknownCanonicalization.selector, keccak256("UNREGISTERED"))
        );
        registry.openRelease(h);
    }

    // REL-3
    function test_OpenRelease_RevertsOnInvalidRootCidAndLongLabel() public {
        IProvenanceRegistry.ReleaseInput memory h = header();
        h.rootCid = hex"1220";
        vm.prank(owner);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.InvalidCid.selector, h.rootCid));
        registry.openRelease(h);

        h = header();
        h.label = string(new bytes(257));
        vm.prank(owner);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.LabelTooLong.selector, uint256(257)));
        registry.openRelease(h);
    }

    // REL-3: a release label of 256 bytes, the limit versions have (PUB-4), is accepted.
    function test_OpenRelease_AcceptsLabelOf256Bytes() public {
        IProvenanceRegistry.ReleaseInput memory h = header();
        h.label = string(new bytes(256));
        vm.prank(owner);
        uint32 releaseId = registry.openRelease(h);
        assertEq(bytes(registry.getRelease(releaseId).label).length, 256);
    }

    // REL-4
    function test_OpenRelease_StoresHeaderAndEmits() public {
        IProvenanceRegistry.ReleaseInput memory h = header();
        h.rootCid = cidOf("root");
        h.arweaveId = ARWEAVE_ID;
        vm.expectEmit(address(registry));
        emit IProvenanceRegistry.ReleaseOpened(1, owner, 1, h, uint40(block.timestamp));
        vm.prank(owner);
        registry.openRelease(h);

        IProvenanceRegistry.Release memory r = registry.getRelease(1);
        assertEq(r.releaseId, 1);
        assertFalse(r.isSealed);
        assertEq(r.openedAt, block.timestamp);
        assertEq(r.sealedAt, 0);
        assertEq(r.firstSequence, 1);
        assertEq(r.recordCount, 0);
        assertEq(r.openedBy, owner);
        assertEq(r.manifestCid, h.manifestCid);
        assertEq(r.manifestHash.algorithm, h.manifestHash.algorithm);
        assertEq(r.manifestHash.digest, h.manifestHash.digest);
        assertEq(r.manifestHash.canonicalizationId, h.manifestHash.canonicalizationId);
        assertEq(r.rootCid, h.rootCid);
        assertEq(r.arweaveId, h.arweaveId);
        assertEq(r.sourceCommit, h.sourceCommit);
        assertEq(r.label, h.label);
        assertEq(registry.openReleaseId(), 1);
        assertEq(registry.releaseCount(), 1);
    }

    // REL-4
    function test_OpenRelease_FirstSequenceFollowsPublishedRecords() public {
        publishInRelease(record(SUBJECT_A, "a1", 0));
        uint32 id = openRelease();
        assertEq(registry.getRelease(id).firstSequence, 2);
    }

    // REL-5
    function test_Publish_RevertsForWrongOrNoRelease() public {
        vm.prank(owner);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.ReleaseNotOpen.selector, uint32(1), uint32(0)));
        registry.publish(1, one(record(SUBJECT_A, "a1", 0)));

        uint32 id = openRelease();
        vm.prank(owner);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.ReleaseNotOpen.selector, uint32(0), id));
        registry.publish(0, one(record(SUBJECT_A, "a1", 0)));
        vm.prank(owner);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.ReleaseNotOpen.selector, id + 1, id));
        registry.publish(id + 1, one(record(SUBJECT_A, "a1", 0)));

        // A sealed release, numbered below the open one, takes no versions and cannot be sealed.
        vm.prank(owner);
        registry.sealRelease(id, 0);
        uint32 next = openRelease();
        vm.prank(owner);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.ReleaseNotOpen.selector, id, next));
        registry.publish(id, one(record(SUBJECT_A, "a1", 0)));
        vm.prank(owner);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.ReleaseNotOpen.selector, id, next));
        registry.sealRelease(id, 0);
    }

    // REL-5, REL-6
    function test_SealRelease_RecordsCountAndClosesRelease() public {
        uint32 id = openRelease();
        IProvenanceRegistry.RecordInput[] memory batch = new IProvenanceRegistry.RecordInput[](2);
        batch[0] = record(SUBJECT_A, "a1", 0);
        batch[1] = record(SUBJECT_B, "b1", 0);
        vm.prank(owner);
        registry.publish(id, batch);
        assertEq(registry.getRelease(id).recordCount, 2);

        vm.warp(block.timestamp + 60);
        vm.expectEmit(address(registry));
        emit IProvenanceRegistry.ReleaseSealed(id, publisher, 2, uint40(block.timestamp));
        vm.prank(publisher);
        registry.sealRelease(id, 2);

        IProvenanceRegistry.Release memory r = registry.getRelease(id);
        assertTrue(r.isSealed);
        assertEq(r.sealedBy, publisher);
        assertEq(r.sealedAt, block.timestamp);
        assertEq(r.recordCount, 2);
        assertEq(registry.openReleaseId(), 0);

        vm.prank(owner);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.ReleaseNotOpen.selector, id, uint32(0)));
        registry.publish(id, one(record(SUBJECT_A, "a2", 1)));
        vm.prank(owner);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.ReleaseNotOpen.selector, id, uint32(0)));
        registry.sealRelease(id, 2);
    }

    // REL-6
    function test_SealRelease_RevertsOnCountMismatch() public {
        uint32 id = openRelease();
        publishOne(id, record(SUBJECT_A, "a1", 0));
        vm.prank(owner);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.RecordCountMismatch.selector, uint32(2), uint32(1)));
        registry.sealRelease(id, 2);
        // A count below the release's is refused too.
        vm.prank(owner);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.RecordCountMismatch.selector, uint32(0), uint32(1)));
        registry.sealRelease(id, 0);
    }

    // REL-6
    function test_SealRelease_EmptyReleaseIsAllowed() public {
        uint32 id = openRelease();
        vm.prank(owner);
        registry.sealRelease(id, 0);
        assertTrue(registry.getRelease(id).isSealed);
    }

    // REL-1
    function test_SealRelease_RevertsForStranger() public {
        uint32 id = openRelease();
        vm.prank(stranger);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.NotPublisher.selector, stranger));
        registry.sealRelease(id, 0);
    }

    // REL-7
    function test_OwnerCanSealAReleaseAPublisherOpened() public {
        vm.prank(publisher);
        uint32 id = registry.openRelease(header());
        vm.prank(owner);
        registry.registerRecordType("ANOTHER_TYPE");
        vm.prank(owner);
        registry.sealRelease(id, 0);
        assertEq(registry.getRelease(id).openedBy, publisher);
    }

    function test_GetRelease_RevertsForUnknownRelease() public {
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.UnknownRelease.selector, uint32(0)));
        registry.getRelease(0);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.UnknownRelease.selector, uint32(1)));
        registry.getRelease(1);
    }
}
