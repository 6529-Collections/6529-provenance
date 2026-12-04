# Slither triage

Every High or Medium Slither finding on `src/` is either fixed or has a row below that says why it
is not a defect. [`tools/check_slither.py`](../../tools/check_slither.py) fails CI when a High or
Medium finding has no row. A row matches a finding by detector, function and the expression
Slither flags, so a new finding in a function that already has a row still needs its own.

On 4 December 2026, Slither 0.11.6 reported the Medium findings below on the code in `src/`, one
row per flagged expression. It also reported Low
`timestamp` findings on the same comparisons, and two Informational `assembly` findings for the
two assembly blocks in `SSTORE2`, which the library's NatSpec explains. `tools/check_slither.py`
prints the full list.

Two more Informational findings come from the `^0.8.4` pragma of the interfaces. `pragma` reports
two Solidity version constraints in one build, and `solc-version` reports compiler bugs known in
some versions the range allows. The interfaces declare types, events, errors and functions and
hold no executable code. The registry compiles with 0.8.37, pinned. The range lets other projects
import the interfaces ([development.md](../development.md#toolchain)).

| Detector | Function | Expression | Reason |
| --- | --- | --- | --- |
| incorrect-equality | `_validate` | `typePosition == 0` | Tests whether a record type is registered. A position shares a storage word with `registeredAt`, a timestamp, which Slither takes for a timestamp comparison. |
| incorrect-equality | `_validate` | `schemaPosition == 0` | Tests whether a schema is registered. Same reason as `typePosition == 0`. |
| incorrect-equality | `_checkHash` | `position == 0` | Tests whether a canonicalization is registered. Same reason as `typePosition == 0`. |
| incorrect-equality | `_checkChanged` | `previous.schemaPosition == schemaPosition && previous.algorithm == input.contentHash.algorithm && previous.canonicalizationPosition == canonicalizationPosition && previous.effectiveAt == input.effectiveAt && previous.arweaveId == input.arweaveId && _sameCid(previous,input.cid) && keccak256(bytes)(bytes(previous.label)) == keccak256(bytes)(bytes(input.label))` | Decides whether a new version repeats the latest one (rule PUB-7). `effectiveAt` is a time the publisher gives, and a new one makes a new version. No operand is `block.timestamp`. The positions share storage words with `registeredAt`. |
| incorrect-equality | `latest` | `count == 0` | Tests whether a subject has any version. The version count shares the subject's storage word with the deletion ID, which Slither taints through the deletion log's `deletedAt` timestamp. |
| incorrect-equality | `getVersion` | `count == 0` | Same test and reason as in `latest`. |
| incorrect-equality | `getVersions` | `count == 0` | Same test and reason as in `latest`. |
| incorrect-equality | `_freeze` | `time == 0` | Tests whether the block time cut to a `uint40` is 0, which would read as not frozen; the freeze then records 1 (AUT-4). The test is meant to be exact and never decides whether a call succeeds. |
