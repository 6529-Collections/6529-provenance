// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.37;

import {Test} from "forge-std/Test.sol";
import {ProvenanceRegistry} from "../src/ProvenanceRegistry.sol";
import {IProvenanceRegistry} from "../src/IProvenanceRegistry.sol";

/// @dev Golden vectors from real 6529 Network Museum records (test/fixtures/museum-vectors.json,
/// written by tools/make_vectors.py). They check that the registry's ID and hash rules are the
/// ones the Museum's own tooling already uses, byte for byte.
contract MuseumVectorsTest is Test {
    string internal json;
    ProvenanceRegistry internal registry;
    address internal owner = makeAddr("museum safe");

    function setUp() public {
        json = vm.readFile("test/fixtures/museum-vectors.json");
        registry = new ProvenanceRegistry(owner);
    }

    function key(uint256 i, string memory field) internal pure returns (string memory) {
        return string.concat(".records[", vm.toString(i), "].", field);
    }

    function test_CanonicalizationIdIsTheMuseumConstant() public view {
        assertEq(
            keccak256(bytes(vm.parseJsonString(json, ".canonicalization.literal"))),
            vm.parseJsonBytes32(json, ".canonicalization.id")
        );
        assertEq(
            vm.parseJsonBytes32(json, ".canonicalization.id"),
            0x886c7c89c308c459ca8a626e0ef36a5ea9f4c7a7b56aaf86c71a2ddf3b4f9044
        );
    }

    /// Each record's IDs come from its literals, and its CID and content hash cover the same bytes.
    function test_RecordVectorsAreConsistent() public view {
        for (uint256 i; i < 3; ++i) {
            bytes memory jcs = vm.parseJsonBytes(json, key(i, "payloadJcs"));
            bytes memory cid = vm.parseJsonBytes(json, key(i, "cid"));
            assertEq(keccak256(jcs), vm.parseJsonBytes32(json, key(i, "keccak256")), "keccak256");
            assertEq(sha256(jcs), vm.parseJsonBytes32(json, key(i, "sha256")), "sha256");
            assertEq(cid, abi.encodePacked(hex"01551220", sha256(jcs)), "raw CID");
            assertEq(
                keccak256(bytes(vm.parseJsonString(json, key(i, "subjectPreimage")))),
                vm.parseJsonBytes32(json, key(i, "subjectId")),
                "subjectId"
            );
            assertEq(
                keccak256(bytes(vm.parseJsonString(json, key(i, "recordTypeLiteral")))),
                vm.parseJsonBytes32(json, key(i, "recordTypeId")),
                "recordTypeId"
            );
            assertEq(
                keccak256(bytes(vm.parseJsonString(json, key(i, "schemaLiteral")))),
                vm.parseJsonBytes32(json, key(i, "schemaId")),
                "schemaId"
            );
        }
    }

    /// The Museum's records publish unchanged, and a reader gets back exactly what verifies them.
    function test_MuseumRecordsPublishAndVerify() public {
        vm.startPrank(owner);
        bytes32 jcsId = registry.registerCanonicalization("RFC8785_JCS", "");
        bytes memory schemaDoc = vm.parseJsonBytes(json, ".schema.documentJcs");
        bytes32 schemaDigest = vm.parseJsonBytes32(json, ".schema.keccak256");
        bytes memory schemaCid = vm.parseJsonBytes(json, ".schema.cid");
        // The real 22 KB PUBLIC_ENTITY_V1 document, stored on-chain and checked against its hash.
        registry.registerSchema(
            "PUBLIC_ENTITY_V1", IProvenanceRegistry.HashRef(1, schemaDigest, jcsId), schemaCid, schemaDoc
        );
        for (uint256 i = 1; i < 3; ++i) {
            bytes memory h = abi.encodePacked(keccak256(bytes(vm.parseJsonString(json, key(i, "schemaLiteral")))));
            registry.registerSchema(
                vm.parseJsonString(json, key(i, "schemaLiteral")),
                IProvenanceRegistry.HashRef(1, bytes32(h), jcsId),
                abi.encodePacked(hex"01551220", bytes32(h)),
                ""
            );
        }
        IProvenanceRegistry.RecordInput[] memory batch = new IProvenanceRegistry.RecordInput[](3);
        for (uint256 i; i < 3; ++i) {
            string memory typeLiteral = vm.parseJsonString(json, key(i, "recordTypeLiteral"));
            registry.registerRecordType(typeLiteral);
            batch[i] = IProvenanceRegistry.RecordInput({
                subjectId: vm.parseJsonBytes32(json, key(i, "subjectId")),
                recordType: keccak256(bytes(typeLiteral)),
                schemaId: vm.parseJsonBytes32(json, key(i, "schemaId")),
                contentHash: IProvenanceRegistry.HashRef(1, vm.parseJsonBytes32(json, key(i, "keccak256")), jcsId),
                // forge-lint: disable-next-line(unsafe-typecast)
                effectiveAt: uint64(vm.parseJsonUint(json, key(i, "effectiveAt"))),
                cid: vm.parseJsonBytes(json, key(i, "cid")),
                arweaveId: bytes32(0),
                label: vm.parseJsonString(json, key(i, "label")),
                expectedVersion: 0
            });
        }
        IProvenanceRegistry.ReleaseInput memory header;
        header.manifestCid = schemaCid;
        header.manifestHash = IProvenanceRegistry.HashRef(1, schemaDigest, jcsId);
        uint32 releaseId = registry.openRelease(header);
        registry.publish(releaseId, batch);
        registry.sealRelease(releaseId, 3);
        vm.stopPrank();

        assertEq(keccak256(registry.schemaDocument(keccak256("PUBLIC_ENTITY_V1"))), schemaDigest);
        for (uint256 i; i < 3; ++i) {
            IProvenanceRegistry.Version memory v = registry.current(vm.parseJsonBytes32(json, key(i, "subjectId")));
            bytes memory jcs = vm.parseJsonBytes(json, key(i, "payloadJcs"));
            // What a verifier does: the CID names the bytes, and the digest checks them.
            assertEq(v.cid, abi.encodePacked(hex"01551220", sha256(jcs)));
            assertEq(v.contentHash.digest, keccak256(jcs));
        }
        assertEq(
            registry.current(vm.parseJsonBytes32(json, key(0, "subjectId"))).label,
            unicode"Vera Molnár and Martin Grasser, Themes and Variations #210"
        );
    }
}
