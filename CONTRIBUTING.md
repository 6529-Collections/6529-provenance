# Contributing

This repository holds the registry contract, its tests, its deployment script and the Python
checkers in `tools/`. Exporters, viewers and record tooling live in other repositories.

## Before you start

1. Read the [specification](docs/specification.md) for the area you are changing. Each rule has
   an ID and names its tests. A change of behavior updates the rule and its tests in the same
   pull request.
2. Read [development.md](docs/development.md) for the toolchain and the checks.
3. Open an issue before a change to the contract's behavior or storage layout. Deployed
   registries cannot be upgraded, so a change to behavior means a new registry for every
   institution that wants it.

## A pull request

- One focused change, branched from `main`.
- The description says what changed and why, which checks you ran, and the security impact.
- Every check in [development.md](docs/development.md#checks) passes.
- Every commit is signed off (see below).

## Sign your work

This repository uses the [Developer Certificate of Origin](https://developercertificate.org/)
(DCO). Signing off a commit states that you wrote it, or otherwise have the right to submit it
under the repository's license. Add the sign-off with `-s`:

```bash
git commit -s -m "docs: fix a broken link in gas.md"
```

Git adds a `Signed-off-by:` line with the `user.name` and `user.email` you configured. Check them
first with `git config --get user.name` and `git config --get user.email`. Never sign off for
another person. Each commit needs the sign-off of its author. A patch you apply for someone else
keeps their sign-off, and yours goes below it.

The DCO check is the CI job named `DCO`, which runs
[`tools/check_dco.py`](tools/check_dco.py) in place of the DCO GitHub app. It fails a pull request
with any commit, other than a merge, that lacks a `Signed-off-by:` trailer with its author's email.
Git decides what counts as a trailer: the sign-off has to be in the block of trailers at the end of
the message, where `git commit -s` puts it. A bot cannot certify the DCO, so the commits of a
pull request that Dependabot opens are listed but not counted, and a maintainer reviews them. The
check takes the pull request's author from GitHub, not from the commits, so a commit cannot claim
that exemption by its author name or email. Run the same check before you push:

```bash
python tools/check_dco.py --base origin/main --head HEAD
```

To add a missing sign-off to the commits on your branch, run `git rebase --signoff main` and
force-push your branch.

## How a change is merged

- `main` takes changes only through pull requests. Nobody pushes to it directly, and its history
  is never rewritten.
- `main` has two rule sets. The first, `main: required checks, no bypass`, requires the CI checks,
  the DCO check among them, to pass on a branch that is up to date with `main`. It has no bypass,
  so nobody can merge before every check passes, maintainers and administrators included.
- The second, `main: maintainer review and merge`, needs one approval from a member of the
  `6529provenance-maintainers` team and every review conversation resolved. A push after the
  approval needs a new one. Only maintainers merge, with a squash merge.
- GitHub does not let the author of a pull request approve it, and the team has one active
  reviewer today. So the maintainers team can bypass the second rule set when it merges a pull
  request, and each such merge shows as a bypass in the rule history. The bypass skips the
  review, never the checks. Pull requests from anyone else need a maintainer's approval.
- For a question about a change, open an issue or comment on the pull request; the maintainers
  read both.
- Release tags (`v*`) are created by maintainers and never moved or deleted. A registry deployed
  from a release runs that tag's runtime code hash, which
  [deployments.md](docs/deployments.md) records.

## Tests come with the code

- Every new rule gets unit tests named for it, with `vm.expectRevert` on the exact error and
  arguments.
- A new state-changing function gets an action in the
  [invariant handler](test/invariant/RegistryHandler.sol) and, if it adds state, a check in the
  [reference indexer](test/utils/RegistryIndexer.sol), so the logs still rebuild every read.
- A change that raises a gas figure updates its ceiling in [`test/Gas.t.sol`](test/Gas.t.sol) and
  the table in [gas.md](docs/gas.md), with the reason in the pull request.
- A new High or Medium Slither finding is fixed, or gets a row with its reason in
  [slither-triage.md](docs/security/slither-triage.md).

## Writing

Pages, NatSpec, comments and commit messages follow [WRITING.md](docs/WRITING.md) and use the
[glossary](docs/glossary.md)'s words. A commit's first line names the area and what changed, in
under 72 characters.

## Conduct

Everyone who takes part follows the [code of conduct](CODE_OF_CONDUCT.md).

## Security

Report vulnerabilities privately, as [SECURITY.md](SECURITY.md) describes, never in an issue or a
pull request. Never commit private keys, seed phrases, RPC credentials or API tokens.

## License

By contributing, you agree that your contribution is licensed under the Apache License 2.0, the
license of this repository.
