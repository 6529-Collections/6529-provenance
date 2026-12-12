# Changelog

`ProvenanceRegistry` has not been audited, and no audit is planned. The 6529 Network Museum's
registry runs release `v1.0.0` on Ethereum mainnet; the other deployments are Sepolia test
registries ([deployments.md](docs/deployments.md)).

## Unreleased

No change to the contract; the runtime code hash stays `0x8db7…b958`.

- [deployments.md](docs/deployments.md) checks the mainnet registry with toolkit `v0.8.0`, which
  reads it by default and names its build `v1.0.0`. The release record test requires chain ID 1
  before its slot check, which uses mainnet's beacon genesis.
- The provenance profile is no longer called a draft: the Museum's mainnet registry holds its
  catalog under profile V1.3. The mainnet release record names `PRV_PROFILE_V1.3`, and 6529 Writer
  flags "draft profile". The Sepolia release records keep the labels they had then.
- `deployments/mainnet-v1.0.0.json`: the release record of the Museum's mainnet registry, read from
  the chain: the deployment, the Safe's registrations and the publisher key's 50 transactions, each
  with its block, time, gas and price, and release 1's header and counts. The release record test
  checks a record the publisher key sent: nonces without gaps, record spans that cover release 1,
  gas and cost totals exact to the wei, times in order, at most one block per 12-second slot, gas
  within each limit, the state read after the release against the recorded owner and code, and
  deployments.md's mainnet table, totals and counts against the record.
- [deployments.md](docs/deployments.md) leads with the mainnet registry. The Sepolia test
  registries, with each of the Museum registry's sixteen releases, move to the new
  [sepolia-registries.md](docs/sepolia-registries.md), and links into those sections point there.
  gas.md and museum-standards.md give the mainnet figures and profile first, and gas.md replaces its
  estimate for a whole-catalog release with mainnet release 1's measured gas. README.md and
  SECURITY.md say the mainnet owner is a 1-of-1 Safe, SECURITY.md that the deploying key is its
  publisher, and integrators.md that a mainnet read at an old block needs an archive node.
- [deployments.md](docs/deployments.md), README.md, SECURITY.md, REVIEWING.md, AGENTS.md,
  deploying.md, gas.md, integrators.md, publishing.md and testing.md: the 6529 Network Museum's
  registry of `v1.0.0` on Ethereum mainnet, `0x03412407fB9B9c38fFBA1046712a6d8cd9D52707`, deployed
  on 11 December 2026. Its release 1 holds the whole catalog, 3,676 records, and the page gives the
  transactions and the commands that check it. `.6529-writer.json` drops the rule that flagged a
  mainnet deployment as a false claim, and flags the old "not on mainnet" wording instead.
- [sepolia-registries.md](docs/sepolia-registries.md), `deployments/sepolia-v1.0.0-beta.3.json`,
  README.md and testing.md: release 16 of the Museum's catalog, 725 records sealed on 10 December
  2026. They add the history of RAW DAO, a DAO of collectors and photographers, to The Assembly
  Collection's texts, and file the collection's 160 work entries again as 160 new `catalogue_entry`
  subjects.

## 1.0.0 (2026-12-10)

The first release that is not a release candidate. The contract is that of `1.0.0-beta.3`:
`src/`, `script/` and `foundry.toml` are unchanged since that tag, and a build of each tag gives the
same bytes. Runtime code hash
`0x8db79d74b0818f766048928187d7d186a7688f0e1c3494bc6db122830207b958`, 23,573 bytes. Creation code
hash `0x8122d59ae0291703e9dedcd72b949a77145bc68e56cad8e16f5f69a8344441ed`, 24,014 bytes. The
interface ID of `IProvenanceRegistry` stays `0xbaf53c64`. No release is deployed on Ethereum
mainnet.

- SECURITY.md, [design.md](docs/design.md) and [specification.md](docs/specification.md): the
  bound on `effectiveAt` refuses a time in milliseconds later than 19:53:47.775 UTC on 3 November
  2004 (#25). design.md says why the unchanged-record test compares labels by their hashes, and
  [review-dispositions.md](docs/security/review-dispositions.md) records the reports of
  6 December 2026.
- [gas.md](docs/gas.md): the Museum's catalog under the Osaka rules, from a replay of its Sepolia
  transactions on an Anvil fork, in place of the estimate for an older catalog; the largest schema
  document one `registerSchema` transaction stores; the deletion figures with a non-zero reason
  digest, and a row for the largest version shape, which `test/Gas.t.sol` measures.
  [development.md](docs/development.md#toolchain) records the check of solc 0.8.37 against
  Solidity's known bugs. [deploying.md](docs/deploying.md) checks the owner Safe's modules, guard
  and fallback handler, and reads the chain ID from the release record. publishing.md,
  SECURITY.md, README.md, deployments.md, REVIEWING.md, design.md, integrators.md and testing.md
  take the review of 6 December 2026 that review-dispositions.md records.

- [deployments.md](docs/deployments.md) and `deployments/sepolia-v1.0.0-beta.3.json`: the Museum's
  catalog is on a Sepolia registry of `v1.0.0-beta.3`,
  `0xD21b24aE64D82685B0752db11Fe6af473999A55C`, deployed on 4 December 2026. Its release 1 holds
  the whole catalog, 3,467 records at version 1, and the page gives the commands that check it. The
  beta.1 registry, which the new registry's declaration names as its predecessor, and the earlier
  test registries form one history section.
- README.md, REVIEWING.md, deploying.md, gas.md, integrators.md, publishing.md, testing.md and
  review-dispositions.md give the beta.3 registry's figures and links where they gave the beta.1
  registry's, and SECURITY.md describes the `v1.0.0-beta.3` build.
- [deployments.md](docs/deployments.md) and `deployments/sepolia-v1.0.0-beta.3.json`: the beta.1
  registry is frozen. Its owner declared the beta.3 registry its successor on 4 December 2026, in
  block 12,272,235.
- [deployments.md](docs/deployments.md), `deployments/sepolia-v1.0.0-beta.3.json`, README.md and
  testing.md: release 2 of the Museum's catalog on the beta.3 registry, 206 records sealed on
  5 December 2026, with its transactions and how to check it.
- [deployments.md](docs/deployments.md), `deployments/sepolia-v1.0.0-beta.3.json`, README.md and
  testing.md: release 3 of the Museum's catalog, 728 records sealed on 5 December 2026.
- [deployments.md](docs/deployments.md), `deployments/sepolia-v1.0.0-beta.3.json`, README.md and
  REVIEWING.md: the beta.3 registry registered profile V1.3's nine schemas on 5 December 2026,
  and 6529.io/museum/network reads this registry; the Museum's link is fixed.
- [deployments.md](docs/deployments.md), `deployments/sepolia-v1.0.0-beta.3.json`, README.md and
  testing.md: release 4 of the Museum's catalog, 13 records sealed on 5 December 2026, which
  records RegularDad's signed Statement of Purchasing Agent.
- [deployments.md](docs/deployments.md), `deployments/sepolia-v1.0.0-beta.3.json`, README.md and
  testing.md: release 5 of the Museum's catalog, 64 records sealed on 6 December 2026, which revise
  the text of three votes and an essay and the records that cite them.
- [deployments.md](docs/deployments.md), `deployments/sepolia-v1.0.0-beta.3.json`, README.md and
  testing.md: release 6 of the Museum's catalog, 65 records sealed on 6 December 2026: essay
  sections and summaries, the Museum's statement, a snapshot of the Museum Safe's signers, and the
  21 records whose receipt citation release 5 reduced to a hash.
- [deployments.md](docs/deployments.md), `deployments/sepolia-v1.0.0-beta.3.json`, README.md and
  testing.md: releases 7 and 8 of the Museum's catalog, 26 and 14 records sealed on 6 December 2026,
  which answer a review of the Museum repository and of how 6529.io shows the About and Essays texts.
- [deployments.md](docs/deployments.md), `deployments/sepolia-v1.0.0-beta.3.json`, README.md and
  testing.md: release 9 of the Museum's catalog, 21 records sealed on 6 December 2026: an independent
  flash review of the *MAX PAIN* animation, after which the Museum set its size cap at 448 CSS pixels,
  and the *Chromie Squiggle #6529* page running its live work first.
- [deployments.md](docs/deployments.md), `deployments/sepolia-v1.0.0-beta.3.json`, README.md and
  testing.md: releases 10 to 12 of the Museum's catalog, 82, 28 and 25 records sealed on 7 December 2026:
  the Wave vote tallies, the Chromie Squiggle series essay and Art Blocks project facts, and acquisition
  titles that name what was acquired, with the day each acquisition's works entered the Museum's custody
  or, for works the Museum does not hold yet, the date of the decision that selected them.
- [deployments.md](docs/deployments.md), `deployments/sepolia-v1.0.0-beta.3.json`, README.md and
  testing.md: release 13 of the Museum's catalog, 2 records sealed on 7 December 2026: five paragraphs
  added to the Museum's statement, and the last acquisition label that named a method.
- [deployments.md](docs/deployments.md), `deployments/sepolia-v1.0.0-beta.3.json`, README.md and
  testing.md: release 14 of the Museum's catalog, 2 records sealed on 8 December 2026: the Network's
  vote on The Complaint Cards (not) by 6529 corrected from not adopted to open, with its status reading.
- [deployments.md](docs/deployments.md), `deployments/sepolia-v1.0.0-beta.3.json`, README.md and
  testing.md: release 15 of the Museum's catalog, 1 record sealed on 8 December 2026: version 1.1.0 of
  the Chromie Squiggle essay.

## 1.0.0-beta.3 (2026-12-04)

A release candidate with one contract change before mainnet. Runtime code hash
`0x8db79d74b0818f766048928187d7d186a7688f0e1c3494bc6db122830207b958`, 23,573 bytes. The code
snapshot now records the creation code too: 24,014 bytes, with the hash
`0x8122d59ae0291703e9dedcd72b949a77145bc68e56cad8e16f5f69a8344441ed`. No function, event, error or
storage slot changed, so the interface ID of `IProvenanceRegistry` stays `0xbaf53c64`; compare
code hashes to tell the builds apart. The Sepolia Museum registry stays on `v1.0.0-beta.1` and
keeps its rules.

### Contract

- A freeze in a block whose time cuts to 0 as a `uint40`, at each multiple of 2^40 seconds from
  the year 36812 on, records 1 as its time and emits `Frozen(1)`. It recorded 0, which `frozen`
  and the writes a freeze stops read as not frozen, so the registry stayed open (AUT-4, INV-7).
  `freeze` and a first `declareSuccessor` both freeze this way. The NatSpec of `Frozen` and
  `frozenAt` states the rule.
- Gas: `freeze` and `declareSuccessor` cost 33 gas more each, and the deployment 4,322 more
  ([gas.md](docs/gas.md)). Every figure in `Gas.t.sol` is unchanged, and no gas ceiling changed.

### Docs and tools

- [integrators.md](docs/integrators.md#transaction-input): state and events are the source of
  truth for what a registry holds, and the input of the publishing transaction is not. The
  registry accepts calldata encodings that some ABI decoders refuse, and stores and emits what it
  read. `test_Publish_NonstandardCalldataStoresWhatTheRegistryRead` publishes two such encodings.
- [deploying.md](docs/deploying.md#3-have-a-second-person-recompute-the-values): before the
  Safe's owners accept the deployment values, a second person recomputes the commit, the code
  hashes, the init code hash and the address from a clone of their own on another machine. The
  script's approvals come from the release record, and the page lists the record's fields.
- `ProvenanceRegistry.code.json` holds the creation code hash and size, which
  `check_snapshots.py` checks like the runtime hash. `Deploy.s.sol` has `creationCodeHash()` and
  prints the creation and init code hashes before it deploys.
- The nightly workflow installs `sigstore` 4.5.1, which checks the Medusa download, from
  `requirements-sigstore.txt`, with it and its 28 dependencies pinned by hash, in a virtual
  environment of its own.
- `foundry.lock` names forge-std as `lib/forge-std`, where it named `lib\forge-std`, which Forge on
  Linux did not find. `tools/test_tools.py` checks the lock's paths and commits against the
  submodules.
- The invariant handler freezes about half of its registries at a block time that cuts to 0, and
  INV-7 checks the freeze time. The reference indexer marks the registry frozen from the `Frozen`
  event. `check_FreezeStopsEveryOtherWrite` takes any block time.
- [review-dispositions.md](docs/security/review-dispositions.md) records the attack review of
  `v1.0.0-beta.1`.
- 6529 Writer 0.10.0 checks the repository's writing. `.6529-writer.json` gives each page its
  voice, freezes the changelog and the design record, names the glossary and lists the claims that
  are untrue here. The `Writing` workflow runs it on the lines a pull request changes, and it is not
  a required check. [development.md](docs/development.md#checks) has the command.
- `docs/WRITING.md`, the glossary's "Words we do not use" table and `tools/check_writing.py` are
  gone, with the checker's strict step in CI and its tests. The `glossary_patterns` in
  `.6529-writer.json` keep the glossary's retired words.

## 1.0.0-beta.2 (2026-12-04)

A release candidate with three contract changes before mainnet. Runtime code hash
`0x46f68fc80d2e8bb2c7581aea3418a6e1c8d5a3f5dd0a2fc123ff16154cd429c9`, 23,553 bytes. No function
changed, so the interface ID of `IProvenanceRegistry` stays `0xbaf53c64`; compare code hashes to
tell the builds apart. The Sepolia Museum registry stays on `v1.0.0-beta.1` and keeps its rules.

### Contract

- The owner can set another record type for a subject with no live version, by publishing its
  next version under that type (PUB-6, INV-5). A publisher key cannot. A subject published under
  the wrong type, by mistake or with a stolen key, can then be corrected without giving up its ID.
- `effectiveAt` above 2^40 - 1 reverts, so a time in milliseconds is refused (PUB-2).
  `InvalidEffectiveAt` carries the value: `InvalidEffectiveAt(uint64)`, selector `0x8fa3c40b`,
  where `InvalidEffectiveAt()` was `0xb9fb57e8`.
- A different `effectiveAt` alone makes a new version, so a wrong time can be corrected on its own
  (PUB-7).
- Labels of versions and release headers take up to 256 bytes, from 128 (PUB-4, REL-3).
- The NatSpec at the head of `ProvenanceRegistry.sol` names the SHA-256 precompile among the
  accounts the registry touches.
- Gas: each published record costs 59 gas more, and the deployment 31,804 more
  ([gas.md](docs/gas.md)). No gas ceiling changed. Storage layout and events are unchanged.
- [review-dispositions.md](docs/security/review-dispositions.md) records the three contract
  points of the community comments of 1 December 2026 as fixed, and
  [publishing.md](docs/publishing.md#correct-a-subjects-record-type) gives the steps to correct a
  record type.

### Docs and tools

- [publishing.md](docs/publishing.md) puts a release's registrations before `openRelease`, which
  reverts on a first release otherwise.
  [review-dispositions.md](docs/security/review-dispositions.md) records the three contract points
  of the community comments of 1 December 2026, for the next release candidate.
- The `DCO` check is GitHub's DCO app, as in `6529seize-frontend`. `tools/check_dco.py`, its tests
  and its CI job are gone.
- `deployments/sepolia-v1.0.0-beta.1.json`: the release record of the Sepolia Museum registry.
  [deployments.md](docs/deployments.md) separates what the chain shows from the operator's account
  of the deployment. The 6529.io preview has read this registry since 28 November 2026.
- Docs: three execution-gas figures remeasured, the history page's sources linked to public
  copies, and both private reporting routes in SECURITY.md. The Halmos, Medusa and mutation
  figures in [testing.md](docs/testing.md) come from this repository's first nightly run, which
  passed all 21 jobs.
- CONTRIBUTING.md describes the two rule sets on `main`: required checks that nobody can bypass,
  and a review rule set that maintainers can bypass while the team has one active reviewer.
- README.md opens with what the registry gives museums, collections and artists. No audit is
  planned; SECURITY.md gives the reasons, and `docs/security/audit-scope.md` is now
  [review-scope.md](docs/security/review-scope.md).
- `tools/check_writing.py` has five strict structural rules: `opening-caveat`, `slogan-opener`,
  `pointer-ending`, `disclaimer-pile` and `negative-close`.
  [WRITING.md](https://github.com/6529-Collections/6529-provenance/blob/v1.0.0-beta.2/docs/WRITING.md#the-check)
  describes each. An irregular past tense, such as "made", now counts as a verb in an opening.
- README.md's Museum standards section, in 6529's wording, and
  [docs/museum-standards.md](docs/museum-standards.md): what CIDOC CRM, Linked Art, the Getty
  vocabularies, Wikidata, LIDO, Spectrum, PREMIS, IIIF, EDTF and Dublin Core are, who maintains and
  uses each, and how a record uses it, with the toolkit's optional exports. The toolkit keeps the
  same page.
- [deployments.md](docs/deployments.md) and the release record list the registration of profile
  draft V1.2's nine schemas on the Sepolia Museum registry, in transaction
  `0x6ef864f3df70dc22d76b76abc61ff769f482347e61959edbaa16db182ffd7d2f`.

- [deployments.md](docs/deployments.md) and the release record list release 2 of the Museum's
  catalog: version 2 of all 589 records under profile V1.2, in 11 Safe transactions on 29 November
  2026.
- [deployments.md](docs/deployments.md) and the release record list release 3: 3,321 records under
  profile V1.2, in 74 Safe transactions on 29 November 2026, with a file index of 6,345 files stored
  as a UnixFS file. `tools/test_tools.py` checks each later release's totals, order and sequence
  count.
- Docs, after the follow-up review of 29 November 2026
  ([review-dispositions.md](docs/security/review-dispositions.md)):
  - SECURITY.md names the runtime's one `STATICCALL`, to the SHA-256 precompile, and its one
    zero-value `CREATE`, in `SSTORE2`, run once per chunk of a stored schema document, where it
    said the registry calls no other contract.
  - README.md says what stays on Ethereum and what needs the files to stay pinned. SECURITY.md,
    design.md, integrators.md and publishing.md say an owner can move after the one successor
    declaration is used, and that readers then need another way to find the new registry.
  - docs/museum-standards.md, regenerated from the toolkit's copy, corrects its Linked Art,
    Getty, Wikidata, LIDO, Spectrum, PREMIS, IIIF, identifier, EDTF and language-tag statements.
  - CONTRIBUTING.md separates the sign-off rule from what the DCO app checks, and gives the full
    reach of the review bypass.
  - deployments.md lists every change release 2 made and that both releases share one file index,
    and describes the 6529.io page as an independent reader of the registry.
- `tools/check_writing.py`: `negative-close` passes a paragraph that ends on a step to take, and
  the structural rules catch a few more phrasings. WRITING.md records that the check is a heuristic
  aid.

## 1.0.0-beta.1 (2026-11-28)

The first public release, for testing by the 6529 community on Sepolia. Runtime code hash
`0xcb3d55665a7e9385d97c0bcbf69f0b0b8f8aaa0285aeadb19dfaa5f2705a1bd5`, 23,406 bytes; interface ID
of `IProvenanceRegistry` `0xbaf53c64`. The Sepolia Museum registry
`0x10e1c00D13c9281d9aed0c8581C41fEA95C2bc03` runs this build.

### Contract

- `ProvenanceRegistry`: versioned records about subjects, published in numbered releases that are
  opened, filled and sealed with an exact record count. Each version commits to its content by
  hash and names where the content is stored: a CIDv1, an Arweave ID, or both.
- Registered literals for schemas, record types and canonicalizations, permanent once registered.
  Schema documents can be stored on-chain in data contracts.
- One owner, normally a Safe, with two-step ownership transfer and no renounce. The owner
  authorizes publisher keys; only the owner deletes, freezes and names a successor.
- Deletion of one version, a range or a whole subject. A deletion clears the content locations
  and label from state, keeps the hash and lineage, and appends a record with its time and the
  digest of its reason. Only the owner can publish to a deleted subject again.
- `findCurrent` finds the current version within a window the caller sets, with a resume point,
  so a reader's cost stays bounded after many deletions.
- Freeze ends registrations, key changes and publishing. Deletion, ownership transfer and one
  successor declaration still work.
- Every stored field is in state with a read function and in an event, so a reader needs no
  logs and an indexer can rebuild the registry from logs alone.
- Limits: release, sequence and version counts stop at 2^32 - 1 with `RegistryFull`, and the
  release holding the last sequence can still be sealed. Index reads past the end revert with
  `IndexOutOfRange(index, count)`.
- ERC-165 `supportsInterface` for `IERC165` and `IProvenanceRegistry`.
- `IProvenanceRegistry.sol` and `IERC165.sol` declare `^0.8.4`, so other projects can import them;
  the registry compiles with solc 0.8.37, Cancun, optimizer 200 runs.
- No proxy, no `delegatecall`, no `selfdestruct`, no payable function and no call to another
  contract, apart from creating schema data contracts.

### Deployment

- `script/Deploy.s.sol` deploys through the canonical CREATE2 deployer. Before it broadcasts, it
  checks five values against the release record: the chain ID, the deployer's code hash, the
  predicted address, the runtime code hash and the owner. Afterwards it checks the deployed code
  and owner. `PROVENANCE_TEST_NETWORK=true` relaxes the approvals on Sepolia, Hoodi and local
  Anvil only.

### Assurance

- A unit test for every specification rule, property tests, and a stateful invariant suite with a
  reference indexer that rebuilds the registry from logs.
- Halmos proofs within stated bounds, and a Medusa campaign against its own model of the rules.
- A test of releases through a Safe on a mainnet fork, gas ceilings, and a mutation campaign with
  every surviving mutant triaged.
- Checks on every pull request: every rule names tests that exist (`tools/check_rules.py`). The
  ABI, storage layout and runtime code match committed snapshots, and the code stays under 24,000
  bytes (`tools/check_snapshots.py`). NatSpec, links, Slither triage and the writing guide are
  checked, and every commit needs a DCO sign-off (`tools/check_dco.py`). The nightly run adds the
  coverage gate and the mutation campaign.

### Documentation

- `docs/specification.md` (every rule with its tests), `docs/design.md`, `docs/integrators.md`,
  `docs/publishing.md`, `docs/deploying.md`, `docs/gas.md`, `docs/testing.md`,
  `docs/ethereum-roadmap.md`, `docs/security/audit-scope.md`, `SECURITY.md` and
  `docs/history/SCOPE.md`, the design record written before the code.
