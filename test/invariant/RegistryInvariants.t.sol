// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.37;

import {IProvenanceRegistry} from "../../src/IProvenanceRegistry.sol";
import {ProvenanceRegistry} from "../../src/ProvenanceRegistry.sol";
import {RegistryIndexer} from "../utils/RegistryIndexer.sol";
import {RegistryHandler} from "./RegistryHandler.sol";
import {RegistryOracles} from "../utils/RegistryOracles.sol";

/// @dev Stateful invariants INV-1 to INV-9 in docs/specification.md, over random histories of
/// releases, batches, deletions, record type changes, key changes, owner rotations, schema
/// registrations and freezes.
contract RegistryInvariantsTest is RegistryOracles {
    ProvenanceRegistry internal registry;
    RegistryIndexer internal indexer;
    RegistryHandler internal handler;

    function setUp() public {
        vm.warp(1_790_000_000);
        vm.recordLogs();
        address owner = makeAddr("owner");
        address publisher = makeAddr("publisher");
        registry = new ProvenanceRegistry(owner);
        vm.startPrank(owner);
        bytes32 jcs = registry.registerCanonicalization("RFC8785_JCS", "");
        registry.registerRecordType("PUBLIC_ENTITY");
        registry.registerRecordType("PUBLIC_RELATION");
        IProvenanceRegistry.HashRef memory h = IProvenanceRegistry.HashRef(1, keccak256("entity schema"), jcs);
        registry.registerSchema("PUBLIC_ENTITY_V1", h, abi.encodePacked(hex"01551220", h.digest), "");
        h.digest = keccak256("relation schema");
        registry.registerSchema("PUBLIC_RELATION_V1", h, abi.encodePacked(hex"01551220", h.digest), "");
        registry.setPublisher(publisher, true);
        vm.stopPrank();

        indexer = new RegistryIndexer(address(registry));
        indexer.ingest(vm.getRecordedLogs());
        handler = new RegistryHandler(registry, indexer, owner, publisher);
        targetContract(address(handler));
    }

    /// INV-1: the logs alone rebuild every read.
    function invariant_LogsRebuildState() public view {
        indexer.assertMatchesRegistry();
    }

    /// INV-2: no account without authority ever changed state.
    function invariant_NoUnauthorizedWrite() public view {
        assertFalse(handler.ghostUnauthorizedWrite());
    }

    /// INV-3: a version's lineage never changes; its content changes only by deletion, which
    /// clears it.
    function invariant_VersionsChangeOnlyByDeletion() public view {
        bytes32[] memory ids = registry.subjects(0, type(uint256).max);
        for (uint256 i; i < ids.length; ++i) {
            IProvenanceRegistry.Version[] memory versions = registry.getVersions(ids[i], 1, type(uint32).max);
            for (uint256 j; j < versions.length; ++j) {
                IProvenanceRegistry.Version memory v = versions[j];
                bytes32 lineage = keccak256(
                    abi.encode(
                        v.sequence, v.releaseId, v.schemaId, v.contentHash, v.effectiveAt, v.publishedAt, v.publisher
                    )
                );
                assertEq(lineage, handler.ghostLineage(ids[i], v.version), "lineage changed");
                if (v.deleted) {
                    assertEq(v.cid.length, 0, "deleted CID");
                    assertEq(v.arweaveId, bytes32(0), "deleted Arweave ID");
                    assertEq(bytes(v.label).length, 0, "deleted label");
                } else {
                    assertEq(
                        keccak256(abi.encode(v.cid, v.arweaveId, v.label)),
                        handler.ghostContent(ids[i], v.version),
                        "content changed"
                    );
                    assertTrue(v.cid.length != 0 || v.arweaveId != bytes32(0), "no location");
                }
            }
        }
    }

    /// INV-4: sequences are 1..sequenceCount, each used exactly once, and the version counts add
    /// up to the sequence count.
    function invariant_SequencesArePermutation() public view {
        uint32 total = registry.sequenceCount();
        bool[] memory seen = new bool[](uint256(total) + 1);
        uint256 sum;
        bytes32[] memory ids = registry.subjects(0, type(uint256).max);
        for (uint256 i; i < ids.length; ++i) {
            IProvenanceRegistry.Version[] memory versions = registry.getVersions(ids[i], 1, type(uint32).max);
            sum += versions.length;
            for (uint256 j; j < versions.length; ++j) {
                uint32 s = versions[j].sequence;
                assertTrue(s >= 1 && s <= total, "sequence out of range");
                assertFalse(seen[s], "sequence reused");
                seen[s] = true;
                assertEq(versions[j].version, j + 1, "version numbering");
            }
        }
        assertEq(sum, total, "version counts");
    }

    /// INV-5: a subject's record type is its first version's until the owner sets another while
    /// no version is live, and a subject appears once in the list.
    function invariant_SubjectsAreStable() public view {
        bytes32[] memory ids = registry.subjects(0, type(uint256).max);
        for (uint256 i; i < ids.length; ++i) {
            assertEq(registry.subject(ids[i]).recordType, handler.ghostRecordType(ids[i]), "record type");
            for (uint256 j = i + 1; j < ids.length; ++j) {
                assertTrue(ids[i] != ids[j], "duplicate subject");
            }
        }
    }

    /// INV-6: releases partition the sequences in order, and only the last release can be open.
    function invariant_ReleasesPartitionSequences() public view {
        _assertReleasesPartitionSequences(registry);
    }

    /// INV-7: a freeze is permanent and leaves no release open. A frozen registry's freeze time
    /// is not 0, also after a freeze at a block time that cuts to 0 as a `uint40` (AUT-4).
    function invariant_FreezeIsPermanent() public view {
        assertEq(registry.successor(), handler.ghostSuccessor(), "successor");
        if (handler.ghostFrozen()) {
            assertTrue(registry.frozen(), "unfrozen");
            assertTrue(registry.frozenAt() != 0, "frozen at 0");
            assertEq(registry.openReleaseId(), 0, "open release after freeze");
        } else {
            assertFalse(registry.frozen(), "frozen without a freeze");
            assertEq(registry.frozenAt(), 0, "freeze time without a freeze");
        }
    }

    /// @dev Guards the handler itself: every action path changes state when its preconditions
    /// hold, so a green campaign is not a campaign of no-ops.
    function test_HandlerPathsReachState() public {
        handler.openRelease(7);
        handler.publishBatch(11, 5);
        handler.publishBatch(12, 5);
        handler.sealRelease(1);
        handler.deleteVersion(3);
        // A range deletion that removes at least one version adds one deletion to the log.
        uint256 deletionsBefore = handler.deletions();
        for (uint256 seed; handler.deletions() == deletionsBefore && seed < 64; ++seed) {
            handler.deleteVersions(seed);
        }
        assertEq(handler.deletions(), deletionsBefore + 1, "deleteVersions reached state");
        indexer.assertMatchesRegistry();
        handler.deleteSubject(4);
        handler.togglePublisher();
        handler.rotateOwner();
        handler.registerSchema(8);
        handler.registerNames(9);
        handler.proposeOwner();
        handler.strangerWrites(5);
        handler.cancelPendingOwner();
        handler.proposeOwner();
        handler.acceptPendingOwner();
        // A batch from the publisher key over a deleted subject is refused; the owner publishes it.
        if (!registry.isPublisher(handler.publisher())) handler.togglePublisher();
        handler.openRelease(13);
        for (uint256 seed; handler.refusedRestores() == 0 && seed < 64; ++seed) {
            handler.deleteSubject(seed);
            handler.publishBatch(seed * 2, 5);
        }
        // A publisher key's attempt to set a record type is refused; the owner sets it (PUB-6).
        if (!registry.isPublisher(handler.publisher())) handler.togglePublisher();
        for (uint256 seed; handler.recordTypeChanges() == 0 && seed < 64; ++seed) {
            handler.deleteSubject(seed);
            handler.setRecordType(seed);
        }
        handler.sealRelease(1);
        handler.strangerWrites(7);
        for (uint256 i; handler.calls() <= 96; ++i) {
            handler.togglePublisher();
        }
        // Seed 1 freezes at a block time that cuts to 0 as a uint40.
        handler.freeze(1);
        assertEq(handler.cutTimeFreezes(), 1);
        assertEq(registry.frozenAt(), 1);
        handler.strangerWrites(6);
        handler.declareSuccessor(3);
        handler.strangerWrites(8);

        assertGt(handler.publishedVersions(), 0);
        assertEq(handler.sealedReleases(), 2);
        assertGt(handler.deletions(), 0);
        assertTrue(handler.ghostFrozen());
        assertGt(handler.refusedRestores(), 0);
        assertGt(handler.recordTypeChanges(), 0);
        assertGt(handler.refusedRecordTypeChanges(), 0);
        assertTrue(handler.ghostSuccessor() != address(0));
        assertFalse(handler.ghostUnauthorizedWrite());
        indexer.assertMatchesRegistry();
    }

    /// INV-9: every subject's live count is its number of versions not deleted; every deleted
    /// version names a deletion that covers it; and the deletion log's counts add up.
    function invariant_DeletionsAreAccounted() public view {
        uint256 removedTotal;
        uint32 n = registry.deletionCount();
        for (uint32 id = 1; id <= n; ++id) {
            removedTotal += registry.deletion(id).deletedCount;
        }
        uint256 deletedTotal;
        bytes32[] memory ids = registry.subjects(0, type(uint256).max);
        for (uint256 i; i < ids.length; ++i) {
            IProvenanceRegistry.Version[] memory versions = registry.getVersions(ids[i], 1, type(uint32).max);
            uint32 live;
            for (uint256 j; j < versions.length; ++j) {
                IProvenanceRegistry.Version memory v = versions[j];
                if (!v.deleted) {
                    ++live;
                    assertEq(v.deletionId, 0, "live version with a deletion");
                    continue;
                }
                ++deletedTotal;
                IProvenanceRegistry.Deletion memory d = registry.deletion(v.deletionId);
                assertEq(d.subjectId, ids[i], "deletion of another subject");
                assertTrue(v.version >= d.fromVersion && v.version <= d.toVersion, "version outside its deletion");
            }
            IProvenanceRegistry.Subject memory s = registry.subject(ids[i]);
            assertEq(s.liveVersionCount, live, "live count");
            if (s.deleted) assertEq(live, 0, "deleted subject with a live version");
        }
        assertEq(deletedTotal, removedTotal, "deleted versions against the log");
    }

    /// INV-8: the owner is always one of the accounts the handler handed ownership to, and the
    /// pending owner is the one it proposed, if any.
    function invariant_OwnerIsTracked() public view {
        assertEq(registry.owner(), handler.owner(), "owner");
        assertEq(registry.pendingOwner(), handler.pendingOwner(), "pending owner");
    }
}
