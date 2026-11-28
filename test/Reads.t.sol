// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.37;

import {RegistryFixture} from "./utils/RegistryFixture.sol";
import {IERC165} from "../src/IERC165.sol";
import {IProvenanceRegistry} from "../src/IProvenanceRegistry.sol";

/// @dev Paging and lookups, and interface detection (rules RD-1 and RD-2 in docs/specification.md).
contract ReadsTest is RegistryFixture {
    bytes32[] internal ids;

    function setUp() public override {
        super.setUp();
        uint32 releaseId = openRelease();
        IProvenanceRegistry.RecordInput[] memory batch = new IProvenanceRegistry.RecordInput[](8);
        for (uint256 i; i < 5; ++i) {
            ids.push(keccak256(abi.encode("subject", i)));
            batch[i] = record(ids[i], abi.encode("v1", i), 0);
        }
        batch[5] = record(ids[0], "v2", 1);
        batch[6] = record(ids[0], "v3", 2);
        batch[7] = record(ids[0], "v4", 3);
        vm.prank(owner);
        registry.publish(releaseId, batch);
    }

    function test_Subjects_Pages() public view {
        bytes32[] memory page = registry.subjects(0, 2);
        assertEq(page.length, 2);
        assertEq(page[0], ids[0]);
        assertEq(page[1], ids[1]);
        page = registry.subjects(3, 10);
        assertEq(page.length, 2);
        assertEq(page[1], ids[4]);
        assertEq(registry.subjects(5, 1).length, 0);
        assertEq(registry.subjects(0, 0).length, 0);
        assertEq(registry.subjects(type(uint256).max, type(uint256).max).length, 0);
    }

    function _expectOutOfRange(uint256 count) internal {
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.IndexOutOfRange.selector, count, count));
    }

    function test_SubjectAt_RevertsPastTheEnd() public {
        _expectOutOfRange(5);
        registry.subjectAt(5);
    }

    // RD-3: every index read reverts with IndexOutOfRange(index, count) at its count.
    function test_IndexReads_RevertPastTheEnd() public {
        uint256 n = registry.ownerCount();
        _expectOutOfRange(n);
        registry.ownerAt(n);
        n = registry.publisherChangeCount();
        _expectOutOfRange(n);
        registry.publisherChangeAt(n);
        n = registry.schemaCount();
        _expectOutOfRange(n);
        registry.schemaAt(n);
        n = registry.recordTypeCount();
        _expectOutOfRange(n);
        registry.recordTypeAt(n);
        n = registry.canonicalizationCount();
        _expectOutOfRange(n);
        registry.canonicalizationAt(n);
        // The last valid index still reads.
        assertEq(registry.subjectAt(4), ids[4]);
    }

    function testFuzz_SubjectAt_RevertsForEveryIndexPastTheEnd(uint256 index) public {
        index = bound(index, 5, type(uint256).max);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.IndexOutOfRange.selector, index, 5));
        registry.subjectAt(index);
    }

    function test_GetVersions_Pages() public view {
        IProvenanceRegistry.Version[] memory page = registry.getVersions(ids[0], 2, 2);
        assertEq(page.length, 2);
        assertEq(page[0].version, 2);
        assertEq(page[1].version, 3);
        page = registry.getVersions(ids[0], 3, 100);
        assertEq(page.length, 2);
        assertEq(page[1].version, 4);
        assertEq(registry.getVersions(ids[0], 5, 1).length, 0);
        assertEq(registry.getVersions(ids[0], 1, 0).length, 0);
        assertEq(registry.getVersions(ids[0], type(uint32).max, type(uint32).max).length, 0);
    }

    function test_VersionReads_RevertForUnknownSubjectOrVersion() public {
        bytes32 none = keccak256("none");
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.UnknownSubject.selector, none));
        registry.subject(none);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.UnknownSubject.selector, none));
        registry.latest(none);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.UnknownSubject.selector, none));
        registry.current(none);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.UnknownSubject.selector, none));
        registry.getVersion(none, 1);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.UnknownSubject.selector, none));
        registry.getVersions(none, 1, 1);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.UnknownVersion.selector, ids[0], uint32(0)));
        registry.getVersion(ids[0], 0);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.UnknownVersion.selector, ids[0], uint32(5)));
        registry.getVersion(ids[0], 5);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.UnknownVersion.selector, ids[0], uint32(0)));
        registry.getVersions(ids[0], 0, 1);
    }

    function test_OpenReleaseCountIsLive() public view {
        assertEq(registry.getRelease(1).recordCount, 8);
        assertFalse(registry.getRelease(1).isSealed);
    }

    function test_SupportsInterface_Erc165AndRegistry() public view {
        assertTrue(registry.supportsInterface(0x01ffc9a7));
        assertTrue(registry.supportsInterface(type(IERC165).interfaceId));
        assertTrue(registry.supportsInterface(type(IProvenanceRegistry).interfaceId));
        assertFalse(registry.supportsInterface(0xffffffff));
    }

    /// The ID covers the selectors `IProvenanceRegistry` declares, not the inherited
    /// `supportsInterface`. tools/check_snapshots.py computes the same value from the ABI.
    function test_SupportsInterface_RegistryIdIsTheDocumentedValue() public pure {
        assertEq(type(IProvenanceRegistry).interfaceId, bytes4(0xbaf53c64));
    }

    function testFuzz_SupportsInterface_FalseForEveryOtherId(bytes4 id) public view {
        vm.assume(id != type(IERC165).interfaceId && id != type(IProvenanceRegistry).interfaceId);
        assertFalse(registry.supportsInterface(id));
    }

    function test_SupportsInterface_SameAfterFreeze() public {
        vm.startPrank(owner);
        registry.sealRelease(1, 8);
        registry.freeze();
        vm.stopPrank();
        assertTrue(registry.supportsInterface(type(IERC165).interfaceId));
        assertTrue(registry.supportsInterface(type(IProvenanceRegistry).interfaceId));
    }
}
