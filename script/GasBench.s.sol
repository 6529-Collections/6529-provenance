// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.37;

import {Script} from "forge-std/Script.sol";
import {ProvenanceRegistry} from "../src/ProvenanceRegistry.sol";
import {IProvenanceRegistry} from "../src/IProvenanceRegistry.sol";

/// @title GasBench
/// @notice Sends the transactions of a realistic release to a local node, one transaction per
/// step, so the receipts give whole-transaction gas: intrinsic cost, calldata and execution.
/// @dev Not a deployment script. tools/gas_bench.py starts Anvil, runs this script and prints
/// the receipts; docs/gas.md records the results.
contract GasBench is Script {
    bytes32 internal jcs;
    bytes32 internal entityType;
    bytes32 internal schemaId;

    function run() external {
        vm.startBroadcast();
        ProvenanceRegistry registry = new ProvenanceRegistry(msg.sender);
        jcs = registry.registerCanonicalization("RFC8785_JCS", "");
        entityType = registry.registerRecordType("PUBLIC_ENTITY");
        IProvenanceRegistry.HashRef memory h = IProvenanceRegistry.HashRef(1, keccak256("schema"), jcs);
        schemaId = registry.registerSchema("PUBLIC_ENTITY_V1", h, cid("schema"), "");

        uint32 releaseId = registry.openRelease(_header());
        // Steps 1 to 4 of the measured release, in docs/gas.md's order.
        registry.publish(releaseId, _batch(1, 0, 0, 0)); // a single new subject
        registry.publish(releaseId, _batch(40, 1000, 0, 55)); // 40 new subjects with labels
        registry.publish(releaseId, _batch(60, 2000, 0, 0)); // 60 new subjects without labels
        registry.publish(releaseId, _batch(60, 2000, 1, 0)); // 60 new versions of those
        registry.sealRelease(releaseId, 161);
        vm.stopBroadcast();
    }

    function cid(bytes memory data) internal pure returns (bytes memory) {
        return abi.encodePacked(hex"01551220", sha256(data));
    }

    function _header() internal view returns (IProvenanceRegistry.ReleaseInput memory r) {
        r.manifestCid = cid("manifest");
        r.manifestHash = IProvenanceRegistry.HashRef(1, keccak256("manifest"), jcs);
        r.sourceCommit = bytes20(keccak256("commit"));
        r.label = "Gas benchmark release";
    }

    function _batch(uint256 n, uint256 first, uint32 expectedVersion, uint256 labelLength)
        internal
        view
        returns (IProvenanceRegistry.RecordInput[] memory batch)
    {
        batch = new IProvenanceRegistry.RecordInput[](n);
        for (uint256 i; i < n; ++i) {
            bytes memory content = abi.encode(first + i, expectedVersion);
            IProvenanceRegistry.RecordInput memory r = batch[i];
            r.subjectId = keccak256(abi.encode("bench subject", first + i));
            r.recordType = entityType;
            r.schemaId = schemaId;
            r.contentHash = IProvenanceRegistry.HashRef(1, keccak256(content), jcs);
            r.effectiveAt = 1_787_478_417;
            r.cid = cid(content);
            bytes memory label = new bytes(labelLength);
            for (uint256 j; j < labelLength; ++j) {
                label[j] = bytes1(uint8(0x41 + (j + i) % 26));
            }
            r.label = string(label);
            r.expectedVersion = expectedVersion;
        }
    }
}
