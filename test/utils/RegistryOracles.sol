// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.37;

import {Test} from "forge-std/Test.sol";
import {IProvenanceRegistry} from "../../src/IProvenanceRegistry.sol";

/// @dev Checks shared by the invariant suite and the width tests. Spans are computed in 256 bits:
/// the exclusive end of the release that holds sequence 2^32 - 1, and the sequence count plus 1,
/// are both 2^32.
abstract contract RegistryOracles is Test {
    /// INV-6: releases partition the sequences in order, and only the last release can be open.
    function _assertReleasesPartitionSequences(IProvenanceRegistry r) internal view {
        _assertPartition(r, 1, 1);
    }

    /// INV-6 from release `fromRelease` on, for a test that moved the counters to a limit first: the
    /// releases from there partition the sequences from that release's first one.
    function _assertReleasesPartitionFrom(IProvenanceRegistry r, uint32 fromRelease) internal view {
        _assertPartition(r, fromRelease, r.getRelease(fromRelease).firstSequence);
    }

    function _assertPartition(IProvenanceRegistry r, uint32 fromRelease, uint256 next) private view {
        uint32 count = r.releaseCount();
        uint32 open = r.openReleaseId();
        assertTrue(open == 0 || open == count, "open release is not the last");
        for (uint256 i = fromRelease; i <= count; ++i) {
            // forge-lint: disable-next-line(unsafe-typecast)
            IProvenanceRegistry.Release memory rel = r.getRelease(uint32(i));
            assertEq(rel.firstSequence, next, "release gap");
            assertEq(rel.isSealed, i != open, "sealed flag");
            next = uint256(rel.firstSequence) + rel.recordCount;
        }
        assertEq(next, uint256(r.sequenceCount()) + 1, "sequences outside releases");

        bytes32[] memory ids = r.subjects(0, type(uint256).max);
        for (uint256 i; i < ids.length; ++i) {
            IProvenanceRegistry.Version[] memory versions = r.getVersions(ids[i], 1, type(uint32).max);
            for (uint256 j; j < versions.length; ++j) {
                if (versions[j].releaseId < fromRelease) continue;
                IProvenanceRegistry.Release memory rel = r.getRelease(versions[j].releaseId);
                assertTrue(
                    versions[j].sequence >= rel.firstSequence
                        && uint256(versions[j].sequence) < uint256(rel.firstSequence) + rel.recordCount,
                    "version outside its release"
                );
            }
        }
    }
}
