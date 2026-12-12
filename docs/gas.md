# Gas

Under the Osaka rules that mainnet runs today, publishing a new record in a batch costs about
154,000 gas, or about 223,000 with a 55-byte label. A new version of an existing record costs about
117,000. On Ethereum mainnet, the 47 publish transactions of the 6529 Network Museum's release 1
used 183,388 gas a record on average. Its first 46 batches held 69 to 82 records each and used
177,605 to 212,397 gas a record; the last held 11. With the deployment, the publisher key's 50
transactions used 679,820,790 gas and cost 0.124613 ether, at 0.106 to 0.239 gwei
([deployments.md](deployments.md#mainnet-transactions)).

Before mainnet, the catalog went onto the Museum's Sepolia test registry through a Safe: the
deployment, the registrations and 3,467 records in release 1. Replayed under the Osaka rules,
those transactions used 651,500,645 gas, about 0.65 ether at a base fee of 1 gwei and 6.5 ether at
10 gwei ([The Network Museum's catalog](#the-network-museums-catalog)). Under the Glamsterdam
rules, which Sepolia runs, the same Safe transactions used 4.0 to 4.5 times as much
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
  since the Fusaka fork of 3 December 2025. It last ran on 6 December 2026, on the current code.
- `forge test` executes with the compiler target, Cancun. Osaka changes no opcode or storage cost
  these calls use: on 6 December 2026 every figure in `Gas.t.sol` was the same with
  `--evm-version osaka`.

The Glamsterdam figures were measured on Sepolia, including transactions sent through a Safe.
The Osaka figures for the Museum's catalog come from those Sepolia transactions, replayed on an
Anvil fork ([The Network Museum's catalog](#the-network-museums-catalog)).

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

The cap also bounds a schema document stored on-chain. The largest document one `registerSchema`
transaction stores, sent straight to the registry with a gas limit of 16,777,216, is 72,569 bytes
with no CID, and 72,268 bytes with a 36-byte CID. One byte more runs out of gas. These figures come
from a binary search on 6 December 2026, on an Anvil node set to Osaka. Each attempt used a 15-byte
literal, a Keccak-256 document hash and a document with no zero byte, as no JSON text has, with
one schema already registered. They are limits for those inputs: the 72,569-byte transaction used 16,777,148
gas, and a literal longer than 31 bytes, up to the 128 the registry takes, stores more words and
lowers the limit. Sent through a Safe, the largest document is smaller by the
Safe's own cost, which was not measured.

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
| `deleteVersion`, with its deletion record, before refunds | 137,596 | 140,500 |
| `deleteVersions` over 200 versions with a 64-byte CID, an Arweave ID and a 256-byte label, per version, before refunds | 74,337 | 75,900 |
| `deleteSubject` over 200 versions not yet deleted, per version, before refunds | 17,986 | 18,400 |
| `deleteSubject` over 199 deleted versions above 1 live, per deleted version, fixed and live costs included | 2,863 | 2,920 |
| `deleteSubject` after every version was deleted, for any number of versions | 86,121 | 88,000 |
| `current` over 199 deleted versions above 1 live, per deleted version, fixed costs included | 2,562 | 2,620 |
| `findCurrent` over a window of 50 deleted versions, per version read, fixed costs included | 2,514 | 2,570 |
| `registerSchema` with a 21,984-byte document stored on-chain | 4,896,632 | 5,000,000 |
| `supportsInterface`, called from another account | 3,646 | 3,750 |

Every row was measured on 6 December 2026 on the current code, with `forge test --match-path
test/Gas.t.sol -vv` under Foundry 1.7.1, which prints each figure. The whole-transaction table was
measured the same day on the same code, 23,573 bytes of runtime code. Storing a schema document
on-chain costs about 223 gas per byte, the rate the `registerSchema` row measures for its
21,984-byte document.

Each deletion row passes a non-zero reason digest, as a real deletion does, and the deletion
record then writes its digest to a word of its own. With a zero digest the same calls cost about
19,900 gas less, which is how these rows were measured until 6 December 2026: 117,696 for
`deleteVersion` and 66,221 for `deleteSubject` after every version was deleted.

On 4 December 2026, with those zero digests, every row of the execution table was the same
against release `v1.0.0-beta.2`. So was every row of the whole-transaction table but the
deployment, which costs 4,322 gas more.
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
ID. For that shape, 17,986 gas per version puts the limit at about 930 versions in one call,
under the transaction gas cap, which counts gas before refunds. With a 10% margin for the call's
fixed costs and the Safe, plan on about 840.

A label or an Arweave ID adds words to clear. For the largest version a publisher can write, with
a 64-byte CID, an Arweave ID and a 256-byte label, `deleteVersions` costs 74,337 gas per version
in `test_Gas_DeleteVersionsLargestShape`. That puts the limit at about 225 versions in one call,
and about 200 with the same 10% margin. `deleteSubject` clears the same words per version.

Each deleted version above the oldest live one adds a read, 2,863 gas or less in
`test_Gas_DeleteSubjectPerDeletedVersionRead`. At that rate about 5,850 deleted versions above a
live one fill the cap, and about 5,250 with the same 10% margin, however few versions are live.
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

## The Network Museum's catalog

The Museum's catalog went onto its Sepolia registry ([sepolia-registries.md](sepolia-registries.md))
in 105 transactions: the deployment, then 104 Safe transactions. On 6 December 2026 each was sent
again with its original input, to an Anvil node that forked Sepolia at block 12,271,231, the block
before the deployment, and ran the Osaka rules:

```bash
anvil --fork-url https://sepolia.gateway.tenderly.co --fork-block-number 12271231 --hardfork osaka --auto-impersonate
```

The transactions went in their order on Sepolia, from their original senders, each with a gas
limit of 16,777,216. The Safe's transactions at nonces 138 to 242 kept their original signatures.
They include nonce 221, the beta.1 registry's successor declaration, which the table leaves out.
Every transaction succeeded, and none emitted the Safe's `ExecutionFailure`. The registry then
held 4,478 versions of 3,476 subjects in 5 releases, as on Sepolia:

| Transactions | Count | Records | Gas under Osaka, replayed | Gas used on Sepolia |
| --- | ---: | ---: | ---: | ---: |
| Deploy, through the CREATE2 factory | 1 | | 5,237,447 | 37,015,619 |
| Registrations: 3 canonicalizations, 9 record types, 9 schemas by hash and CID | 2 | | 3,074,821 | 13,642,921 |
| Release 1: open, 3,467 new subjects, seal | 81 | 3,467 | 643,188,377 | 2,859,586,537 |
| **Deployment, registrations and release 1** | 84 | 3,467 | **651,500,645** | 2,910,245,077 |
| Release 2: 204 second versions, 2 new subjects | 4 | 206 | 32,729,198 | 138,329,958 |
| Release 3: 728 later versions | 13 | 728 | 108,223,409 | 453,018,569 |
| The 9 profile V1.3 schemas, by hash and CID | 1 | | 1,832,640 | 8,175,180 |
| Release 4: 6 second versions, 7 new subjects | 1 | 13 | 2,818,008 | 12,202,728 |
| Release 5: 64 later versions | 2 | 64 | 9,893,707 | 41,267,827 |
| **All** | 105 | 4,478 | **806,997,607** | 3,563,239,339 |

Release 1 cost 185,517 gas per record under Osaka. That figure includes the Safe and
MultiSendCallOnly, the release's opening and seal, and each record's own label and CID. The
per-record figures at the top of the page call the registry directly, with one record shape each.
Release 1's 45-record Safe transactions used about 8,076,000 gas each, under half the cap. At
185,517 gas per record, about 81 records fit in 90% of the cap, and release 1 would need about 43
transactions in place of 81.

Mainnet release 1 has since published the catalog's 3,676 subjects, sent by a publisher key
directly, not through a Safe. With the deployment, the key's 50 transactions used 679,820,790 gas,
and the Safe's registrations another 3,082,982
([deployments.md](deployments.md#mainnet-transactions)).

## Under Glamsterdam

Sepolia has run Glamsterdam since 6 October 2026. The Museum's Sepolia registry measured the first
of these whole transactions there on 4 December 2026
([sepolia-registries.md](sepolia-registries.md)). The beta.1 registry measured the next four on 28
November 2026 ([sepolia-registries.md](sepolia-registries.md#earlier-test-registries)), and an
earlier test registry the last two on 22 November:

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

The Museum's deployment, registrations and release 1 used 2,910,245,077 gas on Sepolia, 4.47 times
the same transactions under Osaka ([The Network Museum's catalog](#the-network-museums-catalog)).
State gas does not count against the 16,777,216 cap, so the block gas limit bounds a batch. One
simulated `publish` of 250 new subjects used 170,475,881 gas on Sepolia
([publishing.md](publishing.md#batch-size)).
