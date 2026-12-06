// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.37;

import {console} from "forge-std/console.sol";
import {RegistryFixture} from "./utils/RegistryFixture.sol";
import {IProvenanceRegistry} from "../src/IProvenanceRegistry.sol";

/// @dev Execution-gas ceilings per operation. Each measured call is the first call of its test
/// function, and every state it needs is prepared in `setUp`, which Forge runs as a separate
/// transaction. The measured call therefore sees storage as a new transaction would: no slot
/// already written in the same transaction (EIP-2200), and every slot cold (`vm.cool`).
/// `gasleft()` brackets a low-level call with pre-encoded calldata, so a figure is execution gas
/// before refunds, with the CALL itself and nothing else from the test. A transaction adds 21,000
/// plus calldata; docs/gas.md has whole-transaction figures from a local node. A change that
/// raises a figure past its ceiling fails here and must update docs/gas.md with a reason.
/// Ceilings sit about 2% above the measured figures.
abstract contract GasBase is RegistryFixture {
    uint32 internal releaseId;
    string internal constant LABEL_55 = "Vera Molnar and Martin Grasser, Themes and Variations 2";
    /// @dev A non-zero reason digest, as a real deletion carries. A zero digest leaves the
    /// deletion record's digest word unwritten and measures about 20,000 gas less.
    bytes32 internal constant REASON = keccak256("deletion reason document");

    function setUp() public virtual override {
        super.setUp();
        releaseId = openRelease();
        // Warm-up publish so the release and counters exist, as in a real batch.
        publishOne(releaseId, record(keccak256("warm"), "warm", 0));
    }

    function measure(IProvenanceRegistry.RecordInput[] memory batch) internal returns (uint256) {
        return measureCall(owner, abi.encodeCall(registry.publish, (releaseId, batch)));
    }

    function measureCall(address caller, bytes memory data) internal returns (uint256 gasUsed) {
        vm.cool(address(registry));
        vm.prank(caller);
        uint256 before = gasleft();
        (bool ok,) = address(registry).call(data);
        gasUsed = before - gasleft();
        assertTrue(ok, "measured call reverted");
    }

    function batchOf(uint256 n, uint32 expectedVersion, string memory label, bool arweave)
        internal
        view
        returns (IProvenanceRegistry.RecordInput[] memory batch)
    {
        batch = new IProvenanceRegistry.RecordInput[](n);
        for (uint256 i; i < n; ++i) {
            batch[i] = record(keccak256(abi.encode("gas subject", i)), abi.encode(i, expectedVersion), expectedVersion);
            batch[i].label = label;
            if (arweave) batch[i].arweaveId = ARWEAVE_ID;
        }
    }

    function publishHistory(bytes32 subjectId, uint32 n) internal {
        for (uint32 v; v < n; ++v) {
            publishOne(releaseId, record(subjectId, abi.encode(v), v));
        }
    }
}

/// Operations that need only the shared setup.
contract GasTest is GasBase {
    function test_Gas_NewSubject() public {
        uint256 g = measure(batchOf(1, 0, "", false));
        console.log("new subject, no label:", g);
        assertLt(g, 177_000);
    }

    function test_Gas_NewSubjectWithLabel() public {
        uint256 g = measure(batchOf(1, 0, LABEL_55, false));
        console.log("new subject, 55-byte label:", g);
        assertLt(g, 246_000);
    }

    function test_Gas_NewSubjectIpfsAndArweave() public {
        uint256 g = measure(batchOf(1, 0, "", true));
        console.log("new subject, CID and Arweave ID:", g);
        assertLt(g, 200_000);
    }

    /// The per-record marginal cost inside a 50-record batch, the shape of a real release.
    function test_Gas_BatchOf50NewSubjects() public {
        uint256 g = measure(batchOf(50, 0, LABEL_55, false));
        console.log("batch of 50 new labelled subjects:", g);
        console.log("  per record:", g / 50);
        // EIP-7825 caps a transaction at 16,777,216 gas; keep room for the Safe and calldata.
        assertLt(g, 11_100_000);
    }

    function test_Gas_SealRelease() public {
        uint256 g = measureCall(owner, abi.encodeCall(registry.sealRelease, (releaseId, 1)));
        console.log("seal release:", g);
        // 48,000 since the seal records `sealedBy` in a new storage word (rule REL-7).
        assertLt(g, 49_000);
    }

    function test_Gas_RegisterSchemaOnChain22KB() public {
        bytes memory doc = new bytes(21_984);
        uint256 g =
            measureCall(owner, abi.encodeCall(registry.registerSchema, ("GAS_V1", keccakRef(doc), cidOf(doc), doc)));
        console.log("register 21,984-byte schema on-chain:", g);
        assertLt(g, 5_000_000);
    }
}

/// A new version of a subject published in `setUp`.
contract GasNewVersionTest is GasBase {
    function setUp() public override {
        super.setUp();
        publishOne(releaseId, record(keccak256(abi.encode("gas subject", uint256(0))), abi.encode(0, 0), 0));
    }

    function test_Gas_NewVersion() public {
        uint256 g = measure(batchOf(1, 1, "", false));
        console.log("new version of existing subject, no label:", g);
        assertLt(g, 134_000);
    }
}

/// Opening a release after a sealed one.
contract GasOpenReleaseTest is GasBase {
    function setUp() public override {
        super.setUp();
        vm.prank(owner);
        registry.sealRelease(releaseId, 1);
    }

    function test_Gas_OpenRelease() public {
        uint256 g = measureCall(owner, abi.encodeCall(registry.openRelease, (header())));
        console.log("open release:", g);
        assertLt(g, 209_000);
    }
}

/// Deleting one labelled version with a CID and an Arweave ID.
contract GasDeleteVersionTest is GasBase {
    bytes32 internal constant SUBJECT = keccak256(abi.encode("gas subject", uint256(0)));

    function setUp() public override {
        super.setUp();
        IProvenanceRegistry.RecordInput memory r = record(SUBJECT, "deleted", 0);
        r.label = LABEL_55;
        r.arweaveId = ARWEAVE_ID;
        publishOne(releaseId, r);
    }

    function test_Gas_DeleteVersion() public {
        uint256 g = measureCall(owner, abi.encodeCall(registry.deleteVersion, (SUBJECT, 1, REASON)));
        console.log("delete version (before refund):", g);
        // Includes the 3-word deletion record kept in state.
        assertLt(g, 140_500);
    }
}

/// `deleteVersions` over 200 versions of the largest shape a publisher can write: a 64-byte CID,
/// an Arweave ID and a 256-byte label, so each version has the most words to clear. The figure
/// is before refunds; the transaction gas cap applies before refunds.
contract GasDeleteLargestVersionsTest is GasBase {
    bytes32 internal constant SUBJECT = keccak256("largest versions");
    uint32 internal constant N = 200;

    function setUp() public override {
        super.setUp();
        bytes memory label = new bytes(256);
        for (uint256 i; i < label.length; ++i) {
            label[i] = bytes1(uint8(0x41 + i % 26));
        }
        for (uint32 v; v < N; ++v) {
            IProvenanceRegistry.RecordInput memory r = record(SUBJECT, abi.encode(v), v);
            r.cid = abi.encodePacked(hex"01551220", keccak256(abi.encode(v)), bytes28(keccak256(abi.encode(v, v))));
            r.arweaveId = ARWEAVE_ID;
            r.label = string(label);
            publishOne(releaseId, r);
        }
    }

    function test_Gas_DeleteVersionsLargestShape() public {
        uint256 g = measureCall(owner, abi.encodeCall(registry.deleteVersions, (SUBJECT, 1, N, REASON)));
        console.log("deleteVersions over 200 largest versions:", g);
        console.log("  per version:", g / N);
        assertLt(g / N, 75_900);
    }
}

/// `deleteSubject` over 200 versions not yet deleted (36-byte CID, no label, no Arweave ID): the
/// first-time case, which clears storage per version. The figure is before refunds; the
/// transaction gas cap applies before refunds.
contract GasDeleteLiveSubjectTest is GasBase {
    bytes32 internal constant SUBJECT = keccak256("long live history");
    uint32 internal constant N = 200;

    function setUp() public override {
        super.setUp();
        publishHistory(SUBJECT, N);
    }

    function test_Gas_DeleteSubjectPerLiveVersion() public {
        uint256 g = measureCall(owner, abi.encodeCall(registry.deleteSubject, (SUBJECT, REASON)));
        console.log("deleteSubject over 200 live versions:", g);
        console.log("  per version:", g / N);
        assertLt(g / N, 18_400);
    }
}

/// `deleteSubject` over a sparse history: of 200 versions, 2 to 200 are deleted with
/// `deleteVersions` and version 1 is live. The call reads the 199 deleted versions above it.
contract GasDeleteSparseSubjectTest is GasBase {
    bytes32 internal constant SUBJECT = keccak256("sparse history");
    uint32 internal constant N = 200;

    function setUp() public override {
        super.setUp();
        publishHistory(SUBJECT, N);
        vm.prank(owner);
        registry.deleteVersions(SUBJECT, 2, N, REASON);
    }

    function test_Gas_DeleteSubjectPerDeletedVersionRead() public {
        uint256 g = measureCall(owner, abi.encodeCall(registry.deleteSubject, (SUBJECT, REASON)));
        console.log("deleteSubject, 199 deleted versions above 1 live:", g);
        console.log("  per deleted version, fixed and live costs included:", g / (N - 1));
        assertLt(g / (N - 1), 2_920);
    }

    /// `current` reads every deleted version above the newest live one (rule DEL-8).
    function test_Gas_CurrentPerDeletedVersionRead() public {
        uint256 g = measureCall(makeAddr("any caller"), abi.encodeCall(registry.current, (SUBJECT)));
        console.log("current, 199 deleted versions above 1 live:", g);
        console.log("  per deleted version, fixed costs included:", g / (N - 1));
        assertLt(g / (N - 1), 2_620);
    }

    /// `findCurrent` reads at most the window it is given (rule DEL-9): 50 of the 199 deleted
    /// versions, then returns where to resume.
    function test_Gas_FindCurrentWindow() public {
        uint256 g = measureCall(makeAddr("any caller"), abi.encodeCall(registry.findCurrent, (SUBJECT, 0, 50)));
        console.log("findCurrent, a window of 50 deleted versions:", g);
        console.log("  per version read, fixed costs included:", g / 50);
        assertLt(g / 50, 2_570);
    }
}

/// `deleteSubject` over 200 versions already deleted one by one with `deleteVersion`.
contract GasDeleteDeletedSubjectTest is GasBase {
    bytes32 internal constant SUBJECT = keccak256("long history");
    uint32 internal constant N = 200;

    function setUp() public override {
        super.setUp();
        publishHistory(SUBJECT, N);
        vm.startPrank(owner);
        for (uint32 v = 1; v <= N; ++v) {
            registry.deleteVersion(SUBJECT, v, REASON);
        }
        vm.stopPrank();
    }

    /// The cost does not depend on the history's length: the call reads no version.
    function test_Gas_DeleteSubjectAfterVersionsDeleted() public {
        uint256 g = measureCall(owner, abi.encodeCall(registry.deleteSubject, (SUBJECT, REASON)));
        console.log("deleteSubject after all 200 versions were deleted:", g);
        assertLt(g, 88_000);
    }
}

/// `supportsInterface`, called cold, as a contract checking an address before storing it would.
/// Most of the figure is the cold account access, 2,600 gas.
contract GasSupportsInterfaceTest is GasBase {
    function test_Gas_SupportsInterface() public {
        uint256 g = measureCall(
            makeAddr("any caller"), abi.encodeCall(registry.supportsInterface, (type(IProvenanceRegistry).interfaceId))
        );
        console.log("supportsInterface:", g);
        assertLt(g, 3_750);
    }
}
