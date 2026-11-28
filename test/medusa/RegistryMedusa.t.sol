// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.37;

import {Test} from "forge-std/Test.sol";
import {RegistryMedusa} from "./RegistryMedusa.sol";

/// @dev Runs the Medusa harness under Forge too, so a change that breaks the harness fails
/// `forge test` on every pull request, not only the nightly Medusa campaign.
contract RegistryMedusaTest is Test {
    RegistryMedusa internal harness;

    function setUp() public {
        harness = new RegistryMedusa();
        targetContract(address(harness));
    }

    /// The harness's model agrees with the registry over random call sequences.
    /// forge-config: default.invariant.runs = 64
    /// forge-config: default.invariant.depth = 64
    function invariant_MedusaPropertiesHold() public view {
        _assertProperties();
    }

    /// Each action changes state at least once, so a passing campaign is not a campaign of
    /// calls the harness turned away.
    function test_HarnessActionsReachState() public {
        harness.openRelease(true);
        harness.publish(true, 0x0102, 3);
        harness.publish(false, 0x03, 0);
        harness.sealRelease(true, true);
        harness.sealRelease(false, false);
        assertEq(harness.registry().sequenceCount(), 5);
        assertEq(harness.registry().releaseCount(), 1);
        assertEq(harness.registry().openReleaseId(), 0);

        harness.deleteVersion(1, 0);
        harness.deleteVersions(0, 1, 1);
        harness.deleteSubject(3);
        assertEq(harness.registry().deletionCount(), 3);

        address before = address(harness.owner());
        harness.rotateOwner();
        assertTrue(address(harness.owner()) != before);
        assertEq(harness.registry().owner(), address(harness.owner()));

        harness.togglePublisher();
        assertFalse(harness.registry().isPublisher(address(harness.publisher())));
        harness.unauthorizedWrite(0, 0);
        harness.registerRecordType();
        assertEq(harness.registry().recordTypeCount(), 2);

        harness.freeze(0);
        assertTrue(harness.registry().frozen());
        harness.deleteVersion(0, 1);
        assertEq(harness.registry().deletionCount(), 4);
        _assertProperties();
    }

    function _assertProperties() internal view {
        assertTrue(harness.property_ModelPredictsEveryOutcome(), harness.lastMismatch());
        assertTrue(harness.property_NoUnauthorizedWrite(), "unauthorized write");
        assertTrue(harness.property_CountersMatchTheModel(), "counters");
        assertTrue(harness.property_SubjectsMatchTheModel(), "subjects");
    }
}
