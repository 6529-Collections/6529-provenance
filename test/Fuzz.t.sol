// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.37;

import {RegistryFixture} from "./utils/RegistryFixture.sol";
import {IProvenanceRegistry} from "../src/IProvenanceRegistry.sol";

/// @dev Property tests: each input rule is checked against an independent predicate written
/// from docs/specification.md, over random inputs.
contract FuzzTest is RegistryFixture {
    uint32 internal releaseId;

    function setUp() public override {
        super.setUp();
        releaseId = openRelease();
    }

    function tryPublish(IProvenanceRegistry.RecordInput memory r) internal returns (bool ok) {
        vm.prank(owner);
        (ok,) = address(registry).call(abi.encodeCall(registry.publish, (releaseId, one(r))));
    }

    // CID-1, PUB-3
    function testFuzz_CidRule(bytes memory cid, bool withArweave) public {
        IProvenanceRegistry.RecordInput memory r = record(SUBJECT_A, "a1", 0);
        r.cid = cid;
        if (withArweave) r.arweaveId = ARWEAVE_ID;
        bool wellFormed = cid.length >= 34 && cid.length <= 64 && cid[0] == 0x01;
        bool expected = cid.length == 0 ? withArweave : wellFormed;
        assertEq(tryPublish(r), expected);
    }

    // CID-1: the same rule with lengths spread evenly around the bounds.
    function testFuzz_CidLengths(uint8 length, uint8 firstByte) public {
        bytes memory cid = new bytes(length);
        if (length != 0) cid[0] = bytes1(firstByte);
        IProvenanceRegistry.RecordInput memory r = record(SUBJECT_A, "a1", 0);
        r.cid = cid;
        r.arweaveId = ARWEAVE_ID;
        bool expected = length == 0 || (length >= 34 && length <= 64 && firstByte == 1);
        assertEq(tryPublish(r), expected);
    }

    // PUB-4
    function testFuzz_LabelRule(uint256 length) public {
        length = bound(length, 0, 600);
        IProvenanceRegistry.RecordInput memory r = record(SUBJECT_A, "a1", 0);
        r.label = string(new bytes(length));
        assertEq(tryPublish(r), length <= 256);
    }

    // PUB-2: `effectiveAt` publishes exactly when it is 1 to 2^40 - 1.
    function testFuzz_EffectiveAtRule(uint64 effectiveAt) public {
        IProvenanceRegistry.RecordInput memory r = record(SUBJECT_A, "a1", 0);
        r.effectiveAt = effectiveAt;
        assertEq(tryPublish(r), effectiveAt != 0 && effectiveAt <= type(uint40).max);
    }

    // PUB-2: the same rule with values spread evenly around the upper bound, where seconds and
    // milliseconds meet.
    function testFuzz_EffectiveAtNearTheBound(uint64 offset, bool above) public {
        offset = uint64(bound(offset, 0, 1e12));
        uint64 effectiveAt = above ? uint64(type(uint40).max) + 1 + offset : uint64(type(uint40).max) - offset;
        IProvenanceRegistry.RecordInput memory r = record(SUBJECT_A, "a1", 0);
        r.effectiveAt = effectiveAt;
        assertEq(tryPublish(r), !above);
    }

    // PUB-2
    function testFuzz_HashRule(uint16 algorithm, bytes32 digest) public {
        IProvenanceRegistry.RecordInput memory r = record(SUBJECT_A, "a1", 0);
        r.contentHash.algorithm = algorithm;
        r.contentHash.digest = digest;
        assertEq(tryPublish(r), (algorithm == 1 || algorithm == 2) && digest != bytes32(0));
    }

    // PUB-5
    function testFuzz_ExpectedVersionRule(uint8 published, uint32 expected) public {
        uint256 n = bound(published, 0, 5);
        for (uint256 i; i < n; ++i) {
            // forge-lint: disable-next-line(unsafe-typecast)
            publishOne(releaseId, record(SUBJECT_A, abi.encode(i), uint32(i)));
        }
        IProvenanceRegistry.RecordInput memory r = record(SUBJECT_A, "next", expected);
        assertEq(tryPublish(r), expected == n);
    }

    // REG-2
    function testFuzz_LiteralRule(bytes memory literal) public {
        bool expected = literal.length != 0 && literal.length <= 128;
        for (uint256 i; i < literal.length && expected; ++i) {
            expected = uint8(literal[i]) >= 0x21 && uint8(literal[i]) <= 0x7e;
        }
        // The fixture already registered PUBLIC_ENTITY and PUBLIC_RELATION (rule REG-3).
        bytes32 id = keccak256(literal);
        if (id == publicEntity || id == publicRelation) expected = false;
        vm.prank(owner);
        (bool ok, bytes memory ret) =
            address(registry).call(abi.encodeCall(registry.registerRecordType, (string(literal))));
        assertEq(ok, expected);
        if (ok) assertEq(abi.decode(ret, (bytes32)), keccak256(literal));
    }

    // PUB-8, PUB-9: any valid input round-trips exactly.
    function testFuzz_PublishRoundTrip(
        bytes32 subjectId,
        bytes32 digest,
        bool sha,
        uint64 effectiveAt,
        bytes32 cidDigest,
        bytes32 arweaveId,
        uint8 labelLength
    ) public {
        vm.assume(subjectId != bytes32(0) && digest != bytes32(0));
        effectiveAt = uint64(bound(effectiveAt, 1, type(uint40).max));
        IProvenanceRegistry.RecordInput memory r;
        r.subjectId = subjectId;
        r.recordType = publicEntity;
        r.schemaId = entitySchema;
        r.contentHash = IProvenanceRegistry.HashRef(sha ? 2 : 1, digest, jcs);
        r.effectiveAt = effectiveAt;
        r.cid = abi.encodePacked(hex"01701220", cidDigest);
        r.arweaveId = arweaveId;
        r.label = string(new bytes(labelLength));
        publishOne(releaseId, r);

        IProvenanceRegistry.Version memory v = registry.getVersion(subjectId, 1);
        assertEq(v.contentHash.algorithm, r.contentHash.algorithm);
        assertEq(v.contentHash.digest, digest);
        assertEq(v.effectiveAt, effectiveAt);
        assertEq(v.cid, r.cid);
        assertEq(v.arweaveId, arweaveId);
        assertEq(bytes(v.label).length, bytes(r.label).length);
        assertEq(v.publisher, owner);
        assertEq(v.sequence, 1);
    }

    // REG-5: documents of any length round-trip through their data contracts.
    function testFuzz_SchemaDocumentRoundTrip(uint256 length, uint256 salt) public {
        length = bound(length, 1, 60_000);
        bytes memory doc = new bytes(length);
        for (uint256 i; i < length; i += 32) {
            bytes32 word = keccak256(abi.encode(salt, i));
            for (uint256 j; j < 32 && i + j < length; ++j) {
                doc[i + j] = word[j];
            }
        }
        vm.prank(owner);
        bytes32 id = registry.registerSchema("FUZZ_V1", keccakRef(doc), "", doc);
        assertEq(keccak256(registry.schemaDocument(id)), keccak256(doc));
        assertEq(registry.schema(id).chunks.length, (length + 24_574) / 24_575);
    }

    // DEL-9: over histories of 50 to 100 versions, with the current version anywhere, every version
    // above it deleted and a random set below it deleted, paging `findCurrent` with any window ends
    // at `current`'s answer. Each call that finds nothing reads its whole window and resumes just
    // below it, so the number of calls is the one the window gives.
    function testFuzz_FindCurrentPagesToCurrent(uint256 count, uint256 liveSeed, uint256 window, uint256 holes) public {
        bytes32 subjectId = keccak256("findCurrent fuzz");
        uint32 n = uint32(bound(count, 50, 100));
        uint32 live = uint32(bound(liveSeed, 1, n));
        uint32 w = uint32(bound(window, 1, n + 2));

        IProvenanceRegistry.RecordInput[] memory batch = new IProvenanceRegistry.RecordInput[](n);
        for (uint32 v; v < n; ++v) {
            batch[v] = record(subjectId, abi.encode(v), v);
        }
        vm.startPrank(owner);
        registry.publish(releaseId, batch);
        if (live < n) registry.deleteVersions(subjectId, live + 1, n, bytes32(0));
        // Deleted versions below the current one must not change the answer.
        for (uint32 v = 1; v < live; ++v) {
            if (uint256(keccak256(abi.encode(holes, v))) % 3 == 0) registry.deleteVersion(subjectId, v, bytes32(0));
        }
        vm.stopPrank();
        assertEq(registry.current(subjectId).version, live);

        uint32 from;
        uint32 calls;
        while (true) {
            uint32 start = from == 0 ? n : from;
            (uint32 version, uint32 resumeAt) = registry.findCurrent(subjectId, from, w);
            ++calls;
            if (version != 0) {
                assertEq(version, live);
                assertEq(resumeAt, 0);
                break;
            }
            assertGe(start - live, w);
            assertEq(resumeAt, start - w);
            from = resumeAt;
        }
        assertEq(calls, (n - live) / w + 1);
        (uint32 whole,) = registry.findCurrent(subjectId, 0, n);
        assertEq(whole, live);
    }

    // RD-1: paging returns the right window for any offset and limit.
    function testFuzz_SubjectPaging(uint8 total, uint256 offset, uint256 limit) public {
        uint256 n = bound(total, 0, 20);
        if (n != 0) {
            IProvenanceRegistry.RecordInput[] memory batch = new IProvenanceRegistry.RecordInput[](n);
            for (uint256 i; i < n; ++i) {
                batch[i] = record(keccak256(abi.encode(i)), abi.encode(i), 0);
            }
            vm.prank(owner);
            registry.publish(releaseId, batch);
        }
        bytes32[] memory page = registry.subjects(offset, limit);
        uint256 expected = offset >= n ? 0 : (limit < n - offset ? limit : n - offset);
        assertEq(page.length, expected);
        for (uint256 i; i < page.length; ++i) {
            assertEq(page[i], keccak256(abi.encode(offset + i)));
        }
    }
}
