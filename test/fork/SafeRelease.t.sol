// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.37;

import {Test} from "forge-std/Test.sol";
import {IProvenanceRegistry} from "../../src/IProvenanceRegistry.sol";
import {ProvenanceRegistry} from "../../src/ProvenanceRegistry.sol";

/// @dev The parts of Safe v1.4.1 the test calls, declared here so the repository takes no
/// dependency on the Safe contracts.
interface ISafe {
    function setup(
        address[] calldata owners,
        uint256 threshold,
        address to,
        bytes calldata data,
        address fallbackHandler,
        address paymentToken,
        uint256 payment,
        address payable paymentReceiver
    ) external;

    function execTransaction(
        address to,
        uint256 value,
        bytes calldata data,
        uint8 operation,
        uint256 safeTxGas,
        uint256 baseGas,
        uint256 gasPrice,
        address gasToken,
        address payable refundReceiver,
        bytes memory signatures
    ) external payable returns (bool success);

    function getTransactionHash(
        address to,
        uint256 value,
        bytes calldata data,
        uint8 operation,
        uint256 safeTxGas,
        uint256 baseGas,
        uint256 gasPrice,
        address gasToken,
        address refundReceiver,
        uint256 nonce
    ) external view returns (bytes32);

    function nonce() external view returns (uint256);
    function VERSION() external view returns (string memory);
}

interface ISafeProxyFactory {
    function createProxyWithNonce(address singleton, bytes memory initializer, uint256 saltNonce)
        external
        returns (address proxy);
}

interface IMultiSendCallOnly {
    function multiSend(bytes memory transactions) external payable;
}

/// @dev Publishes a release the way an institution does in production: one Safe transaction,
/// signed by two of three owners, that delegatecalls Safe's `MultiSendCallOnly` to open the
/// release, publish and seal it. Runs against a fork of Ethereum mainnet, where Safe v1.4.1 is
/// deployed at its canonical addresses. Skipped unless FORK_RPC_URL names an RPC endpoint.
contract SafeReleaseForkTest is Test {
    // Safe v1.4.1 canonical deployments (github.com/safe-global/safe-deployments).
    address internal constant SAFE_SINGLETON = 0x41675C099F32341bf84BFc5382aF534df5C7461a;
    address internal constant PROXY_FACTORY = 0x4e1DCf7AD4e460CfD30791CCC4F9c8a4f820ec67;
    address internal constant MULTI_SEND_CALL_ONLY = 0x9641d764fc13c8B624c04430C7356C1C7C8102e2;
    address internal constant FALLBACK_HANDLER = 0xfd0732Dc9E303f09fCEf3a7388Ad10A83459Ec99;
    uint8 internal constant CALL = 0;
    uint8 internal constant DELEGATECALL = 1;

    ISafe internal safe;
    ProvenanceRegistry internal registry;
    uint256[3] internal keys;
    bytes32 internal jcs;
    bytes32 internal entityType;
    bytes32 internal entitySchema;

    function setUp() public {
        string memory rpc = vm.envOr("FORK_RPC_URL", string(""));
        if (bytes(rpc).length == 0) {
            vm.skip(true);
            return;
        }
        vm.createSelectFork(rpc);
        assertGt(SAFE_SINGLETON.code.length, 0, "no Safe singleton at the canonical address");
        assertGt(MULTI_SEND_CALL_ONLY.code.length, 0, "no MultiSendCallOnly at the canonical address");
        assertEq(ISafe(SAFE_SINGLETON).VERSION(), "1.4.1");

        address[] memory owners = new address[](3);
        for (uint256 i; i < 3; ++i) {
            (owners[i], keys[i]) = makeAddrAndKey(string(abi.encodePacked("safe owner ", vm.toString(i))));
        }
        bytes memory init = abi.encodeCall(
            ISafe.setup, (owners, 2, address(0), "", FALLBACK_HANDLER, address(0), 0, payable(address(0)))
        );
        safe = ISafe(
            ISafeProxyFactory(PROXY_FACTORY).createProxyWithNonce(SAFE_SINGLETON, init, uint256(keccak256("6529")))
        );
        registry = new ProvenanceRegistry(address(safe));

        jcs = keccak256("RFC8785_JCS");
        entityType = keccak256("PUBLIC_ENTITY");
        entitySchema = keccak256("PUBLIC_ENTITY_V1");
        bytes[] memory calls = new bytes[](3);
        calls[0] = abi.encodeCall(registry.registerCanonicalization, ("RFC8785_JCS", ""));
        calls[1] = abi.encodeCall(registry.registerRecordType, ("PUBLIC_ENTITY"));
        calls[2] = abi.encodeCall(registry.registerSchema, ("PUBLIC_ENTITY_V1", _hash("schema"), _cid("schema"), ""));
        assertTrue(_execMultiSend(calls, 2));
    }

    /// The release is opened, filled with a batch and sealed in one Safe transaction, and every
    /// version records the Safe as its publisher.
    function test_SafePublishesAReleaseInOneTransaction() public {
        IProvenanceRegistry.RecordInput[] memory batch = new IProvenanceRegistry.RecordInput[](3);
        for (uint256 i; i < 3; ++i) {
            batch[i] = _record(bytes32(i + 1), abi.encode(i));
        }
        assertTrue(_execMultiSend(_release(batch, 3), 2));

        assertEq(registry.releaseCount(), 1);
        assertEq(registry.openReleaseId(), 0);
        IProvenanceRegistry.Release memory r = registry.getRelease(1);
        assertTrue(r.isSealed);
        assertEq(r.recordCount, 3);
        assertEq(r.openedBy, address(safe));
        for (uint256 i; i < 3; ++i) {
            IProvenanceRegistry.Version memory v = registry.latest(bytes32(i + 1));
            assertEq(v.publisher, address(safe));
            assertEq(v.sequence, i + 1);
            assertEq(v.cid, _cid(abi.encode(i)));
        }
    }

    /// One invalid input makes the whole Safe transaction revert: no release is left open and
    /// no version is written, so a release is published whole or not at all.
    function test_OneBadInputRevertsTheWholeSafeTransaction() public {
        IProvenanceRegistry.RecordInput[] memory batch = new IProvenanceRegistry.RecordInput[](2);
        batch[0] = _record(bytes32(uint256(1)), "good");
        batch[1] = _record(bytes32(uint256(2)), "bad");
        batch[1].effectiveAt = 0; // InvalidEffectiveAt
        uint256 nonceBefore = safe.nonce();
        assertFalse(_execMultiSend(_release(batch, 2), 2));

        assertEq(safe.nonce(), nonceBefore);
        assertEq(registry.releaseCount(), 0);
        assertEq(registry.sequenceCount(), 0);
        assertEq(registry.subjectCount(), 0);
    }

    /// A transaction signed by one owner of a 2-of-3 Safe does not reach the registry.
    function test_OneSignatureIsNotEnough() public {
        IProvenanceRegistry.RecordInput[] memory batch = new IProvenanceRegistry.RecordInput[](1);
        batch[0] = _record(bytes32(uint256(1)), "one");
        assertFalse(_execMultiSend(_release(batch, 1), 1));
        assertEq(registry.releaseCount(), 0);
    }

    /// A publisher key the Safe authorized publishes on its own; the Safe revokes it, and the
    /// key's versions keep it as their publisher.
    function test_SafeAuthorizesAndRevokesAPublisherKey() public {
        address key = makeAddr("publisher key");
        bytes[] memory grant = new bytes[](1);
        grant[0] = abi.encodeCall(registry.setPublisher, (key, true));
        assertTrue(_execMultiSend(grant, 2));

        vm.startPrank(key);
        uint32 releaseId = registry.openRelease(_header());
        registry.publish(releaseId, _one(_record(bytes32(uint256(7)), "key")));
        registry.sealRelease(releaseId, 1);
        vm.stopPrank();

        bytes[] memory revoke = new bytes[](1);
        revoke[0] = abi.encodeCall(registry.setPublisher, (key, false));
        assertTrue(_execMultiSend(revoke, 2));
        assertFalse(registry.isPublisher(key));
        assertEq(registry.latest(bytes32(uint256(7))).publisher, key);
    }

    // ---------------------------------------------------------------------------------------
    // Helpers
    // ---------------------------------------------------------------------------------------

    function _release(IProvenanceRegistry.RecordInput[] memory batch, uint32 count)
        internal
        view
        returns (bytes[] memory calls)
    {
        uint32 releaseId = registry.releaseCount() + 1;
        calls = new bytes[](3);
        calls[0] = abi.encodeCall(registry.openRelease, (_header()));
        calls[1] = abi.encodeCall(registry.publish, (releaseId, batch));
        calls[2] = abi.encodeCall(registry.sealRelease, (releaseId, count));
    }

    /// Signs and executes one Safe transaction that delegatecalls MultiSendCallOnly with a CALL
    /// to the registry for each entry of `calls`. Returns false when the Safe reverts.
    function _execMultiSend(bytes[] memory calls, uint256 signers) internal returns (bool) {
        bytes memory packed;
        for (uint256 i; i < calls.length; ++i) {
            packed = abi.encodePacked(packed, CALL, address(registry), uint256(0), calls[i].length, calls[i]);
        }
        bytes memory data = abi.encodeCall(IMultiSendCallOnly.multiSend, (packed));
        bytes32 txHash = safe.getTransactionHash(
            MULTI_SEND_CALL_ONLY, 0, data, DELEGATECALL, 0, 0, 0, address(0), address(0), safe.nonce()
        );
        bytes memory signatures = _sign(txHash, signers);
        try safe.execTransaction(
            MULTI_SEND_CALL_ONLY, 0, data, DELEGATECALL, 0, 0, 0, address(0), payable(address(0)), signatures
        ) returns (
            bool ok
        ) {
            return ok;
        } catch {
            return false;
        }
    }

    /// Signatures of the first `count` owners, sorted by address as Safe requires.
    function _sign(bytes32 txHash, uint256 count) internal view returns (bytes memory signatures) {
        uint256[] memory sorted = new uint256[](count);
        for (uint256 i; i < count; ++i) {
            sorted[i] = keys[i];
        }
        for (uint256 i; i < count; ++i) {
            for (uint256 j = i + 1; j < count; ++j) {
                if (vm.addr(sorted[j]) < vm.addr(sorted[i])) (sorted[i], sorted[j]) = (sorted[j], sorted[i]);
            }
        }
        for (uint256 i; i < count; ++i) {
            (uint8 v, bytes32 r, bytes32 s) = vm.sign(sorted[i], txHash);
            signatures = abi.encodePacked(signatures, r, s, v);
        }
    }

    function _header() internal view returns (IProvenanceRegistry.ReleaseInput memory h) {
        h.manifestCid = _cid("manifest");
        h.manifestHash = _hash("manifest");
        h.label = "Safe release";
    }

    function _record(bytes32 subjectId, bytes memory content)
        internal
        view
        returns (IProvenanceRegistry.RecordInput memory r)
    {
        r.subjectId = subjectId;
        r.recordType = entityType;
        r.schemaId = entitySchema;
        r.contentHash = _hash(content);
        r.effectiveAt = 1_787_478_417;
        r.cid = _cid(content);
    }

    function _one(IProvenanceRegistry.RecordInput memory r)
        internal
        pure
        returns (IProvenanceRegistry.RecordInput[] memory batch)
    {
        batch = new IProvenanceRegistry.RecordInput[](1);
        batch[0] = r;
    }

    function _hash(bytes memory data) internal view returns (IProvenanceRegistry.HashRef memory) {
        return IProvenanceRegistry.HashRef({algorithm: 1, digest: keccak256(data), canonicalizationId: jcs});
    }

    function _cid(bytes memory data) internal pure returns (bytes memory) {
        return abi.encodePacked(hex"01551220", keccak256(data));
    }
}
