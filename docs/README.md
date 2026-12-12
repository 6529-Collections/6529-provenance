# Documentation

| If you want to | Read |
| --- | --- |
| Read, verify or index records | [integrators.md](integrators.md) |
| Publish releases, delete, rotate keys | [publishing.md](publishing.md) |
| Deploy a registry for your institution | [deploying.md](deploying.md) |
| Know exactly what the contract does | [specification.md](specification.md) |
| Know what publishing costs | [gas.md](gas.md) |
| Run or extend the tests | [testing.md](testing.md) |
| Review the contract, its tests and its claims, in order | [REVIEWING.md](../REVIEWING.md) |
| Change the code | [development.md](development.md), then [CONTRIBUTING.md](../CONTRIBUTING.md) |
| Report a vulnerability, or read the known limits | [SECURITY.md](../SECURITY.md) |
| See what changed after each external review | [security/review-dispositions.md](security/review-dispositions.md) |
| Look up a term | [glossary.md](glossary.md) |
| Know what the design guarantees, the mechanism behind each guarantee, and how it compares with EAS | [design.md](design.md) |
| Know how planned Ethereum changes affect the registry, and the rules for contracts built now | [ethereum-roadmap.md](ethereum-roadmap.md) |
| Read the design record written before the code | [history/SCOPE.md](history/SCOPE.md) |
| Know which releases exist and what changed | [CHANGELOG.md](../CHANGELOG.md) |
| See how records line up with CIDOC CRM, Linked Art, LIDO, Spectrum, PREMIS and IIIF | [museum-standards.md](museum-standards.md) |

## Where each fact lives

Each fact has one owner page. Other pages link to it instead of repeating it.

| Fact | Owner |
| --- | --- |
| Rules, errors and invariants | [specification.md](specification.md), by rule ID |
| Function, event and error signatures, NatSpec | [`IProvenanceRegistry.sol`](../src/IProvenanceRegistry.sol) |
| Event topic hashes and indexer replay rules | [integrators.md](integrators.md#events) |
| Gas figures, measured and estimated | [gas.md](gas.md) |
| Known limits and the trust model | [SECURITY.md](../SECURITY.md) |
| Slither findings and their reasons | [security/slither-triage.md](security/slither-triage.md) |
| Surviving mutants and their reasons | [security/mutation-triage.md](security/mutation-triage.md) |
| What a security review covers | [security/review-scope.md](security/review-scope.md) |
| External review findings and what changed for each | [security/review-dispositions.md](security/review-dispositions.md) |
| Deployed registries, their addresses and transactions | [deployments.md](deployments.md) |
| The Sepolia test registries, their releases and transactions | [sepolia-registries.md](sepolia-registries.md) |
| The deployment steps and the fields of a release record | [deploying.md](deploying.md) |
| Test layers and coverage | [testing.md](testing.md) |
| Compiler, EVM version and tool versions | [development.md](development.md#toolchain) |
| Sign-off, review and merge rules | [CONTRIBUTING.md](../CONTRIBUTING.md#how-a-change-is-merged) |
| Design guarantees, their mechanisms, and the comparison with EAS | [design.md](design.md) |
| Effects of planned Ethereum protocol changes, and the rules for contracts built now | [ethereum-roadmap.md](ethereum-roadmap.md) |
| Batch sizes per transaction | [publishing.md](publishing.md#batch-size) |
| Nightly workflow results | [testing.md](testing.md#nightly-campaigns) |
| Releases, tags and their code hashes | [CHANGELOG.md](../CHANGELOG.md) |
| The ERC-165 interface ID of each tag | [integrators.md](integrators.md#check-an-address) |
| The code size ceiling and its margin | [development.md](development.md#code-size) |
| Where the contract departs from the design record | [specification.md](specification.md#differences-from-the-scope-document) |
| A reading order for a reviewer | [REVIEWING.md](../REVIEWING.md) |
| How records line up with museum standards | [museum-standards.md](museum-standards.md), the same page as the toolkit's `profile/docs/museum-standards.md` |
