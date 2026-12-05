# Contributing

This repository holds the registry contract, its tests, its deployment script and the Python
checkers in `tools/`. Exporters, viewers and record tooling live in other repositories.

## Reporting a bug

Report bugs, ideas and documentation problems as
[issues](https://github.com/6529-Collections/6529-provenance/issues/new/choose).

- Search the open and closed issues first. If the bug is already there,
  add a thumbs-up, or a comment with details the issue lacks.
- Report one bug per issue.
- Report only bugs you have seen happen yourself. A report written with
  an AI tool is welcome when you have reproduced the bug and checked
  every step and detail in it. Do not file unverified findings from an
  AI or automated audit of the code, alone or in bulk.
- Do not post keys, tokens, seed phrases, private messages or other
  people's personal data.
- Report security problems privately, as [SECURITY.md](SECURITY.md)
  describes, never in a public issue.
- Not on GitHub? Post in the
  [6529 Tech Feedback wave](https://6529.io/waves/e933d8d6-0c78-4e8f-aa12-f67d8c11b4dc)
  on 6529.io.

## Pull requests from outside the team

For now, maintainers accept pull requests from outside the team only for
issues labelled
[`help wanted`](https://github.com/6529-Collections/6529-provenance/labels/help%20wanted).

1. Comment on the issue to claim it before you start, and check that
   nobody else has claimed it.
2. Sign off every commit (see [Sign your work](#sign-your-work)).
3. Add tests that cover the change, as
   [Tests come with the code](#tests-come-with-the-code) describes.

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
another person.

The project's rule is that every commit carries a `Signed-off-by:` trailer with its author's name
and email, at the end of the message, where `git commit -s` puts it. A patch you apply for someone
else keeps their sign-off, and yours goes below it.

GitHub's [DCO app](https://github.com/apps/dco) reports the required `DCO` check on every pull
request, and checks less than the rule. Its
[published source](https://github.com/dcoapp/app/blob/1f76e915889f250f194c72e896957aaf4ab066f7/lib/dco.js)
skips merge commits and commits by GitHub bot accounts. It accepts a sign-off that matches the
commit's committer as well as its author, and finds a `Signed-off-by:` line anywhere in the
message. A commit that passes the app and breaks the rule still gets fixed.

To add a missing sign-off to your own commits on your branch, run `git rebase --signoff main` and
force-push your branch. The rebase signs off as you, so it cannot fix another author's commit: ask
that author to sign it off.

## How a change is merged

- `main` takes changes only through pull requests. Nobody pushes to it directly, and its history
  is never rewritten.
- `main` has two rule sets. The first, `main: required checks, no bypass`, requires the CI checks
  and the DCO app's check to pass on a branch that is up to date with `main`. It has no bypass,
  so nobody can merge before every check passes, maintainers and administrators included.
- The second, `main: maintainer review and merge`, asks for one approval from a member of the
  `6529provenance-maintainers` team, every review conversation resolved, and a new approval after
  a later push. It lets only maintainers update `main`, with a squash merge.
- The maintainers team can bypass the second rule set when it merges a pull request. The bypass
  covers the whole rule set: the approval, the resolved conversations, the new approval after a
  push and the limit on who updates `main`. Only the team can update `main`, so every merge goes
  through the bypass and shows as one in the rule history, reviewed or not. The first rule set
  still applies to every merge.
- GitHub does not let the author of a pull request approve it, and the team has one active
  reviewer today, so maintainers merge their own pull requests through the bypass. Every update of
  `main` in the rule history up to 29 November 2026 used it. A maintainer reviews a pull request
  from anyone else before merging it.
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

## Commit messages

A commit's first line names the area and what changed, in under 72 characters.

## Conduct

Everyone who takes part follows the [code of conduct](CODE_OF_CONDUCT.md).

## Security

Report vulnerabilities privately, as [SECURITY.md](SECURITY.md) describes, never in an issue or a
pull request. Never commit private keys, seed phrases, RPC credentials or API tokens.

## License

By contributing, you agree that your contribution is licensed under the Apache License 2.0, the
license of this repository.
