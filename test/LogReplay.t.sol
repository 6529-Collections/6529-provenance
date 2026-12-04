// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.37;

import {RegistryFixture} from "./utils/RegistryFixture.sol";
import {RegistryIndexer} from "./utils/RegistryIndexer.sol";
import {IProvenanceRegistry} from "../src/IProvenanceRegistry.sol";
import {ProvenanceRegistry} from "../src/ProvenanceRegistry.sol";

/// @dev Rule EVT-1: the registry can be rebuilt from its logs alone. This scripted history
/// emits every event the registry has; the invariant suite checks the same property over
/// random histories.
contract LogReplayTest is RegistryFixture {
    RegistryIndexer internal indexer;

    function setUp() public override {
        vm.recordLogs();
        super.setUp();
        indexer = new RegistryIndexer(address(registry));
        sync();
    }

    function sync() internal {
        indexer.ingest(vm.getRecordedLogs());
        indexer.assertMatchesRegistry();
    }

    function test_EveryEventReplaysToTheSameState() public {
        vm.startPrank(owner);
        registry.registerCanonicalization("RAW_BYTES_LF", cidOf("spec"));
        bytes memory doc = new bytes(30_000);
        doc[29_999] = 0x7d;
        registry.registerSchema("ONCHAIN_V1", keccakRef(doc), cidOf(doc), doc);
        vm.stopPrank();
        sync();

        IProvenanceRegistry.ReleaseInput memory h = header();
        h.rootCid = cidOf("root");
        h.arweaveId = ARWEAVE_ID;
        vm.prank(publisher);
        uint32 first = registry.openRelease(h);
        IProvenanceRegistry.RecordInput[] memory batch = new IProvenanceRegistry.RecordInput[](3);
        batch[0] = record(SUBJECT_A, "a1", 0);
        batch[0].label = "A";
        batch[0].arweaveId = ARWEAVE_ID;
        batch[1] = record(SUBJECT_B, "b1", 0);
        batch[1].cid = "";
        batch[1].arweaveId = ARWEAVE_ID;
        batch[2] = record(SUBJECT_A, "a2", 1);
        vm.prank(publisher);
        registry.publish(first, batch);
        sync();

        vm.warp(block.timestamp + 1 days);
        vm.prank(publisher);
        registry.sealRelease(first, 3);
        uint32 second = openRelease();
        publishOne(second, record(SUBJECT_B, "b2", 1));
        bytes32 subjectC = keccak256("subject C");
        for (uint32 v; v < 4; ++v) {
            publishOne(second, record(subjectC, abi.encode("c", v), v));
        }
        sync();

        vm.startPrank(owner);
        registry.deleteVersion(SUBJECT_A, 1, keccak256("reason"));
        registry.deleteSubject(SUBJECT_B, keccak256("reason"));
        registry.deleteVersion(subjectC, 2, keccak256("one"));
        registry.deleteVersions(subjectC, 1, 3, keccak256("range"));
        registry.deleteVersions(subjectC, 4, 4, keccak256("last"));
        // Every version is gone, so this whole-subject deletion removes none.
        registry.deleteSubject(subjectC, keccak256("subject"));
        registry.setPublisher(publisher, false);
        registry.sealRelease(second, 5);
        vm.stopPrank();
        sync();

        // The owner restores the deleted subject under another record type (PUB-6).
        IProvenanceRegistry.RecordInput memory b3 = record(SUBJECT_B, "b3", 2);
        b3.recordType = publicRelation;
        publishInRelease(b3);
        sync();

        address next = makeAddr("next owner");
        vm.prank(owner);
        registry.transferOwnership(next);
        sync();
        vm.prank(next);
        registry.acceptOwnership();
        ProvenanceRegistry successorRegistry = new ProvenanceRegistry(next);
        vm.prank(next);
        registry.declareSuccessor(address(successorRegistry));
        sync();

        vm.prank(next);
        registry.deleteVersion(SUBJECT_A, 2, keccak256("after freeze"));
        sync();
    }

    /// @dev Negative control: the comparison fails when state and logs disagree. Storage slot 0
    /// holds the owner.
    function test_IndexerDetectsStateThatLogsDoNotExplain() public {
        vm.store(address(registry), bytes32(0), bytes32(uint256(uint160(stranger))));
        vm.expectRevert();
        indexer.assertMatchesRegistry();
    }
}
