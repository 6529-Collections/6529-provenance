// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.37;

import {Script} from "forge-std/Script.sol";
import {IProvenanceRegistry} from "../src/IProvenanceRegistry.sol";

interface ISafeExec {
    function nonce() external view returns (uint256);

    function getTransactionHash(
        address to,
        uint256 value,
        bytes calldata data,
        uint8 operation,
        uint256 safeTxGas,
        uint256 baseGas,
        uint256 gasPrice,
        address gasToken,
        address refundReceiver,
        uint256 _nonce
    ) external view returns (bytes32);

    function execTransaction(
        address to,
        uint256 value,
        bytes calldata data,
        uint8 operation,
        uint256 safeTxGas,
        uint256 baseGas,
        uint256 gasPrice,
        address gasToken,
        address payable refundReceiver,
        bytes memory signatures
    ) external payable returns (bool success);
}

/// @notice Builds the two Safe batches for the Sepolia test deployment from the real 6529
/// Network Museum vectors in test/fixtures, as `multiSend` calldata for the Safe to delegatecall
/// into MultiSendCallOnly. `batch`, `registrations`, `release` and `safeTxHash` do not broadcast;
/// only `exec` sends. It reproduces the batches of the Sepolia test registry (docs/deployments.md):
/// a change to what it builds no longer matches that registry's release.
contract SepoliaBatches is Script {
    address internal constant MULTI_SEND_CALL_ONLY = 0x9641d764fc13c8B624c04430C7356C1C7C8102e2;
    uint8 internal constant DELEGATECALL = 1;
    string internal json;

    /// `which` 0 is the registrations batch, 1 the release batch.
    function batch(address registry, uint8 which, uint32 releaseId) public returns (bytes memory) {
        return which == 0 ? registrations(registry) : release(registry, releaseId);
    }

    /// The hash the Safe owners sign for batch `which` at the Safe's current nonce.
    function safeTxHash(address safe, address registry, uint8 which, uint32 releaseId) external returns (bytes32) {
        return _hash(ISafeExec(safe), batch(registry, which, releaseId));
    }

    function _hash(ISafeExec safe, bytes memory data) internal view returns (bytes32) {
        uint256 n = safe.nonce();
        return safe.getTransactionHash(MULTI_SEND_CALL_ONLY, 0, data, DELEGATECALL, 0, 0, 0, address(0), address(0), n);
    }

    /// Executes batch `which` through the Safe with the owners' signatures, sorted by owner.
    function exec(address safe, address registry, uint8 which, uint32 releaseId, bytes calldata signatures) external {
        bytes memory data = batch(registry, which, releaseId);
        vm.startBroadcast();
        bool ok = ISafeExec(safe)
            .execTransaction(
                MULTI_SEND_CALL_ONLY, 0, data, DELEGATECALL, 0, 0, 0, address(0), payable(address(0)), signatures
            );
        vm.stopBroadcast();
        require(ok, "Safe transaction failed");
    }

    function _key(uint256 i, string memory field) internal pure returns (string memory) {
        return string.concat(".records[", vm.toString(i), "].", field);
    }

    function _load() internal {
        json = vm.readFile("test/fixtures/museum-vectors.json");
        // The batches are laid out for exactly three records.
        require(vm.keyExistsJson(json, ".records[2]") && !vm.keyExistsJson(json, ".records[3]"), "need 3 records");
    }

    /// The canonicalization, the three record types, the PUBLIC_ENTITY_V1 schema with its 22 KB
    /// document stored on-chain, and the other two schemas by hash and CID.
    function registrations(address registry) public returns (bytes memory) {
        _load();
        IProvenanceRegistry r = IProvenanceRegistry(registry);
        bytes32 jcs = vm.parseJsonBytes32(json, ".canonicalization.id");
        bytes[] memory calls = new bytes[](7);
        calls[0] = abi.encodeCall(r.registerCanonicalization, ("RFC8785_JCS", ""));
        calls[1] = abi.encodeCall(
            r.registerSchema,
            (
                "PUBLIC_ENTITY_V1",
                IProvenanceRegistry.HashRef(1, vm.parseJsonBytes32(json, ".schema.keccak256"), jcs),
                vm.parseJsonBytes(json, ".schema.cid"),
                vm.parseJsonBytes(json, ".schema.documentJcs")
            )
        );
        for (uint256 i = 1; i < 3; ++i) {
            string memory literal = vm.parseJsonString(json, _key(i, "schemaLiteral"));
            bytes32 h = keccak256(bytes(literal));
            calls[1 + i] = abi.encodeCall(
                r.registerSchema,
                (literal, IProvenanceRegistry.HashRef(1, h, jcs), abi.encodePacked(hex"01551220", h), "")
            );
        }
        for (uint256 i; i < 3; ++i) {
            calls[4 + i] =
                abi.encodeCall(r.registerRecordType, (vm.parseJsonString(json, _key(i, "recordTypeLiteral"))));
        }
        return _multiSend(registry, calls);
    }

    /// Opens release `releaseId`, publishes the three Museum records and seals it.
    function release(address registry, uint32 releaseId) public returns (bytes memory) {
        _load();
        IProvenanceRegistry r = IProvenanceRegistry(registry);
        bytes32 jcs = vm.parseJsonBytes32(json, ".canonicalization.id");
        IProvenanceRegistry.RecordInput[] memory records = new IProvenanceRegistry.RecordInput[](3);
        for (uint256 i; i < 3; ++i) {
            records[i] = IProvenanceRegistry.RecordInput({
                subjectId: vm.parseJsonBytes32(json, _key(i, "subjectId")),
                recordType: keccak256(bytes(vm.parseJsonString(json, _key(i, "recordTypeLiteral")))),
                schemaId: vm.parseJsonBytes32(json, _key(i, "schemaId")),
                contentHash: IProvenanceRegistry.HashRef(1, vm.parseJsonBytes32(json, _key(i, "keccak256")), jcs),
                // forge-lint: disable-next-line(unsafe-typecast)
                effectiveAt: uint64(vm.parseJsonUint(json, _key(i, "effectiveAt"))),
                cid: vm.parseJsonBytes(json, _key(i, "cid")),
                arweaveId: bytes32(0),
                label: vm.parseJsonString(json, _key(i, "label")),
                expectedVersion: 0
            });
        }
        // The vectors carry no release manifest, so this test release names the schema document's
        // CID and hash in its place. A real release names its own manifest.
        IProvenanceRegistry.ReleaseInput memory header;
        header.manifestCid = vm.parseJsonBytes(json, ".schema.cid");
        header.manifestHash = IProvenanceRegistry.HashRef(1, vm.parseJsonBytes32(json, ".schema.keccak256"), jcs);
        // The Museum commit the vectors came from: a full 40-hex-digit Git commit hash.
        bytes memory commit = vm.parseBytes(vm.parseJsonString(json, ".source.commit"));
        require(commit.length == 20, "source.commit must be a full commit hash");
        // casting to 'bytes20' is safe because the require above checks the length is 20
        // forge-lint: disable-next-line(unsafe-typecast)
        header.sourceCommit = bytes20(commit);
        header.label = "Sepolia test release: three 6529 Network Museum records";
        bytes[] memory calls = new bytes[](3);
        calls[0] = abi.encodeCall(r.openRelease, (header));
        calls[1] = abi.encodeCall(r.publish, (releaseId, records));
        calls[2] = abi.encodeCall(r.sealRelease, (releaseId, 3));
        return _multiSend(registry, calls);
    }

    function _multiSend(address to, bytes[] memory calls) internal pure returns (bytes memory packed) {
        for (uint256 i; i < calls.length; ++i) {
            // MultiSend's packed layout per call: operation (uint8, 0 = CALL), to (address),
            // value (uint256), data length (uint256), data.
            packed = abi.encodePacked(packed, uint8(0), to, uint256(0), calls[i].length, calls[i]);
        }
        return abi.encodeWithSignature("multiSend(bytes)", packed);
    }
}
