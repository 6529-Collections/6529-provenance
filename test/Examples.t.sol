// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.37;

import {RegistryFixture} from "./utils/RegistryFixture.sol";
import {IProvenanceRegistry} from "../src/IProvenanceRegistry.sol";
import {ProvenanceRegistry} from "../src/ProvenanceRegistry.sol";
import {ProvenanceCheck} from "./examples/ProvenanceCheck.sol";
import {IERC165} from "../src/IERC165.sol";

/// @dev Answers ERC-165 as a registry does, then fails `findCurrent` with an error the example does
/// not expect, as a broken or hostile registry might.
contract FailingRegistry {
    error Unexpected();

    function supportsInterface(bytes4 id) external pure returns (bool) {
        return id == type(IERC165).interfaceId || id == type(IProvenanceRegistry).interfaceId;
    }

    function findCurrent(bytes32, uint32, uint32) external pure returns (uint32, uint32) {
        revert Unexpected();
    }
}

/// @dev Answers ERC-165 as a registry of the first ABI does, as the two oldest test builds do: true
/// only for ERC-165 and that ABI's interface ID.
contract AnswersAsAnOlderBuild {
    bytes4 internal constant FIRST_ABI_INTERFACE_ID = 0x5d79f565;

    function supportsInterface(bytes4 id) external pure returns (bool) {
        return id == type(IERC165).interfaceId || id == FIRST_ABI_INTERFACE_ID;
    }
}

/// @dev A contract that answers ERC-165 for everything, as a lying or careless contract might.
contract AnswersYes {
    function supportsInterface(bytes4) external pure returns (bool) {
        return true;
    }
}

/// @dev A contract whose `supportsInterface` returns 2, which is not a valid `bool`.
contract AnswersTwo {
    fallback() external {
        assembly {
            mstore(0, 2)
            return(0, 32)
        }
    }
}

/// @dev Answers true for ERC-165 and the registry's interface ID, and fails the `0xffffffff` probe
/// in one of three ways: a revert, a word other than 0 or 1, or an answer shorter than a word.
contract FailsTheInvalidProbe {
    uint8 internal immutable mode;

    constructor(uint8 mode_) {
        mode = mode_;
    }

    fallback() external {
        bytes4 id;
        assembly {
            id := calldataload(4)
        }
        if (id != 0xffffffff) {
            bool yes = id == type(IERC165).interfaceId || id == type(IProvenanceRegistry).interfaceId;
            assembly {
                mstore(0, yes)
                return(0, 32)
            }
        }
        if (mode == 0) revert("no");
        if (mode == 1) {
            assembly {
                mstore(0, 7)
                return(0, 32)
            }
        }
        assembly {
            return(0, 16)
        }
    }
}

/// @dev The integrator example in test/examples/ProvenanceCheck.sol, against a real registry.
contract ExamplesTest is RegistryFixture {
    bytes32 internal constant SUBJECT = keccak256("example subject");
    bytes4 internal constant FIRST_ABI_INTERFACE_ID = 0x5d79f565;
    ProvenanceCheck internal check;

    bytes32[] internal noHashes;
    bytes4[] internal noIds;

    function setUp() public override {
        super.setUp();
        check = new ProvenanceCheck(registry, codeHashes(), noIds);
    }

    /// The runtime code hash of this build. A registry has no immutables, so every registry built
    /// from this source has it; test/snapshots/ProvenanceRegistry.code.json records it.
    function codeHashes() internal pure returns (bytes32[] memory hashes) {
        hashes = new bytes32[](1);
        hashes[0] = keccak256(type(ProvenanceRegistry).runtimeCode);
    }

    function ids(bytes4 a) internal pure returns (bytes4[] memory list) {
        list = new bytes4[](1);
        list[0] = a;
    }

    function ids(bytes4 a, bytes4 b) internal pure returns (bytes4[] memory list) {
        list = new bytes4[](2);
        list[0] = a;
        list[1] = b;
    }

    function test_ProvenanceCheck_AcceptsARegistryByCodeHash() public {
        assertEq(address(registry).codehash, codeHashes()[0]);
        assertTrue(check.hasCodeHash(address(registry), codeHashes()));
        assertTrue(check.isRegistry(address(registry), codeHashes(), noIds));
        // Another registry of the same build has the same code hash, whoever owns it.
        address other = address(new ProvenanceRegistry(makeAddr("other owner")));
        assertTrue(check.isRegistry(other, codeHashes(), noIds));

        // Code that is not this build fails the code-hash check, whatever it answers to ERC-165.
        assertFalse(check.hasCodeHash(address(new AnswersYes()), codeHashes()));
        assertFalse(check.isRegistry(address(new AnswersYes()), codeHashes(), noIds));
        // An address without code never matches, even a list holding the hash of empty code or 0.
        bytes32[] memory empty = new bytes32[](2);
        empty[0] = keccak256("");
        address plain = makeAddr("plain key");
        assertFalse(check.hasCodeHash(plain, empty));
        assertFalse(check.hasCodeHash(makeAddr("never used"), empty));
    }

    function test_ProvenanceCheck_AcceptsARegistryByInterfaceId() public {
        bytes4 current = type(IProvenanceRegistry).interfaceId;
        assertTrue(check.isRegistry(address(registry), noHashes, ids(current)));
        assertTrue(check.isRegistry(address(registry), noHashes, ids(FIRST_ABI_INTERFACE_ID, current)));
        // A registry answers only its own build's ID, so a list of older IDs rejects it.
        assertFalse(check.isRegistry(address(registry), noHashes, ids(FIRST_ABI_INTERFACE_ID)));

        // A contract answering as an older build passes only when the list holds that build's ID.
        address older = address(new AnswersAsAnOlderBuild());
        assertFalse(check.isRegistry(older, noHashes, ids(current)));
        assertTrue(check.isRegistry(older, noHashes, ids(FIRST_ABI_INTERFACE_ID, current)));
    }

    function test_ProvenanceCheck_RejectsWhatIsNotARegistry() public {
        bytes4[] memory current = ids(type(IProvenanceRegistry).interfaceId);
        assertFalse(check.isRegistry(makeAddr("plain key"), codeHashes(), current));
        assertFalse(check.isRegistry(address(check), codeHashes(), current));
        // A contract that answers true for every ID fails the 0xffffffff test.
        assertFalse(check.isRegistry(address(new AnswersYes()), codeHashes(), current));
        // An answer that is not 0 or 1 is false, not a revert.
        assertFalse(check.isRegistry(address(new AnswersTwo()), codeHashes(), current));
        // Two true answers do not pass when the 0xffffffff probe fails instead of answering false.
        for (uint8 mode; mode < 3; ++mode) {
            address candidate = address(new FailsTheInvalidProbe(mode));
            assertFalse(check.supportsOneOf(candidate, current));
            assertFalse(check.isRegistry(candidate, noHashes, current));
        }
        // Empty lists accept nothing, the registry included.
        assertFalse(check.isRegistry(address(registry), noHashes, noIds));

        address plain = makeAddr("plain key");
        vm.expectRevert(abi.encodeWithSelector(ProvenanceCheck.NotARegistry.selector, plain));
        new ProvenanceCheck(IProvenanceRegistry(plain), codeHashes(), current);
        vm.expectRevert(abi.encodeWithSelector(ProvenanceCheck.NotARegistry.selector, address(registry)));
        new ProvenanceCheck(registry, noHashes, ids(FIRST_ABI_INTERFACE_ID));
    }

    function test_ProvenanceCheck_FollowsTheCurrentVersion() public {
        assertFalse(check.isCurrent(SUBJECT, 1, keccak256("v1")));

        uint32 releaseId = openRelease();
        publishOne(releaseId, record(SUBJECT, "v1", 0));
        assertTrue(check.isCurrent(SUBJECT, 1, keccak256("v1")));
        assertFalse(check.isCurrent(SUBJECT, 2, keccak256("v1")));

        publishOne(releaseId, record(SUBJECT, "v2", 1));
        assertFalse(check.isCurrent(SUBJECT, 1, keccak256("v1")));
        assertTrue(check.isCurrent(SUBJECT, 1, keccak256("v2")));

        vm.prank(owner);
        registry.deleteSubject(SUBJECT, bytes32(0));
        assertFalse(check.isCurrent(SUBJECT, 1, keccak256("v2")));
    }

    // More deleted versions above the current one than the example reads: it reverts with where to
    // resume, instead of answering false.
    function test_ProvenanceCheck_RevertsPastItsBound() public {
        uint32 releaseId = openRelease();
        uint32 n = check.MAX_VERSIONS() + 2;
        for (uint32 v; v < n; ++v) {
            publishOne(releaseId, record(SUBJECT, abi.encode(v), v));
        }
        vm.prank(owner);
        registry.deleteVersions(SUBJECT, 2, n, bytes32(0));
        vm.expectRevert(
            abi.encodeWithSelector(
                ProvenanceCheck.CurrentNotFoundWithinBound.selector, SUBJECT, n - check.MAX_VERSIONS()
            )
        );
        check.isCurrent(SUBJECT, 1, keccak256(abi.encode(uint32(0))));
        (uint32 version,) = registry.findCurrent(SUBJECT, n - check.MAX_VERSIONS(), check.MAX_VERSIONS());
        assertEq(version, 1);
    }

    // The bound at its edge: with `MAX_VERSIONS - 1` deleted versions above version 1 the window
    // reaches it; with `MAX_VERSIONS` it does not, and the call reverts with version 1 as the resume
    // point.
    function test_ProvenanceCheck_BoundIsMaxVersionsDeletedAbove() public {
        uint32 releaseId = openRelease();
        uint32 max = check.MAX_VERSIONS();
        for (uint32 v; v < max; ++v) {
            publishOne(releaseId, record(SUBJECT, abi.encode(v), v));
        }
        vm.prank(owner);
        registry.deleteVersions(SUBJECT, 2, max, bytes32(0));
        assertTrue(check.isCurrent(SUBJECT, 1, keccak256(abi.encode(uint32(0)))));

        publishOne(releaseId, record(SUBJECT, abi.encode(max), max));
        vm.prank(owner);
        registry.deleteVersion(SUBJECT, max + 1, bytes32(0));
        vm.expectRevert(abi.encodeWithSelector(ProvenanceCheck.CurrentNotFoundWithinBound.selector, SUBJECT, 1));
        check.isCurrent(SUBJECT, 1, keccak256(abi.encode(uint32(0))));
    }

    // A failure other than "no current version" is passed up, not turned into false.
    function test_ProvenanceCheck_PassesOtherFailuresUp() public {
        ProvenanceCheck failing = new ProvenanceCheck(
            IProvenanceRegistry(address(new FailingRegistry())), noHashes, ids(type(IProvenanceRegistry).interfaceId)
        );
        vm.expectRevert(FailingRegistry.Unexpected.selector);
        failing.isCurrent(SUBJECT, 1, keccak256("v1"));
    }
}
