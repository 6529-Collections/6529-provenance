// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.37;

import {Test, Vm} from "forge-std/Test.sol";
import {IProvenanceRegistry} from "../../src/IProvenanceRegistry.sol";

/// @dev A reference indexer. It rebuilds the registry from its event logs alone, then checks
/// that every read function of the live contract returns what the logs imply (rule EVT-1). It
/// is the test-side model of what an off-chain indexer must do; docs/integrators.md describes
/// the same rules for indexer authors.
contract RegistryIndexer is Test {
    address public immutable target;

    address internal _owner;
    address internal _pendingOwner;
    address internal _successor;
    /// Set by the `Frozen` event itself, not read from its time (rule AUT-4).
    bool internal _frozen;
    uint40 internal _frozenAt;
    uint40 internal _successorDeclaredAt;
    uint32 internal _sequenceCount;
    uint32 internal _releaseCount;
    uint32 internal _openReleaseId;

    address[] internal _publisherKeys;
    mapping(address => bool) internal _seenPublisher;
    mapping(address => bool) internal _publishers;
    IProvenanceRegistry.PublisherChange[] internal _publisherChanges;
    IProvenanceRegistry.OwnerRecord[] internal _owners;
    IProvenanceRegistry.Deletion[] internal _deletions;

    bytes32[] internal _subjectList;
    mapping(bytes32 => IProvenanceRegistry.Subject) internal _subjects;
    mapping(bytes32 => mapping(uint32 => IProvenanceRegistry.Version)) internal _versions;
    mapping(uint32 => IProvenanceRegistry.Release) internal _releases;

    bytes32[] internal _schemaIds;
    mapping(bytes32 => IProvenanceRegistry.Schema) internal _schemas;
    mapping(bytes32 => bytes) internal _documents;
    bytes32[] internal _recordTypeIds;
    mapping(bytes32 => IProvenanceRegistry.RecordType) internal _recordTypes;
    bytes32[] internal _canonicalizationIds;
    mapping(bytes32 => IProvenanceRegistry.Canonicalization) internal _canonicalizations;

    constructor(address registry) {
        target = registry;
    }

    /// @dev Applies every log the registry emitted; logs from other emitters are ignored.
    function ingest(Vm.Log[] memory logs) external {
        for (uint256 i; i < logs.length; ++i) {
            if (logs[i].emitter == target) _apply(logs[i]);
        }
    }

    function _apply(Vm.Log memory log) internal {
        bytes32 sig = log.topics[0];
        if (sig == IProvenanceRegistry.RecordPublished.selector) {
            bytes32 subjectId = log.topics[1];
            IProvenanceRegistry.Version memory v = abi.decode(log.data, (IProvenanceRegistry.Version));
            IProvenanceRegistry.Subject storage s = _subjects[subjectId];
            if (s.versionCount == 0) {
                _subjectList.push(subjectId);
                s.firstSequence = v.sequence;
            } else if (s.recordType != log.topics[2]) {
                // A new record type comes only from the owner, while no version is live (PUB-6).
                assertEq(v.publisher, _owner, "indexer: record type set by a key");
                assertEq(s.liveVersionCount, 0, "indexer: record type set over a live version");
            }
            // Topic 2 is the subject's record type from this version on.
            s.recordType = log.topics[2];
            assertEq(v.version, s.versionCount + 1, "indexer: version gap");
            assertEq(v.sequence, _sequenceCount + 1, "indexer: sequence gap");
            assertEq(uint256(log.topics[3]), v.releaseId, "indexer: release topic");
            assertEq(v.deletionId, 0, "indexer: published deleted");
            s.versionCount = v.version;
            s.liveVersionCount += 1;
            s.deleted = false;
            _versions[subjectId][v.version] = v;
            _sequenceCount = v.sequence;
        } else if (sig == IProvenanceRegistry.VersionsDeleted.selector) {
            IProvenanceRegistry.Deletion memory d;
            d.subjectId = log.topics[1];
            uint32 id = uint32(uint256(log.topics[2]));
            (d.fromVersion, d.toVersion, d.deletedCount, d.reasonDigest, d.deletedAt) =
                abi.decode(log.data, (uint32, uint32, uint32, bytes32, uint40));
            uint32 removed;
            for (uint256 i = d.fromVersion; i <= d.toVersion; ++i) {
                // forge-lint: disable-next-line(unsafe-typecast)
                if (_clear(_versions[d.subjectId][uint32(i)], id)) ++removed;
            }
            assertEq(removed, d.deletedCount, "indexer: deleted count");
            _subjects[d.subjectId].liveVersionCount -= removed;
            _recordDeletion(id, d);
        } else if (sig == IProvenanceRegistry.SubjectDeleted.selector) {
            IProvenanceRegistry.Deletion memory d;
            d.subjectId = log.topics[1];
            uint32 id = uint32(uint256(log.topics[2]));
            (d.toVersion, d.deletedCount, d.reasonDigest, d.deletedAt) =
                abi.decode(log.data, (uint32, uint32, bytes32, uint40));
            d.fromVersion = 1;
            d.wholeSubject = true;
            uint32 removed;
            for (uint256 i = 1; i <= d.toVersion; ++i) {
                // forge-lint: disable-next-line(unsafe-typecast)
                if (_clear(_versions[d.subjectId][uint32(i)], id)) ++removed;
            }
            assertEq(removed, d.deletedCount, "indexer: deleted count");
            IProvenanceRegistry.Subject storage s = _subjects[d.subjectId];
            s.deleted = true;
            s.liveVersionCount = 0;
            s.deletionId = id;
            _recordDeletion(id, d);
        } else if (sig == IProvenanceRegistry.ReleaseOpened.selector) {
            uint32 id = uint32(uint256(log.topics[1]));
            (uint32 firstSequence, IProvenanceRegistry.ReleaseInput memory h, uint40 openedAt) =
                abi.decode(log.data, (uint32, IProvenanceRegistry.ReleaseInput, uint40));
            IProvenanceRegistry.Release storage r = _releases[id];
            r.releaseId = id;
            r.openedBy = address(uint160(uint256(log.topics[2])));
            r.openedAt = openedAt;
            r.firstSequence = firstSequence;
            r.manifestCid = h.manifestCid;
            r.manifestHash = h.manifestHash;
            r.rootCid = h.rootCid;
            r.arweaveId = h.arweaveId;
            r.sourceCommit = h.sourceCommit;
            r.label = h.label;
            _releaseCount = id;
            _openReleaseId = id;
        } else if (sig == IProvenanceRegistry.ReleaseSealed.selector) {
            IProvenanceRegistry.Release storage r = _releases[uint32(uint256(log.topics[1]))];
            r.sealedBy = address(uint160(uint256(log.topics[2])));
            (r.recordCount, r.sealedAt) = abi.decode(log.data, (uint32, uint40));
            r.isSealed = true;
            _openReleaseId = 0;
        } else if (sig == IProvenanceRegistry.SchemaRegistered.selector) {
            bytes32 id = log.topics[1];
            IProvenanceRegistry.Schema storage s = _schemas[id];
            bytes memory document;
            (s.literal, s.documentHash, s.cid, s.chunks, document, s.registeredAt) =
                abi.decode(log.data, (string, IProvenanceRegistry.HashRef, bytes, address[], bytes, uint40));
            s.documentLength = uint32(document.length);
            _documents[id] = document;
            _schemaIds.push(id);
        } else if (sig == IProvenanceRegistry.RecordTypeRegistered.selector) {
            IProvenanceRegistry.RecordType storage t = _recordTypes[log.topics[1]];
            (t.literal, t.registeredAt) = abi.decode(log.data, (string, uint40));
            _recordTypeIds.push(log.topics[1]);
        } else if (sig == IProvenanceRegistry.CanonicalizationRegistered.selector) {
            IProvenanceRegistry.Canonicalization storage c = _canonicalizations[log.topics[1]];
            (c.literal, c.specCid, c.registeredAt) = abi.decode(log.data, (string, bytes, uint40));
            _canonicalizationIds.push(log.topics[1]);
        } else if (sig == IProvenanceRegistry.PublisherSet.selector) {
            address key = address(uint160(uint256(log.topics[1])));
            (bool authorized, uint256 index, uint40 changedAt) = abi.decode(log.data, (bool, uint256, uint40));
            assertEq(index, _publisherChanges.length, "indexer: publisher change index");
            _publishers[key] = authorized;
            _publisherChanges.push(
                IProvenanceRegistry.PublisherChange({publisher: key, authorized: authorized, changedAt: changedAt})
            );
            if (!_seenPublisher[key]) {
                _seenPublisher[key] = true;
                _publisherKeys.push(key);
            }
        } else if (sig == IProvenanceRegistry.OwnershipTransferStarted.selector) {
            _pendingOwner = address(uint160(uint256(log.topics[2])));
        } else if (sig == IProvenanceRegistry.OwnerChanged.selector) {
            _owner = address(uint160(uint256(log.topics[2])));
            _pendingOwner = address(0);
            (uint256 index, uint40 since) = abi.decode(log.data, (uint256, uint40));
            assertEq(index, _owners.length, "indexer: owner index");
            _owners.push(IProvenanceRegistry.OwnerRecord({owner: _owner, since: since}));
        } else if (sig == IProvenanceRegistry.Frozen.selector) {
            _frozen = true;
            _frozenAt = abi.decode(log.data, (uint40));
        } else if (sig == IProvenanceRegistry.SuccessorDeclared.selector) {
            _successor = address(uint160(uint256(log.topics[1])));
            _successorDeclaredAt = abi.decode(log.data, (uint40));
        } else {
            revert("indexer: unknown event");
        }
    }

    /// @dev Deletes a version not yet deleted; returns whether it did.
    function _clear(IProvenanceRegistry.Version storage v, uint32 deletionId) internal returns (bool) {
        if (v.deleted) return false;
        v.deleted = true;
        v.deletionId = deletionId;
        delete v.cid;
        delete v.arweaveId;
        delete v.label;
        return true;
    }

    function _recordDeletion(uint32 id, IProvenanceRegistry.Deletion memory d) internal {
        assertEq(id, _deletions.length + 1, "indexer: deletion ID");
        _deletions.push(d);
    }

    /// @dev Compares the rebuilt model with every read function of the live registry.
    function assertMatchesRegistry() external view {
        IProvenanceRegistry r = IProvenanceRegistry(target);
        assertEq(r.owner(), _owner, "owner");
        assertEq(r.pendingOwner(), _pendingOwner, "pendingOwner");
        assertEq(r.successor(), _successor, "successor");
        assertEq(r.successorDeclaredAt(), _successorDeclaredAt, "successorDeclaredAt");
        assertEq(r.frozen(), _frozen, "frozen");
        assertEq(r.frozenAt(), _frozenAt, "frozenAt");
        assertEq(r.ownerCount(), _owners.length, "ownerCount");
        for (uint256 i; i < _owners.length; ++i) {
            assertEq(keccak256(abi.encode(r.ownerAt(i))), keccak256(abi.encode(_owners[i])), "ownerAt");
        }
        assertEq(r.publisherChangeCount(), _publisherChanges.length, "publisherChangeCount");
        for (uint256 i; i < _publisherChanges.length; ++i) {
            assertEq(
                keccak256(abi.encode(r.publisherChangeAt(i))),
                keccak256(abi.encode(_publisherChanges[i])),
                "publisherChangeAt"
            );
        }
        assertEq(r.deletionCount(), _deletions.length, "deletionCount");
        for (uint256 i; i < _deletions.length; ++i) {
            // forge-lint: disable-next-line(unsafe-typecast)
            assertEq(keccak256(abi.encode(r.deletion(uint32(i + 1)))), keccak256(abi.encode(_deletions[i])), "deletion");
        }
        assertEq(r.sequenceCount(), _sequenceCount, "sequenceCount");
        assertEq(r.releaseCount(), _releaseCount, "releaseCount");
        assertEq(r.openReleaseId(), _openReleaseId, "openReleaseId");
        for (uint256 i; i < _publisherKeys.length; ++i) {
            assertEq(r.isPublisher(_publisherKeys[i]), _publishers[_publisherKeys[i]], "isPublisher");
        }

        assertEq(r.subjectCount(), _subjectList.length, "subjectCount");
        assertEq(
            keccak256(abi.encode(r.subjects(0, type(uint256).max))), keccak256(abi.encode(_subjectList)), "subjects"
        );
        for (uint256 i; i < _subjectList.length; ++i) {
            bytes32 id = _subjectList[i];
            IProvenanceRegistry.Subject memory s = _subjects[id];
            assertEq(keccak256(abi.encode(r.subject(id))), keccak256(abi.encode(s)), "subject");
            IProvenanceRegistry.Version[] memory live = r.getVersions(id, 1, type(uint32).max);
            assertEq(live.length, s.versionCount, "version count");
            for (uint256 v = 1; v <= s.versionCount; ++v) {
                // forge-lint: disable-next-line(unsafe-typecast)
                IProvenanceRegistry.Version memory model = _versions[id][uint32(v)];
                assertEq(keccak256(abi.encode(live[v - 1])), keccak256(abi.encode(model)), "version fields");
                // The single-version getter returns the same struct as the paged one.
                // forge-lint: disable-next-line(unsafe-typecast)
                assertEq(keccak256(abi.encode(r.getVersion(id, uint32(v)))), keccak256(abi.encode(model)), "getVersion");
            }
            _assertCurrent(r, id, s);
        }

        for (uint256 i = 1; i <= _releaseCount; ++i) {
            // forge-lint: disable-next-line(unsafe-typecast)
            uint32 id = uint32(i);
            IProvenanceRegistry.Release memory model = _releases[id];
            // The span of an open release, in 256 bits: it reaches 2^32 - 1 when the release holds
            // the last sequence (LIM-2).
            // forge-lint: disable-next-line(unsafe-typecast)
            if (!model.isSealed) model.recordCount = uint32(uint256(_sequenceCount) + 1 - model.firstSequence);
            assertEq(keccak256(abi.encode(r.getRelease(id))), keccak256(abi.encode(model)), "release");
        }

        assertEq(r.schemaCount(), _schemaIds.length, "schemaCount");
        for (uint256 i; i < _schemaIds.length; ++i) {
            bytes32 id = _schemaIds[i];
            assertEq(r.schemaAt(i), id, "schemaAt");
            assertEq(keccak256(abi.encode(r.schema(id))), keccak256(abi.encode(_schemas[id])), "schema");
            assertEq(keccak256(r.schemaDocument(id)), keccak256(_documents[id]), "schema document");
        }
        assertEq(r.recordTypeCount(), _recordTypeIds.length, "recordTypeCount");
        for (uint256 i; i < _recordTypeIds.length; ++i) {
            bytes32 id = _recordTypeIds[i];
            assertEq(r.recordTypeAt(i), id, "recordTypeAt");
            assertEq(keccak256(abi.encode(r.recordType(id))), keccak256(abi.encode(_recordTypes[id])), "recordType");
        }
        assertEq(r.canonicalizationCount(), _canonicalizationIds.length, "canonicalizationCount");
        for (uint256 i; i < _canonicalizationIds.length; ++i) {
            bytes32 id = _canonicalizationIds[i];
            assertEq(r.canonicalizationAt(i), id, "canonicalizationAt");
            assertEq(
                keccak256(abi.encode(r.canonicalization(id))),
                keccak256(abi.encode(_canonicalizations[id])),
                "canonicalization"
            );
        }
    }

    /// @dev DEL-8: `latest`, `current` and `findCurrent` against the model, results and errors.
    function _assertCurrent(IProvenanceRegistry r, bytes32 id, IProvenanceRegistry.Subject memory s) internal view {
        // `latest` returns the whole newest version, deleted or not.
        assertEq(keccak256(abi.encode(r.latest(id))), keccak256(abi.encode(_versions[id][s.versionCount])), "latest");
        uint32 expected;
        if (!s.deleted) {
            for (uint256 v = s.versionCount; v != 0; --v) {
                // forge-lint: disable-next-line(unsafe-typecast)
                if (!_versions[id][uint32(v)].deleted) {
                    // forge-lint: disable-next-line(unsafe-typecast)
                    expected = uint32(v);
                    break;
                }
            }
        }
        bytes4 expectedError;
        if (s.deleted) expectedError = IProvenanceRegistry.SubjectIsDeleted.selector;
        else if (expected == 0) expectedError = IProvenanceRegistry.NoCurrentVersion.selector;

        try r.current(id) returns (IProvenanceRegistry.Version memory v) {
            assertEq(expectedError, bytes4(0), "current returned where the model has none");
            assertEq(keccak256(abi.encode(v)), keccak256(abi.encode(_versions[id][expected])), "current");
        } catch (bytes memory reason) {
            assertTrue(
                expectedError != bytes4(0) && reason.length >= 4, "current reverted where the model has a version"
            );
            assertEq(bytes4(reason), expectedError, "current error");
        }

        if (expectedError != bytes4(0)) {
            try r.findCurrent(id, 0, 1) returns (uint32, uint32) {
                revert("indexer: findCurrent returned where the model has none");
            } catch (bytes memory reason) {
                assertTrue(reason.length >= 4, "findCurrent reverted with no error");
                assertEq(bytes4(reason), expectedError, "findCurrent error");
            }
            return;
        }
        // One version per call, resuming each time, ends at the same version as `current`.
        uint32 from;
        uint32 found;
        for (uint256 calls; calls < s.versionCount; ++calls) {
            (uint32 v, uint32 resumeAt) = r.findCurrent(id, from, 1);
            if (v != 0) {
                found = v;
                break;
            }
            assertTrue(resumeAt != 0, "findCurrent stopped without a version");
            from = resumeAt;
        }
        assertEq(found, expected, "findCurrent");
        assertEq(
            keccak256(abi.encode(r.getVersion(id, found))),
            keccak256(abi.encode(_versions[id][expected])),
            "findCurrent version fields"
        );
        (uint32 whole,) = r.findCurrent(id, 0, s.versionCount);
        assertEq(whole, expected, "findCurrent over every version");
    }

    function subjectList() external view returns (bytes32[] memory) {
        return _subjectList;
    }
}
