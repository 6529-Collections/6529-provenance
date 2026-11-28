// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.37;

import {Test} from "forge-std/Test.sol";
import {SSTORE2} from "../src/SSTORE2.sol";
import {RegistryFixture} from "./utils/RegistryFixture.sol";
import {IProvenanceRegistry} from "../src/IProvenanceRegistry.sol";

contract SSTORE2Harness {
    function write(bytes memory data) external returns (address) {
        return SSTORE2.write(data);
    }

    function read(address pointer) external view returns (bytes memory) {
        return SSTORE2.read(pointer);
    }

    function readInto(address pointer, uint256 size, uint256 offset)
        external
        view
        returns (bytes memory out, uint256 next)
    {
        out = new bytes(size);
        next = SSTORE2.readInto(pointer, out, offset);
    }
}

/// @dev The data-contract library (rule REG-5) and the registration-list bound (rule REG-6).
contract SSTORE2Test is Test {
    SSTORE2Harness internal harness = new SSTORE2Harness();

    function test_RoundTripAndStopByte() public {
        address pointer = harness.write("hello");
        assertEq(harness.read(pointer), "hello");
        assertEq(pointer.code, hex"0068656c6c6f");
        // Calling the data contract halts at once on the STOP byte and returns nothing.
        (bool ok, bytes memory ret) = pointer.call("");
        assertTrue(ok);
        assertEq(ret.length, 0);
    }

    function test_EmptyData() public {
        address pointer = harness.write("");
        assertEq(pointer.code.length, 1);
        assertEq(harness.read(pointer).length, 0);
    }

    function test_ReadOfAccountWithoutCodeIsEmpty() public view {
        assertEq(harness.read(address(0xbeef)).length, 0);
    }

    // REG-5: `schemaDocument` fills one buffer chunk by chunk with `readInto`.
    function test_ReadIntoFillsAtTheOffset() public {
        address pointer = harness.write("abc");
        (bytes memory out, uint256 next) = harness.readInto(pointer, 5, 1);
        assertEq(out, hex"0061626300");
        assertEq(next, 4);
        (out, next) = harness.readInto(address(0xbeef), 2, 1);
        assertEq(out, hex"0000");
        assertEq(next, 1);
    }

    function test_ReadIntoRevertsPastTheBuffer() public {
        address pointer = harness.write("abc");
        vm.expectRevert(SSTORE2.SSTORE2ReadOutOfBounds.selector);
        harness.readInto(pointer, 3, 1);
    }

    /// A full chunk plus the STOP byte is exactly the EIP-170 limit of 24,576 bytes. Forge does
    /// not enforce EIP-170 for contracts created inside tests, so the write-failure branch for
    /// one byte more is not exercised here (docs/testing.md).
    function test_MaxChunkIsTheCodeSizeLimit() public {
        assertEq(SSTORE2.MAX_CHUNK_BYTES + 1, 24_576);
        address pointer = harness.write(new bytes(SSTORE2.MAX_CHUNK_BYTES));
        assertEq(pointer.code.length, 24_576);
    }

    function testFuzz_RoundTrip(bytes memory data) public {
        vm.assume(data.length <= SSTORE2.MAX_CHUNK_BYTES);
        assertEq(harness.read(harness.write(data)), data);
    }
}

contract RegistryFullTest is RegistryFixture {
    /// Storage slot of `_canonicalizationIds` (`forge inspect ProvenanceRegistry storageLayout`).
    uint256 internal constant CANONICALIZATION_IDS_SLOT = 16;

    /// REG-6: versions store a canonicalization's position in 16 bits, so the list stops at
    /// 65,535 entries.
    function test_CanonicalizationListStopsAt65535() public {
        vm.store(address(registry), bytes32(CANONICALIZATION_IDS_SLOT), bytes32(uint256(65_534)));
        vm.prank(owner);
        registry.registerCanonicalization("LAST_ONE", "");
        assertEq(registry.canonicalizationCount(), 65_535);
        vm.prank(owner);
        vm.expectRevert(IProvenanceRegistry.RegistryFull.selector);
        registry.registerCanonicalization("ONE_TOO_MANY", "");
    }
}
