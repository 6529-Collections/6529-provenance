// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.37;

import {IProvenanceRegistry} from "../../src/IProvenanceRegistry.sol";
import {ProvenanceRegistry} from "../../src/ProvenanceRegistry.sol";

/// @dev An account the harness acts through, so the harness needs no cheatcodes and runs
/// unchanged under Medusa, Echidna and Forge.
contract Actor {
    function call(address target, bytes calldata data) external returns (bool ok, bytes memory ret) {
        (ok, ret) = target.call(data);
    }
}

/// @dev Stateful fuzzing harness for Medusa (docs/testing.md#second-fuzzer). Every action is a
/// public function the fuzzer calls with random arguments; every `property_` function must
/// return true after every call.
///
/// The harness keeps its own model of the registry, written from docs/specification.md and not
/// from the contract: which calls should succeed, and what each subject and version should hold
/// after them. It predicts the outcome of each call before making it, so a call the model
/// expects to fail that succeeds, or the reverse, breaks `property_ModelPredictsEveryOutcome`.
/// This is a differential test of the contract against a second implementation of the rules,
/// independent of the Forge handler in test/invariant/.
contract RegistryMedusa {
    uint256 internal constant SUBJECTS = 6;
    uint32 internal constant MAX_VERSIONS = 12;

    ProvenanceRegistry public registry;
    Actor public owner;
    Actor public publisher;
    Actor public stranger;
    bytes32 internal canon;
    bytes32 internal recordType;
    bytes32 internal schemaId;

    // The model.
    uint32 public modelSequenceCount;
    uint32 public modelReleaseCount;
    uint32 public modelOpenRelease;
    bool public modelFrozen;
    bool public modelPublisherAuthorized = true;
    mapping(bytes32 subjectId => uint32 count) public modelVersionCount;
    mapping(bytes32 subjectId => bool deleted) public modelSubjectDeleted;
    mapping(bytes32 subjectId => mapping(uint32 version => bool deleted)) public modelVersionDeleted;
    uint32 public modelDeletionCount;

    bool public outcomeMismatch;
    bool public unauthorizedWriteSucceeded;
    string public lastMismatch;
    uint256 internal nonce;

    constructor() {
        owner = new Actor();
        publisher = new Actor();
        stranger = new Actor();
        registry = new ProvenanceRegistry(address(owner));
        canon =
            abi.decode(_must(owner, abi.encodeCall(registry.registerCanonicalization, ("RFC8785_JCS", ""))), (bytes32));
        recordType = abi.decode(_must(owner, abi.encodeCall(registry.registerRecordType, ("PUBLIC_ENTITY"))), (bytes32));
        IProvenanceRegistry.HashRef memory h = IProvenanceRegistry.HashRef(1, keccak256("schema"), canon);
        schemaId = abi.decode(
            _must(owner, abi.encodeCall(registry.registerSchema, ("PUBLIC_ENTITY_V1", h, _cid(h.digest), ""))),
            (bytes32)
        );
        _must(owner, abi.encodeCall(registry.setPublisher, (address(publisher), true)));
    }

    // ---------------------------------------------------------------------------------------
    // Actions
    // ---------------------------------------------------------------------------------------

    function openRelease(bool asPublisher) public {
        Actor who = asPublisher ? publisher : owner;
        bool expected = _canPublish(who) && !modelFrozen && modelOpenRelease == 0;
        IProvenanceRegistry.ReleaseInput memory h;
        h.manifestCid = _cid(keccak256(abi.encode("manifest", ++nonce)));
        h.manifestHash = IProvenanceRegistry.HashRef(1, keccak256(abi.encode(nonce)), canon);
        if (_expect(who, abi.encodeCall(registry.openRelease, (h)), expected, "openRelease")) {
            modelOpenRelease = ++modelReleaseCount;
        }
    }

    /// Publishes up to four inputs for random subjects of the pool, in one batch.
    function publish(bool asPublisher, uint256 seed, uint8 size) public {
        Actor who = asPublisher ? publisher : owner;
        uint256 n = 1 + uint256(size) % 4;
        IProvenanceRegistry.RecordInput[] memory batch = new IProvenanceRegistry.RecordInput[](n);
        bytes32[] memory ids = new bytes32[](n);
        uint32[] memory next = new uint32[](n);
        for (uint256 i; i < n; ++i) {
            ids[i] = _subject(seed >> (8 * i));
            uint32 expectedVersion = modelVersionCount[ids[i]];
            for (uint256 j; j < i; ++j) {
                if (ids[j] == ids[i]) expectedVersion = next[j];
            }
            next[i] = expectedVersion + 1;
            batch[i] = _record(ids[i], expectedVersion);
        }
        bool expected = _canPublish(who) && !modelFrozen && modelOpenRelease != 0;
        for (uint256 i; i < n; ++i) {
            if (next[i] > MAX_VERSIONS) return;
            // Only the owner restores a deleted subject (DEL-6).
            if (modelSubjectDeleted[ids[i]] && address(who) != address(owner)) expected = false;
        }
        if (_expect(who, abi.encodeCall(registry.publish, (modelOpenRelease, batch)), expected, "publish")) {
            for (uint256 i; i < n; ++i) {
                modelVersionCount[ids[i]] = next[i];
                modelSubjectDeleted[ids[i]] = false;
            }
            modelSequenceCount += uint32(n);
        }
    }

    function sealRelease(bool asPublisher, bool wrongCount) public {
        Actor who = asPublisher ? publisher : owner;
        uint32 count =
            modelOpenRelease == 0 ? 0 : modelSequenceCount + 1 - registry.getRelease(modelOpenRelease).firstSequence;
        if (wrongCount) ++count;
        bool expected = _canPublish(who) && !modelFrozen && modelOpenRelease != 0 && !wrongCount;
        if (_expect(who, abi.encodeCall(registry.sealRelease, (modelOpenRelease, count)), expected, "sealRelease")) {
            modelOpenRelease = 0;
        }
    }

    function deleteVersion(uint256 seed, uint32 version) public {
        bytes32 id = _subject(seed);
        uint32 count = modelVersionCount[id];
        version = count == 0 ? version : 1 + version % (count + 1); // sometimes one past the end
        bool expected = count != 0 && version >= 1 && version <= count && !modelVersionDeleted[id][version];
        if (_expect(
                owner, abi.encodeCall(registry.deleteVersion, (id, version, bytes32(seed))), expected, "deleteVersion"
            )) {
            modelVersionDeleted[id][version] = true;
            ++modelDeletionCount;
        }
    }

    function deleteVersions(uint256 seed, uint32 fromVersion, uint32 toVersion) public {
        bytes32 id = _subject(seed);
        uint32 count = modelVersionCount[id];
        if (count != 0) {
            fromVersion = fromVersion % (count + 2);
            toVersion = toVersion % (count + 2);
        }
        bool validRange = count != 0 && fromVersion >= 1 && fromVersion <= toVersion && toVersion <= count;
        bool anyLive;
        if (validRange) {
            for (uint32 v = fromVersion; v <= toVersion; ++v) {
                if (!modelVersionDeleted[id][v]) anyLive = true;
            }
        }
        bytes memory data = abi.encodeCall(registry.deleteVersions, (id, fromVersion, toVersion, bytes32(seed)));
        if (_expect(owner, data, validRange && anyLive, "deleteVersions")) {
            for (uint32 v = fromVersion; v <= toVersion; ++v) {
                modelVersionDeleted[id][v] = true;
            }
            ++modelDeletionCount;
        }
    }

    function deleteSubject(uint256 seed) public {
        bytes32 id = _subject(seed);
        uint32 count = modelVersionCount[id];
        bool expected = count != 0 && !modelSubjectDeleted[id];
        if (_expect(owner, abi.encodeCall(registry.deleteSubject, (id, bytes32(seed))), expected, "deleteSubject")) {
            for (uint32 v = 1; v <= count; ++v) {
                modelVersionDeleted[id][v] = true;
            }
            modelSubjectDeleted[id] = true;
            ++modelDeletionCount;
        }
    }

    function togglePublisher() public {
        bool target = !modelPublisherAuthorized;
        bytes memory data = abi.encodeCall(registry.setPublisher, (address(publisher), target));
        if (_expect(owner, data, !modelFrozen, "setPublisher")) modelPublisherAuthorized = target;
    }

    /// A `setPublisher` call that changes nothing, or names the zero address. Neither may succeed.
    function setPublisherWithoutChange(bool zeroKey) public {
        address key = zeroKey ? address(0) : address(publisher);
        bool authorized = zeroKey || modelPublisherAuthorized;
        _expect(owner, abi.encodeCall(registry.setPublisher, (key, authorized)), false, "setPublisher without change");
    }

    /// Hands ownership to a new account in two steps, after a failed accept by a stranger.
    function rotateOwner() public {
        Actor next = new Actor();
        _expect(owner, abi.encodeCall(registry.transferOwnership, (address(next))), true, "transferOwnership");
        _expect(stranger, abi.encodeCall(registry.acceptOwnership, ()), false, "acceptOwnership by stranger");
        if (_expect(next, abi.encodeCall(registry.acceptOwnership, ()), true, "acceptOwnership")) owner = next;
    }

    function registerRecordType() public {
        string memory literal = string(abi.encodePacked("TYPE_", _digits(++nonce)));
        _expect(owner, abi.encodeCall(registry.registerRecordType, (literal)), !modelFrozen, "registerRecordType");
    }

    /// Freezes about one call in 32, so most runs spend most calls before the freeze.
    function freeze(uint8 chance) public {
        if (chance % 32 != 0) return;
        bool expected = !modelFrozen && modelOpenRelease == 0;
        if (_expect(owner, abi.encodeCall(registry.freeze, ()), expected, "freeze")) modelFrozen = true;
    }

    /// A stranger, or a revoked publisher key, attempts a write. None may succeed.
    function unauthorizedWrite(uint8 action, uint256 seed) public {
        Actor who = !modelPublisherAuthorized && seed % 2 == 0 ? publisher : stranger;
        bytes32 id = _subject(seed);
        bytes memory data;
        uint8 a = action % 8;
        if (a == 0) {
            data = abi.encodeCall(registry.publish, (modelOpenRelease, _one(_record(id, modelVersionCount[id]))));
        } else if (a == 1) {
            data = abi.encodeCall(registry.sealRelease, (modelOpenRelease, 0));
        } else if (a == 2) {
            data = abi.encodeCall(registry.deleteVersion, (id, 1, bytes32(0)));
        } else if (a == 3) {
            data = abi.encodeCall(registry.deleteSubject, (id, bytes32(0)));
        } else if (a == 4) {
            data = abi.encodeCall(registry.setPublisher, (address(who), true));
        } else if (a == 5) {
            data = abi.encodeCall(registry.transferOwnership, (address(who)));
        } else if (a == 6) {
            data = abi.encodeCall(registry.freeze, ());
        } else {
            data = abi.encodeCall(registry.registerRecordType, ("STRANGER"));
        }
        (bool ok,) = who.call(address(registry), data);
        if (ok) unauthorizedWriteSucceeded = true;
    }

    // ---------------------------------------------------------------------------------------
    // Properties
    // ---------------------------------------------------------------------------------------

    function property_ModelPredictsEveryOutcome() public view returns (bool) {
        return !outcomeMismatch;
    }

    function property_NoUnauthorizedWrite() public view returns (bool) {
        return !unauthorizedWriteSucceeded;
    }

    function property_CountersMatchTheModel() public view returns (bool) {
        return registry.sequenceCount() == modelSequenceCount && registry.releaseCount() == modelReleaseCount
            && registry.openReleaseId() == modelOpenRelease && registry.frozen() == modelFrozen
            && registry.owner() == address(owner) && registry.deletionCount() == modelDeletionCount
            && registry.isPublisher(address(publisher)) == modelPublisherAuthorized;
    }

    /// Every version is deleted exactly when the model says so, deleted versions hold no
    /// location or label, live counts are right, and version counts add up to the sequences.
    function property_SubjectsMatchTheModel() public view returns (bool) {
        uint256 total;
        for (uint256 s; s < SUBJECTS; ++s) {
            bytes32 id = _subjectAt(s);
            uint32 count = modelVersionCount[id];
            total += count;
            if (count == 0) continue;
            IProvenanceRegistry.Subject memory subj = registry.subject(id);
            if (subj.versionCount != count || subj.deleted != modelSubjectDeleted[id]) return false;
            uint32 live;
            IProvenanceRegistry.Version[] memory versions = registry.getVersions(id, 1, count);
            for (uint32 v = 1; v <= count; ++v) {
                IProvenanceRegistry.Version memory version = versions[v - 1];
                bool deleted = modelVersionDeleted[id][v];
                if (version.deleted != deleted || version.version != v) return false;
                if (deleted) {
                    if (version.cid.length != 0 || version.arweaveId != 0 || bytes(version.label).length != 0) {
                        return false;
                    }
                } else {
                    ++live;
                    if (version.cid.length != 36 && version.arweaveId == 0) return false;
                }
            }
            if (subj.liveVersionCount != live) return false;
        }
        return total == modelSequenceCount;
    }

    // ---------------------------------------------------------------------------------------
    // Helpers
    // ---------------------------------------------------------------------------------------

    function _canPublish(Actor who) internal view returns (bool) {
        return address(who) == address(owner) || (address(who) == address(publisher) && modelPublisherAuthorized);
    }

    /// Makes the call and records a mismatch when its success differs from the model's
    /// prediction. Returns whether the call succeeded.
    function _expect(Actor who, bytes memory data, bool expected, string memory what) internal returns (bool ok) {
        (ok,) = who.call(address(registry), data);
        if (ok != expected && !outcomeMismatch) {
            outcomeMismatch = true;
            lastMismatch = string(abi.encodePacked(what, ok ? " succeeded" : " reverted"));
        }
    }

    function _must(Actor who, bytes memory data) internal returns (bytes memory ret) {
        bool ok;
        (ok, ret) = who.call(address(registry), data);
        require(ok, "setup call failed");
    }

    function _record(bytes32 id, uint32 expectedVersion) internal returns (IProvenanceRegistry.RecordInput memory r) {
        bytes32 digest = keccak256(abi.encode("content", ++nonce));
        r.subjectId = id;
        r.recordType = recordType;
        r.schemaId = schemaId;
        r.contentHash = IProvenanceRegistry.HashRef(1, digest, canon);
        r.effectiveAt = 1;
        if (nonce % 3 == 0) {
            r.arweaveId = digest; // Arweave only
        } else {
            r.cid = _cid(digest);
            if (nonce % 3 == 1) r.arweaveId = digest;
            r.label = "label";
        }
        r.expectedVersion = expectedVersion;
    }

    function _one(IProvenanceRegistry.RecordInput memory r)
        internal
        pure
        returns (IProvenanceRegistry.RecordInput[] memory batch)
    {
        batch = new IProvenanceRegistry.RecordInput[](1);
        batch[0] = r;
    }

    function _cid(bytes32 digest) internal pure returns (bytes memory) {
        return abi.encodePacked(hex"01551220", digest);
    }

    function _subject(uint256 seed) internal pure returns (bytes32) {
        return _subjectAt(seed % SUBJECTS);
    }

    function _subjectAt(uint256 i) internal pure returns (bytes32) {
        return keccak256(abi.encode("subject", i));
    }

    function _digits(uint256 n) internal pure returns (bytes memory out) {
        do {
            out = abi.encodePacked(bytes1(uint8(48 + n % 10)), out);
            n /= 10;
        } while (n != 0);
    }
}
