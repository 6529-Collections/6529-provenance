// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.4;

/// @title IERC165
/// @notice Standard interface detection, as specified in ERC-165.
/// @dev https://eips.ethereum.org/EIPS/eip-165. The interface ID is `0x01ffc9a7`.
interface IERC165 {
    /// @notice Whether the contract implements the interface `interfaceId`.
    /// @param interfaceId The interface ID: the XOR of the interface's function selectors.
    /// @return True if the contract implements it; false for `0xffffffff`.
    function supportsInterface(bytes4 interfaceId) external view returns (bool);
}
