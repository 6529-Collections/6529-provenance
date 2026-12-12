# Testing

Every rule in the [specification](specification.md) has a unit test named after it. Fuzz tests
and stateful invariants test the same rules again on random inputs and histories. Halmos proves
some of them for every value of their inputs, a second fuzzer checks them against its own model,
and a fork test publishes through a real Safe on a mainnet fork.

## Run it

```bash
forge test
```

The full suite runs 217 tests, including the stateful invariants at 256 runs of 128 calls each.
Without `FORK_RPC_URL` it skips the 4 Safe fork tests, which Forge reports as 1 skipped test. On
6 December 2026 all 217 passed in 67 seconds on a 48-thread Windows machine. The invariants take
most of that time; to skip them:

```bash
forge test --no-match-test "^invariant_"
```

The `deep` profile runs 10,000 fuzz runs and 2,000 invariant runs of 256 calls. The nightly
workflow uses it, and it is the run to make before a release:

```bash
FOUNDRY_PROFILE=deep forge test
```

## Layers

| Layer | Files | What it checks |
| --- | --- | --- |
| Unit | `Releases.t.sol`, `Publish.t.sol`, `Registries.t.sol`, `Deletion.t.sol`, `Authority.t.sol`, `Reads.t.sol`, `SSTORE2.t.sol`, `Widths.t.sol` | Every rule in the [specification](specification.md), each test named by the rule it tests. Every revert is checked with its exact error and arguments. |
| Property | `Fuzz.t.sol` | Each input rule against an independent predicate on random inputs: CIDs, labels, hash algorithms, `effectiveAt`, literals, `expectedVersion`, paging, `findCurrent` over 50 to 100 versions, schema documents up to 60,000 bytes, and exact round-trips of published versions. |
| Stateful | `invariant/RegistryInvariants.t.sol`, `invariant/RegistryHandler.sol` | INV-1 to INV-9 over random histories of every write, with CIDs of every allowed length. The handler also tries the writes that must revert; see below the table. |
| Symbolic | `symbolic/RegistrySymbolic.t.sol` | Halmos proofs over every value of their inputs, within the bounds in [Symbolic proofs](#symbolic-proofs): authority, the freeze, the `UnchangedRecord` rule, the CID and literal rules, deletion and `current`. See [Symbolic proofs](#symbolic-proofs). |
| Second fuzzer | `medusa/RegistryMedusa.sol`, `medusa/RegistryMedusa.t.sol` | A harness with its own model of which calls succeed and which versions are deleted, run by Medusa and by Forge. See [Second fuzzer](#second-fuzzer). |
| Safe | `fork/SafeRelease.t.sol` | Releases published through a 2-of-3 Safe v1.4.1 and `MultiSendCallOnly` on a mainnet fork. See [Safe fork test](#safe-fork-test). |
| Log replay | `LogReplay.t.sol`, `utils/RegistryIndexer.sol` | A history that emits every event rebuilds to the same state from logs alone (EVT-1), and the comparison fails when state and logs disagree. |
| Real data | `MuseumVectors.t.sol`, `fixtures/museum-vectors.json` | Three 6529 Network Museum records and the real `PUBLIC_ENTITY_V1` schema: their IDs, Keccak-256 digests and raw-block CIDs, published and read back. |
| Gas | `Gas.t.sol` | Execution gas per operation from cold storage, under ceilings about 2% above the measured figures. |
| Deployment | `Deploy.t.sol` | The CREATE2 prediction, each approval `script/Deploy.s.sol` requires, test-network mode refused on mainnet and every unlisted chain, and re-runs. |
| Interface | `snapshots/`, `tools/check_snapshots.py` | The ABI, with every selector and topic hash, the storage layout of every state variable and stored struct, and the runtime and creation code hashes and ERC-165 interface IDs, against committed snapshots, and the [code size](development.md#code-size). |
| Integrator example | `Examples.t.sol`, `examples/ProvenanceCheck.sol` | The [integrators.md](integrators.md#use-from-solidity) example against a real registry: acceptance by code hash or by a list of interface IDs, a contract that answers true for every ID, and `isCurrent` across versions and deletion. |
| Traceability | `tools/check_rules.py` | Every rule in the specification names at least one test, and every test it names exists. |
| Tools | `tools/test_tools.py` | The NatSpec, Slither, link, rule, snapshot and mutation checkers, including that each one reports the faults it exists to find. |

The handler's histories cover releases, batches, single and range deletions, subject deletions,
record type changes, key changes, owner transfers left pending, accepted or cancelled, all three
registrations, freezes and successors. About half of the freezes, by `freeze` or by a successor,
fall in a block whose time cuts to 0 as a `uint40`. Labels run from 0 to 256 bytes and
`effectiveAt` from 1 to 2^40 - 1. It also makes these calls, each of which must revert:

- every write, as a stranger;
- every owner-only write, as a publisher key and as a pending owner;
- every write a freeze forbids, after a freeze;
- a second `declareSuccessor`;
- a batch from a publisher key over a deleted subject;
- a version with another record type from a publisher key, for a subject with no live version,
  before the owner publishes the same version (PUB-6).

The invariant handler has its own test. `test_HandlerPathsReachState` drives each of its actions
once and checks that each one changed state. A campaign that passes therefore did more than make
calls that returned early.

## Symbolic proofs

[`test/symbolic/RegistrySymbolic.t.sol`](../test/symbolic/RegistrySymbolic.t.sol) holds 21 proofs.
[Halmos](https://github.com/a16z/halmos) checks each one for every value of its arguments, where a
fuzzer tries a sample. Each proof names the rules it proves, and the
[specification](specification.md) lists the proofs beside those rules. Forge skips them. Run them
with Halmos:

```bash
python -m pip install -r requirements-symbolic.txt
FOUNDRY_PROFILE=halmos halmos --contract RegistrySymbolicTest
```

The `halmos` profile builds into `out-halmos/` with ASTs, which Halmos needs. `halmos.toml` sets
the loop bound to 140, so the 129-byte literal case is unrolled in full. Each proof has these
bounds:

- The authority and freeze proofs take any caller and any pending owner.
  `check_FreezeStopsEveryOtherWrite` also takes any block time, so it covers a freeze in a block
  whose time cuts to 0 as a `uint40`.
- `check_UnchangedRuleIsExact` takes any two inputs. Each has any digest, algorithm, schema,
  canonicalization, `effectiveAt`, Arweave ID and CID content, a 36-byte or 34-byte CID or none,
  and one of three labels.
- `check_InvalidInputsRevert` takes any `effectiveAt`, 0 and values above 2^40 - 1 included.
- `check_CidShapeRule` covers every CID content at each length from 30 to 66 bytes. A byte
  string cannot have a symbolic length, so each length is its own case.
- `check_LiteralRule` covers every literal content at lengths 0, 1, 2, 32, 33, 128 and 129.
- The deletion proofs, and `check_OnlyTheOwnerSetsARecordTypeWithNoLiveVersion`, take a subject
  of four versions with any of them already deleted. The record type proof also deletes the whole
  subject or not, and sends the version as the owner or as a publisher key.
  `check_RangeDeletionIsExact` covers every range with bounds from 0 to 5, and
  `check_RangeOutsideTheVersionsReverts` every `uint32` range outside the versions.

The proofs compute their expected values with branch-free helpers (`_and`, `_or`, `_pick`).
Halmos splits the paths at every jump on a symbolic value, and `&&`, `||` and `?:` compile to
jumps. Written with them, `check_UnchangedRuleIsExact` did not finish in 40 minutes. In
[nightly run 46152620824](https://github.com/6529-Collections/6529-provenance/actions/runs/46152620824)
of 28 November 2026 (Halmos 0.3.3), all 20 proofs passed in 32 minutes.
`check_UnchangedRuleIsExact` took 25 of those minutes, over 14,618 paths.

## Second fuzzer

[`test/medusa/RegistryMedusa.sol`](../test/medusa/RegistryMedusa.sol) is a harness for
[Medusa](https://github.com/crytic/medusa). It keeps a model of the registry written from the
specification: which calls succeed, and which versions are deleted afterwards. Before each call it
predicts the outcome. Four `property_` functions check that every prediction held. They also check
the counters, the owner, the publisher key, each subject's version and live counts, and which
versions are deleted, against the model. A deleted version must hold no location or label. The model does not
track the other version fields, such as content hashes and labels of live versions. The reference
indexer in the stateful and log-replay layers compares those field by field. The harness acts through `Actor`
contracts and uses no cheatcodes, so Medusa, Echidna and Forge all run it. It shares no code with
the Forge handler in `test/invariant/`, so a mistake in one is unlikely to hide the same bug in the
other.

```bash
medusa fuzz --timeout 1800
```

`medusa.json` holds the settings. The nightly job downloads Medusa 1.5.1 from the `crytic/medusa`
releases, with the Sigstore bundle published beside it. `sigstore` 4.5.1 checks that Medusa's
`ci.yml` workflow, at that tag, signed the binary, and the job runs no other binary. The job
installs `sigstore` and the 28 packages it needs from `requirements-sigstore.txt`, each pinned with
its hashes, in a virtual environment of its own.

Forge runs the same harness on every pull request, in `RegistryMedusa.t.sol`, at 64 runs of 64
calls. `test_HarnessActionsReachState` checks that each action changes state. Four bugs were
planted in the registry one at a time, and each broke a property under Forge:

- a range deletion that keeps the live count;
- `setPublisher` without its unchanged-call guard;
- publishing that leaves a subject deleted;
- `deleteSubject` allowed twice.

## Safe fork test

[`test/fork/SafeRelease.t.sol`](../test/fork/SafeRelease.t.sol) publishes the way institutions do.
A 2-of-3 Safe v1.4.1 at its canonical mainnet addresses signs one transaction that delegatecalls
`MultiSendCallOnly` to open, fill and seal a release. The test checks four things:

- the release lands whole, with the Safe as publisher;
- one invalid input reverts the whole Safe transaction and leaves no release open;
- one signature of the three is refused;
- a publisher key the Safe grants can publish, and keeps its versions after the Safe revokes it.

```bash
FORK_RPC_URL=https://your-mainnet-rpc forge test --match-contract SafeReleaseForkTest
```

Without `FORK_RPC_URL`, Forge skips the suite. The nightly job reads the URL from a repository
secret of the same name and fails when the secret is not set, so it cannot pass by skipping. The
secret points at 6529's own mainnet node, `https://rpc1.6529.io`. Any mainnet endpoint works
locally.

## Nightly campaigns

[`.github/workflows/nightly.yml`](../.github/workflows/nightly.yml) runs at 03:17 UTC and on
demand:

| Job | What it runs |
| --- | --- |
| Deep fuzz and invariants | `FOUNDRY_PROFILE=deep forge test` |
| Medusa | 30 minutes of `medusa fuzz`, keeping its corpus between runs |
| Halmos | Every proof in `test/symbolic/` |
| Coverage | `tools/check_coverage.py`, which fails when more lines or branches of `src/` are missed than [Coverage](#coverage) lists |
| Safe on a mainnet fork | `SafeRelease.t.sol` against the `FORK_RPC_URL` secret |
| Mutation campaign | One runner per mutator, then `check_mutants.py` over the joined logs; see [Mutation campaign](#mutation-campaign) |

The first nightly run in this repository,
[46152620824](https://github.com/6529-Collections/6529-provenance/actions/runs/46152620824) on
28 November 2026, passed all 21 jobs. The runs below, and the runs before 28 November named in
[Mutation campaign](#mutation-campaign), were in the earlier development repository, which is
private. There, the run of 23 November 2026 passed all 20 jobs. The six scheduled runs before it
failed:

| Date | Failed jobs | Cause | Fixed by |
| --- | --- | --- | --- |
| 2026-11-17 | Every job | GitHub did not start the jobs: the account's spending limit | Billing, outside the repository |
| 2026-11-18 to 2026-11-21 | Safe on a mainnet fork, Medusa | The `FORK_RPC_URL` secret was not set; `gh attestation verify` found no attestation for the Medusa 1.5.1 binary | Setting the secret; checking Medusa against its Sigstore bundle instead |
| 2026-11-22 | Mutation triage | The change that added the 32-bit limits left 8 mutants alive without a triage row, and 7 rows named mutants that no longer compiled | New tests that catch 3 of them; triage rows for the 5 equivalent ones |

`gh run list --workflow nightly.yml` lists the runs.

## Real-data vectors

[`tools/make_vectors.py`](../tools/make_vectors.py) writes `test/fixtures/museum-vectors.json`
from a clone of the Museum's repository, reading each file at a pinned commit with `git show`. It
stops if a computed digest, subject ID or schema ID differs from the one in the record's own
envelope. The Museum's records are CC0. To regenerate the file:

```bash
python tools/make_vectors.py --museum PATH_TO_MUSEUM_CLONE
```

The script needs the packages in `requirements-tools.in`. For the work record and the schema,
Kubo 0.43.1 (`ipfs add --only-hash --cid-version=1 --raw-leaves`) gave the same CIDs as the
script.

## Coverage

```bash
FOUNDRY_PROFILE=lite forge coverage --report summary --no-match-coverage "(test|script)/" --no-match-contract "^Gas"
```

The command skips the gas suites. Coverage builds without the optimizer, which raises every gas
figure past its ceiling. `python tools/check_coverage.py` runs it with an lcov report and compares
every line and branch of `src/` not taken with its list, by file and source text. It fails on a
miss the list does not name, and on a listed miss that is now covered, so the list below stays
exact. Every function must be covered. The nightly workflow runs it.

On 3 December 2026, on the current code, the run covered 483 of 484 lines in `src/`, every
function and 109 of 110 branches. The line and the branch not taken:

- The `revert NoCurrentVersion(subjectId)` after the loop in `current`. The line above it reverts
  when the live count is 0. Otherwise the loop returns the newest live version, so the line cannot
  run: INV-9 and `check_CurrentIsTheLatestLiveVersion` show the live count equals the versions not
  deleted.
- `DocumentTooLarge` in `registerSchema`. It needs a schema document of 2^32 bytes, which no
  transaction can carry.

The write-failure branch in `SSTORE2.write` is covered:
`test_RegisterSchema_LeastGasThatSucceedsStoresTheChunk` starves the data contract's `CREATE` of
gas, and the registration reverts through that branch.

## Mutation campaign

Coverage shows which lines ran. A mutation campaign shows whether a wrong line fails a test: it
plants one bug at a time and runs the suite against each.

```bash
python tools/check_mutants.py --run
```

The tool runs slither-mutate with `--comprehensive` over `ProvenanceRegistry` and `SSTORE2`. Each
of its 15 mutators runs in its own copy of the tree, against the suite without the gas ceilings
and with the invariants at 16 runs of 32 calls. Every mutant that compiles and survives needs a
row in [security/mutation-triage.md](security/mutation-triage.md), and the row's site count must
equal the number of places the same change survives, or the check fails.

The check also fails on a campaign that did not run whole. slither-mutate runs with `--verbose`,
so the log lists every mutant with its outcome, caught or not. For each mutator the check needs
these in its section of the log:

- an exit status of 0 for both the build and slither-mutate, in a footer naming the mutator;
- the line that says the campaign finished;
- for each of `ProvenanceRegistry` and `SSTORE2`, the lines that start and finish the contract and
  the line that says what this mutator found in it;
- for each contract and each mutant kind (revert, comment, tweak), either its counts or
  slither-mutate's "Zero ... mutants analyzed";
- summary counts that equal the mutants the section lists, all of them from this mutator.

A mutator with no candidates in the code, such as BOR, passes only on that evidence, never on an
empty section.

The nightly workflow gives each mutator its own runner, because a GitHub job stops at 6 hours. On
16 November 2026 the 15 shares took about 6 hours between them, and the longest, ROR, about 2.
`--mutators` and `--no-check` run one share, and `--log` checks the joined logs.

slither-mutate 0.11.6 restores each file in text mode after a mutant. On Windows that writes CRLF
line endings, which shifts the byte offsets of every later mutant. The mutants after the first
then land in the wrong place and fail to compile. `check_mutants.py` runs slither-mutate with
text-mode writes forced to LF, which gives the same mutants on every platform. Run the campaign
through `check_mutants.py` and never through `slither-mutate` directly.

An earlier run on the same code caught 1,568 of 1,741 mutants. Of the 173 survivors, 3 were gaps
in the tests, all in `findCurrent`: a start at the latest version by its number, and a window past
65,535 versions read with a 16-bit counter. `test_FindCurrent_StartsAtTheLatestVersionByNumber`
and `test_FindCurrentReadsPast16Bits` now catch them. Nightly run
[46152620824](https://github.com/6529-Collections/6529-provenance/actions/runs/46152620824) of
28 November 2026 compiled 1,741 mutants and caught 1,571. Its 170 survivors are equivalent or
unreachable, in 132 triage rows. A run of `check_mutants.py --run` on a 48-thread Windows machine,
on the code of `v1.0.0-beta.2`, ended on 4 December 2026: 1,755 mutants compiled, 1,585 caught, and
the 170 survivors match the same 132 rows. The freeze time check in `v1.0.0-beta.3` adds one
equivalent mutant, `time == 0` to `time <= 0`, and its row. Nightly run
[47367224576](https://github.com/6529-Collections/6529-provenance/actions/runs/47367224576) of
4 December 2026, on the `v1.0.0-beta.3` code, compiled 1,765 mutants and caught 1,594. Its 171
survivors match the 133 rows.

On 16 November 2026, 1,551 mutants compiled and the suite caught 1,369. The 182 survivors were
read one by one. 24 changed a result a caller can see, and each got a test. Re-run against the
suite with those tests, all 24 fail it:

| Survivor | Test that now catches it |
| --- | --- |
| Publishing or sealing accepts a release ID below the open one | `test_Publish_RevertsForWrongOrNoRelease` |
| Sealing accepts a count below the release's | `test_SealRelease_RevertsOnCountMismatch` |
| A schema document's hash check is an ordering, not equality | `test_RegisterSchema_RejectsMismatchedDocument` |
| A new version that changes only the digest is refused when the digest sorts lower | `test_Publish_NewDigestAloneIsAccepted` |
| `RecordTypeMismatch` names the first registered type | `test_Publish_RevertsOnRecordTypeChange` |
| A version reads back the first canonicalization, or one truncated to 8 bits | `test_CanonicalizationPositionAbove255` |
| Deletion leaves a CID that is not 36 bytes in storage | `test_DeleteVersion_ClearsLongCidBytes` |
| A document length, a schema or record type position, a deletion ID, a version number in `getVersions` or `deleteVersions`, or an owner or publisher log index is truncated to 16 bits | `test_RegisterSchema_DocumentOver16BitLength` and the tests in `Widths.t.sol` |

The other 158 are equivalent mutants, such as `count == 0` against `count <= 0` on an unsigned
count, or differ only in a state no transaction reaches. The triage page gives the reason for each.

Before the campaign, a spot check planted 18 bugs by hand, and the suite caught all of them:

| Planted bug | Failing tests |
| --- | ---: |
| The publisher check uses `\|\|` in place of `&&` | 48 |
| `sealRelease` skips the count check | 2 |
| Deletion keeps the label | 10 |
| Deletion keeps the CID's digest | 2 |
| The unchanged-record check ignores the `deleted` flag | 2 |
| Publishing does not restore a deleted subject | 4 |
| `acceptOwnership` accepts with no transfer pending | 2 |
| The CID length bound is off by one | 2 |
| `expectedVersion` is not checked | 4 |
| `freeze` is allowed with a release open | 2 |
| Publishing does not raise the live version count | 28 |
| A range deletion does not lower the live version count | 12 |
| A range deletion that removes nothing succeeds | 2 |
| The range check lets `toVersion` pass the version count | 2 |
| A 36-byte CID is compared by its prefix only | 1 |
| A deleted version still reads back its CID | 8 |
| The publisher log is not written | 20 |
| A range deletion is recorded as a whole-subject deletion | 6 |

The prefix-only comparison of a 36-byte CID survived that check at first.
`test_Publish_UnchangedCheckAcrossCidForms` was extended to catch it.

## What is not tested

- On Ethereum mainnet, the Museum's release tool deployed its registry of `v1.0.0` from the key
  the Safe then made its publisher. The owner Safe sent it one transaction with 21 registrations
  and `setPublisher`, and the key then sent 49 more: `openRelease`, 47 with release 1's 3,676
  records, up to 82 per transaction, and `sealRelease`
  ([deployments.md](deployments.md#mainnet-transactions)). That run was under the Osaka rules
  mainnet runs, and its owner is a Safe v1.5.0. The [Safe fork test](#safe-fork-test) and the
  `safeTxGas` analysis in [publishing.md](publishing.md) cover Safe v1.4.1 only, and no release
  has been published through a Safe on mainnet.
- On Sepolia, under the Glamsterdam rules, the deployment script deployed the Museum's registry of
  `v1.0.0-beta.3` ([sepolia-registries.md](sepolia-registries.md)). A 2-of-3 Safe sent it 83 transactions: 2 with
  21 registrations, and 81 with release 1's 3,467 records, up to 45 per transaction. On 5 December
  2026 it sent 4 more with release 2's 206 records, 13 with release 3's 728, 1 with profile V1.3's 9
  registrations and 1 with release 4's 13 records. On 6 December 2026 it sent 2 with release 5's 64
  records, 2 with release 6's 65, 1 with release 7's 26, 1 with release 8's 14 and 1 with release
  9's 21. On 7 December 2026 it sent 2 with release 10's 82, 1 with release 11's 28, 1 with release
  12's 25 and 1 with release 13's 2. On 8 December 2026 it sent 1 with release 14's 2 and 1 with
  release 15's 1. On 10 December 2026 it sent 14 with release 16's 725. The beta.1 registry and the
  earlier test registries took the same path. The beta.1 registry's owner froze it on 4 December
  2026 by declaring a successor
  ([sepolia-registries.md](sepolia-registries.md#earlier-test-registries)). No deletion, key
  revocation or ownership transfer has been sent on a live network.
- The beta.3 registry runs the current rules, but its releases hold only first to fourth versions,
  with labels of at most 113 bytes. PUB-4's and REL-3's 256-byte labels, PUB-6's record
  type change, PUB-7's test of `effectiveAt`, and AUT-4's freeze at a block time that cuts to 0 have
  run in these tests and on local nodes only. Each of the beta.3 registry's 5,469 versions passed
  PUB-2's bound on `effectiveAt`, and no version on Sepolia has met its revert. The one freeze on a
  live network, the beta.1 registry's, ran on that registry's `v1.0.0-beta.1` build.
- The Halmos proofs cover every value of their inputs within the bounds in
  [Symbolic proofs](#symbolic-proofs): four versions per subject, and the listed CID and literal
  lengths. On Sepolia, 22 subjects reached version 4 in the beta.3 registry's release 7, the proofs'
  bound. After release 16, 129 subjects are at version 4, and none has a fifth. No proof covers an
  unbounded history, and no other prover, such as Certora or SMTChecker, has been run.
- Medusa runs only in the nightly workflow, for 30 minutes a night. It first passed on
  22 November 2026, in the earlier development repository. In this repository's first nightly run,
  on 28 November 2026, it made 3.1 million calls and all four properties held. Its harness runs
  under Forge on every pull request, at 64 runs of 64 calls.
- Coverage runs nightly, not on each pull request ([Coverage](#coverage)).
- The contract has not been audited, and no audit is planned ([SECURITY.md](../SECURITY.md)).
- The CID check is structural only (rule CID-2). Whether a CID matches its content is for the
  publisher's tooling to check, and that tooling is not in this repository.
