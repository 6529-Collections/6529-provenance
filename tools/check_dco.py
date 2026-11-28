#!/usr/bin/env python3
"""Checks that every commit of a pull request carries a Developer Certificate of Origin sign-off.

Usage (Python 3.10 or later, standard library only; needs git):

    python tools/check_dco.py --base BASE_SHA --head HEAD_SHA

It reads the commits in BASE..HEAD, leaving out merge commits, which bring in commits already
checked on their own branch. Each commit needs a `Signed-off-by: Name <email>` line whose email is
the commit's author or committer email, compared without regard to case. CONTRIBUTING.md says how
to sign off. Commits by GitHub bot accounts, such as Dependabot, cannot certify the DCO and are
listed but not counted as failures; a maintainer reviews them. Exits 0 when every other commit is
signed off, 1 otherwise.

The CI job that runs this is named `DCO`, the status check the main branch's rules require. It
replaces the DCO GitHub app.
"""

from __future__ import annotations

import argparse
import re
import subprocess
import sys

SIGN_OFF = re.compile(r"^Signed-off-by:\s*(.+?)\s*<([^<>\s]+)>\s*$", re.M)
BOT = re.compile(r"\[bot\]@users\.noreply\.github\.com$", re.I)
FIELD = "\x1f"
RECORD = "\x1e"


def commits(base: str, head: str) -> list[dict]:
    """The non-merge commits in base..head, oldest first, with author, committer and message."""
    fmt = FIELD.join(["%H", "%an", "%ae", "%cn", "%ce", "%B"]) + RECORD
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
        sha, author, author_email, committer, committer_email, body = record.split(FIELD, 5)
        found.append(
            {
                "sha": sha,
                "author": author,
                "author_email": author_email,
                "committer": committer,
                "committer_email": committer_email,
                "body": body,
            }
        )
    return found


def problem(commit: dict) -> str | None:
    """Why a commit fails the check, or None when it is signed off by its author or committer."""
    emails = {commit["author_email"].lower(), commit["committer_email"].lower()}
    signed = [m.group(2).lower() for m in SIGN_OFF.finditer(commit["body"])]
    if not signed:
        return "no Signed-off-by line"
    if not emails & set(signed):
        return f"signed off by {', '.join(sorted(set(signed)))}, not by the author or committer"
    return None


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("--base", required=True, help="the pull request's base commit")
    ap.add_argument("--head", required=True, help="the pull request's head commit")
    args = ap.parse_args(argv)
    failures = 0
    checked = commits(args.base, args.head)
    for commit in checked:
        short = commit["sha"][:12]
        if BOT.search(commit["author_email"]):
            print(f"{short}: by {commit['author']}, a bot account; not checked")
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
