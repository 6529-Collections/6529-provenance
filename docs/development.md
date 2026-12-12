# Development

The repository builds one contract, `ProvenanceRegistry`, with a pinned compiler and pinned
settings, so the same source always gives the same bytecode. Every pull request has to pass the
checks below; [CONTRIBUTING.md](../CONTRIBUTING.md) has the rest of the workflow.

## Layout

| Path | What it holds |
| --- | --- |
| `src/` | The contract, its interface and the `SSTORE2` library. [src/README.md](../src/README.md) is the code map. |
| `test/` | Foundry tests, with the subdirectories `invariant/`, `symbolic/`, `medusa/`, `fork/`, `examples/`, `utils/`, `fixtures/` and `snapshots/`. [testing.md](testing.md) describes each layer. |
| `script/` | `Deploy.s.sol`, the deployment script, and `GasBench.s.sol`, the gas benchmark. |
| `deployments/` | The release record of each registry deployed from a release, as its operator wrote it: approvals, transactions and gas. [deployments.md](deployments.md) and [sepolia-registries.md](sepolia-registries.md) describe each registry. |
| `tools/` | Python checkers and generators, standard library only except `make_vectors.py` and the Slither runs in `check_slither.py` and `check_mutants.py`. |
| `halmos.toml`, `medusa.json` | Settings for Halmos and Medusa; [testing.md](testing.md) has the commands. |
| `docs/` | Everything else; [docs/README.md](README.md) is the index. |
| `lib/forge-std` | forge-std v1.17.0, the only dependency, as a git submodule. `foundry.lock` names its tag and commit. `forge build` warns when the checkout is at another commit, and `python -m unittest tools.test_tools` fails when the lock's path or commit differs from the submodule's. |

The contract has no other dependency. Two-step ownership and the data-contract library are
about 60 lines between them. They are written here so that an auditor reads every line that runs.

## Toolchain

| Tool | Version | Why |
| --- | --- | --- |
| Foundry | 1.7.1 | The version CI installs. The checkers call `forge`, and `check_snapshots.py` also `cast`, both from PATH. |
| solc | 0.8.37, pinned, `auto_detect_solc = false` | The compiler 6529's other Foundry repositories pin. `IProvenanceRegistry.sol` and `IERC165.sol` declare `^0.8.4`, the first version with custom errors, so other projects can import them. CI compiles them on 0.8.4, in the step `Interface compiles on solc 0.8.4` of `.github/workflows/ci.yml`, which also gives the command. |
| EVM version | `cancun` | PUSH0 and MCOPY only. Chains that run Cancun run this bytecode unchanged, so one build gives one CREATE2 address everywhere. |
| Optimizer | on, 200 runs; `via_ir` off | The legacy pipeline keeps the bytecode close to the source for review |
| Metadata | `bytecode_hash = "ipfs"`, CBOR metadata on | Sourcify reports an exact match only when the bytecode carries the metadata hash |
| Python | 3.10 or later; CI uses 3.12.13 | The checkers in `tools/` |
| Slither | 0.11.6, in `requirements-tools.in`, installed with hashes from `requirements-tools.txt` | Static analysis in CI, and `slither-mutate` for the mutation campaign |
| Halmos | 0.3.3, in `requirements-symbolic.in` | Symbolic proofs, nightly |
| Medusa | 1.5.1 | The second fuzzer, nightly |
| Sigstore | 4.5.1, in `requirements-sigstore.in`, installed with hashes from `requirements-sigstore.txt` | Checks the Medusa download, nightly |
| 6529 Writer | 0.10.0, pinned in `.github/workflows/writing.yml` | The writing check. Install it with `pip install "git+https://github.com/6529-Collections/6529-writer@v0.10.0"`. |

On 6 December 2026 the pinned compiler was checked against Solidity's list of known bugs:
[`bugs_by_version.json`](https://github.com/ethereum/solidity/blob/bd3995f1353686c2e9d421af814ee437597f4351/docs/bugs_by_version.json),
read for 0.8.37, and the conditions of each bug in
[`bugs.json`](https://github.com/ethereum/solidity/blob/bd3995f1353686c2e9d421af814ee437597f4351/docs/bugs.json),
both at Solidity commit `bd3995f`. The list names four bugs for 0.8.37:

| Bug | Severity | Fixed in | Applicability to this build |
| --- | --- | --- | --- |
| `ABIDecodeStaticArrayMemoryAliasing` | `very low` | no release; `bugs.json` names 0.9.0, which drops ABI coder v1 | It needs ABI coder v1. Solidity 0.8 uses v2 unless a file selects v1, and no file under `src/` does. |
| `OverlappingRecursiveStorageStructCopyCorruption` | `medium` | 0.8.39 | It needs a recursive struct: one that holds an array of its own type, or an array of another struct that refers back to it. No struct under `src/` refers back to itself, directly or through another struct. |
| `OverlappingRecursiveStorageStructCopyCorruptionViaIR` | `medium` | 0.8.39 | It needs `via_ir`, which is off. |
| `YulOptimizerKnowledgeBaseStaleBookkeeping` | `low` | 0.8.38 | See below. |

The optimizer is on, which turns on the Yul optimizer, so the last bug's condition holds. With
`via_ir` off, `bugs.json` limits it to inline assembly that names no Solidity variable or function,
and to the Yul helpers the compiler generates. Each of the three assembly blocks in `SSTORE2.sol`
names Solidity variables. Reading the source cannot rule out the generated helpers. An outside
review compiled the registry with 0.8.38 and with 0.8.39 and reported the same runtime and creation
code as the 0.8.37 build, apart from the metadata hash
([review-dispositions.md](security/review-dispositions.md#a-community-review-of-6-december-2026)).

The deployed bytecode depends on all of the compiler settings above and on every byte of the
source, comments included, through the metadata hash. Changing any of them changes the CREATE2
address.

## Checks

CI runs each of these on every pull request. Run them before you push:

```bash
forge fmt --check
forge build
forge lint --deny notes
forge test
python tools/check_natspec.py
python tools/check_links.py
python tools/check_rules.py
python tools/check_snapshots.py
python -m unittest tools.test_tools
python tools/check_slither.py
6529-writer check --diff origin/main
```

`check_slither.py` needs Slither. Install it with `python -m pip install -r requirements-tools.in`.
CI installs `requirements-tools.txt`, the same packages locked with hashes for Linux and Python
3.12. `python -m unittest tools.test_tools` fails when a pin in a `requirements-*.in` file is
missing from its `.txt` lock, has another version there, or has no hash.

The [nightly workflow](testing.md#nightly-campaigns) runs the long campaigns: deep fuzzing,
Medusa, Halmos, the Safe fork test and the mutation campaign.

| Check | Fails when |
| --- | --- |
| `forge fmt --check` | A file is not formatted |
| `forge lint --deny notes` | `src/` or `script/` has a lint finding. Without `--deny notes`, Forge 1.7.1 reports findings and exits 0. Tests are not linted; they build inputs with deliberate casts. |
| `forge test` | A test fails, including a gas ceiling in `Gas.t.sol` |
| `check_natspec.py` | An external function, event or error under `src/` lacks a `@notice`, a `@param` or a `@return` |
| `check_links.py` | A relative link or `#anchor` in a Markdown file does not resolve |
| `check_rules.py` | A rule in the [specification](specification.md) names no test, or names a test function or file that does not exist, or an invariant has no `invariant_` function |
| `check_snapshots.py` | The ABI, storage layout, runtime code hash or creation code hash differs from `test/snapshots/`, or the runtime code is over 24,000 bytes. After an agreed change, `python tools/check_snapshots.py --update` rewrites the snapshots. |
| `check_slither.py` | Slither reports a High or Medium finding without a row in [security/slither-triage.md](security/slither-triage.md) |
| `6529-writer check --diff origin/main` | A strict 6529 Writer rule hits a line the change touches. CI runs it as the `writing` job, which is not a required check, so a failure there does not block a merge. |

## Code size

EIP-170 limits runtime code to 24,576 bytes on every chain that has not adopted EIP-7954, and
the registry builds for Cancun so that it deploys on all of them. `check_snapshots.py` fails above
24,000 bytes, which keeps 576 bytes for a fix found late. `findCurrent`
alone added 462 bytes. `python tools/check_snapshots.py` prints the current size and the room left
under 24,000. Raising the ceiling needs the reason in the pull request, as a gas ceiling does.

## Storage layout

`forge inspect ProvenanceRegistry storageLayout` prints the layout.
[`test/snapshots/ProvenanceRegistry.storage.json`](../test/snapshots/ProvenanceRegistry.storage.json)
holds it with every stored struct's members, and `check_snapshots.py` fails when the build
differs. `SSTORE2.t.sol` writes the length of `_canonicalizationIds` at slot 16 to test rule
REG-6. If a change to the state variables moves that slot, the test fails, so it cannot pass while
it tests the wrong slot.