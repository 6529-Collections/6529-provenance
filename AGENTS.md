# Agent guide

Automated coding agents follow [CONTRIBUTING.md](CONTRIBUTING.md), as people do, and the rules
below as well.

## Scope

- The repository holds Solidity, its tests, its deployment script and the Python checkers in
  `tools/`. Do not add exporters, viewers, web code or record tooling.
- The contract's behavior is the [specification](docs/specification.md). Do not change behavior,
  storage layout, events or errors without an issue that the maintainers have agreed to.
- **Maturity: not audited, no audit planned.** The contract moves no money, each registry has one
  owner, and an owner can move to a fixed registry ([SECURITY.md](SECURITY.md)). Release `v1.0.0`
  runs one registry on Ethereum mainnet, the 6529 Network Museum's; the other deployments are
  Sepolia test registries ([deployments.md](docs/deployments.md)). Never write that the contract is
  audited, or that an audit is coming. <!-- writing: allow false-claim: the sentence forbids these claims -->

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

## Writing

Before writing or editing any text, run `6529-writer guide --voice <voice>` and follow it; run
`6529-writer check --diff origin/main` before you hand over.

[`.6529-writer.json`](.6529-writer.json) gives each page its voice:

- `solidity`: `src/`, SECURITY.md, and specification.md, design.md, gas.md, ethereum-roadmap.md
  and `security/` under `docs/`. NatSpec and comments in `src/` use it too; the check reads only
  Markdown, so read them against the guide yourself.
- `developer`: AGENTS.md, CONTRIBUTING.md, development.md, testing.md, `.github/` and `.claude/`.
- `technical`: every other page.

Install the release CI pins with
`pip install "git+https://github.com/6529-Collections/6529-writer@v0.10.0"`. The
[6529-writer skill](.claude/skills/6529-writer/SKILL.md) gives the same steps.

## Rules for text

- Numbers come from a run on the current build. Commands are run before they are written down.
- Each fact has one owner page ([docs/README.md](docs/README.md#where-each-fact-lives)); update the
  owner, link from elsewhere.

## Before you hand over

Run every check in [development.md](docs/development.md#checks) and report each result,
including failures, with the output.

## Merging into main

One eligible maintainer can merge a pull request, including their own.
A request to merge covers the maintainer's PR permission. A review request
alone does not authorize a merge. Keep all release and deployment limits.

If GitHub says `BLOCKED`, check the reason. Stop for conflicts, unresolved
feedback, a stale branch, pending or failed required checks, or a change
in policy. When the live rules require zero approvals and the maintainer
has permission to update `main` through a PR, do not ask for a second reviewer.

Review the diff and feedback. Run `seize-merge NUMBER` to check the actor,
rules and head. For an authorized merge, run
`seize-merge NUMBER --merge REVIEWED_HEAD_SHA` with the full commit ID you
reviewed. Report an actual rejection with its reason. Never push directly
to `main`, invent an approval or change protections to land a PR.

If the command is missing, review the [shared helper][merge-helper] and
verify the file's SHA-256 before running it. Use Python 3.10 or later,
Git and an authenticated GitHub CLI. From this repository, run
`python /path/to/merge_6529.py NUMBER` with the same options.

Expected SHA-256 of the linked file is
`f039dfd9f2ffc31f172c61463f3c8a06275301f2010cdf3c16176b52529a86e8`.

[merge-helper]: https://github.com/6529-Collections/6529seize-frontend/blob/9c5898787e625fa22c343b9a619dbab7499a515f/ops/scripts/maintainer-merge/merge_6529.py
