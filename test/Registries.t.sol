// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.37;

import {RegistryFixture} from "./utils/RegistryFixture.sol";
import {IProvenanceRegistry} from "../src/IProvenanceRegistry.sol";
import {SSTORE2} from "../src/SSTORE2.sol";

/// @dev Rules REG-1 to REG-5 in docs/specification.md.
contract RegistriesTest is RegistryFixture {
    // REG-2: the IDs the Network Museum already uses are reproduced from their literals.
    function test_Ids_MatchTheMuseumConstants() public view {
        assertEq(jcs, 0x886c7c89c308c459ca8a626e0ef36a5ea9f4c7a7b56aaf86c71a2ddf3b4f9044);
        assertEq(entitySchema, keccak256("PUBLIC_ENTITY_V1"));
        assertEq(entitySchema, 0xd8aef6592fe156c4c3c10e59de540f5cdf8b130eedca322e0e22b30764bee1a9);
        assertEq(publicEntity, keccak256("PUBLIC_ENTITY"));
    }

    // REG-1
    function test_Register_OwnerOnly() public {
        vm.startPrank(publisher);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.NotOwner.selector, publisher));
        registry.registerRecordType("X");
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.NotOwner.selector, publisher));
        registry.registerCanonicalization("X", "");
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.NotOwner.selector, publisher));
        registry.registerSchema("X", keccakRef("x"), cidOf("x"), "");
        vm.stopPrank();
    }

    // REG-2
    function test_Register_RejectsBadLiterals() public {
        string[5] memory bad = ["", "HAS SPACE", "TAB\t", unicode"CAFÉ", string(new bytes(129))];
        vm.startPrank(owner);
        for (uint256 i; i < bad.length; ++i) {
            vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.InvalidLiteral.selector, bad[i]));
            registry.registerRecordType(bad[i]);
            vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.InvalidLiteral.selector, bad[i]));
            registry.registerCanonicalization(bad[i], "");
            vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.InvalidLiteral.selector, bad[i]));
            registry.registerSchema(bad[i], keccakRef("x"), cidOf("x"), "");
        }
        vm.stopPrank();
    }

    // REG-2: the full printable range, at the maximum length.
    function test_Register_AcceptsPrintableAsciiUpTo128Bytes() public {
        bytes memory literal = new bytes(128);
        for (uint256 i; i < 128; ++i) {
            literal[i] = bytes1(uint8(0x21 + (i % 94)));
        }
        vm.prank(owner);
        bytes32 id = registry.registerRecordType(string(literal));
        assertEq(id, keccak256(literal));
        assertEq(registry.recordType(id).literal, string(literal));
    }

    // REG-3
    function test_Register_RejectsDuplicates() public {
        vm.startPrank(owner);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.RecordTypeAlreadyRegistered.selector, publicEntity));
        registry.registerRecordType("PUBLIC_ENTITY");
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.CanonicalizationAlreadyRegistered.selector, jcs));
        registry.registerCanonicalization("RFC8785_JCS", "");
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.SchemaAlreadyRegistered.selector, entitySchema));
        registry.registerSchema("PUBLIC_ENTITY_V1", keccakRef("other"), cidOf("other"), "");
        vm.stopPrank();
    }

    // REG-1, REG-3: registrations are stored, enumerable and emitted.
    function test_Register_StoresAndEnumerates() public {
        bytes memory spec = cidOf("jcs spec");
        vm.expectEmit(address(registry));
        emit IProvenanceRegistry.CanonicalizationRegistered(
            keccak256("RAW_BYTES_LF"), "RAW_BYTES_LF", spec, uint40(block.timestamp)
        );
        vm.prank(owner);
        bytes32 raw = registry.registerCanonicalization("RAW_BYTES_LF", spec);

        IProvenanceRegistry.Canonicalization memory c = registry.canonicalization(raw);
        assertEq(c.literal, "RAW_BYTES_LF");
        assertEq(c.specCid, spec);
        assertEq(c.registeredAt, block.timestamp);
        assertEq(registry.canonicalizationCount(), 2);
        assertEq(registry.canonicalizationAt(0), jcs);
        assertEq(registry.canonicalizationAt(1), raw);
        assertEq(registry.recordTypeCount(), 2);
        assertEq(registry.recordTypeAt(1), publicRelation);
        assertEq(registry.schemaCount(), 1);
        assertEq(registry.schemaAt(0), entitySchema);
    }

    function test_Register_RejectsBadSpecCid() public {
        vm.prank(owner);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.InvalidCid.selector, bytes(hex"01")));
        registry.registerCanonicalization("X", hex"01");
    }

    // REG-4
    function test_RegisterSchema_HashOnlyWithCid() public view {
        IProvenanceRegistry.Schema memory s = registry.schema(entitySchema);
        assertEq(s.literal, "PUBLIC_ENTITY_V1");
        assertEq(s.documentHash.digest, keccak256("schema document"));
        assertEq(s.cid, cidOf("schema document"));
        assertEq(s.chunks.length, 0);
        assertEq(s.documentLength, 0);
        assertEq(registry.schemaDocument(entitySchema).length, 0);
    }

    // REG-4
    function test_RegisterSchema_NeedsCidOrDocument() public {
        vm.prank(owner);
        vm.expectRevert(IProvenanceRegistry.NoStorageLocation.selector);
        registry.registerSchema("X_V1", keccakRef("x"), "", "");
    }

    // REG-4
    function test_RegisterSchema_RejectsInvalidHash() public {
        IProvenanceRegistry.HashRef memory h = keccakRef("x");
        h.algorithm = 9;
        vm.prank(owner);
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.InvalidHash.selector, uint16(9), h.digest));
        registry.registerSchema("X_V1", h, cidOf("x"), "");

        h = keccakRef("x");
        h.canonicalizationId = keccak256("UNKNOWN");
        vm.prank(owner);
        vm.expectRevert(
            abi.encodeWithSelector(IProvenanceRegistry.UnknownCanonicalization.selector, keccak256("UNKNOWN"))
        );
        registry.registerSchema("X_V1", h, cidOf("x"), "");
    }

    // REG-4, REG-5
    function test_RegisterSchema_StoresDocumentOnChain() public {
        bytes memory doc = bytes('{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object"}');
        vm.prank(owner);
        bytes32 id = registry.registerSchema("SMALL_V1", keccakRef(doc), "", doc);
        IProvenanceRegistry.Schema memory s = registry.schema(id);
        assertEq(s.chunks.length, 1);
        assertEq(s.documentLength, doc.length);
        assertEq(s.cid.length, 0);
        assertEq(registry.schemaDocument(id), doc);
        assertEq(s.chunks[0].code.length, doc.length + 1);
        assertEq(uint8(s.chunks[0].code[0]), 0);
    }

    // REG-4: SHA-256 documents are checked with SHA-256.
    function test_RegisterSchema_VerifiesSha256Document() public {
        bytes memory doc = "sha document";
        IProvenanceRegistry.HashRef memory h =
            IProvenanceRegistry.HashRef({algorithm: 2, digest: sha256(doc), canonicalizationId: jcs});
        vm.prank(owner);
        bytes32 id = registry.registerSchema("SHA_V1", h, "", doc);
        assertEq(registry.schemaDocument(id), doc);
    }

    // REG-4
    function test_RegisterSchema_RejectsMismatchedDocument() public {
        vm.prank(owner);
        vm.expectRevert(
            abi.encodeWithSelector(
                IProvenanceRegistry.DocumentHashMismatch.selector, keccak256("declared"), keccak256("actual")
            )
        );
        registry.registerSchema("X_V1", keccakRef("declared"), "", "actual");

        // A declared digest below and one above the computed one both revert: the check is
        // equality, not an ordering.
        bytes32[2] memory declared = [bytes32(uint256(1)), bytes32(type(uint256).max)];
        for (uint256 i; i < 2; ++i) {
            IProvenanceRegistry.HashRef memory h = keccakRef("");
            h.digest = declared[i];
            vm.prank(owner);
            vm.expectRevert(
                abi.encodeWithSelector(
                    IProvenanceRegistry.DocumentHashMismatch.selector, declared[i], keccak256("actual")
                )
            );
            registry.registerSchema("X_V1", h, "", "actual");
        }
    }

    // REG-5: whatever gas the caller supplies, a registration that succeeds stores a data contract
    // for its chunk. Success is monotone in gas, so the least gas that succeeds is where a
    // registration would first get through with a CREATE that ran out of gas; there the stored
    // chunk must still hold the document.
    function test_RegisterSchema_LeastGasThatSucceedsStoresTheChunk() public {
        bytes memory doc = new bytes(SSTORE2.MAX_CHUNK_BYTES);
        doc[0] = 0x7b;
        bytes memory data = abi.encodeCall(registry.registerSchema, ("STARVED_V1", keccakRef(doc), "", doc));
        uint256 start = vm.snapshotState();
        uint256 lo = 1_000_000;
        uint256 hi = 12_000_000;
        while (hi - lo > 32) {
            uint256 mid = (lo + hi) / 2;
            vm.prank(owner);
            (bool ok,) = address(registry).call{gas: mid}(data);
            vm.revertToState(start);
            if (ok) hi = mid;
            else lo = mid;
        }
        vm.prank(owner);
        (bool success,) = address(registry).call{gas: hi}(data);
        assertTrue(success, "the search did not end on a success");
        IProvenanceRegistry.Schema memory s = registry.schema(keccak256("STARVED_V1"));
        assertEq(s.chunks[0].code.length, doc.length + 1, "empty chunk stored");
        assertEq(keccak256(registry.schemaDocument(keccak256("STARVED_V1"))), keccak256(doc));
    }

    // REG-5: a document longer than one data contract is split and read back in order.
    function test_RegisterSchema_SplitsLargeDocument() public {
        bytes memory doc = new bytes(SSTORE2.MAX_CHUNK_BYTES * 2 + 7);
        for (uint256 i; i < doc.length; ++i) {
            doc[i] = bytes1(uint8(i * 31));
        }
        vm.prank(owner);
        bytes32 id = registry.registerSchema("LARGE_V1", keccakRef(doc), cidOf(doc), doc);
        IProvenanceRegistry.Schema memory s = registry.schema(id);
        assertEq(s.chunks.length, 3);
        assertEq(s.chunks[0].code.length, SSTORE2.MAX_CHUNK_BYTES + 1);
        assertEq(s.chunks[2].code.length, 8);
        assertEq(keccak256(registry.schemaDocument(id)), keccak256(doc));
    }

    // REG-5: a document over 65,535 bytes keeps its full length; lengths are stored in 32 bits.
    function test_RegisterSchema_DocumentOver16BitLength() public {
        bytes memory doc = new bytes(70_000);
        for (uint256 i; i < doc.length; ++i) {
            doc[i] = bytes1(uint8(i * 7));
        }
        vm.prank(owner);
        bytes32 id = registry.registerSchema("HUGE_V1", keccakRef(doc), "", doc);
        assertEq(registry.schema(id).documentLength, 70_000);
        assertEq(registry.schema(id).chunks.length, 3);
        assertEq(keccak256(registry.schemaDocument(id)), keccak256(doc));
    }

    // REG-6: a canonicalization past position 255 is stored and read back exactly.
    function test_CanonicalizationPositionAbove255() public {
        vm.startPrank(owner);
        bytes32 last;
        for (uint256 i; i < 300; ++i) {
            last = registry.registerCanonicalization(string.concat("CANON_", vm.toString(i)), "");
        }
        vm.stopPrank();
        assertEq(registry.canonicalizationCount(), 301);
        IProvenanceRegistry.RecordInput memory r = record(SUBJECT_A, "a1", 0);
        r.contentHash.canonicalizationId = last;
        publishInRelease(r);
        assertEq(registry.getVersion(SUBJECT_A, 1).contentHash.canonicalizationId, last);
    }

    // REG-5: exactly one full chunk stays one chunk.
    function test_RegisterSchema_ExactChunkBoundary() public {
        bytes memory doc = new bytes(SSTORE2.MAX_CHUNK_BYTES);
        vm.prank(owner);
        bytes32 id = registry.registerSchema("EXACT_V1", keccakRef(doc), "", doc);
        assertEq(registry.schema(id).chunks.length, 1);
        assertEq(keccak256(registry.schemaDocument(id)), keccak256(doc));
    }

    function test_RegisterSchema_Emits() public {
        bytes memory doc = "doc";
        address[] memory chunks = new address[](1);
        chunks[0] = vm.computeCreateAddress(address(registry), vm.getNonce(address(registry)));
        vm.expectEmit(address(registry));
        emit IProvenanceRegistry.SchemaRegistered(
            keccak256("DOC_V1"), "DOC_V1", keccakRef(doc), "", chunks, doc, uint40(block.timestamp)
        );
        vm.prank(owner);
        registry.registerSchema("DOC_V1", keccakRef(doc), "", doc);
    }

    function test_Reads_RevertForUnknownIds() public {
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.UnknownSchema.selector, bytes32(uint256(1))));
        registry.schema(bytes32(uint256(1)));
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.UnknownSchema.selector, bytes32(uint256(1))));
        registry.schemaDocument(bytes32(uint256(1)));
        vm.expectRevert(abi.encodeWithSelector(IProvenanceRegistry.UnknownRecordType.selector, bytes32(uint256(1))));
        registry.recordType(bytes32(uint256(1)));
        vm.expectRevert(
            abi.encodeWithSelector(IProvenanceRegistry.UnknownCanonicalization.selector, bytes32(uint256(1)))
        );
        registry.canonicalization(bytes32(uint256(1)));
    }
}
