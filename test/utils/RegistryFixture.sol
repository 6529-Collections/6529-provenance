// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.37;

import {RegistryOracles} from "./RegistryOracles.sol";
import {ProvenanceRegistry} from "../../src/ProvenanceRegistry.sol";
import {IProvenanceRegistry} from "../../src/IProvenanceRegistry.sol";

/// @dev Shared setup: a registry owned by `owner`, one authorized `publisher`, and the
/// registrations the Network Museum uses (RFC 8785 JCS, `PUBLIC_ENTITY`, `PUBLIC_ENTITY_V1`).
abstract contract RegistryFixture is RegistryOracles {
    ProvenanceRegistry internal registry;

    address internal owner = makeAddr("owner");
    address internal publisher = makeAddr("publisher");
    address internal stranger = makeAddr("stranger");

    bytes32 internal jcs;
    bytes32 internal publicEntity;
    bytes32 internal publicRelation;
    bytes32 internal entitySchema;

    bytes32 internal constant SUBJECT_A = keccak256("subject A");
    bytes32 internal constant SUBJECT_B = keccak256("subject B");
    bytes32 internal constant ARWEAVE_ID = keccak256("arweave tx");
    uint64 internal constant EFFECTIVE_AT = 1_787_478_417;

    function setUp() public virtual {
        vm.warp(1_790_000_000);
        registry = new ProvenanceRegistry(owner);
        vm.startPrank(owner);
        jcs = registry.registerCanonicalization("RFC8785_JCS", "");
        publicEntity = registry.registerRecordType("PUBLIC_ENTITY");
        publicRelation = registry.registerRecordType("PUBLIC_RELATION");
        entitySchema =
            registry.registerSchema("PUBLIC_ENTITY_V1", keccakRef("schema document"), cidOf("schema document"), "");
        registry.setPublisher(publisher, true);
        vm.stopPrank();
    }

    // ---------------------------------------------------------------------------------------
    // Builders
    // ---------------------------------------------------------------------------------------

    /// @dev A well-formed 36-byte CIDv1 (raw codec, SHA-256 multihash header) for `data`. The
    /// digest bytes are Keccak-256, not SHA-256: the registry checks only a CID's shape, and
    /// calling the SHA-256 precompile here would use up a pending `vm.prank`. The vector tests
    /// in MuseumVectors.t.sol check real CIDs.
    function cidOf(bytes memory data) internal pure returns (bytes memory) {
        return abi.encodePacked(hex"01551220", keccak256(data));
    }

    function keccakRef(bytes memory data) internal view returns (IProvenanceRegistry.HashRef memory) {
        return IProvenanceRegistry.HashRef({algorithm: 1, digest: keccak256(data), canonicalizationId: jcs});
    }

    function header() internal view returns (IProvenanceRegistry.ReleaseInput memory h) {
        h.manifestCid = cidOf("manifest");
        h.manifestHash = keccakRef("manifest");
        h.sourceCommit = bytes20(keccak256("commit"));
        h.label = "Test release";
    }

    function record(bytes32 subjectId, bytes memory content, uint32 expectedVersion)
        internal
        view
        returns (IProvenanceRegistry.RecordInput memory r)
    {
        r.subjectId = subjectId;
        r.recordType = publicEntity;
        r.schemaId = entitySchema;
        r.contentHash = keccakRef(content);
        r.effectiveAt = EFFECTIVE_AT;
        r.cid = cidOf(content);
        r.expectedVersion = expectedVersion;
    }

    function one(IProvenanceRegistry.RecordInput memory r)
        internal
        pure
        returns (IProvenanceRegistry.RecordInput[] memory batch)
    {
        batch = new IProvenanceRegistry.RecordInput[](1);
        batch[0] = r;
    }

    // ---------------------------------------------------------------------------------------
    // Actions as the owner
    // ---------------------------------------------------------------------------------------

    function openRelease() internal returns (uint32 releaseId) {
        vm.prank(owner);
        releaseId = registry.openRelease(header());
    }

    function publishOne(uint32 releaseId, IProvenanceRegistry.RecordInput memory r) internal {
        vm.prank(owner);
        registry.publish(releaseId, one(r));
    }

    /// @dev Opens a release, publishes `r` and seals it.
    function publishInRelease(IProvenanceRegistry.RecordInput memory r) internal returns (uint32 releaseId) {
        releaseId = openRelease();
        publishOne(releaseId, r);
        vm.prank(owner);
        registry.sealRelease(releaseId, 1);
    }
}
