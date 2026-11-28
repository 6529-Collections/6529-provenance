// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.37;

/// @title SSTORE2
/// @notice Stores bytes as the runtime code of a data contract and reads them back.
/// @dev The data contract's code is `0x00` followed by the data. The leading STOP byte means a
/// call to the data contract halts at once, so it can never run the stored bytes as code. Code
/// is immutable, so stored data cannot change. One data contract holds at most 24,575 bytes,
/// the EIP-170 code size limit less the STOP byte.
library SSTORE2 {
    /// @notice The largest number of bytes one data contract holds.
    uint256 internal constant MAX_CHUNK_BYTES = 24_575;

    /// @notice Creating the data contract failed.
    error SSTORE2WriteFailed();

    /// @notice A data contract holds more bytes than the buffer has room for.
    error SSTORE2ReadOutOfBounds();

    /// @notice Deploys a data contract holding `data`.
    /// @dev The 11-byte creation prefix copies everything after itself (the STOP byte and the
    /// data) into memory and returns it as the runtime code:
    /// PUSH1 0x0B, MSIZE, DUP2, CODESIZE, SUB, DUP1, SWAP3, MSIZE, CODECOPY, RETURN.
    /// @param data The bytes to store; at most `MAX_CHUNK_BYTES`.
    /// @return pointer The data contract's address.
    function write(bytes memory data) internal returns (address pointer) {
        bytes memory creationCode = abi.encodePacked(hex"600B5981380380925939F3", hex"00", data);
        assembly ("memory-safe") {
            pointer := create(0, add(creationCode, 0x20), mload(creationCode))
        }
        if (pointer == address(0)) revert SSTORE2WriteFailed();
    }

    /// @notice Reads the bytes stored in a data contract.
    /// @param pointer A data contract written by `write`.
    /// @return data The stored bytes.
    function read(address pointer) internal view returns (bytes memory data) {
        uint256 size = pointer.code.length;
        if (size == 0) return data;
        data = new bytes(size - 1);
        assembly ("memory-safe") {
            extcodecopy(pointer, add(data, 0x20), 1, sub(size, 1))
        }
    }

    /// @notice Copies the bytes stored in a data contract into `out` at `offset`.
    /// @dev The caller sizes `out` to hold them; a data contract longer than the room left in
    /// `out` reverts with `SSTORE2ReadOutOfBounds`.
    /// @param pointer A data contract written by `write`.
    /// @param out The buffer to copy into.
    /// @param offset Where in `out` the bytes start.
    /// @return next The offset just past the copied bytes.
    function readInto(address pointer, bytes memory out, uint256 offset) internal view returns (uint256 next) {
        uint256 size = pointer.code.length;
        if (size == 0) return offset;
        next = offset + size - 1;
        if (next > out.length) revert SSTORE2ReadOutOfBounds();
        assembly ("memory-safe") {
            extcodecopy(pointer, add(add(out, 0x20), offset), 1, sub(size, 1))
        }
    }
}
