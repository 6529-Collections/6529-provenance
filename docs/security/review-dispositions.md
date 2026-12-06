# Review dispositions

Every finding an external review makes about this repository is fixed, or has a row that says why
it stays and who can change it.

## Community reports of 6 December 2026

After the call for review of 5 December 2026, david-6529 opened
[issue #25](https://github.com/6529-Collections/6529-provenance/issues/25), and Firehat posted two
AI reviews of `v1.0.0-beta.3` in the 6529 Network Museum wave. None needs a contract change, and
the runtime code hash stays `0x8db7…b958`.

| Finding | Disposition |
| --- | --- |
| SECURITY.md says the bound on `effectiveAt` refuses a time in milliseconds, but a time in milliseconds before 3 November 2004 is within it | Fixed in the docs: SECURITY.md, design.md, publishing.md and the specification name the exact cutoff, 19:53:47.775 UTC on 3 November 2004. The NatSpec of `InvalidEffectiveAt` keeps the shorter claim until the next contract change, since an edit there changes the code hash. |
| `publish` raises the sequence count in an `unchecked` block, so the count wraps to 0 after 2^32 - 1 | Not a fault. A batch that would pass 2^32 - 1 reverts with `RegistryFull` before the loop starts (LIM-1), so the count can reach 2^32 - 1 and never pass it. |
| No test reaches a sequence count of 2^32 - 1 | Tests do. Each of these in `Widths.t.sol` sets the count to 2^32 - 2 with `vm.store`. `test_PublishStopsAtTheSequenceLimit` sees a two-record batch refused, then publishes the last sequence. `test_PartitionHoldsWithTheLastSequenceOpen` publishes the last sequence and sees the next publish refused. `test_LastSequenceReleaseCanBeSealed` seals the release that holds it and sees the next release refused. |
| `_checkChanged` compares labels by their Keccak-256 hashes, unlike the other fields, and nothing says why | Documented in [design.md](../design.md#refusing-an-unchanged-record). Solidity has no equality operator for `bytes`. Two labels with one hash would make the registry refuse a changed version as unchanged, and nothing else. |
| `deleteSubject` costs gas in proportion to the deleted versions above the oldest live one | Already documented in SECURITY.md and the specification, with `deleteVersions` for long histories. No change. |

## Attack review of `v1.0.0-beta.1`

An outside review attacked contract commit `a1b4e6f`, the `v1.0.0-beta.1` build. Each of its
findings about this repository was still present on `main` after `v1.0.0-beta.2`, at commit
`ce1a096`. The contract fix is in the build for `v1.0.0-beta.3`. The beta.1 Sepolia registry keeps
its records and that build's rules. Since 4 December 2026 the Museum's catalog is on a registry of
`v1.0.0-beta.3` ([deployments.md](../deployments.md)).

| Finding | Disposition |
| --- | --- |
| At a block time that is a multiple of 2^40 seconds, from the year 36812, `freeze` stored a freeze time of 0, emitted `Frozen(0)` and left the registry open | Fixed in the contract. A freeze at such a time records 1 (AUT-4, INV-7). Storage layout, events and the ABI are unchanged. |
| The registry reads calldata structs one field at a time, so it accepts encodings a strict decoder refuses, and a wallet that decodes the input can show an error for a call that published | Documented in [integrators.md](../integrators.md#transaction-input): state and events are the source of truth, and they always agree. A test publishes two such encodings. |
| The deployment approvals came from the clone that deploys, and no snapshot or record held the creation code hash | Fixed. The code snapshot holds the creation code hash, and [deploying.md](../deploying.md#3-have-a-second-person-recompute-the-values) has a second person recompute every value on another machine before the Safe's owners accept them. |
| The nightly workflow installed `sigstore`, which checks the Medusa download, with its dependencies unpinned and unhashed | Fixed. `requirements-sigstore.txt` pins `sigstore` and its 28 dependencies by hash, and the job installs them with `--require-hashes` in a virtual environment of its own. |
| `foundry.lock` named forge-std `lib\forge-std`, which Forge on Linux did not find, so it warned and skipped its revision check | Fixed. The lock names `lib/forge-std`, and a tool test checks its paths and commits against the submodules ([development.md](../development.md#layout)). |

The deployment record format in [deploying.md](../deploying.md#6-check-the-deployment) adds the
creation code hash, the init code hash and the second person's check. The release record of the
beta.1 registry stays as its operator wrote it. The beta.3 registry's record has every field. Its
`secondCheck` records that the values were recomputed in two clones on one machine, with no second
person.

## HugoFaz's comments of 1 December 2026

HugoFaz, who runs a second reader, sent four points to settle before mainnet, since a registry
cannot be upgraded. They were read against contract commit `a1b4e6f`. Three are contract changes,
made in the build for the next release candidate; the fourth is a fix to `publishing.md`. The
beta.1 Sepolia registry keeps its records and that build's rules.

| Finding | Disposition |
| --- | --- |
| A subject's first publish fixes its record type for ever, and deleting the subject does not release it, so a faulty key or a mistake can burn the next accession numbers | Fixed in the contract. A version the owner publishes while the subject has no live version can set another record type; a publisher key cannot (PUB-6, INV-5). [publishing.md](../publishing.md#correct-a-subjects-record-type) gives the steps. |
| `effectiveAt` takes any non-zero `uint64` and cannot be corrected on its own; a time in milliseconds writes a year near 58,000 | Fixed in the contract. A value above 2^40 - 1 reverts with `InvalidEffectiveAt(effectiveAt)` (PUB-2), and a different `effectiveAt` alone makes a new version (PUB-7). |
| The label is 128 bytes, about 42 characters in Chinese, Japanese, Korean or Thai, and one label over the limit reverts the whole batch | Fixed in the contract. Versions and release headers take labels of up to 256 bytes (PUB-4, REL-3). Registries of `v1.0.0-beta.1` keep 128, so a planner checks the limit of the build it publishes to. |
| `publishing.md` gives a call order that reverts on a first release | Fixed. The registrations come before `openRelease`, which needs the manifest hash's canonicalization registered. |

## Follow-up review of 29 November 2026

The review read contract commit `17c9649`, toolkit commit `c5bddff` (package 0.4.1) and the
Sepolia Museum registry at block 12,236,845. Its findings about this repository needed no change
to the contract's behavior, storage, events or errors, and the runtime code hash stayed
`0xcb3d55665a7e9385d97c0bcbf69f0b0b8f8aaa0285aeadb19dfaa5f2705a1bd5`.

| Finding | Disposition |
| --- | --- |
| SECURITY.md says the registry calls no other contract | Fixed. SECURITY.md names the runtime's one `STATICCALL`, to the SHA-256 precompile, its one zero-value `CREATE`, in `SSTORE2` and run once per schema chunk, and its 51 functions, none payable. README, REVIEWING, `src/README.md` and the roadmap's rule 12 row match. |
| README promises the record lasts as long as the art | Fixed. The opening names what stays on Ethereum and says files stay readable while IPFS or Arweave keeps a copy. The limits list adds that a deletion clears the label. |
| An owner can migrate after the one successor declaration | Fixed. SECURITY.md, design.md, integrators.md and publishing.md say so, and that readers then find the new registry through another source. |
| museum-standards.md: CRM and Linked Art, Getty and Wikidata, LIDO, Spectrum, PREMIS, IIIF, identifiers, dates and language tags | Fixed in the toolkit's copy and regenerated here. The export rows link the toolkit's validation sections and claim no conformance. |
| CONTRIBUTING.md describes the DCO rule as what the DCO app enforces | Fixed. The project's rule and the app's published behavior are described apart. |
| CONTRIBUTING.md understates the review bypass | Documented. The bypass lifts the whole review rule set, and every update of `main` goes through it. A review rule without bypass is a repository-settings change for the owner. |
| The writing check's `negative-close` hit a paragraph that ends on a recovery step | Fixed, with a test on that paragraph as written. |
| Small rewordings pass each structural rule | Kept as a known limit, in [WRITING.md](https://github.com/6529-Collections/6529-provenance/blob/v1.0.0-beta.2/docs/WRITING.md#the-check). Three generalizations were added with tests, and no current page gained a hit. |
| deployments.md lists release 2's changes in part | Fixed. Release 2's entry adds the revision and `effective_at` changes, the term counts and the file index both releases share. The entry is in [deployments.md at `v1.0.0-beta.3`](https://github.com/6529-Collections/6529-provenance/blob/v1.0.0-beta.3/docs/deployments.md#what-it-holds). |
| REVIEWING.md implied the 6529.io page runs the toolkit | Fixed. deployments.md, README and REVIEWING say the page has a reader of its own; deployments.md adds that it does not use the toolkit. The page reads the beta.1 registry, which this review read, and still did on 4 December 2026. |

The NatSpec at the head of `ProvenanceRegistry.sol` said the contract calls no other contract.
A comment in `src/` is part of the runtime code's metadata hash, so it waited for a change to the
contract. The build for the next release candidate names the SHA-256 precompile there. The
beta.1 registry's build keeps the earlier comment. [SECURITY.md](../../SECURITY.md) and
[specification.md](../specification.md) carry the exact statement.

The writing check now counts `lacks`, `lacking`, `unable to` and `no way to` as negations and as
limits. It knows more phrasings of an audit or deployment disclaimer, and counts "do not use it in
production" as a reliance disclaimer. A slogan longer than seven words still passes
`slogan-opener`.

### The 28 November items

The review also gave the status of the earlier review's items. Those about this repository:

| Item | Status at `17c9649` | Disposition |
| --- | --- | --- |
| Separate mandatory checks from the review bypass | Incomplete | Documented in [CONTRIBUTING.md](../../CONTRIBUTING.md#how-a-change-is-merged). The settings change is open for the owner. |
| Align DCO enforcement and documentation | Incomplete | Fixed in [CONTRIBUTING.md](../../CONTRIBUTING.md#sign-your-work). |
| Replace historical workstation references with public sources | Fixed | No change |
| Provide a working private reporting route | Fixed for the launch; delivery not tested | No change. A test report through each route is open for the owner. |
| Correct three execution-gas figures | Fixed | No change |
| Publish evidence for the nightly counts | Fixed | No change |
| Create the issue label the review query uses | Fixed | No change |
| Attribute the deployment process and publish a ledger | Fixed | No change |
