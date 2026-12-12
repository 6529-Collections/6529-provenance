"""Unit tests for the repository's checkers. Run: python -m unittest tools.test_tools"""

from __future__ import annotations

import contextlib
import datetime
import decimal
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

from tools import check_coverage, check_links, check_mutants, check_natspec, check_rules, check_slither, check_snapshots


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
    FOUR = "````markdown\n```\n[inner](gone.md)\n```\n````\n"

    def test_shorter_inner_fence_does_not_close(self):
        fences = check_links.Fences()
        states = [fences.step(line) for line in self.FOUR.splitlines() + ["after"]]
        self.assertEqual(states, [True, True, True, True, True, False])

    def test_fence_indented_four_spaces_does_not_close(self):
        # A line indented 4 or more spaces past the opening fence is code, not a closing fence.
        fences = check_links.Fences()
        lines = ["```", "    ```", "```", "after"]
        self.assertEqual([fences.step(line) for line in lines], [True, True, True, False])

    def test_top_level_fence_with_optional_indentation(self):
        # The opening fence's own 1 to 3 spaces do not move the container: 4 spaces is still code.
        fences = check_links.Fences()
        lines = [" ```", "    ```", "```", "after"]
        self.assertEqual([fences.step(line) for line in lines], [True, True, True, False])

    def test_fence_in_a_nested_list_item_closes_at_its_indentation(self):
        fences = check_links.Fences()
        lines = ["- outer", "  - inner", "    ```", "    code", "    ```", "    after"]
        self.assertEqual([fences.step(line) for line in lines], [False, False, True, True, True, False])

    def test_list_container_is_not_the_fence_indentation(self):
        # Container at 2 spaces, fence 2 spaces past it: a line 6 spaces in is code, and only the
        # fence at 2 to 5 spaces closes the block.
        fences = check_links.Fences()
        lines = ["- item", "", "    ```", "      ```", "  ```", "  after"]
        self.assertEqual([fences.step(line) for line in lines], [False, False, True, True, True, False])

    def test_fence_right_after_a_list_marker(self):
        lines = ["- ```text", "  [example](missing-example.md)", "  ```", "after"]
        fences = check_links.Fences()
        self.assertEqual([fences.step(line) for line in lines], [True, True, True, False])
        with tempfile.TemporaryDirectory() as d:
            root = pathlib.Path(d)
            (root / "page.md").write_text("\n".join(lines) + "\n", encoding="utf-8")
            self.assertEqual(check_links.broken_links(root / "page.md", root), [])

    def test_tab_after_a_list_marker_uses_tab_stops(self):
        # "-\t" puts the item's content at column 4, not 5, so the tab-indented lines stay inside it.
        lines = ["-\t```text", "\t[example](missing.md)", "\t```", "\tafter"]
        fences = check_links.Fences()
        self.assertEqual([fences.step(line) for line in lines], [True, True, True, False])
        with tempfile.TemporaryDirectory() as d:
            root = pathlib.Path(d)
            (root / "page.md").write_text("\n".join(lines) + "\n", encoding="utf-8")
            self.assertEqual(check_links.broken_links(root / "page.md", root), [])

    def test_unclosed_fence_ends_with_its_list_item(self):
        lines = ["- item", "", "  ```text", "  sample", "", "# Outside", "[after](missing.md)"]
        fences = check_links.Fences()
        self.assertEqual([fences.step(line) for line in lines], [False, False, True, True, True, False, False])
        with tempfile.TemporaryDirectory() as d:
            root = pathlib.Path(d)
            (root / "page.md").write_text("\n".join(lines) + "\n", encoding="utf-8")
            problems = check_links.broken_links(root / "page.md", root)
            self.assertEqual(len(problems), 1)
            self.assertIn("missing.md", problems[0])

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

    def test_links_after_a_nested_block_are_read(self):
        with tempfile.TemporaryDirectory() as d:
            root = pathlib.Path(d)
            (root / "page.md").write_text(self.FOUR + "\n[after](missing.md) A thing.\n", encoding="utf-8")
            problems = check_links.broken_links(root / "page.md", root)
            self.assertEqual(len(problems), 1)
            self.assertIn("missing.md", problems[0])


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
                if "publisherKeyTransactions" in r:
                    self._check_publisher_key_record(r)
                    continue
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

    def _check_publisher_key_record(self, r):
        # A registry the publisher key deployed and published, with one Safe transaction for the
        # registrations: the key's nonces run without gaps, and its spans cover release 1.
        sent = r["publisherKeyTransactions"]
        steps = sent["steps"]
        self.assertEqual(sum(s["gasUsed"] for s in steps), sent["gasUsedTotal"])
        self.assertEqual([s["nonce"] for s in steps], list(range(sent["nonces"][0], sent["nonces"][1] + 1)))
        self.assertEqual(len({s["transaction"] for s in steps}), len(steps))
        blocks = [s["block"] for s in steps]
        self.assertEqual(blocks, sorted(blocks))
        self.assertEqual(steps[0]["transaction"], r["deployment"]["transaction"])
        self.assertEqual(r["deployment"]["deployer"], sent["sender"])
        self.assertEqual(r["publisher"]["address"], sent["sender"])
        self.assertLess(r["deployment"]["block"], r["registrations"]["block"])
        self.assertLess(r["registrations"]["block"], blocks[1])
        first = 1
        for s in steps:
            span = re.match(r"records ([0-9]+) to ([0-9]+)$", s["step"])
            if span:
                self.assertEqual((int(span[1]), int(span[2])), (first, first + s["records"] - 1), s["step"])
                first += s["records"]
        release = r["release1"]
        self.assertEqual(first - 1, release["records"])
        self.assertEqual(sum(release["byRecordType"].values()), release["records"])
        self.assertEqual(sum(release["byStatus"].values()), release["records"])
        self.assertEqual(r["stateAfter"]["sequenceCount"], release["records"])
        self.assertEqual(r["stateAfter"]["subjectCount"], release["newSubjects"])
        # The cost is the exact sum of gas times price, in wei.
        wei = sum(s["gasUsed"] * decimal.Decimal(s["effectiveGasPriceGwei"]) * 10**9 for s in steps)
        self.assertEqual(wei, decimal.Decimal(sent["costEth"]) * 10**18)
        # The deployment entry and the release times repeat their steps.
        for field in ("transaction", "block", "time", "gasUsed", "gasLimit"):
            self.assertEqual(r["deployment"][field], steps[0][field], field)
        opened = [s for s in steps if s["step"].startswith("open release")]
        sealed = [s for s in steps if s["step"].startswith("seal release")]
        self.assertEqual([s["time"] for s in opened], [release["openedAt"]])
        self.assertEqual([s["time"] for s in sealed], [release["sealedAt"]])
        self.assertEqual(sent["time"], [steps[0]["time"], steps[-1]["time"]])
        # Times never go back, and no transaction passes its limit or the EIP-7825 cap.
        times = [s["time"] for s in steps]
        self.assertEqual(times, sorted(times))
        self.assertLess(r["deployment"]["time"], r["registrations"]["time"])
        self.assertLessEqual(r["registrations"]["time"], release["openedAt"])
        for s in steps + [r["registrations"]]:
            self.assertLessEqual(s["gasUsed"], s["gasLimit"])
            self.assertLessEqual(s["gasLimit"], 16_777_216)
        # Mainnet makes at most one block per 12-second slot, counted from the beacon chain's
        # genesis. So a block's time is on a slot, the same block has the same time, and two
        # blocks are at least 12 seconds apart for each block between them. The genesis time is
        # mainnet's, so a record from another chain fails here first, by its chain ID.
        self.assertEqual(r["chainId"], 1, "the slot check below uses mainnet's beacon genesis")
        checked = r["deployment"]["checkedAfter"]
        points = sorted(
            {(s["block"], s["time"]) for s in steps + [r["deployment"], r["registrations"]]}
            | {(checked["atBlock"], checked["time"])}
        )
        seconds = [
            (block, int(datetime.datetime.fromisoformat(t.replace("Z", "+00:00")).timestamp()))
            for block, t in points
        ]
        for _, t in seconds:
            self.assertEqual((t - 1_606_824_023) % 12, 0, t)
        for (b1, t1), (b2, t2) in zip(seconds, seconds[1:]):
            self.assertNotEqual(b1, b2, f"block {b1} has two times")
            self.assertLessEqual((b2 - b1) * 12, t2 - t1, (b1, b2))
        # The state read after the release names the recorded owner and code.
        self.assertEqual(checked["owner"], r["owner"]["address"])
        self.assertEqual(checked["runtimeCodeHash"], r["contract"]["runtimeCodeHash"])
        self.assertEqual(checked["pendingOwner"], "0x" + "0" * 40)

    def test_mainnet_record_agrees_with_deployments_md(self):
        # The page's transaction table, totals and counts come from the record; a change to
        # either one without the other fails here.
        r = json.loads((self.ROOT / "deployments" / "mainnet-v1.0.0.json").read_text(encoding="utf-8"))
        page = (self.ROOT / "docs" / "deployments.md").read_text(encoding="utf-8")
        section = page[page.index("## Ethereum mainnet Museum registry") :]
        section = section[: section.index("### How to check the mainnet registry")]
        sent = r["publisherKeyTransactions"]
        steps = sent["steps"]
        by_hash = {s["transaction"]: s for s in steps}
        by_hash[r["registrations"]["transaction"]] = r["registrations"]
        rows = re.findall(r"^\| [^|]+ \| ([0-9,]+) \| `(0x[0-9a-f]{64})` \| ([0-9,]+) \|$", section, re.M)
        self.assertEqual(len(rows), 6)
        for block, tx, gas in rows:
            self.assertIn(tx, by_hash)
            self.assertEqual(int(block.replace(",", "")), by_hash[tx]["block"], tx)
            self.assertEqual(int(gas.replace(",", "")), by_hash[tx]["gasUsed"], tx)
        flat = " ".join(section.split())
        prices = [decimal.Decimal(s["effectiveGasPriceGwei"]) for s in steps]
        publish = [s for s in steps if "records" in s]
        expected = [
            f"the key sent {len(steps)} transactions",
            f"They used {sent['gasUsedTotal']:,} gas",
            f"cost {decimal.Decimal(sent['costEth']).quantize(decimal.Decimal('0.000001'))} ETH",
            f"at {min(prices).quantize(decimal.Decimal('0.001'))} to {max(prices).quantize(decimal.Decimal('0.001'))} gwei",
            f"The largest publish transaction used {max(s['gasUsed'] for s in publish):,} gas",
            f"published its {r['release1']['records']:,} records in {len(publish)} transactions",
        ]
        words = {
            "PRV_RELATION": "relations",
            "PRV_ENTITY": "entities",
            "PRV_DOCUMENT": "documents",
            "PRV_OBSERVATION": "observations",
            "PRV_RIGHTS": "rights statements",
            "PRV_EVENT": "events",
            "PRV_DECISION": "decisions",
        }
        expected += [f"{r['release1']['byRecordType'][k]:,} {w}" for k, w in words.items()]
        expected += [f"{n:,} have the status `{k}`" if k == "active" else f"{n:,} `{k}`" for k, n in r["release1"]["byStatus"].items()]
        for text in expected:
            self.assertIn(text, flat)


class RequirementsLockTest(unittest.TestCase):
    """Each `requirements-*.in` pin is in its `requirements-*.txt` lock at the same version, with
    hashes, so a pin changed in one file and not regenerated in the other fails here."""

    ROOT = pathlib.Path(__file__).resolve().parent.parent
    PIN = re.compile(r"^([A-Za-z0-9_.-]+)==(\S+)\s*$")

    @staticmethod
    def _name(name: str) -> str:
        # PEP 503 normalization: case, `-`, `_` and `.` do not distinguish package names.
        return re.sub(r"[-_.]+", "-", name).lower()

    def test_every_pin_is_locked_with_hashes(self):
        sources = sorted(self.ROOT.glob("requirements-*.in"))
        self.assertTrue(sources)
        for source in sources:
            with self.subTest(source.name):
                lock = source.with_suffix(".txt").read_text(encoding="utf-8")
                locked = {}
                for block in re.split(r"\n(?=\S)", lock):
                    m = re.match(r"([A-Za-z0-9_.-]+)==(\S+)", block)
                    if m:
                        locked[self._name(m.group(1))] = (m.group(2), block.count("--hash=sha256:"))
                pins = [self.PIN.match(line) for line in source.read_text(encoding="utf-8").splitlines()]
                pins = [m for m in pins if m]
                self.assertTrue(pins)
                for m in pins:
                    version, hashes = locked.get(self._name(m.group(1)), (None, 0))
                    self.assertEqual(version, m.group(2), m.group(1))
                    self.assertGreater(hashes, 0, m.group(1))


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
