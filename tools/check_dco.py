#!/usr/bin/env python3
"""Checks that every commit of a pull request carries a Developer Certificate of Origin sign-off.

Usage (Python 3.10 or later, standard library only; needs git 2.22 or later):

    python tools/check_dco.py --base BASE_SHA --head HEAD_SHA [--pr-author LOGIN]

It reads the commits in BASE..HEAD, leaving out merge commits, which bring in commits already
checked on their own branch. Each commit needs a `Signed-off-by: Name <email>` trailer whose email
is the commit's author email, compared without regard to case. Git decides what a trailer is: a
`Signed-off-by:` line counts only in the trailer block at the end of the message, so the same text
quoted higher up in a message does not. CONTRIBUTING.md says how to sign off.

A bot cannot certify the DCO. Commits of a pull request opened by a bot account this file trusts,
such as Dependabot, are listed but not counted, and a maintainer reviews them. The exemption needs
the pull request's author login, which CI passes from GitHub's event (`--pr-author`), and a commit
author email equal to that bot's own address. An author name or email alone exempts nothing,
because anyone can set them. Exits 0 when every counted commit is signed off, 1 otherwise.

The CI job that runs this is named `DCO`, the status check the main branch's rules require. It
replaces the DCO GitHub app.
"""

from __future__ import annotations

import argparse
import re
import subprocess
import sys

SIGN_OFF = re.compile(r"^(.+?)\s*<([^<>\s]+)>$")
# Bot accounts whose pull requests are exempt, by GitHub login, with the author email their
# commits carry.
TRUSTED_BOTS = {"dependabot[bot]": "49699333+dependabot[bot]@users.noreply.github.com"}
FIELD = "\x1f"
RECORD = "\x1e"


def commits(base: str, head: str) -> list[dict]:
    """The non-merge commits in base..head, oldest first, with author and sign-off trailers."""
    trailers = "%(trailers:key=Signed-off-by,valueonly,unfold)"
    fmt = FIELD.join(["%H", "%an", "%ae", trailers]) + RECORD
    out = subprocess.run(
        ["git", "log", "--no-merges", "--reverse", f"--format={fmt}", f"{base}..{head}"],
        capture_output=True,
        text=True,
        encoding="utf-8",
        check=True,
    ).stdout
    found = []
    for record in out.split(RECORD):
        record = record.strip("\n")
        if not record:
            continue
        sha, author, author_email, signed = record.split(FIELD, 3)
        found.append(
            {
                "sha": sha,
                "author": author,
                "author_email": author_email,
                "sign_offs": [line.strip() for line in signed.splitlines() if line.strip()],
            }
        )
    return found


def problem(commit: dict) -> str | None:
    """Why a commit fails the check, or None when its author signed it off."""
    if not commit["sign_offs"]:
        return "no Signed-off-by trailer"
    signed = set()
    for value in commit["sign_offs"]:
        match = SIGN_OFF.match(value)
        if match:
            signed.add(match.group(2).lower())
    if not signed:
        return "no Signed-off-by trailer of the form Name <email>"
    if commit["author_email"].lower() not in signed:
        return f"signed off by {', '.join(sorted(signed))}, not by the author"
    return None


def exempt(commit: dict, pr_author: str | None) -> bool:
    """True for a commit of a trusted bot's pull request that the bot itself authored."""
    email = TRUSTED_BOTS.get(pr_author or "")
    return email is not None and commit["author_email"].lower() == email


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("--base", required=True, help="the pull request's base commit")
    ap.add_argument("--head", required=True, help="the pull request's head commit")
    ap.add_argument("--pr-author", help="the pull request author's GitHub login, from the event")
    args = ap.parse_args(argv)
    failures = 0
    checked = commits(args.base, args.head)
    for commit in checked:
        short = commit["sha"][:12]
        if exempt(commit, args.pr_author):
            print(f"{short}: by {commit['author']} in its own pull request, a bot account; not counted")
            continue
        reason = problem(commit)
        if reason:
            failures += 1
            print(f"{short}: {reason} ({commit['author']} <{commit['author_email']}>)")
    print(f"{len(checked)} commits checked, {failures} without a valid sign-off")
    if failures:
        print("Add sign-offs with `git rebase --signoff <base>` and push the branch again; see CONTRIBUTING.md.")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
