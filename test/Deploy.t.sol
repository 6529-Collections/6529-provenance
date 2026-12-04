// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.37;

import {Test} from "forge-std/Test.sol";
import {Deploy} from "../script/Deploy.s.sol";
import {ProvenanceRegistry} from "../src/ProvenanceRegistry.sol";

/// @dev Code that is not the registry but answers `owner()`, standing in for a wrong contract at
/// the predicted address.
contract NotTheRegistry {
    address public owner;

    constructor(address owner_) {
        owner = owner_;
    }
}

/// @dev The deployment script: the checks before broadcast, CREATE2 prediction, the checks after
/// deploying and re-runs.
contract DeployTest is Test {
    Deploy internal script;
    address internal owner = makeAddr("institution safe");
    bytes32 internal constant SALT = keccak256("salt");

    function setUp() public {
        script = new Deploy();
        // Stand-in code for a Safe: the script refuses an owner without code.
        vm.etch(owner, hex"00");
    }

    /// Every approved value given, as the institutional path requires.
    function _approved(address owner_, bytes32 salt) internal view returns (Deploy.Params memory) {
        return Deploy.Params({
            owner: owner_,
            salt: salt,
            chainId: block.chainid,
            expectedAddress: script.predict(owner_, salt),
            expectedRuntimeHash: script.runtimeHash(),
            testNetwork: false
        });
    }

    /// The init code is the creation code, whose hash the code snapshot records, followed by the
    /// owner as one ABI word.
    function test_InitCodeIsTheCreationCodeAndTheOwner() public view {
        bytes memory creation = type(ProvenanceRegistry).creationCode;
        assertEq(script.creationCodeHash(), keccak256(creation));
        assertEq(script.initCode(owner), abi.encodePacked(creation, abi.encode(owner)));
        assertEq(script.initCodeHash(owner), keccak256(abi.encodePacked(creation, abi.encode(owner))));
    }

    function test_DeploysWithEveryApprovedValue() public {
        Deploy.Params memory p = _approved(owner, SALT);
        ProvenanceRegistry registry = script.deploy(p);
        assertEq(address(registry), p.expectedAddress);
        assertEq(
            address(registry), vm.computeCreate2Address(SALT, script.initCodeHash(owner), script.CREATE2_DEPLOYER())
        );
        assertEq(registry.owner(), owner);
        assertEq(address(registry).codehash, p.expectedRuntimeHash);
    }

    /// The institutional path names each missing approval before anything is broadcast.
    function test_InstitutionalPathRequiresEveryApproval() public {
        Deploy.Params memory p = _approved(owner, SALT);
        p.chainId = 0;
        vm.expectRevert(abi.encodeWithSelector(Deploy.MissingApproval.selector, "PROVENANCE_CHAIN_ID"));
        script.deploy(p);

        p = _approved(owner, SALT);
        p.expectedAddress = address(0);
        vm.expectRevert(abi.encodeWithSelector(Deploy.MissingApproval.selector, "PROVENANCE_EXPECTED_ADDRESS"));
        script.deploy(p);

        p = _approved(owner, SALT);
        p.expectedRuntimeHash = bytes32(0);
        vm.expectRevert(abi.encodeWithSelector(Deploy.MissingApproval.selector, "PROVENANCE_EXPECTED_RUNTIME_HASH"));
        script.deploy(p);
    }

    function test_RefusesOwnerWithoutCode() public {
        address key = makeAddr("plain key");
        Deploy.Params memory approved = _approved(key, SALT);
        vm.expectRevert(abi.encodeWithSelector(Deploy.OwnerHasNoCode.selector, key));
        script.deploy(approved);
        // A test network can opt out, and can leave the approved values out.
        Deploy.Params memory p;
        p.owner = key;
        p.salt = SALT;
        p.testNetwork = true;
        assertEq(script.deploy(p).owner(), key);
    }

    /// Test-network mode, which drops the approvals, is refused on mainnet and on any chain not
    /// listed, before anything is broadcast.
    function test_TestNetworkModeRefusesMainnet() public {
        Deploy.Params memory p;
        p.owner = makeAddr("plain key");
        p.salt = SALT;
        p.testNetwork = true;
        vm.chainId(1);
        vm.expectRevert(abi.encodeWithSelector(Deploy.NotATestNetwork.selector, uint256(1)));
        script.deploy(p);

        // Every approved value given does not make the flag acceptable either.
        Deploy.Params memory approved = _approved(owner, SALT);
        approved.testNetwork = true;
        vm.expectRevert(abi.encodeWithSelector(Deploy.NotATestNetwork.selector, uint256(1)));
        script.deploy(approved);

        vm.chainId(17_000);
        vm.expectRevert(abi.encodeWithSelector(Deploy.NotATestNetwork.selector, uint256(17_000)));
        script.deploy(p);
    }

    function test_TestNetworkModeOnTheListedChains() public {
        assertTrue(script.isTestNetwork(11_155_111));
        assertTrue(script.isTestNetwork(560_048));
        assertTrue(script.isTestNetwork(31_337));
        assertFalse(script.isTestNetwork(1));
        assertFalse(script.isTestNetwork(17_000));

        Deploy.Params memory p;
        p.owner = makeAddr("plain key");
        p.salt = SALT;
        p.testNetwork = true;
        vm.chainId(script.SEPOLIA());
        assertEq(script.deploy(p).owner(), p.owner);
    }

    function testFuzz_TestNetworkModeOnlyOnTheListedChains(uint64 chainId) public {
        vm.assume(chainId != 0);
        Deploy.Params memory p;
        p.owner = makeAddr("plain key");
        p.salt = SALT;
        p.testNetwork = true;
        vm.chainId(chainId);
        if (!script.isTestNetwork(chainId)) {
            vm.expectRevert(abi.encodeWithSelector(Deploy.NotATestNetwork.selector, uint256(chainId)));
        }
        script.deploy(p);
    }

    function test_RefusesTheWrongChain() public {
        Deploy.Params memory p = _approved(owner, SALT);
        p.chainId = block.chainid + 1;
        vm.expectRevert(abi.encodeWithSelector(Deploy.WrongChain.selector, block.chainid + 1, block.chainid));
        script.deploy(p);
    }

    /// Other code at the deployer's address, or none, stops the run before broadcast.
    function test_RefusesAnUnknownDeployer() public {
        Deploy.Params memory p = _approved(owner, SALT);
        vm.etch(script.CREATE2_DEPLOYER(), hex"00");
        vm.expectRevert(abi.encodeWithSelector(Deploy.DeployerCodeMismatch.selector, keccak256(hex"00")));
        script.deploy(p);
    }

    /// A build other than the approved one stops the run before broadcast.
    function test_RefusesAnotherBuild() public {
        Deploy.Params memory p = _approved(owner, SALT);
        p.expectedRuntimeHash = keccak256("another build");
        vm.expectRevert(
            abi.encodeWithSelector(Deploy.RuntimeMismatch.selector, keccak256("another build"), script.runtimeHash())
        );
        script.deploy(p);
    }

    function test_ExpectedAddressGuard() public {
        Deploy.Params memory p = _approved(owner, SALT);
        address predicted = p.expectedAddress;
        p.expectedAddress = address(0x6529);
        vm.expectRevert(abi.encodeWithSelector(Deploy.PredictionMismatch.selector, address(0x6529), predicted));
        script.deploy(p);
    }

    function test_RerunReturnsExistingDeployment() public {
        ProvenanceRegistry first = script.deploy(_approved(owner, SALT));
        ProvenanceRegistry second = script.deploy(_approved(owner, SALT));
        assertEq(address(first), address(second));
    }

    /// The already-deployed path checks the code as well as the owner.
    function test_RerunRefusesOtherCodeAtTheAddress() public {
        Deploy.Params memory p = _approved(owner, SALT);
        vm.etch(p.expectedAddress, address(new NotTheRegistry(owner)).code);
        vm.expectRevert(
            abi.encodeWithSelector(
                Deploy.ExistingDeploymentHasOtherCode.selector, p.expectedAddress, p.expectedAddress.codehash
            )
        );
        script.deploy(p);
    }

    /// The registry has no immutables, so a deployed registry's code is the build's runtime code
    /// whatever its owner, and its `extcodehash` identifies the release. tools/check_snapshots.py
    /// records that hash for the build.
    function test_DeployedCodeIsTheBuildsRuntimeCode() public {
        ProvenanceRegistry first = script.deploy(_approved(owner, SALT));
        address otherOwner = makeAddr("other safe");
        vm.etch(otherOwner, hex"00");
        ProvenanceRegistry second = script.deploy(_approved(otherOwner, bytes32(0)));
        assertEq(address(first).codehash, keccak256(type(ProvenanceRegistry).runtimeCode));
        assertEq(address(second).codehash, address(first).codehash);
    }

    function test_AddressDependsOnOwnerAndSalt() public view {
        assertTrue(script.predict(owner, SALT) != script.predict(owner, bytes32(0)));
        assertTrue(script.predict(owner, SALT) != script.predict(address(1), SALT));
    }

    /// The only test that touches the environment: variables are shared by tests running in
    /// parallel.
    function test_RunReadsTheEnvironment() public {
        address envOwner = makeAddr("env owner");
        vm.etch(envOwner, hex"00");
        vm.setEnv("PROVENANCE_OWNER", vm.toString(envOwner));
        vm.setEnv("PROVENANCE_SALT", vm.toString(SALT));
        vm.setEnv("PROVENANCE_CHAIN_ID", vm.toString(block.chainid));
        vm.setEnv("PROVENANCE_EXPECTED_ADDRESS", vm.toString(script.predict(envOwner, SALT)));
        vm.setEnv("PROVENANCE_EXPECTED_RUNTIME_HASH", vm.toString(script.runtimeHash()));
        vm.setEnv("PROVENANCE_TEST_NETWORK", "false");
        assertEq(script.run().owner(), envOwner);
    }
}
