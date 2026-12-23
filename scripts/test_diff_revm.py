import unittest
from subprocess import CompletedProcess
from unittest.mock import patch

from diff_revm import compare, parse, run


class DifferentialTest(unittest.TestCase):
    def test_revme_aliases_and_index_order(self):
        zig = '{"name":"test","fork":"Cancun","pass":true,"stateRoot":"0xAA","gasUsed":42,"logsHash":"0xbb","v":%d}'
        rev = '{"test":"test","fork":"CANCUN","pass":true,"stateRoot":"0xaa","gasUsed":"0x2a","postLogsHash":"0xbb","v":%d}'
        left = parse((zig % 0) + "\n" + (zig % 1))
        right = parse("Running tests...\n" + (rev % 1) + "\n" + (rev % 0))
        self.assertEqual([diff for _, diff in compare(left, right)], [[], []])
        right = parse((rev % 1).replace("0x2a", "0x2b").replace("true", "false"))
        self.assertEqual(
            [diff for _, diff in compare(left, right)],
            [["missing revme"], ["pass", "gasUsed"]],
        )

    def test_malformed_or_duplicate_outcomes(self):
        row = '{"test":"x","fork":"Prague","pass":true,"stateRoot":"a","logsRoot":"b","gasUsed":1}'
        for text in ["no results", "{bad", row + "\n" + row]:
            with self.assertRaises(ValueError):
                parse(text)

    def test_stderr_outcomes_and_skipped_reference(self):
        command = ["revme", "statetest", "--json-outcome", "test.json"]
        row = '{"test":"x","fork":"Prague","pass":false,"stateRoot":"a","logsRoot":"b","gasUsed":1}'
        with patch("diff_revm.subprocess.run") as runner:
            runner.return_value = CompletedProcess(command, 1, "Running tests...", row)
            self.assertFalse(run(command)[("PRAGUE", "x", 0, 0, 0)]["pass"])
            runner.return_value = CompletedProcess(command, 0, "All tests passed!", "")
            self.assertEqual(run(command), {})
            runner.return_value = CompletedProcess(command, -6, "", row)
            with self.assertRaises(ValueError):
                run(command)
