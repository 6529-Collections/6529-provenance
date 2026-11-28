# Agent guide

Automated coding agents follow [CONTRIBUTING.md](CONTRIBUTING.md), as people do, and the rules
below as well.

## Scope

- The repository holds Solidity, its tests, its deployment script and the Python checkers in
  `tools/`. Do not add exporters, viewers, web code or record tooling.
- The contract's behavior is the [specification](docs/specification.md). Do not change behavior,
  storage layout, events or errors without an issue that the maintainers have agreed to.
- **Maturity: not audited, no audit planned, not on mainnet.** The contract holds no money, each
  registry has one owner, and an owner can move to a fixed registry ([SECURITY.md](SECURITY.md)).
  The only deployments are Sepolia test registries ([deployments.md](docs/deployments.md)). Never
  write that the contract is audited or deployed on mainnet, or that an audit is coming.

## Rules for code

- solc 0.8.37, pinned in `foundry.toml`. No new dependencies; forge-std is the only one.
- No proxies, `delegatecall`, `selfdestruct` or external calls from the registry.
- Follow the [rules for contracts built now](docs/ethereum-roadmap.md#rules-for-contracts-built-now)
  and give the reason in a comment where code departs from one.
- Custom errors that carry the values a caller needs. Events for every state change, carrying
  every stored field.
- A rule change updates [specification.md](docs/specification.md), its tests, the invariant
  handler and the reference indexer in the same change.
- Gas ceilings in `test/Gas.t.sol` only go up with a stated reason, and [gas.md](docs/gas.md)
  changes with them.

## Rules for text

- Follow [WRITING.md](docs/WRITING.md). Run `python tools/check_writing.py` on every page you
  touch and read each hit.
- Numbers come from a run on the current build. Commands are run before they are written down.
- Each fact has one owner page ([docs/README.md](docs/README.md#where-each-fact-lives)); update the
  owner, link from elsewhere.

## Before you hand over

Run every check in [development.md](docs/development.md#checks) and report each result,
including failures, with the output.
