// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.37;

import {Script, console} from "forge-std/Script.sol";
import {ProvenanceRegistry} from "../src/ProvenanceRegistry.sol";

/// @title Deploy
/// @notice Deploys `ProvenanceRegistry` through the canonical CREATE2 deployer, so the address
/// depends only on the bytecode, the owner and the salt, and is the same on every chain.
/// @dev Before anything is broadcast it checks the chain, the deployer's code, this build's runtime
/// code and the predicted address against the values you approved, and it refuses an owner with no
/// code. After deploying, and when the registry is already there, it checks the deployed code and
/// the owner. A test-network run may leave the approved values out and use an owner with no code,
/// and is refused on a chain that `isTestNetwork` does not list.
/// Environment:
///   PROVENANCE_OWNER                  the owner, normally the institution's Safe (required)
///   PROVENANCE_SALT                   32-byte salt (default 0)
///   PROVENANCE_CHAIN_ID               the chain ID to deploy on (required unless a test network)
///   PROVENANCE_EXPECTED_ADDRESS       the approved registry address (required unless a test network)
///   PROVENANCE_EXPECTED_RUNTIME_HASH  keccak256 of the approved runtime code, from the release's
///                                     test/snapshots/ProvenanceRegistry.code.json (required unless a
///                                     test network)
///   PROVENANCE_TEST_NETWORK           true for a test network: Sepolia, Hoodi or a local Anvil node
///                                     (default false)
/// docs/deploying.md has the full procedure, including mining a salt for an address prefix. On
/// a chain with the Glamsterdam rules, add `--skip-simulation --gas-estimate-multiplier 110`:
/// Foundry 1.7.1 simulates the Osaka rules, and the gas limit it sets runs out.
contract Deploy is Script {
    /// @notice The deterministic deployment proxy present on Ethereum and most EVM chains.
    address public constant CREATE2_DEPLOYER = 0x4e59b44847b379578588920cA78FbF26c0B4956C;

    /// @notice keccak256 of the deterministic deployment proxy's runtime code, read from Ethereum
    /// mainnet and Sepolia with `cast codehash` on 28 November 2026.
    bytes32 public constant CREATE2_DEPLOYER_CODEHASH =
        0x2fa86add0aed31f33a762c9d88e807c475bd51d0f52bd0955754b2608f7e4989;

    /// @notice What a deployment must match. Zero in a field means "not given".
    struct Params {
        address owner;
        bytes32 salt;
        uint256 chainId;
        address expectedAddress;
        bytes32 expectedRuntimeHash;
        bool testNetwork;
    }

    error MissingApproval(string name);
    error WrongChain(uint256 expected, uint256 actual);
    error DeployerCodeMismatch(bytes32 actual);
    error RuntimeMismatch(bytes32 expected, bytes32 actual);
    error PredictionMismatch(address expected, address predicted);
    error DeploymentFailed(address predicted, address deployed);
    error ExistingDeploymentHasOtherCode(address registry, bytes32 codehash);
    error ExistingDeploymentHasOtherOwner(address registry, address owner);
    error OwnerHasNoCode(address owner);
    error NotATestNetwork(uint256 chainId);

    /// @notice Sepolia's chain ID.
    uint256 public constant SEPOLIA = 11_155_111;
    /// @notice Hoodi's chain ID.
    uint256 public constant HOODI = 560_048;
    /// @notice The chain ID a local Anvil node uses unless told otherwise.
    uint256 public constant ANVIL = 31_337;

    /// @notice Reads the environment and deploys.
    /// @return registry The registry.
    function run() external returns (ProvenanceRegistry registry) {
        return deploy(
            Params({
                owner: vm.envAddress("PROVENANCE_OWNER"),
                salt: vm.envOr("PROVENANCE_SALT", bytes32(0)),
                chainId: vm.envOr("PROVENANCE_CHAIN_ID", uint256(0)),
                expectedAddress: vm.envOr("PROVENANCE_EXPECTED_ADDRESS", address(0)),
                expectedRuntimeHash: vm.envOr("PROVENANCE_EXPECTED_RUNTIME_HASH", bytes32(0)),
                testNetwork: vm.envOr("PROVENANCE_TEST_NETWORK", false)
            })
        );
    }

    /// @notice Checks `p`, then deploys, or returns the registry already at the predicted address.
    /// @param p The owner, salt and approved values.
    /// @return registry The registry.
    function deploy(Params memory p) public returns (ProvenanceRegistry registry) {
        address predicted = _checkBeforeBroadcast(p);
        if (predicted.code.length != 0) {
            registry = ProvenanceRegistry(predicted);
            _checkDeployed(registry, p.owner, ExistingDeploymentHasOtherCode.selector);
            console.log("already deployed; nothing to do");
            return registry;
        }

        vm.startBroadcast();
        (bool ok, bytes memory ret) = CREATE2_DEPLOYER.call(abi.encodePacked(p.salt, initCode(p.owner)));
        vm.stopBroadcast();

        // casting to 'bytes20' is safe because the deployer returns exactly the 20-byte address
        // forge-lint: disable-next-line(unsafe-typecast)
        address deployed = ok && ret.length == 20 ? address(bytes20(ret)) : address(0);
        if (deployed != predicted) revert DeploymentFailed(predicted, deployed);
        registry = ProvenanceRegistry(deployed);
        _checkDeployed(registry, p.owner, DeploymentFailed.selector);
        console.log("deployed:", deployed);
    }

    /// @notice keccak256 of this build's runtime code. The registry has no immutables, so every
    /// deployment of the build has this code hash.
    function runtimeHash() public pure returns (bytes32) {
        return keccak256(type(ProvenanceRegistry).runtimeCode);
    }

    /// @notice keccak256 of this build's creation code, the init code without the owner. It is
    /// `creationCodeHash` in test/snapshots/ProvenanceRegistry.code.json.
    function creationCodeHash() public pure returns (bytes32) {
        return keccak256(type(ProvenanceRegistry).creationCode);
    }

    function initCode(address owner) public pure returns (bytes memory) {
        return abi.encodePacked(type(ProvenanceRegistry).creationCode, abi.encode(owner));
    }

    function initCodeHash(address owner) public pure returns (bytes32) {
        return keccak256(initCode(owner));
    }

    function predict(address owner, bytes32 salt) public pure returns (address) {
        return address(
            uint160(uint256(keccak256(abi.encodePacked(bytes1(0xff), CREATE2_DEPLOYER, salt, initCodeHash(owner)))))
        );
    }

    /// @notice Whether `chainId` is a chain where `PROVENANCE_TEST_NETWORK=true` may drop the
    /// approvals: Sepolia, Hoodi or a local Anvil node. Holesky is left out: Hoodi replaced it.
    /// Anvil takes a fork's chain ID from the forked chain, so a fork of mainnet is chain 1 unless
    /// Anvil is started with `--chain-id`.
    function isTestNetwork(uint256 chainId) public pure returns (bool) {
        return chainId == SEPOLIA || chainId == HOODI || chainId == ANVIL;
    }

    /// @dev Every check that can stop a wrong deployment before it costs anything.
    function _checkBeforeBroadcast(Params memory p) internal view returns (address predicted) {
        // The flag drops the checks that stop a wrong mainnet deployment, so it holds only on a
        // chain that is known to be a test network.
        if (p.testNetwork && !isTestNetwork(block.chainid)) revert NotATestNetwork(block.chainid);
        if (!p.testNetwork) {
            if (p.chainId == 0) revert MissingApproval("PROVENANCE_CHAIN_ID");
            if (p.expectedAddress == address(0)) revert MissingApproval("PROVENANCE_EXPECTED_ADDRESS");
            if (p.expectedRuntimeHash == bytes32(0)) revert MissingApproval("PROVENANCE_EXPECTED_RUNTIME_HASH");
            if (p.owner.code.length == 0) revert OwnerHasNoCode(p.owner);
        }
        if (p.chainId != 0 && p.chainId != block.chainid) revert WrongChain(p.chainId, block.chainid);
        if (CREATE2_DEPLOYER.codehash != CREATE2_DEPLOYER_CODEHASH) {
            revert DeployerCodeMismatch(CREATE2_DEPLOYER.codehash);
        }
        if (p.expectedRuntimeHash != bytes32(0) && p.expectedRuntimeHash != runtimeHash()) {
            revert RuntimeMismatch(p.expectedRuntimeHash, runtimeHash());
        }
        predicted = predict(p.owner, p.salt);
        if (p.expectedAddress != address(0) && p.expectedAddress != predicted) {
            revert PredictionMismatch(p.expectedAddress, predicted);
        }
        console.log("chain id:", block.chainid);
        console.log("runtime code hash:");
        console.logBytes32(runtimeHash());
        console.log("creation code hash:");
        console.logBytes32(creationCodeHash());
        console.log("init code hash:");
        console.logBytes32(initCodeHash(p.owner));
        console.log("predicted address:", predicted);
    }

    /// @dev The code at `registry` is this build's, and its owner is `owner`. `codeError` names the
    /// path: a registry already there, or one just deployed.
    function _checkDeployed(ProvenanceRegistry registry, address owner, bytes4 codeError) internal view {
        if (address(registry).codehash != runtimeHash()) {
            if (codeError == DeploymentFailed.selector) revert DeploymentFailed(address(registry), address(0));
            revert ExistingDeploymentHasOtherCode(address(registry), address(registry).codehash);
        }
        if (registry.owner() != owner) revert ExistingDeploymentHasOtherOwner(address(registry), registry.owner());
    }
}
