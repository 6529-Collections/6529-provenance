# Review dispositions

Every finding an external review makes about this repository is fixed, or has a row that says why
it stays and who can change it.

## Follow-up review of 29 November 2026

The review read contract commit `17c9649`, toolkit commit `c5bddff` (package 0.4.1) and the
Sepolia Museum registry at block 12,236,845. Its findings about this repository needed no change
to the contract's behavior, storage, events or errors, and the runtime code hash stays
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
| Small rewordings pass each structural rule | Kept as a known limit, in [WRITING.md](../WRITING.md#the-check). Three generalizations were added with tests, and no current page gained a hit. |
| deployments.md lists release 2's changes in part | Fixed. Release 2's entry adds the revision and `effective_at` changes, the term counts and the file index both releases share. |
| REVIEWING.md implied the 6529.io page runs the toolkit | Fixed. deployments.md, README and REVIEWING call the page an independent reader of the same registry. |

The NatSpec at the head of `ProvenanceRegistry.sol` still says the contract calls no other
contract. It stays as it is, because a change to a comment in `src/` changes the metadata hash
in the runtime code, and with it the code hash the Sepolia registry runs.
[SECURITY.md](../../SECURITY.md) and [specification.md](../specification.md) carry the exact
statement.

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
