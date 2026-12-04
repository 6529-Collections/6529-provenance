# Mutation triage

Every mutant of `src/` that compiles and still passes the test suite has a row below that says
why it is not a gap in the tests. [`tools/check_mutants.py`](../../tools/check_mutants.py) runs the
campaign nightly and fails when a surviving mutant has no row. A row matches a mutant by mutator
and by the first line the mutant changes, before and after. Its Sites column is the number of
places in the code where that change survives, and the check fails when the campaign finds a
different number, so the same change surviving somewhere new needs a fresh look. The campaign
and its last result are in [testing.md](../testing.md#mutation-campaign).

Each reason is one of two kinds:

- Equivalent: the mutant leaves every return value, revert, event and storage slot as the
  original does on every input, for example `count == 0` and `count <= 0` on an unsigned
  count. Gas can differ, for example when a mutant writes zero over a zero slot;
- Unreachable: the mutant differs only in a state no transaction can reach, such as a
  schema document of 4 GB in calldata.

A mutant that changes a result a caller can observe gets a test, and no row.

The mutators: AOR arithmetic operator, CR comment out a line, LIR integer literal, MIA `if`
condition set to `true` or `false`, MVIE and MVIV variable initialization, ROR relational
operator, SBR Solidity-specific replacement, UOR unary operator.

| Mutator | Original | Mutant | Sites | Reason |
| --- | --- | --- | ---: | --- |
| CR | `revert NoCurrentVersion(subjectId)` | `//revert NoCurrentVersion(subjectId)` | 1 | Unreachable. `current` reverts earlier when the live count is 0, and otherwise returns inside the loop: INV-9 and `check_CurrentIsTheLatestLiveVersion` prove the live count equals the versions not deleted. |
| LIR | `uint32 removed = 0` | `uint32 removed = 0` | 1 | Equivalent. The mutant is the original text. |
| MIA | `pointer == address(0)` | `false` | 1 | Unreachable from the registry. `CREATE` returns zero when the data contract's deployment fails: the registry never writes more than 24,575 bytes to one (`test_MaxChunkIsTheCodeSizeLimit`), and a `CREATE` that runs out of gas leaves the caller at most 1/64 of the gas it forwarded, too little to finish the registration, so the whole call reverts (`test_RegisterSchema_LeastGasThatSucceedsStoresTheChunk`, which passes with the guard removed). Call depth and an occupied address are out of reach for an owner transaction. |
| MIA | `header.arweaveId != bytes32(0)` | `true` | 1 | Equivalent. When the original condition is false the value is empty or zero, and writing it to its slot, which is empty, leaves state unchanged. |
| MIA | `header.manifestCid.length != 0` | `true` | 1 | Equivalent. When the original condition is false the value is empty or zero, and writing it to its slot, which is empty, leaves state unchanged. |
| MIA | `header.rootCid.length != 0` | `true` | 1 | Equivalent. When the original condition is false the value is empty or zero, and writing it to its slot, which is empty, leaves state unchanged. |
| MIA | `bytes(header.label).length != 0` | `true` | 1 | Equivalent. When the original condition is false the value is empty or zero, and writing it to its slot, which is empty, leaves state unchanged. |
| MIA | `document.length > type(uint32).max` | `false` | 1 | Unreachable. It differs only for a schema document of 2^32 - 1 bytes or more in calldata, which no transaction can carry ([testing.md](../testing.md#coverage)). |
| MIA | `cid.length != 0` | `true` | 1 | Equivalent. When the original condition is false the value is empty or zero, and writing it to its slot, which is empty, leaves state unchanged. |
| MIA | `chunks.length != 0` | `true` | 1 | Equivalent. When the original condition is false the value is empty or zero, and writing it to its slot, which is empty, leaves state unchanged. |
| MIA | `specCid.length != 0` | `true` | 1 | Equivalent. When the original condition is false the value is empty or zero, and writing it to its slot, which is empty, leaves state unchanged. |
| MIA | `s.liveVersionCount == 0` | `false` | 1 | Equivalent. With no live version the loop below finds none and reverts with the same `NoCurrentVersion`. |
| MIA | `input.cid.length != 0` | `true` | 1 | Equivalent. When the original condition is false the value is empty or zero, and writing it to its slot, which is empty, leaves state unchanged. |
| MIA | `input.arweaveId != bytes32(0)` | `true` | 1 | Equivalent. When the original condition is false the value is empty or zero, and writing it to its slot, which is empty, leaves state unchanged. |
| MIA | `bytes(input.label).length != 0` | `true` | 1 | Equivalent. When the original condition is false the value is empty or zero, and writing it to its slot, which is empty, leaves state unchanged. |
| MIA | `v.cidDigest != bytes32(0)` | `true` | 1 | Equivalent. When the original condition is false the slot is already zero, and writing zero leaves it unchanged. |
| MIA | `v.arweaveId != bytes32(0)` | `true` | 1 | Equivalent. When the original condition is false the slot is already zero, and writing zero leaves it unchanged. |
| MVIE | `address[] memory chunks = new address[](0)` | `address[] memory chunks` | 1 | Equivalent. An unassigned memory array is empty, the same as `new address[](0)`. |
| MVIV | `uint32 removed = 0` | `uint32 removed` | 1 | Equivalent. Solidity starts the variable at 0. |
| ROR | `size == 0` | `size <= 0` | 2 | Equivalent. The operands are unsigned, so the two comparisons agree on every value. |
| ROR | `_frozenAt != 0` | `_frozenAt > 0` | 1 | Equivalent. The operands are unsigned, so the two comparisons agree on every value. |
| ROR | `_openReleaseId != 0` | `_openReleaseId > 0` | 3 | Equivalent. The operands are unsigned, so the two comparisons agree on every value. |
| ROR | `header.rootCid.length != 0` | `header.rootCid.length > 0` | 2 | Equivalent. The operands are unsigned, so the two comparisons agree on every value. |
| ROR | `header.arweaveId != bytes32(0)` | `header.arweaveId > bytes32(0)` | 1 | Equivalent. The operands are unsigned, so the two comparisons agree on every value. |
| ROR | `header.arweaveId != bytes32(0)` | `header.arweaveId >= bytes32(0)` | 1 | Equivalent. When the original condition is false the value is empty or zero, and writing it to its slot, which is empty, leaves state unchanged. |
| ROR | `header.manifestCid.length != 0` | `header.manifestCid.length > 0` | 1 | Equivalent. The operands are unsigned, so the two comparisons agree on every value. |
| ROR | `header.manifestCid.length != 0` | `header.manifestCid.length >= 0` | 1 | Equivalent. When the original condition is false the value is empty or zero, and writing it to its slot, which is empty, leaves state unchanged. |
| ROR | `header.rootCid.length != 0` | `header.rootCid.length >= 0` | 1 | Equivalent. When the original condition is false the value is empty or zero, and writing it to its slot, which is empty, leaves state unchanged. |
| ROR | `bytes(header.label).length != 0` | `bytes(header.label).length > 0` | 1 | Equivalent. The operands are unsigned, so the two comparisons agree on every value. |
| ROR | `bytes(header.label).length != 0` | `bytes(header.label).length >= 0` | 1 | Equivalent. When the original condition is false the value is empty or zero, and writing it to its slot, which is empty, leaves state unchanged. |
| ROR | `releaseId == 0 \|\| releaseId != open` | `releaseId <= 0 \|\| releaseId != open` | 2 | Equivalent. The operands are unsigned, so the two comparisons agree on every value. |
| ROR | `n == 0` | `n <= 0` | 2 | Equivalent. The operands are unsigned, so the two comparisons agree on every value. |
| ROR | `i < n` | `i != n` | 2 | Equivalent. The counter starts at or below the bound and rises by 1, so it meets the bound exactly. |
| ROR | `_schemas[schemaId].position != 0` | `_schemas[schemaId].position > 0` | 1 | Equivalent. The operands are unsigned, so the two comparisons agree on every value. |
| ROR | `cid.length != 0` | `cid.length > 0` | 3 | Equivalent. The operands are unsigned, so the two comparisons agree on every value. |
| ROR | `document.length == 0` | `document.length <= 0` | 1 | Equivalent. The operands are unsigned, so the two comparisons agree on every value. |
| ROR | `document.length != 0` | `document.length > 0` | 1 | Equivalent. The operands are unsigned, so the two comparisons agree on every value. |
| ROR | `document.length > type(uint32).max` | `document.length >= type(uint32).max` | 1 | Unreachable. It differs only for a schema document of 2^32 - 1 bytes or more in calldata, which no transaction can carry ([testing.md](../testing.md#coverage)). |
| ROR | `document.length > type(uint32).max` | `document.length == type(uint32).max` | 1 | Unreachable. It differs only for a schema document of 2^32 - 1 bytes or more in calldata, which no transaction can carry ([testing.md](../testing.md#coverage)). |
| ROR | `cid.length != 0` | `cid.length >= 0` | 1 | Equivalent. When the original condition is false the value is empty or zero, and writing it to its slot, which is empty, leaves state unchanged. |
| ROR | `chunks.length != 0` | `chunks.length > 0` | 1 | Equivalent. The operands are unsigned, so the two comparisons agree on every value. |
| ROR | `chunks.length != 0` | `chunks.length >= 0` | 1 | Equivalent. When the original condition is false the value is empty or zero, and writing it to its slot, which is empty, leaves state unchanged. |
| ROR | `t.position != 0` | `t.position > 0` | 1 | Equivalent. The operands are unsigned, so the two comparisons agree on every value. |
| ROR | `c.position != 0` | `c.position > 0` | 1 | Equivalent. The operands are unsigned, so the two comparisons agree on every value. |
| ROR | `specCid.length != 0` | `specCid.length > 0` | 2 | Equivalent. The operands are unsigned, so the two comparisons agree on every value. |
| ROR | `specCid.length != 0` | `specCid.length >= 0` | 1 | Equivalent. When the original condition is false the value is empty or zero, and writing it to its slot, which is empty, leaves state unchanged. |
| ROR | `count == 0` | `count <= 0` | 9 | Equivalent. The operands are unsigned, so the two comparisons agree on every value. |
| ROR | `version == 0 \|\| version > count` | `version <= 0 \|\| version > count` | 2 | Equivalent. The operands are unsigned, so the two comparisons agree on every value. |
| ROR | `fromVersion == 0 \|\| fromVersion > toVersion \|\| toVersion > count` | `fromVersion <= 0 \|\| fromVersion > toVersion \|\| toVersion > count` | 1 | Equivalent. The operands are unsigned, so the two comparisons agree on every value. |
| ROR | `live != 0` | `live > 0` | 1 | Equivalent. The operands are unsigned, so the two comparisons agree on every value. |
| ROR | `deletionId == 0 \|\| deletionId > _deletions.length` | `deletionId <= 0 \|\| deletionId > _deletions.length` | 1 | Equivalent. The operands are unsigned, so the two comparisons agree on every value. |
| ROR | `s.versionCount == 0` | `s.versionCount <= 0` | 1 | Equivalent. The operands are unsigned, so the two comparisons agree on every value. |
| ROR | `s.liveVersionCount == 0` | `s.liveVersionCount < 0` | 1 | Equivalent. With no live version the loop below finds none and reverts with the same `NoCurrentVersion`. |
| ROR | `s.liveVersionCount == 0` | `s.liveVersionCount <= 0` | 2 | Equivalent. The operands are unsigned, so the two comparisons agree on every value. |
| ROR | `i != 0` | `i > 0` | 1 | Equivalent. The operands are unsigned, so the two comparisons agree on every value. |
| ROR | `i != 0` | `i >= 0` | 1 | Equivalent. The loop returns at the first live version, and one exists whenever it runs (INV-9). |
| ROR | `fromVersion == 0` | `fromVersion <= 0` | 1 | Equivalent. The operands are unsigned, so the two comparisons agree on every value. |
| ROR | `fromVersion > count \|\| limit == 0` | `fromVersion > count \|\| limit <= 0` | 1 | Equivalent. The operands are unsigned, so the two comparisons agree on every value. |
| ROR | `fromVersion > count \|\| limit == 0` | `fromVersion > count \|\| limit < 0` | 1 | Equivalent. In the case that differs, the page size computes to 0 and the same empty array is returned. |
| ROR | `i < size` | `i != size` | 2 | Equivalent. The counter starts at or below the bound and rises by 1, so it meets the bound exactly. |
| ROR | `releaseId == 0 \|\| releaseId > _releaseCount` | `releaseId <= 0 \|\| releaseId > _releaseCount` | 1 | Equivalent. The operands are unsigned, so the two comparisons agree on every value. |
| ROR | `s.position == 0` | `s.position <= 0` | 2 | Equivalent. The operands are unsigned, so the two comparisons agree on every value. |
| ROR | `t.position == 0` | `t.position <= 0` | 1 | Equivalent. The operands are unsigned, so the two comparisons agree on every value. |
| ROR | `c.position == 0` | `c.position <= 0` | 1 | Equivalent. The operands are unsigned, so the two comparisons agree on every value. |
| ROR | `input.subjectId == bytes32(0)` | `input.subjectId <= bytes32(0)` | 1 | Equivalent. The operands are unsigned, so the two comparisons agree on every value. |
| ROR | `typePosition == 0` | `typePosition <= 0` | 1 | Equivalent. The operands are unsigned, so the two comparisons agree on every value. |
| ROR | `schemaPosition == 0` | `schemaPosition <= 0` | 1 | Equivalent. The operands are unsigned, so the two comparisons agree on every value. |
| ROR | `effectiveAt == 0 \|\| effectiveAt > type(uint40).max` | `effectiveAt <= 0 \|\| effectiveAt > type(uint40).max` | 1 | Equivalent. The operands are unsigned, so the two comparisons agree on every value. |
| ROR | `input.cid.length != 0` | `input.cid.length >= 0` | 1 | Equivalent. When the original condition is false the value is empty or zero, and writing it to its slot, which is empty, leaves state unchanged. |
| ROR | `input.cid.length != 0` | `input.cid.length > 0` | 1 | Equivalent. The operands are unsigned, so the two comparisons agree on every value. |
| ROR | `input.arweaveId != bytes32(0)` | `input.arweaveId >= bytes32(0)` | 1 | Equivalent. When the original condition is false the value is empty or zero, and writing it to its slot, which is empty, leaves state unchanged. |
| ROR | `input.arweaveId != bytes32(0)` | `input.arweaveId > bytes32(0)` | 1 | Equivalent. The operands are unsigned, so the two comparisons agree on every value. |
| ROR | `bytes(input.label).length != 0` | `bytes(input.label).length >= 0` | 1 | Equivalent. When the original condition is false the value is empty or zero, and writing it to its slot, which is empty, leaves state unchanged. |
| ROR | `bytes(input.label).length != 0` | `bytes(input.label).length > 0` | 1 | Equivalent. The operands are unsigned, so the two comparisons agree on every value. |
| ROR | `removed == 0` | `removed <= 0` | 1 | Equivalent. The operands are unsigned, so the two comparisons agree on every value. |
| ROR | `v.cidDigest != bytes32(0)` | `v.cidDigest >= bytes32(0)` | 1 | Equivalent. When the original condition is false the slot is already zero, and writing zero leaves it unchanged. |
| ROR | `v.cidDigest != bytes32(0)` | `v.cidDigest > bytes32(0)` | 1 | Equivalent. The operands are unsigned, so the two comparisons agree on every value. |
| ROR | `v.arweaveId != bytes32(0)` | `v.arweaveId > bytes32(0)` | 1 | Equivalent. The operands are unsigned, so the two comparisons agree on every value. |
| ROR | `v.arweaveId != bytes32(0)` | `v.arweaveId >= bytes32(0)` | 1 | Equivalent. When the original condition is false the slot is already zero, and writing zero leaves it unchanged. |
| ROR | `i < chunks.length` | `i != chunks.length` | 1 | Equivalent. The counter starts at or below the bound and rises by 1, so it meets the bound exactly. |
| ROR | `offset >= length \|\| limit == 0` | `offset >= length \|\| limit < 0` | 1 | Equivalent. In the case that differs, the page size computes to 0 and the same empty array is returned. |
| ROR | `offset >= length \|\| limit == 0` | `offset >= length \|\| limit <= 0` | 1 | Equivalent. The operands are unsigned, so the two comparisons agree on every value. |
| ROR | `offset >= length \|\| limit == 0` | `offset > length \|\| limit == 0` | 1 | Equivalent. In the case that differs, the page size computes to 0 and the same empty array is returned. |
| ROR | `(hashRef.algorithm != HASH_KECCAK256 && hashRef.algorithm != HASH_SHA256) \|\| hashRef.digest == bytes32(0)` | `(hashRef.algorithm != HASH_KECCAK256 && hashRef.algorithm != HASH_SHA256) \|\| hashRef.digest <= bytes32(0)` | 1 | Equivalent. The operands are unsigned, so the two comparisons agree on every value. |
| ROR | `position == 0` | `position <= 0` | 1 | Equivalent. The operands are unsigned, so the two comparisons agree on every value. |
| ROR | `arweaveId == bytes32(0)` | `arweaveId <= bytes32(0)` | 1 | Equivalent. The operands are unsigned, so the two comparisons agree on every value. |
| ROR | `length == 0 \|\| length > MAX_LITERAL_BYTES` | `length <= 0 \|\| length > MAX_LITERAL_BYTES` | 1 | Equivalent. The operands are unsigned, so the two comparisons agree on every value. |
| ROR | `i < length` | `i != length` | 1 | Equivalent. The counter starts at or below the bound and rises by 1, so it meets the bound exactly. |
| SBR | `uint256 internal constant MAX_CHUNK_BYTES = 24_575` | `uint128 internal constant MAX_CHUNK_BYTES = 24_575` | 1 | Equivalent. The constant fits the narrower type, and each use converts it back. |
| SBR | `uint16 internal constant HASH_KECCAK256 = 1` | `uint8 internal constant HASH_KECCAK256 = 1` | 1 | Equivalent. The constant fits the narrower type, and each use converts it back. |
| SBR | `uint16 internal constant HASH_SHA256 = 2` | `uint8 internal constant HASH_SHA256 = 2` | 1 | Equivalent. The constant fits the narrower type, and each use converts it back. |
| SBR | `uint256 internal constant MAX_LABEL_BYTES = 256` | `uint128 internal constant MAX_LABEL_BYTES = 256` | 1 | Equivalent. The constant fits the narrower type, and each use converts it back. |
| SBR | `uint256 internal constant MAX_LITERAL_BYTES = 128` | `uint128 internal constant MAX_LITERAL_BYTES = 128` | 1 | Equivalent. The constant fits the narrower type, and each use converts it back. |
| SBR | `uint256 internal constant MIN_CID_BYTES = 34` | `uint128 internal constant MIN_CID_BYTES = 34` | 1 | Equivalent. The constant fits the narrower type, and each use converts it back. |
| SBR | `uint256 internal constant MAX_CID_BYTES = 64` | `uint128 internal constant MAX_CID_BYTES = 64` | 1 | Equivalent. The constant fits the narrower type, and each use converts it back. |
| SBR | `uint256 internal constant COMPACT_CID_BYTES = 36` | `uint128 internal constant COMPACT_CID_BYTES = 36` | 1 | Equivalent. The constant fits the narrower type, and each use converts it back. |
| SBR | `for (uint256 i; i < n; ++i) {` | `for (uint128 i; i < n; ++i) {` | 2 | Equivalent. The value is bounded by a 32-bit count or a calldata length, far below 2^128. |
| SBR | `uint256 i` | `uint128 i` | 6 | Equivalent. The value is bounded by a 32-bit count or a calldata length, far below 2^128. |
| ROR | `count == type(uint32).max` | `count >= type(uint32).max` | 1 | Equivalent. `count` is a `uint32`, so it is never above its maximum. |
| SBR | `releaseId = _position(uint256(_releaseCount) + 1, type(uint32).max)` | `releaseId = _position(uint128(_releaseCount) + 1, type(uint32).max)` | 1 | Equivalent. The operand is a 32-bit count, so widening it to 128 bits instead of 256 gives the same sum; neither can overflow. |
| SBR | `uint32 firstSequence = _position(uint256(_sequenceCount) + 1, type(uint32).max)` | `uint32 firstSequence = _position(uint128(_sequenceCount) + 1, type(uint32).max)` | 1 | Equivalent. The operand is a 32-bit count, so widening it to 128 bits instead of 256 gives the same sum; neither can overflow. |
| SBR | `uint256(sequence) + n > type(uint32).max` | `uint128(sequence) + n > type(uint32).max` | 1 | Equivalent while `n`, the batch length, is a `uint256`: the sum is then computed in 256 bits either way. A narrower `n` would need this row checked again. |
| SBR | `return uint32(uint256(_sequenceCount) + 1 - firstSequence)` | `return uint32(uint128(_sequenceCount) + 1 - firstSequence)` | 1 | Equivalent. The operand is a 32-bit count, so widening it to 128 bits instead of 256 gives the same sum; neither can overflow. |
| SBR | `SubjectSlot storage s = _subjects[subjectId]` | `SubjectSlot memory s = _subjects[subjectId]` | 3 | Equivalent. The function only reads, so a memory copy holds the same values. |
| SBR | `uint256 count = _subjects[subjectId].versionCount` | `uint128 count = _subjects[subjectId].versionCount` | 1 | Equivalent. The value is bounded by a 32-bit count or a calldata length, far below 2^128. |
| SBR | `for (uint256 i; i < size; ++i) {` | `for (uint128 i; i < size; ++i) {` | 2 | Equivalent. The value is bounded by a 32-bit count or a calldata length, far below 2^128. |
| SBR | `ReleaseSlot storage r = _releases[releaseId]` | `ReleaseSlot memory r = _releases[releaseId]` | 1 | Equivalent. The function only reads, so a memory copy holds the same values. |
| SBR | `SchemaSlot storage s = _schemas[schemaId]` | `SchemaSlot memory s = _schemas[schemaId]` | 1 | Equivalent. The function only reads, so a memory copy holds the same values. |
| SBR | `address[] storage chunks = s.chunks` | `address[] memory chunks = s.chunks` | 1 | Equivalent. The function only reads, so a memory copy holds the same values. |
| SBR | `NameSlot storage t = _recordTypes[recordTypeId]` | `NameSlot memory t = _recordTypes[recordTypeId]` | 1 | Equivalent. The function only reads, so a memory copy holds the same values. |
| SBR | `NameSlot storage c = _canonicalizations[canonicalizationId]` | `NameSlot memory c = _canonicalizations[canonicalizationId]` | 1 | Equivalent. The function only reads, so a memory copy holds the same values. |
| SBR | `VersionSlot storage v = _versions[subjectId][version]` | `VersionSlot memory v = _versions[subjectId][version]` | 1 | Equivalent. The function only reads, so a memory copy holds the same values. |
| SBR | `uint32 removed = 0` | `uint16 removed = 0` | 1 | Unreachable. It differs only when one call deletes 65,536 versions or more; each costs at least 5,000 gas, over 300 million in all, more than a block's gas limit. |
| SBR | `uint256 i = fromVersion` | `uint128 i = fromVersion` | 1 | Equivalent. The value is bounded by a 32-bit count or a calldata length, far below 2^128. |
| SBR | `for (uint256 i = fromVersion; i <= toVersion; ++i) {` | `for (uint128 i = fromVersion; i <= toVersion; ++i) {` | 1 | Equivalent. The value is bounded by a 32-bit count or a calldata length, far below 2^128. |
| SBR | `for (uint256 i; i < length; ++i) {` | `for (uint128 i; i < length; ++i) {` | 1 | Equivalent. The value is bounded by a 32-bit count or a calldata length, far below 2^128. |
| UOR | `++i` | `i++` | 7 | Equivalent. The expression's value is not used, so prefix and postfix change the variable the same way. |
| UOR | `++sequence` | `sequence++` | 1 | Equivalent. The expression's value is not used, so prefix and postfix change the variable the same way. |
| UOR | `--i` | `i--` | 2 | Equivalent. The expression's value is not used, so prefix and postfix change the variable the same way. |
| UOR | `--live` | `live--` | 1 | Equivalent. The expression's value is not used, so prefix and postfix change the variable the same way. |
| UOR | `++removed` | `removed++` | 1 | Equivalent. The expression's value is not used, so prefix and postfix change the variable the same way. |
| LIR | `uint256 offset = 0` | `uint256 offset = 0` | 1 | Equivalent. The mutant is the original text. |
| MVIV | `uint256 offset = 0` | `uint256 offset` | 1 | Equivalent. In `schemaDocument` a `uint256` starts at 0 without the initializer. |
| MIA | `n == 0` | `false` | 1 | Equivalent. In `schemaDocument` a schema with no chunks has a stored document length of 0, so the mutant allocates an empty document, copies nothing and returns the same empty bytes. |
| ROR | `n == 0` | `n < 0` | 1 | Equivalent. `n` is unsigned, so `n < 0` is always false; the result is the `false` mutant's, which is equivalent. |
| ROR | `_frozenAt == 0` | `_frozenAt <= 0` | 1 | Equivalent. `_frozenAt` is unsigned, so `<= 0` and `== 0` agree on every value. |
| ROR | `time == 0` | `time <= 0` | 1 | Equivalent. In `_freeze`, `time` is unsigned, so `<= 0` and `== 0` agree on every value. |
| ROR | `read < maxVersions` | `read != maxVersions` | 1 | Equivalent. `read` starts at 0 and rises by 1, so it reaches `maxVersions` exactly and the two conditions stop the loop at the same step. |
| MIA | `v == 1` | `false` | 1 | Equivalent. In `findCurrent`, past version 1 the mutant reads version 0, which was never written and so reads as not deleted, and returns version 0 with `resumeAt` 0: the original's answer. |
| ROR | `v == 1` | `v < 1` | 1 | Equivalent. `v` starts at 1 or more and the loop leaves before it would go below 1, so `v < 1` is always false: the `false` mutant, which is equivalent. |
| ROR | `v == 1` | `v <= 1` | 1 | Equivalent. `v` is never 0 at this test, so `v <= 1` and `v == 1` agree. |
| UOR | `++read` | `read++` | 1 | Equivalent. The loop's increment discards its value. |
| UOR | `--v` | `v--` | 1 | Equivalent. The statement discards its value. |
