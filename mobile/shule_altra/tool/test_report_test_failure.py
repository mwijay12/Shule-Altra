"""The CI failure reporter, tested: a log with no failure lines still reports."""
from __future__ import annotations

import unittest

from report_test_failure import escape, report


class ReportTests(unittest.TestCase):
    def test_failing_test_and_assertion_are_reported_first(self) -> None:
        lines = [
            "00:01 +3 -1: some test [E]",
            "  Expected: 'Amina'",
            "    Actual: 'Neema'",
        ]
        commands = report(lines)
        self.assertTrue(commands[0].startswith("::error::00:01 +3 -1: some test [E]"))
        self.assertIn("Expected: 'Amina'", commands[1])
        self.assertTrue(commands[-1].startswith("::error::"))

    def test_escape_protects_workflow_commands(self) -> None:
        self.assertEqual(escape("100% done\r\nnext"), "100%25 done%0D%0Anext")

    def test_a_clean_log_still_gets_one_annotation(self) -> None:
        self.assertEqual(len(report(["all good"])), 1)

    def test_a_long_log_is_split_into_annotations_github_will_keep(self) -> None:
        # Long enough that the tail alone is several chunks; every annotation
        # must stay well under the command-length limit GitHub applies.
        lines = [f"line {i} " + "x" * 80 for i in range(2000)]
        commands = report(lines)
        self.assertGreater(len(commands), 3)
        for command in commands:
            self.assertLess(len(command), 6_000)

    def test_the_tail_of_the_log_is_reported_not_the_head(self) -> None:
        # Flutter puts the summary at the end; a report that sends the first
        # chunks tells the reader about tests that passed.
        lines = [f"line {i} " + "x" * 80 for i in range(2000)]
        lines.append("00:30 +9 -1: Some tests failed.")
        joined = "\n".join(report(lines))
        self.assertIn("Some tests failed", joined)


if __name__ == "__main__":
    unittest.main()


class FailureGroupingTest(unittest.TestCase):
    def _report(self):
        import report_test_failure

        return report_test_failure

    def test_failure_name_carries_its_assertion(self):
        module = self._report()
        lines = [
            '00:01 +1: passing test',
            '00:02 +1 -1: some_screen_test.dart: mic opens [E]',
            'Expected: exactly one matching candidate',
            'Actual: _TextContainingWidgetFinder:<Found 0>',
            'Which: means none were found',
            '00:03 +2 -1: Some tests failed.',
        ]
        out = module.failures(lines)
        self.assertEqual(len(out), 1, 'only the failing test is annotated')
        for fragment in ('mic opens', 'Expected:', 'Actual:', 'Which:'):
            self.assertIn(fragment, out[0], 'the name and its reason travel together')

    def test_no_failures_makes_no_failure_annotations(self):
        module = self._report()
        self.assertEqual(module.failures(['00:01 +1: all good']), [])
