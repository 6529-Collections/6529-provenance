# Reviewing 6529 Provenance

Start with [README.md](README.md): what the registry stores, who can write to it, and its status.
The 6529 Network Museum's registry runs release `v1.0.0` on Ethereum mainnet; the other
deployments are Sepolia test registries. It has not been audited, and no audit is planned;
[SECURITY.md](SECURITY.md) gives why the risk stays small.

Then read the pages in the order below, which takes about an hour and covers the contract, its
tests and its claims. Each row links to the page that owns the fact. The TypeScript toolkit for
reading and publishing, and the draft record profile, are reviewed in
[6529-provenance-app](https://github.com/6529-Collections/6529-provenance-app/blob/main/REVIEWING.md).

## Order

| Read | Then check |
| --- | --- |
| [docs/design.md](docs/design.md) | What the design guarantees and the mechanism behind each guarantee: one registry per institution, no proxy, freeze and successor, 32-bit counters, every stored field in state and in events. [Alternatives](docs/design.md#alternatives) compares EAS |
| [docs/specification.md](docs/specification.md) | Every rule has an ID and the tests that cover it. Pick rules and compare them with [`src/ProvenanceRegistry.sol`](src/ProvenanceRegistry.sol); `python tools/check_rules.py` checks that each rule's tests exist |
| [SECURITY.md](SECURITY.md#what-the-registry-protects-and-how) | The owner's powers, a stolen publisher key, a stolen owner key, and what a deletion removes and what stays ([Known limits](SECURITY.md#known-limits)) |
| [`src/IProvenanceRegistry.sol`](src/IProvenanceRegistry.sol) | The interface, its events and its errors with the values they carry |
| [`src/ProvenanceRegistry.sol`](src/ProvenanceRegistry.sol) | Storage packing ([Storage](docs/specification.md#storage)), the two-step ownership transfer, and the two operations that reach another address: a `STATICCALL` to the SHA-256 precompile and a zero-value `CREATE` in [`SSTORE2.sol`](src/SSTORE2.sol). `forge inspect ProvenanceRegistry storageLayout` and `forge build --sizes` give the layout and the size |
| [docs/testing.md](docs/testing.md) | Unit, fuzz and invariant tests ([`test/invariant/RegistryHandler.sol`](test/invariant/RegistryHandler.sol)), Halmos proofs, the Medusa campaign, the nightly results, coverage, and [what is not tested](docs/testing.md#what-is-not-tested) |
| [docs/security/mutation-triage.md](docs/security/mutation-triage.md) | Each surviving mutant and the reason it survives |
| [docs/security/slither-triage.md](docs/security/slither-triage.md) | Each Slither finding and its reason; `python tools/check_slither.py` fails on a High or Medium finding without a triage row |
| [docs/gas.md](docs/gas.md) | Measured costs, the gas ceilings in [`test/Gas.t.sol`](test/Gas.t.sol), and [Glamsterdam](docs/gas.md#under-glamsterdam); batch sizes are in [publishing.md](docs/publishing.md#batch-size) |
| [CHANGELOG.md](CHANGELOG.md) and [docs/development.md](docs/development.md#toolchain) | The release, its runtime code hash, and the pinned compiler. `python tools/check_snapshots.py` compares the ABI, storage layout and runtime code with the committed snapshots |
| [docs/deploying.md](docs/deploying.md) and [`script/Deploy.s.sol`](script/Deploy.s.sol) | The CREATE2 deployment and its checks |
| [docs/deployments.md](docs/deployments.md) | The mainnet registry of `v1.0.0`: its address, code hashes, source verification, release 1, transactions and gas, and the commands that check it |
| [docs/sepolia-registries.md](docs/sepolia-registries.md) | The Sepolia registry of `v1.0.0-beta.3` and its sixteen releases, in the same detail, then the earlier test registries |
| [docs/security/review-scope.md](docs/security/review-scope.md) | What a security review covers, the known issues, and [where to look first](docs/security/review-scope.md#where-to-look-first) |
| [docs/security/review-dispositions.md](docs/security/review-dispositions.md) | Each finding of an earlier external review and what changed, or why it stays |
| [docs/integrators.md](docs/integrators.md) | ERC-165, reads from state, [rebuilding from logs](docs/integrators.md#rebuild-from-logs), and [verifying a record](docs/integrators.md#verify-a-record) |
| [6529.io/museum/network](https://6529.io/museum/network) | The Museum's catalog, built by the 6529.io server's own reader from records it checked against the chain. The browser checks each image, and each subject's current version when the visitor presses Verify. Since 5 December 2026 it reads the beta.3 registry ([deployments.md](docs/deployments.md)) |
| [docs/museum-standards.md](docs/museum-standards.md) | How records line up with CIDOC CRM, Linked Art, LIDO, Spectrum, PREMIS and IIIF, and the toolkit's optional exports |
| [CONTRIBUTING.md](CONTRIBUTING.md), [.github/workflows](.github/workflows) | Sign-off, review and merge rules, and what CI runs on each pull request |

## Run it

```bash
forge build
forge test
python tools/check_rules.py
python tools/check_snapshots.py
```

[docs/development.md](docs/development.md#checks) lists every check CI runs, with what each one
catches.

## Report what you find

A security issue goes through [SECURITY.md](SECURITY.md#report-a-vulnerability). Anything else is
an issue or a pull request; [CONTRIBUTING.md](CONTRIBUTING.md) says how.
