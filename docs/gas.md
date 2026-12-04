# Gas

Under the Osaka rules that mainnet runs today, publishing a new record in a batch costs about
154,000 gas, or about 223,000 with a 55-byte label. A new version of an existing record costs
about 117,000. The 6529 Network Museum's first release, deployment included, comes to an
estimated 104 million gas: 0.104 ether at a base fee of 1 gwei, 1.04 ether at 10 gwei. Under the
Glamsterdam rules, which Sepolia runs, the same records cost about 4.1 to 4.5 times as much
([Under Glamsterdam](#under-glamsterdam)).

## How the figures were measured

Two tools give the mainnet figures:

- [`tools/gas_bench.py`](../tools/gas_bench.py) runs [`script/GasBench.s.sol`](../script/GasBench.s.sol)
  against a local Anvil node and reads the receipts. Its figures are whole transactions: the
  21,000 base cost, calldata and execution.
- [`test/Gas.t.sol`](../test/Gas.t.sol) measures execution only. It measures each call from cold
  storage, before refunds, with the state the call needs prepared in a separate transaction. CI
  fails when a call passes its ceiling, about 2% above the measured figure.

Both use Foundry 1.7.1 and solc 0.8.37, with the optimizer at 200 runs, and both call the
registry directly. The compiler target and the execution rules are separate settings:

- The registry is compiled for Cancun (`evm_version` in `foundry.toml`), the bytecode that is
  deployed on every chain.
- `gas_bench.py` executes that bytecode on an Anvil node set to Osaka, the rules mainnet has run
  since the Fusaka fork of 3 December 2025. It last ran on 4 December 2026, on the current code.
- `forge test` executes with the compiler target, Cancun. Osaka changes no opcode or storage cost
  these calls use: on 4 December 2026 every figure in `Gas.t.sol` was the same with
  `--evm-version osaka`.

The Glamsterdam figures were measured on Sepolia, including transactions sent through a Safe.

## Whole transactions

Anvil, Osaka hardfork, each record with a 36-byte CID and no Arweave ID:

| Transaction | Gas used | Calldata bytes |
| --- | ---: | ---: |
| Deploy `ProvenanceRegistry` | 5,226,726 | 24,046 |
| `registerCanonicalization` | 122,025 | 164 |
| `registerRecordType` | 121,167 | 100 |
| `registerSchema`, hash and CID only | 242,782 | 388 |
| `openRelease` | 243,315 | 484 |
| `publish`, 1 new subject | 213,598 | 612 |
| `publish`, 40 new subjects with 55-byte labels | 8,933,160 | 23,140 |
| `publish`, 60 new subjects without labels | 9,266,837 | 30,820 |
| `publish`, 60 new versions of those subjects | 7,028,561 | 30,820 |
| `sealRelease` | 66,315 | 68 |

Per record in a batch, that is about 223,000 gas for a new subject with a label, 154,000 without
one, and 117,000 for a new version. Ethereum caps a transaction at 16,777,216 execution gas
(EIP-7825). [publishing.md](publishing.md#batch-size) turns these figures into batch sizes.

## Execution only

From cold storage, with the CALL itself:

| Operation | Gas | Ceiling in `Gas.t.sol` |
| --- | ---: | ---: |
| Publish 1 new subject, no label | 173,628 | 177,000 |
| Publish 1 new subject, 55-byte label | 241,256 | 246,000 |
| Publish 1 new subject, CID and Arweave ID | 195,749 | 200,000 |
| Publish 1 new version, no label | 131,591 | 134,000 |
| Publish 50 new subjects with labels | 10,882,638 | 11,100,000 |
| `openRelease` | 204,596 | 209,000 |
| `sealRelease`, which writes `sealedBy` to a new word | 47,985 | 49,000 |
| `deleteVersion`, with its deletion record, before refunds | 117,696 | 120,000 |
| `deleteSubject` over 200 versions not yet deleted, per version, before refunds | 17,886 | 18,300 |
| `deleteSubject` over 199 deleted versions above 1 live, per deleted version, fixed and live costs included | 2,763 | 2,850 |
| `deleteSubject` after every version was deleted, for any number of versions | 66,221 | 68,000 |
| `current` over 199 deleted versions above 1 live, per deleted version, fixed costs included | 2,562 | 2,620 |
| `findCurrent` over a window of 50 deleted versions, per version read, fixed costs included | 2,514 | 2,570 |
| `registerSchema` with a 21,984-byte document stored on-chain | 4,896,632 | 5,000,000 |
| `supportsInterface`, called from another account | 3,646 | 3,750 |

Every row was measured on 4 December 2026 on the current code, with
`forge test --match-path test/Gas.t.sol -vv` under Foundry 1.7.1, which prints each figure. The
whole-transaction table was measured the same day on the same code, 23,573 bytes of runtime
code. Against release `v1.0.0-beta.2`, every row of the execution table is the same, and so is
every row of the whole-transaction table but the deployment, which costs 4,322 gas more.
`freeze` and `declareSuccessor` cost 33 gas more each in `forge test --gas-report`, for the check
that keeps the freeze time from being 0 (rule AUT-4). Against release `v1.0.0-beta.1`, each
record costs 59 gas more, for the check on `effectiveAt` (rule PUB-2), and the deployment 36,126
more.

Most of a record's cost is new storage, at 22,100 gas per word written for the first time. A
version writes 4 words with a 36-byte CID, and a new subject writes 2 more; the
[specification](specification.md#storage) lists them. A label adds 1 word up to 31 bytes and 1
more for each further 32 bytes. A deletion writes a 3-word record to the deletion log, which is
most of `deleteVersion`'s cost.

### How many versions one `deleteSubject` call can clear

`deleteSubject` reads versions from the newest down to the oldest live one. In the measurement no
deleted version sits above a live one, and each version has a 36-byte CID and no label or Arweave
ID. For that shape, 17,886 gas per version puts the limit at about 930 versions in one call,
under the transaction gas cap, which counts gas before refunds. With a 10% margin for the call's
fixed costs and the Safe, plan on about 840. A label or an Arweave ID adds words to clear, so plan
on fewer versions per call when a history has them.

Each deleted version above the oldest live one adds a read, 2,763 gas or less in
`test_Gas_DeleteSubjectPerDeletedVersionRead`. At that rate about 6,000 deleted versions above a
live one fill the cap, and about 5,400 with the same 10% margin, however few versions are live.
Delete the live versions in ranges with `deleteVersions` first. Once every version is deleted,
`deleteSubject` reads none, and its cost does not depend on the history's length.

### What deleted versions add to `current`

`current` reads versions the same way, from the newest down to the newest live one. Each deleted
version above it costs about 2,562 gas per call: 509,985 gas for 199 in
`test_Gas_CurrentPerDeletedVersionRead`. A contract that calls `current` pays that on every call.
Publishing a corrected version on top makes the newest version live again, and `current` then
reads one version. After a freeze nothing can be published, so that remedy is gone.

`findCurrent` reads at most the window its caller sets, about 2,514 gas per version read: 125,705
gas for a window of 50 in `test_Gas_FindCurrentWindow`. A caller that needs a bounded cost pages
through windows instead ([integrators.md](integrators.md#find-a-record)).

## Estimate: the Network Museum's first release

This estimate applies the Osaka per-record figures above to the Museum's records at commit
[`3926d78f`](https://github.com/6529-Collections/6529networkmuseum/tree/3926d78faacf67a62b8d9b48e15d26c43b52eae9), plus an accession then in preparation:

| Part | Count | Gas |
| --- | ---: | ---: |
| Entities with labels | 152 | about 33.9 million |
| Relations, accession records and observations, without labels | 348 | about 53.7 million |
| Governance, policy and program records, once they have envelopes | about 25 | about 3.9 million |
| Registrations: 1 canonicalization, 18 record types, 18 schemas by hash and CID | 37 | about 6.7 million |
| Deployment, release open and seal | | about 5.4 million |
| **Total** | | **about 104 million** |

Storing the 18 schema documents on-chain as well (114,673 bytes of canonical JSON) adds about 26
million gas, at the 223 gas per byte measured for the 21,984-byte document.

At a base fee of 1 gwei, 104 million gas costs 0.104 ether, and at 10 gwei, 1.04 ether. The
release needs about 8 transactions at the batch sizes in
[publishing.md](publishing.md#batch-size).

A later release that adds about 28 new subjects and changes about 15 records costs about 7
million gas, in one transaction. That holds only if the Museum's records stop embedding release
review data in every payload. Today each release changes about 350 payloads, which would mean
about 350 new versions per release ([SCOPE.md](history/SCOPE.md), section 0.4).

## Under Glamsterdam

Sepolia has run Glamsterdam since 6 October 2026. The Museum's current registry measured the
first of these whole transactions there on 4 December 2026 ([deployments.md](deployments.md)). The
beta.1 registry measured the next four on 28 November 2026
([deployments.md](deployments.md#earlier-test-registries)), and an earlier test registry the last
two on 22 November:

| Transaction on Sepolia | Gas used | Estimate below |
| --- | ---: | ---: |
| Deploy `ProvenanceRegistry` `v1.0.0-beta.3`, 23,573 bytes of runtime code | 37,015,619 | |
| Deploy `ProvenanceRegistry` `v1.0.0-beta.1`, 23,406 bytes of runtime code | 36,757,278 | |
| Through a 2-of-3 Safe: register 3 canonicalizations, 9 record types and 9 schemas by hash and CID | 13,560,006 | |
| Through the Safe: open a release and publish 43 new subjects with labels, Museum catalog records | 35,866,163 | |
| Through the Safe: publish 45 new subjects with labels | 35,802,750 | |
| Earlier test registry, through the Safe: register a canonicalization, three schemas (one with its 21,984-byte document on-chain) and three record types | 39,196,416 | |
| Earlier test registry, through the Safe: open a release, publish three new subjects with labels, seal | 3,810,633 | about 3.1 million for the three records, before the release and Safe costs |

The deployments, the release transactions and the earlier registrations exceed the 16,777,216 cap
on a transaction's gas (EIP-7825). They were included because state gas does not count against
the cap. The Safe's own share of these transactions was not separated from the registry's. Under
these rules a new storage word costs 87,920 gas more than under Osaka, and a rewrite of an
existing word 7,100 more. Code costs 1,530 gas per byte in place of 200
([ethereum-roadmap.md](ethereum-roadmap.md#state-gas-eip-8037-and-eip-8038)).

The per-record figures below come from `eth_simulateV1` on Sepolia against the first earlier test
registry, on 22 November 2026. Each is the difference between a `publish` of 1 record and of 41,
divided by 40. The estimates written on 16 November from the rule changes alone were within 0.2%
of each.

| Per record in a batch | Osaka, measured on Anvil | Glamsterdam, measured on Sepolia |
| --- | ---: | ---: |
| New subject, no label (6 new words) | about 154,000 | 681,478 |
| New subject, 55-byte label (9 new words) | about 223,000 | 1,013,882 |
| New version, no label (4 new words, 1 rewrite) | about 117,000 | 475,511 |
| `openRelease`, execution | 204,596 | 931,187 |
| Deployment of release `v1.0.0-beta.1` (23,406 bytes of runtime code) | 5,190,600 | 36,757,278 |

From these figures the Museum's first release comes to about 470 million gas under these rules.
State gas does not count against the 16,777,216 cap, so the block gas limit bounds a batch. One
simulated `publish` of 250 new subjects used 170,475,881 gas on Sepolia
([publishing.md](publishing.md#batch-size)).
