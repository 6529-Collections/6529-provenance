"""Unit tests for the repository's checkers. Run: python -m unittest tools.test_tools"""

from __future__ import annotations

import contextlib
import io
import collections
import json
import pathlib
import os
import re
import shutil
import subprocess
import tempfile
import unittest

from tools import check_coverage, check_links, check_mutants, check_natspec, check_rules, check_slither, check_snapshots, check_writing


def _fn(name, inputs=(), outputs=()):
    return {
        "type": "function",
        "name": name,
        "inputs": [{"name": n, "type": t} for n, t in inputs],
        "outputs": [{"name": n, "type": t} for n, t in outputs],
    }


class NatSpecTest(unittest.TestCase):
    def test_documented_function_passes(self):
        output = {
            "abi": [_fn("get", [("id", "bytes32")], [("", "uint256")])],
            "userdoc": {"methods": {"get(bytes32)": {"notice": "Gets."}}},
            "devdoc": {"methods": {"get(bytes32)": {"params": {"id": "The ID."}, "returns": {"_0": "The value."}}}},
        }
        self.assertEqual(check_natspec.missing_docs("C", output, {}, {}), [])

    def test_missing_notice_param_and_return_are_reported(self):
        output = {
            "abi": [_fn("get", [("id", "bytes32")], [("", "uint256")])],
            "userdoc": {"methods": {}},
            "devdoc": {"methods": {}},
        }
        problems = check_natspec.missing_docs("C", output, {}, {})
        self.assertEqual(len(problems), 3)
        self.assertTrue(any("@notice" in p for p in problems))
        self.assertTrue(any("@param id" in p for p in problems))
        self.assertTrue(any("@return" in p for p in problems))

    def test_events_and_errors_use_collected_docs(self):
        event = {"type": "event", "name": "Done", "inputs": [{"name": "who", "type": "address"}]}
        error = {"type": "error", "name": "Bad", "inputs": []}
        output = {"abi": [event, error], "userdoc": {}, "devdoc": {}}
        docs = ({"Done(address)": ({"notice": "Done."}, {"params": {"who": "Who."}})}, {"Bad()": ({"notice": "Bad."}, {})})
        self.assertEqual(check_natspec.missing_docs("C", output, *docs), [])
        self.assertEqual(len(check_natspec.missing_docs("C", output, {}, {})), 3)

    def test_tuple_signature(self):
        item = {"name": "f", "inputs": [{"type": "tuple[]", "components": [{"type": "uint16"}, {"type": "bytes"}]}]}
        self.assertEqual(check_natspec.signature(item), "f((uint16,bytes)[])")


class SlitherTest(unittest.TestCase):
    TABLE = (
        "| Detector | Function | Expression | Reason |\n| --- | --- | --- | --- |\n"
        "| incorrect-equality | `_validate` | `typePosition  == 0` | A list index compared with 0. |\n"
        "| incorrect-equality | `_gone` | `x == 0` | Removed. |\n"
    )

    def test_rows_are_parsed(self):
        self.assertEqual(
            check_slither.triage_rows(self.TABLE),
            {("incorrect-equality", "_validate", "typePosition == 0"), ("incorrect-equality", "_gone", "x == 0")},
        )

    def test_only_findings_in_src_count(self):
        def result(path):
            return {"elements": [{"source_mapping": {"filename_relative": path}}]}

        self.assertTrue(check_slither.in_src(result("src/ProvenanceRegistry.sol")))
        self.assertTrue(check_slither.in_src(result("src\\SSTORE2.sol")))
        self.assertFalse(check_slither.in_src(result("test/Gas.t.sol")))
        self.assertFalse(check_slither.in_src(result("lib/forge-std/src/Test.sol")))
        self.assertFalse(check_slither.in_src(result("script/Deploy.s.sol")))

    def test_each_flagged_expression_is_its_own_finding(self):
        report = {"results": {"detectors": [{
            "impact": "Medium", "check": "incorrect-equality",
            "elements": [
                {"type": "function", "name": "_validate", "source_mapping": {"filename_relative": "src/R.sol"}},
                {"type": "node", "name": "typePosition == 0", "source_mapping": {"filename_relative": "src/R.sol"}},
                {"type": "node", "name": "schemaPosition == 0", "source_mapping": {"filename_relative": "src/R.sol"}},
            ],
        }]}}
        found = check_slither.findings(report)
        self.assertEqual([f[3] for f in found], ["typePosition == 0", "schemaPosition == 0"])

    def test_only_untriaged_high_and_medium_fail(self):
        rows = check_slither.triage_rows(self.TABLE)
        found = [
            ("Medium", "incorrect-equality", "_validate", "typePosition == 0"),
            ("Medium", "incorrect-equality", "_validate", "schemaPosition == 0"),
            ("High", "reentrancy-eth", "publish", ""),
            ("Low", "timestamp", "_validate", "now > t"),
        ]
        missing = check_slither.untriaged(found, rows)
        self.assertEqual(
            [(m[1], m[2], m[3]) for m in missing],
            [("incorrect-equality", "_validate", "schemaPosition == 0"), ("reentrancy-eth", "publish", "")],
        )
        self.assertEqual(check_slither.stale(found, rows), {("incorrect-equality", "_gone", "x == 0")})


class LinksTest(unittest.TestCase):
    def test_slug_matches_github(self):
        self.assertEqual(check_links.slug("Rebuild from logs"), "rebuild-from-logs")
        self.assertEqual(check_links.slug("1. Choose a salt"), "1-choose-a-salt")
        self.assertEqual(check_links.slug("Frozen registries and `successors`"), "frozen-registries-and-successors")

    def test_broken_file_and_anchor_are_reported(self):
        with tempfile.TemporaryDirectory() as d:
            root = pathlib.Path(d)
            (root / "a.md").write_text("# Title\n\n## Part two\n", encoding="utf-8")
            (root / "b.md").write_text(
                "[ok](a.md#part-two) [bad anchor](a.md#nope) [missing](c.md) [web](https://example.com)\n"
                "```\n[in code](zzz.md)\n```\n",
                encoding="utf-8",
            )
            problems = check_links.broken_links(root / "b.md", root)
            self.assertEqual(len(problems), 2)
            self.assertIn("#nope", problems[0])
            self.assertIn("c.md", problems[1])


class FencesTest(unittest.TestCase):
    FOUR = "````markdown\n```\n[inner](gone.md) robust\n```\n````\n"

    def test_shorter_inner_fence_does_not_close(self):
        for module in (check_links, check_writing):
            fences = module.Fences()
            states = [fences.step(line) for line in self.FOUR.splitlines() + ["after"]]
            self.assertEqual(states, [True, True, True, True, True, False], module.__name__)

    def test_fence_indented_four_spaces_does_not_close(self):
        # A line indented 4 or more spaces past the opening fence is code, not a closing fence.
        lines = ["```", "    ```", "```", "A robust workflow."]
        for module in (check_links, check_writing):
            fences = module.Fences()
            self.assertEqual([fences.step(line) for line in lines], [True, True, True, False], module.__name__)
        with tempfile.TemporaryDirectory() as d:
            path = pathlib.Path(d) / "page.md"
            path.write_text("\n".join(lines) + "\n", encoding="utf-8")
            hits = check_writing.check(path, "docs/page.md")
            self.assertEqual([h["line"] for h in hits if h["rule"] == "banned"], [4])

    def test_top_level_fence_with_optional_indentation(self):
        # The opening fence's own 1 to 3 spaces do not move the container: 4 spaces is still code.
        lines = [" ```", "    ```", "```", "A robust workflow."]
        for module in (check_links, check_writing):
            fences = module.Fences()
            self.assertEqual([fences.step(line) for line in lines], [True, True, True, False], module.__name__)

    def test_fence_in_a_nested_list_item_closes_at_its_indentation(self):
        fences = check_links.Fences()
        lines = ["- outer", "  - inner", "    ```", "    code", "    ```", "    after"]
        self.assertEqual([fences.step(line) for line in lines], [False, False, True, True, True, False])

    def test_list_container_is_not_the_fence_indentation(self):
        # Container at 2 spaces, fence 2 spaces past it: a line 6 spaces in is code, and only the
        # fence at 2 to 5 spaces closes the block.
        lines = ["- item", "", "    ```", "      ```", "  ```", "  A robust workflow."]
        for module in (check_links, check_writing):
            fences = module.Fences()
            self.assertEqual(
                [fences.step(line) for line in lines], [False, False, True, True, True, False], module.__name__
            )
        with tempfile.TemporaryDirectory() as d:
            path = pathlib.Path(d) / "page.md"
            path.write_text("\n".join(lines) + "\n", encoding="utf-8")
            hits = check_writing.check(path, "docs/page.md")
            self.assertEqual([h["line"] for h in hits if h["rule"] == "banned"], [6])

    def test_fence_right_after_a_list_marker(self):
        lines = ["- ```text", "  [example](missing-example.md)", "  ```", "after"]
        for module in (check_links, check_writing):
            fences = module.Fences()
            self.assertEqual([fences.step(line) for line in lines], [True, True, True, False], module.__name__)
        with tempfile.TemporaryDirectory() as d:
            root = pathlib.Path(d)
            (root / "page.md").write_text("\n".join(lines) + "\n", encoding="utf-8")
            self.assertEqual(check_links.broken_links(root / "page.md", root), [])

    def test_tab_after_a_list_marker_uses_tab_stops(self):
        # "-\t" puts the item's content at column 4, not 5, so the tab-indented lines stay inside it.
        lines = ["-\t```text", "\t[example](missing.md) robust", "\t```", "\tA robust workflow."]
        for module in (check_links, check_writing):
            fences = module.Fences()
            self.assertEqual([fences.step(line) for line in lines], [True, True, True, False], module.__name__)
        with tempfile.TemporaryDirectory() as d:
            root = pathlib.Path(d)
            (root / "page.md").write_text("\n".join(lines) + "\n", encoding="utf-8")
            self.assertEqual(check_links.broken_links(root / "page.md", root), [])
            hits = check_writing.check(root / "page.md", "docs/page.md")
            self.assertEqual([h["line"] for h in hits if h["rule"] == "banned"], [4])

    def test_unclosed_fence_ends_with_its_list_item(self):
        lines = ["- item", "", "  ```text", "  sample", "", "# Outside", "[after](missing.md) robust"]
        for module in (check_links, check_writing):
            fences = module.Fences()
            self.assertEqual(
                [fences.step(line) for line in lines], [False, False, True, True, True, False, False], module.__name__
            )
        with tempfile.TemporaryDirectory() as d:
            root = pathlib.Path(d)
            (root / "page.md").write_text("\n".join(lines) + "\n", encoding="utf-8")
            problems = check_links.broken_links(root / "page.md", root)
            self.assertEqual(len(problems), 1)
            self.assertIn("missing.md", problems[0])
            hits = check_writing.check(root / "page.md", "docs/page.md")
            self.assertEqual([h["line"] for h in hits if h["rule"] == "banned"], [7])

    def test_list_ends_at_a_less_indented_line(self):
        fences = check_links.Fences()
        lines = ["- item", "Paragraph", " ```", "    ```", "```", "after"]
        self.assertEqual([fences.step(line) for line in lines], [False, False, True, True, True, False])

    def test_fence_inside_a_list_item_closes(self):
        fences = check_links.Fences()
        states = [fences.step(line) for line in ["  ```bash", "  forge test", "  ```", "after"]]
        self.assertEqual(states, [True, True, True, False])

    def test_tilde_and_info_string(self):
        fences = check_links.Fences()
        self.assertTrue(fences.step("~~~text"))
        self.assertTrue(fences.step("```"))
        self.assertTrue(fences.step("~~~"))
        self.assertFalse(fences.step("prose"))
        # A backtick fence's info string may not contain a backtick: this is a code span line.
        self.assertFalse(fences.step("```not `a` fence"))

    def test_checkers_read_prose_after_a_nested_block(self):
        with tempfile.TemporaryDirectory() as d:
            root = pathlib.Path(d)
            (root / "page.md").write_text(self.FOUR + "\n[after](missing.md) A robust thing.\n", encoding="utf-8")
            problems = check_links.broken_links(root / "page.md", root)
            self.assertEqual(len(problems), 1)
            self.assertIn("missing.md", problems[0])
            hits = check_writing.check(root / "page.md", "docs/page.md")
            self.assertEqual([h["line"] for h in hits if h["rule"] == "banned"], [7])


class WritingTest(unittest.TestCase):
    def _hits(self, text):
        with tempfile.TemporaryDirectory() as d:
            path = pathlib.Path(d) / "page.md"
            path.write_text(text, encoding="utf-8")
            return {h["rule"] for h in check_writing.check(path, "docs/page.md")}

    def test_faults_are_found(self):
        self.assertIn("emdash", self._hits("The registry — a contract.\n"))
        self.assertIn("banned", self._hits("A robust registry.\n"))
        self.assertIn("glossary", self._hits("The owner can retract a version.\n"))
        self.assertIn("hedge", self._hits("The registry will support signatures.\n"))

    def test_code_and_rule_ids_are_not_faults(self):
        hits = self._hits("Rule REL-1 holds.\n\n```\nrobust — code\n```\n\nCall `leverage()`.\n")
        self.assertEqual(hits, set())

    def test_owner_as_a_role_is_not_process_talk(self):
        self.assertNotIn("process", self._hits("The owner deletes a version.\n"))
        self.assertIn("process", self._hits("The owner decided to add deletion.\n"))


class StructureTest(unittest.TestCase):
    """The structural rules. The same cases run against the app repository's copy of the checker."""

    # The structural rules CI runs with --strict, next to the word rules.
    STRICT = {"opening", "defensive-heading", "mind-reading", "self-reference", "what-why", "opt-out",
              "opening-caveat", "slogan-opener", "pointer-ending", "disclaimer-pile", "negative-close"}

    # An earlier docs/design.md opening, as written.
    DESIGN_OPENING = (
        "# Design\n\n"
        "Why `ProvenanceRegistry` is built the way it is. The [specification](specification.md) says\n"
        "what the contract does, rule by rule; this page gives the reasons for the choices a reviewer is\n"
        "most likely to question. [SCOPE.md](SCOPE.md) is the longer design record written before the\n"
        "code.\n\n## What the registry has to do\n\nAn institution publishes its public record.\n"
    )
    # The same opening, leading with the subject.
    DESIGN_REWRITTEN = (
        "# Design\n\n"
        "Each institution deploys its own `ProvenanceRegistry`, owned by its Safe, with no proxy and no\n"
        "upgrade path. The code you verify on a block explorer is the code that runs, and only the owner\n"
        "and the publisher keys it authorizes can write to it.\n\n"
        "## What the registry has to do\n\nAn institution publishes its public record.\n"
    )
    # The contract README's opening before the rewrite of 28 November 2026, as written.
    OLD_README_OPENING = (
        '# 6529 Provenance\n'
        '\n'
        "`ProvenanceRegistry` puts a museum's curatorial record on Ethereum. What the institution holds,\n"
        'what it says about each work, and every change it makes to those statements live on a public\n'
        "chain. Its hashes, versions and history do not depend on the institution's website, on 6529, or\n"
        'on any service staying online. The content those hashes name is another matter: on IPFS it stays\n'
        'fetchable only while someone keeps a copy. Arweave has no delete, so content stored there cannot\n'
        'be taken down, by the institution or anyone else; it stays fetchable while the Arweave network\n'
        'keeps serving it. A superseded version stays readable, and a takedown stays on the record with its\n'
        'time and the digest of its stated reason.\n'
        '\n'
        'Nobody grants access. Any museum, collection or archive can deploy its own registry. Anyone can\n'
        'read every record from an Ethereum node, fetch the content from IPFS or Arweave, and check it\n'
        'against the hash the institution published.\n'
        '\n'
        'The institution keeps the authority to curate. Only its owner account, normally a Safe, and the\n'
        'publisher keys the owner authorizes can write. Each record is a series of versions, and each\n'
        'version commits to its content by hash and says where the content is stored.\n'
        '\n'
        "The record is as trustworthy as the owner's key management. A deletion removes a version's\n"
        "content locations from state, but the publishing transaction stays in Ethereum's history.\n"
        '[SECURITY.md](SECURITY.md#known-limits) lists every limit.\n'
        '\n'
        '**Status: release `v1.0.0-beta.1`, pre-audit, not deployed on Ethereum mainnet.** One Sepolia\n'
        "test registry runs it and holds the 6529 Network Museum's publication catalog as records of the\n"
        'draft provenance profile ([deployments](docs/deployments.md)).\n'
        '[6529.io/museum/network-onchain](https://6529.io/museum/network-onchain) shows the catalog as a\n'
        'preview on the Sepolia test network ([which registry it reads](docs/deployments.md)); it is not the\n'
        "Museum's record. Read [SECURITY.md](SECURITY.md) before\n"
        'you rely on any of it.\n'
        '\n'
        '## What it does\n'
        '\n'
        '- Publishes versions in numbered releases, each with a manifest of its files. A release can span\n'
        '  several transactions; [publishing.md](docs/publishing.md#batch-size) gives how many records fit\n'
        '  in one.\n'
        '- Keeps every version: content hash, schema, locations, an optional title of up to 128 bytes,\n'
        '  the publishing account and the time.\n'
        '- Names schemas, record types and canonical forms by registered literals, such as\n'
        '  `PUBLIC_ENTITY_V1`, and can store schema documents on-chain.\n'
        '- Keeps its records, releases, registrations and deletion, publisher and owner logs in state\n'
        '  with read functions, and emits every stored field in events, so an indexer can also rebuild\n'
        '  the whole registry from logs. A few facts are in the logs only, such as ownership nominations\n'
        '  and the order of writes within one block ([integrators.md](docs/integrators.md#what-needs-the-logs)).\n'
        '- Deploys through the CREATE2 deployer at `0x4e59b44847b379578588920cA78FbF26c0B4956C`. With the\n'
        '  same owner, salt and build, a registry gets the same address on every chain where that deployer\n'
        '  exists and the address is unused ([deploying.md](docs/deploying.md)).\n'
        '\n'
        'It has no function that receives or moves ether or tokens, makes no call to another contract, and cannot be upgraded. [design.md](docs/design.md)\n'
        'explains each choice, and ends with a comparison with the Ethereum Attestation Service.\n'
    )

    def _hits(self, text, rel="docs/page.md"):
        with tempfile.TemporaryDirectory() as d:
            path = pathlib.Path(d) / "page.md"
            path.write_text(text, encoding="utf-8")
            return check_writing.check(path, rel)

    def _rules(self, text, rel="docs/page.md"):
        return {h["rule"] for h in self._hits(text, rel)}

    def _page(self, opening, sections):
        return "# Title\n\n" + opening + "\n\n" + "".join(f"## {s}\n\nThe registry stores a hash.\n\n" for s in sections)

    def test_design_opening_fails_strict(self):
        rules = self._rules(self.DESIGN_OPENING)
        for rule in ("opening", "self-reference", "mind-reading", "what-why", "filler"):
            self.assertIn(rule, rules)

    def test_design_opening_rewritten_passes(self):
        rules = self._rules(self.DESIGN_REWRITTEN)
        self.assertEqual(rules & (self.STRICT | set(check_writing.STRUCTURAL)), set(), rules)

    def test_alternatives_as_second_section_fails(self):
        page = self._page("The registry stores a hash.", ["What it does", "Alternatives", "Deletion", "Gas"])
        hits = [h for h in self._hits(page) if h["rule"] == "defensive-heading"]
        self.assertEqual(len(hits), 1)
        self.assertIn("section 2 of 4", hits[0]["text"])

    def test_comparison_in_the_last_third_passes(self):
        page = self._page("The registry stores a hash.", ["What it does", "Deletion", "Gas", "Compared with EAS"])
        self.assertNotIn("defensive-heading", self._rules(page))

    def test_defensive_headings(self):
        for heading in ("Why not EAS", "Alternatives considered", "EAS vs. a registry", "Instead of a proxy",
                        "Unlike EAS", "Comparison with other systems", "### Why not one shared contract"):
            page = "# T\n\nThe registry stores a hash.\n\n## " + heading + "\n\nText.\n\n## A\n\nText.\n\n## B\n\nText.\n"
            self.assertIn("defensive-heading", self._rules(page), heading)

    def test_any_defensive_heading_in_a_readme(self):
        page = self._page("The registry stores a hash.", ["Build", "Test", "License", "Why not EAS"])
        self.assertIn("defensive-heading", self._rules(page, "README.md"))
        self.assertNotIn("defensive-heading", self._rules(page, "docs/page.md"))

    def test_openings_that_describe_the_page(self):
        for opening in (
            "This page explains how the registry stores versions.",
            "The sections below list each error.",
            "Below, you find each error.",
            "The following table lists the errors.",
            "Here you find the errors.",
            "Why the registry has no proxy.",
            "How to deploy a registry.",
            "What the registry stores, and what it does not.",
            "Why does the registry have no proxy?",
            "Start with [integrators](integrators.md), then [publishing](publishing.md) and [gas](gas.md).",
            "- [Integrators](integrators.md)\n- [Publishing](publishing.md)",
        ):
            self.assertIn("opening", self._rules(self._page(opening, ["A"])), opening)

    def test_opening_that_repeats_the_title(self):
        self.assertIn("opening", self._rules("# Gas costs\n\nGas costs.\n\n## A\n\nText.\n"))

    def test_openings_that_state_a_fact(self):
        for opening in (
            "The registry stores each version's content hash, schema and publisher.",
            "You deploy a registry once per institution.",
            "`ProvenanceRegistry` reverts with `NotPublisher` unless the caller is a publisher key.",
            "When the owner deletes a version, the registry clears its CID and keeps its hash.",
            "Every mutant that compiles and survives has a row in the triage table.",
            "Run the checks before you push.",
            "Each institution deploys one registry; [deploying.md](deploying.md) has the steps.",
            "Pages, NatSpec and comments use one name for each idea.",
            "You publish a release from the Safe. The steps below assume the registry is deployed.",
        ):
            rules = self._rules(self._page(opening, ["A"]))
            self.assertNotIn("opening", rules, opening)
            self.assertNotIn("opening-fragment", rules, opening)

    def test_opening_without_a_verb_is_flagged(self):
        self.assertIn("opening-fragment", self._rules(self._page("The registry contract, its interface and one library.", ["A"])))

    def test_opening_is_the_first_paragraph_only(self):
        page = "# T\n\n> Status: a draft.\n\nThe registry stores a hash.\n\nHow to deploy is in the next section.\n"
        self.assertNotIn("opening", self._rules(page))

    def test_mind_reading(self):
        for text in (
            "A reviewer is most likely to question the counters.",
            "Readers are likely to ask about proxies.",
            "You might wonder why there is no proxy.",
            "The obvious question is why.",
            "Reviewers often ask about EAS.",
            "It's natural to ask about upgrades.",
            "You may be thinking of EAS.",
        ):
            self.assertIn("mind-reading", self._rules(self._page("The registry stores a hash.", ["A"]) + text + "\n"), text)

    def test_self_reference(self):
        for text in ("Read this document first.", "This section lists the errors.", "The figures on this page come from Anvil."):
            self.assertIn("self-reference", self._rules(self._page("The registry stores a hash.", ["A"]) + text + "\n"), text)

    def test_quotes_code_and_block_quotes_are_skipped(self):
        body = (
            '- Bad: "This page gives the reasons a reviewer is likely to question."\n\n'
            "> This page explains the registry.\n\n"
            "Call `this page()` here.\n\n"
            "```text\nThis document covers a reviewer is likely to ask.\n```\n"
        )
        rules = self._rules(self._page("The registry stores a hash.", ["A"]) + body)
        self.assertEqual(rules & {"self-reference", "mind-reading"}, set(), rules)

    def test_what_why_contrast(self):
        text = "The specification says what the registry does; the design page gives the reasons.\n"
        self.assertIn("what-why", self._rules(self._page("The registry stores a hash.", ["A"]) + text))

    def test_flagged_rhythm(self):
        page = self._page("The registry stores a hash.", ["A"])
        self.assertIn("parallel", self._rules(page + "The owner signs releases; the publisher signs batches.\n"))
        self.assertNotIn("parallel", self._rules(page + "Fuzzing runs long (10,000 runs; 2,000 runs).\n"))
        self.assertIn("triplet", self._rules(page + "It is simple, auditable and portable.\n"))
        self.assertIn("triplet", self._rules(page + "Read [a](a.md), [b](b.md) and [c](c.md) first.\n"))
        self.assertIn("filler", self._rules(page + "The specification lists every check rule by rule.\n"))
        self.assertIn("contrast", self._rules(page + "It is not a list but a log.\n"))
        self.assertIn("section-opening", self._rules("# T\n\nThe registry stores a hash.\n\n## A\n\nThe following table lists them.\n"))

    def test_rebuttal_density(self):
        dense = "Use a Safe instead of a key. Unlike EAS it has one owner. Why not a proxy? It reads state rather than logs.\n"
        self.assertIn("rebuttal", self._rules(self._page("The registry stores a hash.", ["A"]) + dense))
        sparse = dense + ("The registry stores each version's hash and schema. " * 150) + "\n"
        self.assertNotIn("rebuttal", self._rules(self._page("The registry stores a hash.", ["A"]) + sparse))

    def test_old_readme_opening_hits_the_paragraph_rules(self):
        rules = self._rules(self.OLD_README_OPENING, "README.md")
        for rule in ("opening-caveat", "slogan-opener", "pointer-ending", "disclaimer-pile", "negative-close"):
            self.assertIn(rule, rules)

    def test_opening_caveat(self):
        limits = ("The registry stores hashes. The content is another matter: it stays fetchable only while "
                  "someone pins it. Content on Arweave cannot be taken down.")
        self.assertIn("opening-caveat", self._rules(self._page(limits, ["A"])))
        claim = ("The registry stores each version's hash. Anyone can read it from a node. A deleted version "
                 "cannot be restored.")
        self.assertNotIn("opening-caveat", self._rules(self._page(claim, ["A"])))

    def test_slogan_opener(self):
        page = self._page("The registry stores a hash.", ["A"])
        slogans = "Nobody grants access. Any museum can deploy a registry.\n\nThe owner keeps control. Only its Safe can write.\n"
        self.assertIn("slogan-opener", self._rules(page + slogans))
        one = ("Nobody grants access. Any museum can deploy a registry.\n\n"
               "Anyone can read every record from a node and check it. Each version names its schema.\n")
        self.assertNotIn("slogan-opener", self._rules(page + one))

    def test_pointer_ending(self):
        one_section = ("# T\n\nThe registry stores a hash.\n\n## A\n\n"
                       "The owner signs releases. [SECURITY.md](SECURITY.md) lists every limit.\n\n"
                       "A key publishes versions. Read [publishing.md](publishing.md) before you sign.\n")
        self.assertIn("pointer-ending", self._rules(one_section))
        apart = ("# T\n\nThe registry stores a hash.\n\n## A\n\n"
                 "The owner signs releases. [SECURITY.md](SECURITY.md) lists every limit.\n\n"
                 "## B\n\nA key publishes versions. Read [publishing.md](publishing.md) before you sign.\n\n"
                 "## C\n\n[gas.md](gas.md) gives the costs.\n\n[testing.md](testing.md) lists the tests.\n")
        self.assertNotIn("pointer-ending", self._rules(apart))
        # A paragraph that is only the pointer is a link line, however many a section has.
        links = ("# T\n\nThe registry stores a hash.\n\n## A\n\n[gas.md](gas.md) gives the costs.\n\n"
                 "Read [testing.md](testing.md) before you run the suite.\n")
        self.assertNotIn("pointer-ending", self._rules(links))

    def test_disclaimer_pile(self):
        page = self._page("The registry stores a hash.", ["A"])
        pile = "Status: pre-audit, and not deployed on mainnet. Do not rely on it for a public record.\n"
        self.assertIn("disclaimer-pile", self._rules(page + pile))
        two = "Release 1.0 runs on Sepolia only and has not been audited, with no audit planned.\n"
        self.assertNotIn("disclaimer-pile", self._rules(page + two))

    def test_negative_close(self):
        negative = ("# T\n\nThe registry stores a hash.\n\n## A\n\nThe owner signs releases.\n\n"
                    "It has no payable function, makes no external call and cannot be upgraded.\n\n## B\n\nText.\n")
        self.assertIn("negative-close", self._rules(negative))
        given = ("# T\n\nThe registry stores a hash.\n\n## A\n\nIt holds no money, makes no call and cannot be "
                 "upgraded, so the rules a reader checks are the rules it runs. Each registry has one owner. "
                 "Anyone can read it.\n\n## B\n\nText.\n")
        self.assertNotIn("negative-close", self._rules(given))
        instructions = ("# T\n\nThe registry stores a hash.\n\n## Report\n\nDo not open a public issue, and do not "
                        "post details. Never include real keys or seed phrases.\n")
        self.assertNotIn("negative-close", self._rules(instructions))
        # A code block after the paragraph is skipped, so the paragraph still closes the section; a
        # list after it closes the section instead.
        fenced = negative.replace("upgraded.\n\n## B", "upgraded.\n\n```text\nforge test\n```\n\n## B")
        self.assertIn("negative-close", self._rules(fenced))
        listed = negative.replace("upgraded.\n\n## B", "upgraded.\n\n- It stores hashes.\n\n## B")
        self.assertNotIn("negative-close", self._rules(listed))
        # "lacks" negates like "has no".
        lacks = negative.replace("It has no payable function", "It lacks a payable function")
        self.assertIn("negative-close", self._rules(lacks))

    # The DCO paragraph of CONTRIBUTING.md at release v1.0.0-beta.1, as written. It ends on the step
    # that fixes a missing sign-off.
    OLD_DCO_PARAGRAPH = (
        "The DCO check is the CI job named `DCO`, which runs\n"
        "[`tools/check_dco.py`](tools/check_dco.py); it replaced the DCO GitHub app, which never reported a\n"
        "status here. It fails a pull request with any commit, other than a merge, whose `Signed-off-by:`\n"
        "line does not carry the email of its author or committer. Commits by GitHub bot accounts, such as\n"
        "Dependabot, are listed but not counted, because a bot cannot certify the DCO; a maintainer reviews\n"
        "them. To fix earlier commits on your branch, run `git rebase --signoff main` and force-push your\n"
        "branch.\n"
    )

    def test_negative_close_ending_on_a_step(self):
        page = ("# T\n\nThe registry stores a hash.\n\n## Sign your work\n\n" + self.OLD_DCO_PARAGRAPH
                + "\n## How a change is merged\n\nText.\n")
        self.assertNotIn("negative-close", self._rules(page))
        # Without the step, the same paragraph closes the section on three negations.
        cut = page.replace(" To fix earlier commits on your branch, run `git rebase --signoff main` and force-push your\nbranch.", "")
        self.assertNotEqual(cut, page)
        self.assertIn("negative-close", self._rules(cut))
        # A step that is itself a negation does not end the check.
        never = page.replace("To fix earlier commits on your branch, run", "Never skip the check; run")
        self.assertIn("negative-close", self._rules(never))
        self.assertTrue(check_writing.instruction("If a commit lacks a sign-off, run `git rebase --signoff main`."))
        self.assertFalse(check_writing.instruction("When the owner deletes a version, the registry keeps its hash."))
        # A negation in the leading condition is not in the step.
        lacks = page.replace("To fix earlier commits on your branch, run", "If a commit lacks a sign-off, run")
        self.assertNotEqual(lacks, page)
        self.assertNotIn("negative-close", self._rules(lacks))
        # An adverb can sit between the leading clause and the step.
        adverb = page.replace("on your branch, run", "on your branch, carefully run")
        self.assertNotEqual(adverb, page)
        self.assertNotIn("negative-close", self._rules(adverb))
        self.assertEqual(check_writing.action("To fix it, carefully run the check."), "run the check.")
        # A step that negates after the leading clause still counts as a negation.
        refuse = page.replace("To fix earlier commits on your branch, run `git rebase --signoff main` and force-push your\nbranch.",
                              "If a commit lacks a sign-off, never merge it.")
        self.assertNotEqual(refuse, page)
        self.assertIn("negative-close", self._rules(refuse))

    def test_reworded_caveat_and_disclaimers(self):
        caveat = ("The registry stores hashes. The content lacks that guarantee: it stays fetchable while someone "
                  "pins it. The institution is unable to take down content on Arweave.")
        self.assertIn("opening-caveat", self._rules(self._page(caveat, ["A"])))
        page = self._page("The registry stores a hash.", ["A"])
        pile = "Status: no independent audit yet, and not yet on Ethereum mainnet. Do not use it in production.\n"
        self.assertIn("disclaimer-pile", self._rules(page + pile))
        two = "It has had no independent audit, and it runs only on a test network.\n"
        self.assertNotIn("disclaimer-pile", self._rules(page + two))

    def test_irregular_past_tense_is_a_verb(self):
        for opening in ("NFTs made digital art permanent.", "The registry kept every version."):
            self.assertNotIn("opening-fragment", self._rules(self._page(opening, ["A"])), opening)
        # The same words as nouns: no subject before them, or no object after.
        for opening in ("A clean cut.", "The salt and the set.", "A clean cut of the record."):
            self.assertIn("opening-fragment", self._rules(self._page(opening, ["A"])), opening)

    def test_opt_out_with_a_reason(self):
        page = self._page("The registry stores a hash.", ["What it does", "Alternatives", "Deletion", "Gas"])
        kept = page.replace("## Alternatives", "<!-- writing: allow defensive-heading, the owner asked for it here -->\n## Alternatives")
        self.assertNotIn("defensive-heading", self._rules(kept))
        inline = page.replace("## Alternatives", "## Alternatives <!-- writing: allow defensive-heading, compared on purpose -->")
        self.assertNotIn("defensive-heading", self._rules(inline))
        self.assertNotIn("opt-out", self._rules(inline))

    def test_malformed_opt_out_is_reported_on_its_own_line(self):
        page = "# T\n\nThe registry stores a hash.\n\nFirst line of a paragraph,\nsecond line. <!-- writing: allow filler -->\n"
        hits = [h for h in self._hits(page) if h["rule"] == "opt-out"]
        self.assertEqual([h["line"] for h in hits], [6])

    def test_opt_out_needs_a_reason_and_a_known_rule(self):
        page = self._page("The registry stores a hash.", ["What it does", "Alternatives", "Deletion", "Gas"])
        bare = page.replace("## Alternatives", "<!-- writing: allow defensive-heading -->\n## Alternatives")
        rules = self._rules(bare)
        self.assertIn("opt-out", rules)
        self.assertIn("defensive-heading", rules)
        self.assertIn("opt-out", self._rules(page + "<!-- writing: allow everything, because -->\nText.\n"))
        with tempfile.TemporaryDirectory() as d:
            path = pathlib.Path(d) / "page.md"
            path.write_text(bare, encoding="utf-8")
            with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
                # A malformed opt-out fails any strict run, whichever rules it lists.
                self.assertEqual(check_writing.main(["--summary", "--strict", "emdash", str(path)]), 1)
                self.assertEqual(check_writing.main(["--summary", str(path)]), 0)
                self.assertEqual(check_writing.main(["--summary", "--strict", "nosuchrule", str(path)]), 2)

    def test_word_lists_get_the_structural_rules_only(self):
        text = "# Writing\n\nEvery page leads with its subject.\n\nNever write robust. This page covers it.\n"
        rules = self._rules(text, "docs/WRITING.md")
        self.assertNotIn("banned", rules)
        self.assertIn("self-reference", rules)

    def test_frozen_pages_are_not_read(self):
        found = {p.relative_to(check_writing.ROOT).as_posix() for p in check_writing.pages(check_writing.ROOT)}
        self.assertEqual({rel for rel in found if check_writing.frozen(rel)}, set())
        self.assertIn("docs/glossary.md", found)
        self.assertTrue(check_writing.frozen("CHANGELOG.md"))
        # A frozen directory is frozen at any depth.
        self.assertTrue(check_writing.frozen("node_modules/pkg/README.md"))
        self.assertTrue(check_writing.frozen("tools/node_modules/pkg/README.md"))
        self.assertFalse(check_writing.frozen("docs/my_node_modules/README.md"))
        self.assertTrue(check_writing.frozen("docs/history/SCOPE.md"))
        self.assertTrue(check_writing.frozen("lib/forge-std/README.md"))
        self.assertTrue(check_writing.frozen("script/lib/x/README.md"))

    def test_ci_and_development_md_run_the_same_strict_rules(self):
        root = check_writing.ROOT
        ci = (root / ".github/workflows/ci.yml").read_text(encoding="utf-8")
        line = next(x for x in ci.splitlines() if "check_writing.py --strict" in x).split("run: ", 1)[1].strip()
        self.assertIn(line, (root / "docs/development.md").read_text(encoding="utf-8"))
        rules = set(line.split("--strict ", 1)[1].split(","))
        self.assertLessEqual(self.STRICT - {"opt-out"}, rules)


class RulesTest(unittest.TestCase):
    SPEC = (
        "| ID | Rule | Tests |\n| --- | --- | --- |\n"
        "| REL-1 | Only publishers. | `Releases.t.sol`, `test_Open_*` |\n"
        "| REL-2 | One open release. | `test_Open_RevertsWhileOpen`, INV-1 |\n"
        "\n| ID | Invariant |\n| --- | --- |\n| INV-1 | Logs rebuild state. |\n"
    )
    SOURCE = (
        "contract T {\n    function test_Open_RevertsWhileOpen() public {}\n"
        "    /// INV-1: logs rebuild state.\n    function invariant_Logs() public view {}\n}\n"
    )

    def _problems(self, spec, source):
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            (root / "Releases.t.sol").write_text(source, encoding="utf-8")
            return check_rules.check(spec, root)

    def test_resolving_references_pass(self):
        self.assertEqual(self._problems(self.SPEC, self.SOURCE), [])

    def test_missing_function_file_and_glob_are_reported(self):
        spec = self.SPEC.replace("test_Open_RevertsWhileOpen", "test_Gone").replace("Releases.t.sol", "Nope.t.sol")
        problems = self._problems(spec, self.SOURCE.replace("test_Open_RevertsWhileOpen", "test_Other"))
        self.assertTrue(any("test_Gone" in p for p in problems))
        self.assertTrue(any("Nope.t.sol" in p for p in problems))
        self.assertTrue(any("test_Open_*" in p for p in problems))

    def test_rule_without_tests_and_unknown_rule_id_are_reported(self):
        spec = self.SPEC.replace("`Releases.t.sol`, `test_Open_*`", "None").replace("INV-1 |\n", "INV-7 |\n", 1)
        problems = self._problems(spec, self.SOURCE)
        self.assertIn("REL-1: names no test", problems)
        self.assertTrue(any("INV-7" in p for p in problems))

    def test_invariant_without_a_function_is_reported(self):
        problems = self._problems(self.SPEC, self.SOURCE.replace("/// INV-1:", "/// Logs:"))
        self.assertTrue(any(p.startswith("INV-1: no invariant_") for p in problems))


class SnapshotsTest(unittest.TestCase):
    LAYOUT = {
        "storage": [{"label": "_slots", "slot": "0", "offset": 0, "type": "t_struct(Slot)17_storage", "astId": 3}],
        "types": {
            "t_struct(Slot)17_storage": {
                "label": "struct C.Slot",
                "members": [{"label": "a", "slot": "0", "offset": 0, "type": "t_uint32", "astId": 9}],
            },
            "t_uint32": {"label": "uint32"},
        },
    }

    def test_storage_drops_ast_ids(self):
        snap = check_snapshots.storage_snapshot(self.LAYOUT)
        self.assertEqual(list(snap["structs"]), ["t_struct(Slot)_storage"])
        self.assertNotIn("astId", check_snapshots.render(snap))
        moved = json.loads(json.dumps(self.LAYOUT).replace(")17_", ")99_"))
        self.assertEqual(check_snapshots.storage_snapshot(moved), snap)

    def test_abi_entries_carry_ids_including_struct_events(self):
        event = {"type": "event", "name": "Done", "inputs": [{"type": "tuple", "components": [{"type": "uint32"}]}]}
        snap = check_snapshots.abi_snapshot([event, _fn("get")], {"get()": "0x6d4ce63c", "Done(C.S)": "0xab"})
        self.assertEqual([e["id"] for e in snap], ["0xab", "0x6d4ce63c"])
        self.assertEqual(snap[0]["signature"], "Done((uint32))")

    def test_interface_id_is_the_xor_of_selectors(self):
        self.assertEqual(check_snapshots.interface_id({"supportsInterface(bytes4)": "0x01ffc9a7"}), "0x01ffc9a7")
        # ERC-721's ID from the selectors of its nine functions, as in the ERC.
        erc721 = ["0x70a08231", "0x6352211e", "0xb88d4fde", "0x42842e0e", "0x23b872dd",
                  "0x095ea7b3", "0xa22cb465", "0x081812fc", "0xe985e9c5"]
        self.assertEqual(check_snapshots.interface_id({s: s for s in erc721}), "0x80ac58cd")

    def test_code_record_counts_bytes_and_leaves_inherited_functions_out(self):
        seen = []
        record = check_snapshots.code_record(
            "0x600160ff",
            "0x60806040600160ff",
            {"supportsInterface(bytes4)": "01ffc9a7", "a()": "0x0000000f", "b()": "0x000000f0"},
            hasher=lambda data: seen.append(data) or f"0xhash{len(seen)}",
        )
        self.assertEqual(seen, ["0x60806040600160ff", "0x600160ff"])
        self.assertEqual(record["creationCodeHash"], "0xhash1")
        self.assertEqual(record["creationCodeBytes"], 8)
        self.assertEqual(record["runtimeCodeHash"], "0xhash2")
        self.assertEqual(record["runtimeCodeBytes"], 4)
        self.assertEqual(record["interfaceIds"], {"IERC165": "0x01ffc9a7", "IProvenanceRegistry": "0x000000ff"})
        for runtime, creation in (("0x", "0x60"), ("0x601", "0x60"), ("0x60", "0x"), ("0x60", "0x601")):
            with self.assertRaises(ValueError):
                check_snapshots.code_record(runtime, creation, {}, hasher=str)

    @unittest.skipUnless(shutil.which("cast"), "needs Foundry's cast on PATH")
    def test_keccak_matches_known_vectors(self):
        self.assertEqual(
            check_snapshots.keccak("0x"), "0xc5d2460186f7233c927e7db2dcc703c0e500b653ca82273b7bfad8045d85a470"
        )
        # The selector of supportsInterface(bytes4) is the first 4 bytes of its signature's hash.
        sig = "0x" + "supportsInterface(bytes4)".encode().hex()
        self.assertTrue(check_snapshots.keccak(sig).startswith("0x01ffc9a7"))

    def test_missing_tool_names_the_binary(self):
        with self.assertRaises(SystemExit) as ctx:
            check_snapshots.run(["no-such-foundry-binary", "--version"])
        self.assertIn("no-such-foundry-binary", str(ctx.exception))

    def test_code_size_ceiling_keeps_the_margin_under_eip170(self):
        self.assertEqual(check_snapshots.CODE_SIZE_CEILING, 24_000)
        self.assertEqual(check_snapshots.EIP170_LIMIT - check_snapshots.CODE_SIZE_CEILING, check_snapshots.CODE_SIZE_MARGIN)
        self.assertIsNone(check_snapshots.code_size_problem({"runtimeCodeBytes": 24_000}))
        problem = check_snapshots.code_size_problem({"runtimeCodeBytes": 24_001})
        self.assertIn("24,001 bytes", problem)
        self.assertIn("575 bytes under the EIP-170 limit", problem)
        self.assertIsNotNone(check_snapshots.code_size_problem({"runtimeCodeBytes": 24_577}))

    def test_committed_code_is_within_the_ceiling(self):
        path = check_snapshots.SNAPSHOTS / f"{check_snapshots.CONTRACT}.code.json"
        record = json.loads(path.read_text(encoding="utf-8"))
        self.assertIsNone(check_snapshots.code_size_problem(record))

    def test_too_large_code_fails_the_run(self):
        record = {"interfaceIds": {}, "runtimeCodeBytes": 24_001, "runtimeCodeHash": "0x"}
        name = f"{check_snapshots.CONTRACT}.code.json"
        snapshots = {name: check_snapshots.render(record)}
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            (root / name).write_text(snapshots[name], encoding="utf-8")
            original = (check_snapshots.current, check_snapshots.SNAPSHOTS, check_snapshots.ROOT)
            check_snapshots.current, check_snapshots.SNAPSHOTS, check_snapshots.ROOT = (lambda: snapshots), root, root
            try:
                out = io.StringIO()
                with contextlib.redirect_stdout(out):
                    self.assertEqual(check_snapshots.main([]), 1)
                self.assertIn("over the ceiling of 24,000", out.getvalue())
                # --update writes the snapshots and still fails on the size.
                (root / name).unlink()
                out = io.StringIO()
                with contextlib.redirect_stdout(out):
                    self.assertEqual(check_snapshots.main(["--update"]), 1)
                self.assertIn("over the ceiling of 24,000", out.getvalue())
                self.assertEqual((root / name).read_text(encoding="utf-8"), snapshots[name])

                snapshots[name] = check_snapshots.render(dict(record, runtimeCodeBytes=24_000))
                with contextlib.redirect_stdout(io.StringIO()):
                    self.assertEqual(check_snapshots.main(["--update"]), 0)
                    self.assertEqual(check_snapshots.main([]), 0)
            finally:
                check_snapshots.current, check_snapshots.SNAPSHOTS, check_snapshots.ROOT = original

    def test_changed_snapshot_is_reported(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            (root / "a.json").write_text("[1]\n", encoding="utf-8")
            self.assertEqual(check_snapshots.compare({"a.json": "[1]\n"}, root), [])
            self.assertEqual(len(check_snapshots.compare({"a.json": "[2]\n"}, root)), 1)
            self.assertEqual(len(check_snapshots.compare({"b.json": "[]\n"}, root)), 1)


class MutantsTest(unittest.TestCase):
    LOG = (
        "INFO:Slither-Mutate:[ROR] Line 10: 'a < b' ==> 'a <= b' --> UNCAUGHT\n"
        "INFO:Slither-Mutate:[RR] Line 11: 'x = 1' ==> 'revert()' --> CAUGHT\n"
        "INFO:Slither-Mutate:[SBR] Line 12: 'uint a' ==> 'uint128 a' --> COMPILATION FAILURE\n"
        "INFO:Slither-Mutate:[LOR] Line 13: 'p || q' ==> 'p && q' --> UNCAUGHT\n"
    )
    TRIAGE = (
        "| Mutator | Original | Mutant | Sites | Reason |\n| --- | --- | --- | ---: | --- |\n"
        "| ROR | `a  <  b` | `a <= b` | 1 | Equivalent. |\n"
        "| AOR | `c + 1` | `c - 1` | 1 | Gone. |\n"
    )

    @staticmethod
    def section(mutator, body, exit_code=0, finished=True, evidence=True):
        """A shard's log. `body` belongs to ProvenanceRegistry; SSTORE2 gets an empty result. With
        `evidence` each contract also gets slither-mutate's start, found, finish and per-kind lines."""
        end = "INFO:Slither-Mutate:Finished mutation testing assessment of 'src/' in 9 seconds\n" if finished else ""
        if not evidence:
            return f"=== {mutator}\n{body}{end}\n=== END {mutator} exit {exit_code}\n"
        kinds = ("Revert", "Comment", "Tweak")
        zero = "".join(f"INFO:Slither-Mutate:Zero {k} mutants analyzed\n" for k in kinds)
        sstore2 = (
            "INFO:Slither-Mutate:Mutating contract SSTORE2\n"
            f"INFO:Slither-Mutate:Mutator {mutator} found 0 caught tweak mutants (out of 0 that compile)\n"
            "INFO:Slither-Mutate:Done mutating SSTORE2.\n" + zero
        )
        missing = [k for k in kinds if f"{k} mutants:" not in body and f"Zero {k}" not in body]
        registry = (
            "INFO:Slither-Mutate:Mutating contract ProvenanceRegistry\n"
            + body
            + f"INFO:Slither-Mutate:Mutator {mutator} found 0 caught tweak mutants (out of 0 that compile)\n"
            + "INFO:Slither-Mutate:Done mutating ProvenanceRegistry.\n"
            + "".join(f"INFO:Slither-Mutate:Zero {k} mutants analyzed\n" for k in missing)
        )
        return f"=== {mutator}\n{sstore2}{registry}{end}\n=== END {mutator} exit {exit_code}\n"

    def test_log_is_parsed(self):
        mutants = check_mutants.parse_log(self.LOG)
        self.assertEqual([m["outcome"] for m in mutants], ["UNCAUGHT", "CAUGHT", "COMPILATION FAILURE", "UNCAUGHT"])
        self.assertEqual(mutants[0]["line"], 10)

    def test_untriaged_survivors_and_stale_rows_are_reported(self):
        untriaged, stale, miscounted = check_mutants.check(
            check_mutants.parse_log(self.LOG), check_mutants.parse_triage(self.TRIAGE)
        )
        self.assertEqual([m["mutator"] for m in untriaged], ["LOR"])
        self.assertEqual(stale, {("AOR", "c + 1", "c - 1")})
        self.assertEqual(miscounted, [])

    def test_a_second_site_of_a_triaged_change_fails_until_the_count_is_raised(self):
        log = self.LOG + "INFO:Slither-Mutate:[ROR] Line 40: 'a < b' ==> 'a <= b' --> UNCAUGHT\n"
        triaged = check_mutants.parse_triage(self.TRIAGE)
        _, _, miscounted = check_mutants.check(check_mutants.parse_log(log), triaged)
        self.assertEqual(len(miscounted), 1)
        self.assertIn("covers 1 sites, the campaign found 2", miscounted[0])
        triaged[("ROR", "a < b", "a <= b")] = 2
        self.assertEqual(check_mutants.check(check_mutants.parse_log(log), triaged)[2], [])

    def test_multiline_mutant_is_keyed_by_its_first_changed_line(self):
        log = (
            "INFO:Slither-Mutate:[SBR] Line 5: 'for (uint256 i; i < n; ++i) {\n    f(i);\n}' ==> "
            "'for (uint128 i; i < n; ++i) {\n    f(i);\n}' --> UNCAUGHT\n"
            "INFO:Slither-Mutate:[UOR] Line 9: '++i' ==> 'i++' --> CAUGHT\n"
        )
        mutants = check_mutants.parse_log(log)
        self.assertEqual(len(mutants), 2)
        self.assertEqual(
            check_mutants.key(mutants[0]), ("SBR", "for (uint256 i; i < n; ++i) {", "for (uint128 i; i < n; ++i) {")
        )

    def test_totals_add_up_every_summary_line(self):
        text = "INFO:x:Revert mutants: 3 caught of 4 (75%)\nINFO:x:Tweak mutants: 10 caught of 12 (83%)\n"
        self.assertEqual(check_mutants.totals(text), (16, 13))

    def test_escaped_pipes_match(self):
        triage = "| LOR | `p \\|\\| q` | `p && q` | 1 | Reason. |\n"
        untriaged, _, _ = check_mutants.check(check_mutants.parse_log(self.LOG), check_mutants.parse_triage(triage))
        self.assertEqual([m["mutator"] for m in untriaged], ["ROR"])

    def test_complete_campaign_reconciles(self):
        body = (
            "INFO:Slither-Mutate:[ROR] Line 10: 'a < b' ==> 'a <= b' --> UNCAUGHT\n"
            "INFO:Slither-Mutate:[ROR] Line 11: 'a > b' ==> 'a >= b' --> CAUGHT\n"
            "INFO:Slither-Mutate:Tweak mutants: 1 caught of 2 (50.0% caught)\n"
        )
        text = self.section("ROR", body) + self.section("BOR", "")
        self.assertEqual(check_mutants.completeness(text, ["ROR", "BOR"]), [])

    def test_a_campaign_with_no_compiled_mutant_fails(self):
        with tempfile.TemporaryDirectory() as d:
            log = pathlib.Path(d) / "campaign.log"
            log.write_text(self.section("ROR", "") + self.section("BOR", ""), encoding="utf-8")
            with contextlib.redirect_stdout(io.StringIO()) as out:
                code = check_mutants.main(["--log", str(log), "--mutators", "ROR,BOR"])
            self.assertEqual(code, 1)
            self.assertIn("no mutant compiled", out.getvalue())

    def test_incomplete_campaigns_are_reported(self):
        body = "INFO:Slither-Mutate:Tweak mutants: 1 caught of 2 (50.0% caught)\n"
        listed = "INFO:Slither-Mutate:[ROR] Line 10: 'a < b' ==> 'a <= b' --> UNCAUGHT\n"
        cases = {
            "missing": ("", "no section"),
            "error": (self.section("ROR", listed + body, exit_code=1), "exited with status 1"),
            "unfinished": (self.section("ROR", listed + body, finished=False), "did not finish"),
            "unreconciled": (self.section("ROR", listed + body), "summary says 2 compiled"),
            "no footer": ("=== ROR\n" + listed + body, "no exit status"),
        }
        for name, (text, expected) in cases.items():
            with self.subTest(name):
                problems = check_mutants.completeness(text, ["ROR"])
                self.assertTrue(any(expected in p for p in problems), problems)


    def test_an_empty_shard_needs_affirmative_evidence(self):
        good = self.section("BOR", "")
        self.assertEqual(check_mutants.completeness(good, ["BOR"]), [])
        cases = {
            # A normal footer and the finished line, with nothing about any contract.
            "no evidence": (self.section("BOR", "", evidence=False), "no complete result for contract"),
            "contract missing": (good.replace("Done mutating SSTORE2.", "x"), "contract SSTORE2"),
            "kind missing": (good.replace("Zero Comment mutants analyzed\n", "", 1), "1 Comment results"),
            "found missing": (good.replace("Mutator BOR found", "Mutator found"), "says what the mutator found"),
            "other mutator reported": (good.replace("Mutator BOR found", "Mutator ROR found", 1), "reports mutator ROR"),
            "other footer": (good.replace("=== END BOR", "=== END ROR"), "footer of ROR"),
            "other mutant listed": (
                self.section("BOR", "INFO:Slither-Mutate:[ROR] Line 1: 'a' ==> 'b' --> CAUGHT\n"),
                "lists mutants of ROR",
            ),
        }
        for name, (text, expected) in cases.items():
            with self.subTest(name):
                problems = check_mutants.completeness(text, ["BOR"])
                self.assertTrue(any(expected in p for p in problems), problems)

class CoverageTest(unittest.TestCase):
    REPORT = (
        "| File | % Lines | % Statements | % Branches | % Funcs |\n"
        "| Total                      | 99.79% (480/481) | 99.66% (585/587) | 99.08% (108/109) | 100.00% (81/81) |\n"
    )

    def test_parses_the_total_row(self):
        total = check_coverage.parse_total(self.REPORT)
        self.assertEqual(total["lines"], (480, 481))
        self.assertEqual(total["branches"], (108, 109))

    def test_misses_are_counted_by_source_text(self):
        with tempfile.TemporaryDirectory() as d:
            root = pathlib.Path(d)
            (root / "src").mkdir()
            (root / "src" / "R.sol").write_text("a\n    revert X();\nb\n  if (y) z();\n", encoding="utf-8")
            lcov = "SF:src/R.sol\nDA:1,3\nDA:2,0\nBRDA:4,0,0,-\nBRDA:4,0,1,2\nend_of_record\nSF:test/T.sol\nDA:1,0\n"
            self.assertEqual(
                dict(check_coverage.misses(lcov, root)),
                {("src/R.sol", "line", "revert X();"): 1, ("src/R.sol", "branch", "if (y) z();"): 1},
            )

    def test_a_second_identical_uncovered_line_fails(self):
        with tempfile.TemporaryDirectory() as d:
            root = pathlib.Path(d)
            (root / "src").mkdir()
            line = "revert NoCurrentVersion(subjectId);"
            (root / "src" / "ProvenanceRegistry.sol").write_text(f"{line}\nx\n    {line}\n", encoding="utf-8")
            lcov = "SF:src/ProvenanceRegistry.sol\nDA:1,0\nDA:2,4\nDA:3,0\n"
            found = check_coverage.misses(lcov, root)
            self.assertEqual(found[("src/ProvenanceRegistry.sol", "line", line)], 2)
            total = check_coverage.parse_total(self.REPORT)
            found[("src/ProvenanceRegistry.sol", "branch", "if (document.length > type(uint32).max) revert DocumentTooLarge(document.length);")] = 1
            problems = check_coverage.problems(found, total)
            self.assertEqual(len(problems), 1)
            self.assertIn("2 places, 1 listed", problems[0])

    def test_an_unlisted_miss_and_a_covered_entry_both_fail(self):
        total = check_coverage.parse_total(self.REPORT)
        allowed = collections.Counter(check_coverage.ALLOWED)
        self.assertEqual(check_coverage.problems(allowed, total), [])
        extra = allowed + collections.Counter({("src/ProvenanceRegistry.sol", "branch", "if (x) revert Y();"): 1})
        self.assertEqual(len(check_coverage.problems(extra, total)), 1)
        fewer = collections.Counter(dict(sorted(check_coverage.ALLOWED.items())[1:]))
        self.assertEqual(len(check_coverage.problems(fewer, total)), 1)
        total = check_coverage.parse_total(self.REPORT.replace("(81/81)", "(80/81)"))
        self.assertEqual(len(check_coverage.problems(allowed, total)), 1)

    def test_missing_row_is_an_error(self):
        with self.assertRaises(ValueError):
            check_coverage.parse_total("no table")


class ReleaseRecordTest(unittest.TestCase):
    """Each release record in deployments/ agrees with itself."""

    ROOT = pathlib.Path(__file__).resolve().parent.parent

    def test_totals_and_approvals_agree(self):
        records = sorted((self.ROOT / "deployments").glob("*.json"))
        self.assertTrue(records)
        for path in records:
            with self.subTest(path.name):
                r = json.loads(path.read_text(encoding="utf-8"))
                steps = r["safeTransactions"]["steps"]
                self.assertEqual(sum(s["gasUsed"] for s in steps), r["safeTransactions"]["gasUsedTotal"])
                self.assertEqual(
                    r["safeTransactions"]["gasUsedTotal"] + r["deployment"]["gasUsed"], r["gasUsedWithDeployment"]
                )
                blocks = [r["deployment"]["block"]] + [s["block"] for s in steps]
                self.assertEqual(blocks, sorted(blocks))
                self.assertEqual(len({s["transaction"] for s in steps}), len(steps))
                self.assertEqual(r["deployment"]["approvals"]["PROVENANCE_EXPECTED_RUNTIME_HASH"], r["contract"]["runtimeCodeHash"])
                self.assertEqual(r["deployment"]["approvals"]["PROVENANCE_EXPECTED_ADDRESS"], r["registry"])
                earlier = blocks + [g["block"] for g in r.get("profileRegistrations", [])]
                later_names = sorted(
                    (k for k in r if re.fullmatch(r"release[0-9]+", k) and k != "release1"),
                    key=lambda k: int(k[len("release") :]),
                )
                # Release IDs have no gaps, so a missing release is a broken record, not one to skip.
                self.assertEqual(later_names, [f"release{n}" for n in range(2, len(later_names) + 2)])
                if later_names:
                    self.assertIn("release1", r)
                sequences = subjects = r["release1"]["records"] if "release1" in r else 0
                for name in later_names:
                    release = r[name]
                    later = release["steps"]
                    self.assertEqual(sum(s["gasUsed"] for s in later), release["gasUsedTotal"])
                    self.assertEqual(sum(s["records"] for s in later), release["records"])
                    self.assertEqual(len({s["transaction"] for s in later}), len(later))
                    later_blocks = [s["block"] for s in later]
                    self.assertEqual(later_blocks, sorted(later_blocks))
                    self.assertGreater(later_blocks[0], max(earlier))
                    earlier = earlier + later_blocks
                    first = 1
                    for s in later:
                        span = re.match(r"records ([0-9]+) to ([0-9]+)", s["step"])
                        self.assertIsNotNone(span, s["step"])
                        self.assertEqual((int(span[1]), int(span[2])), (first, first + s["records"] - 1), s["step"])
                        first += s["records"]
                    sequences += release["records"]
                    subjects += release["newSubjects"]
                    self.assertEqual(release["after"]["sequenceCount"], sequences)
                    self.assertEqual(release["after"]["subjectCount"], subjects)


class FoundryLockTest(unittest.TestCase):
    """foundry.lock names each submodule by its path in .gitmodules, with forward slashes, at the
    commit the repository records for it. Forge reads a backslash in the path as part of a file
    name on Linux, finds no dependency there and skips its revision check."""

    ROOT = pathlib.Path(__file__).resolve().parent.parent

    def test_lock_names_each_submodule_by_its_path(self):
        lock = json.loads((self.ROOT / "foundry.lock").read_text(encoding="utf-8"))
        gitmodules = (self.ROOT / ".gitmodules").read_text(encoding="utf-8")
        paths = re.findall(r"^\s*path\s*=\s*(\S+)\s*$", gitmodules, re.M)
        self.assertTrue(paths)
        self.assertEqual(sorted(lock), sorted(paths))
        for path in lock:
            self.assertNotIn("\\", path)

    @unittest.skipUnless(shutil.which("git"), "needs git on PATH")
    def test_lock_pins_the_commit_the_repository_records(self):
        lock = json.loads((self.ROOT / "foundry.lock").read_text(encoding="utf-8"))
        for path, entry in lock.items():
            with self.subTest(path):
                (pin,) = entry.values()
                # A submodule is a gitlink in the index: mode 160000 and the commit it points to.
                staged = subprocess.run(
                    ["git", "ls-files", "--stage", "--", path], cwd=self.ROOT, check=True, capture_output=True, text=True
                ).stdout.split()
                self.assertEqual(staged[:2], ["160000", pin["rev"]])


if __name__ == "__main__":
    unittest.main()
