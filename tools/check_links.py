#!/usr/bin/env python3
"""Checks every relative link and #anchor in the repository's Markdown files.

Usage (Python 3.10 or later, standard library only):

    python tools/check_links.py

A link to another file must name a file or directory that exists. A link with #anchor must
match a heading in the target file, slugged the way GitHub slugs headings. External links
(http, https, mailto) are not fetched. It reads the Markdown files git tracks or would track,
so ignored directories such as `.claude/` are skipped, and files under lib/ too. Exits 0
when every link resolves, 1 when one does not.
"""

from __future__ import annotations

import pathlib
import re
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
SKIP_DIRS = {"lib", "out", "cache", "out-lite", "cache-lite", "broadcast", "node_modules", ".git"}
LINK = re.compile(r"(?<!!)\[[^\]]*\]\(([^)\s]+)\)")


class Fences:
    """Tracks fenced code blocks the way CommonMark opens and closes them, inside list items too.

    An opening fence is 3 or more backticks or tildes, indented at most 3 spaces past its
    container; a backtick fence's info string has no backtick. Only a line of the same character,
    at least as long as the opening fence, indented at most 3 spaces past the same container and
    followed by nothing but spaces, closes the block.

    The container is the content of the innermost open list item, found from list-item lines
    (`-`, `*`, `+` or a number followed by `.` or `)`): its indentation is the marker's
    indentation plus the marker and the spaces after it. A non-blank line indented less than the
    container ends that item. Block quotes are not tracked. A fence that sits more than 3 spaces
    past every known container is measured from its own indentation.
    """

    OPEN = re.compile(r"^( *)(`{3,}|~{3,})(.*)$")
    CLOSE = re.compile(r"^( *)(`{3,}|~{3,}) *$")
    ITEM = re.compile(r"^( *)([-*+]|[0-9]{1,9}[.)])( +)\S")

    def __init__(self) -> None:
        # (character, length, container indentation) of the open fence.
        self.fence: tuple[str, int, int] | None = None
        # Content indentation of each open list item, innermost last.
        self.items: list[int] = []

    def _container(self, indent: int) -> int:
        """The innermost open container whose content starts at or before `indent`."""
        for start in reversed(self.items):
            if start <= indent:
                return start
        return 0

    def step(self, line: str) -> bool:
        """Feeds one line. True when the line is a fence or inside a code block."""
        # Tabs advance to the next multiple of 4 columns, as in CommonMark.
        line = line.expandtabs(4)
        indent = len(line) - len(line.lstrip(" "))
        if self.fence is not None:
            char, length, container = self.fence
            if container and line.strip() and indent < container:
                # A non-blank line less indented than the list item ends the item, and an
                # unclosed fence inside it with it; the line itself is read outside the fence.
                self.fence = None
            else:
                m = self.CLOSE.match(line)
                if m and m.group(2)[0] == char and len(m.group(2)) >= length and container <= len(m.group(1)) <= container + 3:
                    self.fence = None
                return True
        if not line.strip():
            return False
        while self.items and indent < self.items[-1] and not self.ITEM.match(line):
            self.items.pop()
        item = self.ITEM.match(line)
        if item:
            while self.items and self.items[-1] > len(item.group(1)):
                self.items.pop()
            content = len(item.group(1)) + len(item.group(2)) + len(item.group(3))
            self.items.append(content)
            # The item's first block can itself be a fence: "- ```text".
            return self._open(line[content:], content)
        container = self._container(indent)
        if indent - container > 3:
            container = indent
        return self._open(line[container:], container)

    def _open(self, text: str, container: int) -> bool:
        """Opens a fence if `text`, the line after its container's indentation, starts one."""
        m = self.OPEN.match(text)
        if m and len(m.group(1)) <= 3 and not (m.group(2)[0] == "`" and "`" in m.group(3)):
            self.fence = (m.group(2)[0], len(m.group(2)), container)
            return True
        return False


def slug(heading: str) -> str:
    """GitHub's anchor for a heading: lower case, punctuation dropped, spaces to hyphens."""
    text = re.sub(r"`", "", heading.strip().lower())
    text = re.sub(r"[^\w\- ]", "", text)
    return text.replace(" ", "-")


def anchors(path: pathlib.Path) -> set[str]:
    found: dict[str, int] = {}
    out = set()
    fences = Fences()
    for line in path.read_text(encoding="utf-8").splitlines():
        if fences.step(line):
            continue
        m = re.match(r"^#{1,6}\s+(.*)$", line)
        if m:
            base = slug(m.group(1))
            n = found.get(base, 0)
            out.add(base if n == 0 else f"{base}-{n}")
            found[base] = n + 1
    return out


def markdown_files(root: pathlib.Path) -> list[pathlib.Path]:
    """The Markdown files git tracks, or would track: untracked files count, ignored ones do not.

    Outside a git checkout, every Markdown file under `root` except those in SKIP_DIRS.
    """
    try:
        out = subprocess.run(
            ["git", "ls-files", "-z", "--cached", "--others", "--exclude-standard", "--", "*.md"],
            cwd=root, check=True, capture_output=True, text=True,
        ).stdout
    except (FileNotFoundError, subprocess.CalledProcessError):
        return sorted(p for p in root.rglob("*.md") if not SKIP_DIRS & set(p.relative_to(root).parts))
    paths = {root / name for name in out.split("\0") if name}
    return sorted(p for p in paths if p.is_file() and not SKIP_DIRS & set(p.relative_to(root).parts))


def broken_links(path: pathlib.Path, root: pathlib.Path) -> list[str]:
    problems = []
    fences = Fences()
    for n, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        if fences.step(line):
            continue
        for target in LINK.findall(re.sub(r"`[^`]*`", "", line)):
            if re.match(r"^(https?:|mailto:)", target):
                continue
            file_part, _, anchor = target.partition("#")
            dest = path if not file_part else (path.parent / file_part).resolve()
            rel = path.relative_to(root).as_posix()
            if not dest.exists():
                problems.append(f"{rel}:{n}: no such file: {file_part}")
            elif anchor and dest.suffix == ".md" and anchor not in anchors(dest):
                problems.append(f"{rel}:{n}: no heading #{anchor} in {file_part or rel}")
    return problems


def main() -> int:
    problems = []
    files = markdown_files(ROOT)
    for path in files:
        problems += broken_links(path, ROOT)
    for p in problems:
        print(p)
    print(f"{len(problems)} broken links in {len(files)} Markdown files")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
