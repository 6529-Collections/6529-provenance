// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.37;

import {RegistryFixture} from "./utils/RegistryFixture.sol";
import {IProvenanceRegistry} from "../src/IProvenanceRegistry.sol";
import {ProvenanceRegistry} from "../src/ProvenanceRegistry.sol";

/// @dev Rules AUT-1 to AUT-5 in docs/specification.md.
contract AuthorityTest is RegistryFixture {
    // AUT-1
    function test_Constructor_SetsOwnerAndEmits() public {
        vm.expectEmit();
        emit IProvenanceRegistry.OwnerChanged(address(0), owner, 0, uint40(block.timestamp));
        ProvenanceRegistry fresh = new ProvenanceRegistry(owner);
        assertEq(fresh.owner(), owner);
        assertEq(fresh.pendingOwner(), address(0));
        assertFalse(fresh.frozen());
        assertEq(fresh.successor(), address(0));
    }

    // AUT-1
    function test_Constructor_RevertsOnZeroOwner() public {
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.InvalidAddress.selector, address(0)));
        new ProvenanceRegistry(address(0));
    }

    // AUT-2
    function test_TransferOwnership_TwoSteps() public {
        address next = makeAddr("next");
        vm.expectEmit(address(registry));
        emit IProvenanceRegistry.OwnershipTransferStarted(owner, next);
        vm.prank(owner);
        registry.transferOwnership(next);
        assertEq(registry.owner(), owner);
        assertEq(registry.pendingOwner(), next);

        // A pending owner has no powers.
        vm.prank(next);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.NotOwner.selector, next));
        registry.freeze();

        vm.expectEmit(address(registry));
        emit IProvenanceRegistry.OwnerChanged(owner, next, 1, uint40(block.timestamp));
        vm.prank(next);
        registry.acceptOwnership();
        assertEq(registry.owner(), next);
        assertEq(registry.pendingOwner(), address(0));
        // The owner log keeps every owner in state (rule AUT-6).
        assertEq(registry.ownerCount(), 2);
        assertEq(registry.ownerAt(0).owner, owner);
        assertEq(registry.ownerAt(1).owner, next);
        assertEq(registry.ownerAt(1).since, block.timestamp);

        vm.prank(owner);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.NotOwner.selector, owner));
        registry.transferOwnership(owner);
    }

    // AUT-2
    function test_TransferOwnership_ZeroCancels() public {
        address next = makeAddr("next");
        vm.startPrank(owner);
        registry.transferOwnership(next);
        registry.transferOwnership(address(0));
        vm.stopPrank();
        assertEq(registry.pendingOwner(), address(0));
        vm.prank(next);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.NotPendingOwner.selector, next));
        registry.acceptOwnership();
    }

    // AUT-2
    function test_AcceptOwnership_RevertsWithNoPendingOwner() public {
        // With no transfer pending, not even address(0) can accept.
        vm.prank(address(0));
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.NotPendingOwner.selector, address(0)));
        registry.acceptOwnership();
    }

    // AUT-2
    function test_TransferOwnership_Guards() public {
        vm.prank(stranger);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.NotOwner.selector, stranger));
        registry.transferOwnership(stranger);
        vm.prank(owner);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.InvalidAddress.selector, owner));
        registry.transferOwnership(owner);
    }

    // AUT-2: ownership can move after a freeze, so the power to delete moves with it.
    function test_TransferOwnership_WorksAfterFreeze() public {
        address next = makeAddr("next");
        vm.startPrank(owner);
        registry.freeze();
        registry.transferOwnership(next);
        vm.stopPrank();
        vm.prank(next);
        registry.acceptOwnership();
        assertEq(registry.owner(), next);
    }

    // AUT-3
    function test_SetPublisher_GrantRevokeAndGuards() public {
        address key = makeAddr("key");
        vm.expectEmit(address(registry));
        emit IProvenanceRegistry.PublisherSet(key, true, 1, uint40(block.timestamp));
        vm.prank(owner);
        registry.setPublisher(key, true);
        assertTrue(registry.isPublisher(key));

        vm.prank(owner);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.PublisherUnchanged.selector, key, true));
        registry.setPublisher(key, true);

        vm.warp(block.timestamp + 1 days);
        vm.prank(owner);
        registry.setPublisher(key, false);
        assertFalse(registry.isPublisher(key));

        // The publisher log keeps every grant and revocation in state (rule AUT-6). Change 0 is
        // the fixture's grant to `publisher`.
        assertEq(registry.publisherChangeCount(), 3);
        IProvenanceRegistry.PublisherChange memory grant = registry.publisherChangeAt(1);
        IProvenanceRegistry.PublisherChange memory revoke = registry.publisherChangeAt(2);
        assertEq(grant.publisher, key);
        assertTrue(grant.authorized);
        assertEq(revoke.publisher, key);
        assertFalse(revoke.authorized);
        assertEq(revoke.changedAt, grant.changedAt + 1 days);

        vm.prank(owner);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.InvalidAddress.selector, address(0)));
        registry.setPublisher(address(0), true);

        vm.prank(publisher);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.NotOwner.selector, publisher));
        registry.setPublisher(key, true);
    }

    // AUT-3: a revoked key's versions stay attributed to it.
    function test_RevokedPublisherHistoryRemains() public {
        uint32 id = openRelease();
        vm.prank(publisher);
        registry.publish(id, one(record(SUBJECT_A, "a1", 0)));
        vm.prank(owner);
        registry.setPublisher(publisher, false);
        assertEq(registry.latest(SUBJECT_A).publisher, publisher);
        vm.prank(publisher);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.NotPublisher.selector, publisher));
        registry.publish(id, one(record(SUBJECT_B, "b1", 0)));
    }

    // AUT-4
    function test_Freeze_BlocksWrites() public {
        vm.expectEmit(address(registry));
        emit IProvenanceRegistry.Frozen(uint40(block.timestamp));
        vm.prank(owner);
        registry.freeze();
        assertTrue(registry.frozen());
        assertEq(registry.frozenAt(), block.timestamp);

        vm.startPrank(owner);
        vm.expectRevert(IProvenanceRegistry.RegistryFrozen.selector);
        registry.openRelease(header());
        vm.expectRevert(IProvenanceRegistry.RegistryFrozen.selector);
        registry.publish(1, one(record(SUBJECT_A, "a1", 0)));
        vm.expectRevert(IProvenanceRegistry.RegistryFrozen.selector);
        registry.sealRelease(1, 0);
        vm.expectRevert(IProvenanceRegistry.RegistryFrozen.selector);
        registry.registerRecordType("X");
        vm.expectRevert(IProvenanceRegistry.RegistryFrozen.selector);
        registry.registerCanonicalization("X", "");
        vm.expectRevert(IProvenanceRegistry.RegistryFrozen.selector);
        registry.registerSchema("X", keccakRef("x"), cidOf("x"), "");
        vm.expectRevert(IProvenanceRegistry.RegistryFrozen.selector);
        registry.setPublisher(stranger, true);
        vm.expectRevert(IProvenanceRegistry.RegistryFrozen.selector);
        registry.freeze();
        // declareSuccessor still works once after a freeze (AUT-5,
        // test_DeclareSuccessor_WorksAfterFreezeOnce).
        vm.stopPrank();
    }

    // AUT-4: at a block time that cuts to 0 as a uint40, 2^40 seconds or the year 36812, the
    // freeze records 1, so `frozen` and every write it stops still read it as frozen.
    function test_Freeze_HoldsWhenTheTimeCutsToZero() public {
        vm.warp(uint256(1) << 40);
        vm.expectEmit(address(registry));
        emit IProvenanceRegistry.Frozen(1);
        vm.prank(owner);
        registry.freeze();
        assertTrue(registry.frozen());
        assertEq(registry.frozenAt(), 1);

        vm.startPrank(owner);
        vm.expectRevert(IProvenanceRegistry.RegistryFrozen.selector);
        registry.openRelease(header());
        vm.expectRevert(IProvenanceRegistry.RegistryFrozen.selector);
        registry.setPublisher(stranger, true);
        vm.expectRevert(IProvenanceRegistry.RegistryFrozen.selector);
        registry.freeze();
        vm.stopPrank();
    }

    // AUT-4: the freeze time is the block time when that is not 0 after the cut.
    function test_Freeze_RecordsTheBlockTime() public {
        vm.warp(1_800_000_123);
        vm.prank(owner);
        registry.freeze();
        assertEq(registry.frozenAt(), 1_800_000_123);
    }

    // AUT-4: a freeze, by `freeze` or by a first `declareSuccessor`, holds at every block time.
    // The time is a multiple of 2^40 plus an offset, which the fuzzer sets to 0 in some runs.
    function testFuzz_FreezeHoldsAtEveryBlockTime(uint216 wraps, uint40 offset, bool viaSuccessor) public {
        address next = address(new ProvenanceRegistry(owner));
        vm.warp((uint256(wraps) << 40) + offset);
        uint40 expected = offset == 0 ? 1 : offset;
        vm.expectEmit(address(registry));
        emit IProvenanceRegistry.Frozen(expected);
        vm.prank(owner);
        if (viaSuccessor) registry.declareSuccessor(next);
        else registry.freeze();

        assertTrue(registry.frozen());
        assertEq(registry.frozenAt(), expected);
        vm.prank(publisher);
        vm.expectRevert(IProvenanceRegistry.RegistryFrozen.selector);
        registry.openRelease(header());
    }

    // AUT-4
    function test_Freeze_RevertsWhileReleaseOpen() public {
        uint32 id = openRelease();
        vm.prank(owner);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.ReleaseStillOpen.selector, id));
        registry.freeze();
        address next = address(new ProvenanceRegistry(owner));
        vm.prank(owner);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.ReleaseStillOpen.selector, id));
        registry.declareSuccessor(next);
    }

    // AUT-4
    function test_Freeze_OwnerOnly() public {
        vm.prank(publisher);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.NotOwner.selector, publisher));
        registry.freeze();
        vm.prank(publisher);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.NotOwner.selector, publisher));
        registry.declareSuccessor(address(1));
    }

    // AUT-5
    function test_DeclareSuccessor_FreezesAndPoints() public {
        ProvenanceRegistry next = new ProvenanceRegistry(owner);
        vm.expectEmit(address(registry));
        emit IProvenanceRegistry.SuccessorDeclared(address(next), uint40(block.timestamp));
        vm.expectEmit(address(registry));
        emit IProvenanceRegistry.Frozen(uint40(block.timestamp));
        vm.prank(owner);
        registry.declareSuccessor(address(next));
        assertEq(registry.successor(), address(next));
        assertEq(registry.successorDeclaredAt(), block.timestamp);
        assertTrue(registry.frozen());
    }

    // AUT-4, AUT-5: a declaration at a block time that cuts to 0 freezes the registry, with a
    // freeze time of 1. The declaration time keeps the cut value; `successor` shows the
    // declaration.
    function test_DeclareSuccessor_FreezesWhenTheTimeCutsToZero() public {
        ProvenanceRegistry next = new ProvenanceRegistry(owner);
        vm.warp(uint256(3) << 40);
        vm.expectEmit(address(registry));
        emit IProvenanceRegistry.SuccessorDeclared(address(next), 0);
        vm.expectEmit(address(registry));
        emit IProvenanceRegistry.Frozen(1);
        vm.prank(owner);
        registry.declareSuccessor(address(next));
        assertEq(registry.successor(), address(next));
        assertEq(registry.successorDeclaredAt(), 0);
        assertTrue(registry.frozen());
        assertEq(registry.frozenAt(), 1);

        vm.prank(publisher);
        vm.expectRevert(IProvenanceRegistry.RegistryFrozen.selector);
        registry.openRelease(header());
    }

    // AUT-5: a frozen registry can still name its successor, once; the freeze time stays.
    function test_DeclareSuccessor_WorksAfterFreezeOnce() public {
        vm.prank(owner);
        registry.freeze();
        uint40 frozenAt = registry.frozenAt();
        vm.warp(block.timestamp + 1 days);

        ProvenanceRegistry next = new ProvenanceRegistry(owner);
        vm.recordLogs();
        vm.prank(owner);
        registry.declareSuccessor(address(next));
        // One SuccessorDeclared event and no second Frozen event.
        assertEq(vm.getRecordedLogs().length, 1);
        assertEq(registry.successor(), address(next));
        assertEq(registry.successorDeclaredAt(), block.timestamp);
        assertEq(registry.frozenAt(), frozenAt);

        ProvenanceRegistry other = new ProvenanceRegistry(owner);
        vm.prank(owner);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.SuccessorAlreadyDeclared.selector, address(next)));
        registry.declareSuccessor(address(other));
    }

    // AUT-5: the successor is written once, also when the first declaration froze the registry.
    function test_DeclareSuccessor_RevertsWhenAlreadyDeclared() public {
        ProvenanceRegistry next = new ProvenanceRegistry(owner);
        vm.prank(owner);
        registry.declareSuccessor(address(next));
        vm.prank(owner);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.SuccessorAlreadyDeclared.selector, address(next)));
        registry.declareSuccessor(address(next));
    }

    // AUT-5
    function test_DeclareSuccessor_RejectsBadTargets() public {
        address[3] memory bad = [address(0), address(registry), makeAddr("eoa")];
        for (uint256 i; i < bad.length; ++i) {
            vm.prank(owner);
            vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.InvalidAddress.selector, bad[i]));
            registry.declareSuccessor(bad[i]);
        }
    }

    // AUT-2: a transfer leaves publisher keys as they are; the new owner revokes them.
    function test_AcceptOwnership_KeepsPublisherKeys() public {
        address next = makeAddr("next");
        vm.prank(owner);
        registry.transferOwnership(next);
        vm.prank(next);
        registry.acceptOwnership();
        assertTrue(registry.isPublisher(publisher));

        // The old owner's key still publishes until the new owner revokes it.
        vm.prank(publisher);
        uint32 id = registry.openRelease(header());
        vm.prank(next);
        registry.sealRelease(id, 0);
        vm.prank(next);
        registry.setPublisher(publisher, false);
        assertFalse(registry.isPublisher(publisher));
    }

    // AUT-5
    function test_DeclareSuccessor_RevertsWhileAReleaseIsOpen() public {
        uint32 id = openRelease();
        address next = address(new ProvenanceRegistry(owner));
        vm.prank(owner);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.ReleaseStillOpen.selector, id));
        registry.declareSuccessor(next);
        assertEq(registry.successor(), address(0));
        assertFalse(registry.frozen());

        // Once the release is sealed, the same call succeeds.
        vm.startPrank(owner);
        registry.sealRelease(id, 0);
        registry.declareSuccessor(next);
        vm.stopPrank();
        assertEq(registry.successor(), next);
        assertTrue(registry.frozen());
    }
}
