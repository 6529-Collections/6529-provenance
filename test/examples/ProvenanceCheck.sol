// SPDX-License-Identifier: Apache-2.0
// A range, unlike the rest of this repository, so the example builds with the compiler of the
// project that copies it. 0.8.4 is the first version with custom errors.
pragma solidity ^0.8.4;

import {IERC165} from "../../src/IERC165.sol";
import {IProvenanceRegistry} from "../../src/IProvenanceRegistry.sol";

/// @title ProvenanceCheck
/// @notice An example of reading a registry from another contract. It accepts a registry address
/// when the code at the address has one of the runtime code hashes you list, or when the address
/// answers ERC-165 for one of the interface IDs you list. It then says whether a content hash is a
/// subject's current version.
/// @dev Not part of the registry and not deployed by this repository; copy and adapt it.
/// docs/integrators.md#use-from-solidity explains it. A code hash names one build, the exact code
/// that runs. An interface ID names one ABI, and every build that adds a function has a new one, so
/// a registry answers true only for the ID of its own build's ABI. `isCurrent` calls `findCurrent`,
/// so list only builds that have it: release v1.0.0-beta.1 or later. Neither check says who runs
/// the registry: check the address and its owner before you rely on it.
contract ProvenanceCheck {
    /// @notice `candidate` has none of the listed code hashes and answers ERC-165 for none of the
    /// listed interface IDs.
    error NotARegistry(address candidate);

    /// @notice The registry this contract reads.
    IProvenanceRegistry public immutable registry;

    /// @param registry_ A registry address the institution publishes.
    /// @param codeHashes Runtime code hashes of the builds you accept, from `runtimeCodeHash` in
    /// test/snapshots/ProvenanceRegistry.code.json at each tag. Can be empty.
    /// @param interfaceIds Interface IDs of the ABIs you accept, from `interfaceIds` in the same
    /// file. Can be empty.
    constructor(IProvenanceRegistry registry_, bytes32[] memory codeHashes, bytes4[] memory interfaceIds) {
        if (!isRegistry(address(registry_), codeHashes, interfaceIds)) revert NotARegistry(address(registry_));
        registry = registry_;
    }

    /// @notice `MAX_VERSIONS` or more deleted versions sit above the subject's current version, so
    /// this call cannot answer within its bound. Call `findCurrent` from `resumeAt` to continue.
    error CurrentNotFoundWithinBound(bytes32 subjectId, uint32 resumeAt);

    /// @notice The most versions `isCurrent` reads, which bounds its gas.
    uint32 public constant MAX_VERSIONS = 64;

    /// @notice Whether `subjectId`'s current version has the content hash `algorithm`, `digest`.
    /// @dev False when the current version has another content hash, and when the registry answers
    /// that there is no current version: the subject is unknown, deleted, or has no version that is
    /// not deleted. Any other failure, such as running
    /// out of gas or an unexpected revert, reverts here too, so a false never stands for a call that
    /// failed. The search reads at most `MAX_VERSIONS` versions.
    function isCurrent(bytes32 subjectId, uint16 algorithm, bytes32 digest) external view returns (bool) {
        try registry.findCurrent(subjectId, 0, MAX_VERSIONS) returns (uint32 version, uint32 resumeAt) {
            if (version == 0) revert CurrentNotFoundWithinBound(subjectId, resumeAt);
            IProvenanceRegistry.HashRef memory h = registry.getVersion(subjectId, version).contentHash;
            return h.algorithm == algorithm && h.digest == digest;
        } catch (bytes memory reason) {
            bytes4 selector;
            if (reason.length >= 4) {
                assembly {
                    selector := mload(add(reason, 32))
                }
            }
            if (
                selector == IProvenanceRegistry.UnknownSubject.selector
                    || selector == IProvenanceRegistry.SubjectIsDeleted.selector
                    || selector == IProvenanceRegistry.NoCurrentVersion.selector
            ) return false;
            assembly {
                revert(add(reason, 32), mload(reason))
            }
        }
    }

    /// @notice Whether `candidate` holds code with one of `codeHashes`, or passes ERC-165 detection
    /// for one of `interfaceIds`.
    function isRegistry(address candidate, bytes32[] memory codeHashes, bytes4[] memory interfaceIds)
        public
        view
        returns (bool)
    {
        return hasCodeHash(candidate, codeHashes) || supportsOneOf(candidate, interfaceIds);
    }

    /// @notice Whether the code at `candidate` has one of `codeHashes`. An address without code never
    /// matches, whatever the list holds.
    function hasCodeHash(address candidate, bytes32[] memory codeHashes) public view returns (bool) {
        if (candidate.code.length == 0) return false;
        bytes32 codehash = candidate.codehash;
        for (uint256 i; i < codeHashes.length; ++i) {
            if (codeHashes[i] == codehash) return true;
        }
        return false;
    }

    /// @notice ERC-165 detection as the ERC specifies it: `candidate` answers true for ERC-165 and
    /// false for `0xffffffff`, and then true for one of `interfaceIds`. Each answer must be a
    /// successful call returning a word of 0 or 1; a revert, a short answer or any other value fails
    /// detection, including for `0xffffffff`, where only a successful false passes.
    function supportsOneOf(address candidate, bytes4[] memory interfaceIds) public view returns (bool) {
        if (_probe(candidate, type(IERC165).interfaceId) != Answer.True) return false;
        if (_probe(candidate, 0xffffffff) != Answer.False) return false;
        for (uint256 i; i < interfaceIds.length; ++i) {
            if (_probe(candidate, interfaceIds[i]) == Answer.True) return true;
        }
        return false;
    }

    /// @dev The three outcomes of one `supportsInterface` call.
    enum Answer {
        Invalid,
        False,
        True
    }

    /// @dev A static call with 30,000 gas, the limit ERC-165 sets. `True` and `False` need a successful
    /// call that returns at least one word equal to 1 or 0. A revert, a short answer, any other
    /// value, or no code is `Invalid`. The answer is decoded as a word, not a `bool`: decoding a
    /// `bool` reverts on any other value.
    function _probe(address candidate, bytes4 interfaceId) private view returns (Answer) {
        if (candidate.code.length == 0) return Answer.Invalid;
        (bool ok, bytes memory answer) =
            candidate.staticcall{gas: 30_000}(abi.encodeWithSelector(IERC165.supportsInterface.selector, interfaceId));
        if (!ok || answer.length < 32) return Answer.Invalid;
        uint256 word = abi.decode(answer, (uint256));
        if (word == 1) return Answer.True;
        if (word == 0) return Answer.False;
        return Answer.Invalid;
    }
}
