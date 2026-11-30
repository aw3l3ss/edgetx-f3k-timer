"""Тесты вырезки текста релиза из CHANGELOG."""

import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

CHANGELOG = """# Changelog

## [Unreleased]

- черновик

## [1.1.0] - 2027-01-01

### Добавлено
- новое

## [1.0.0] - 2026-11-30

### Добавлено
- первый выпуск

[1.1.0]: https://example.com/v1.1.0
[1.0.0]: https://example.com/v1.0.0
"""


class ReleaseNotes(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.path = Path(self.tmp.name) / "CHANGELOG.md"
        self.path.write_text(CHANGELOG, encoding="utf-8")

    def tearDown(self):
        self.tmp.cleanup()

    def notes(self, version):
        return subprocess.run([str(ROOT / "tools/release-notes.sh"), version, str(self.path)],
                              capture_output=True, text=True)

    def test_middle_section(self):
        r = self.notes("1.1.0")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(r.stdout.strip(), "### Добавлено\n- новое")

    def test_last_section_without_link_refs(self):
        r = self.notes("1.0.0")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(r.stdout.strip(), "### Добавлено\n- первый выпуск")

    def test_dots_are_literal(self):
        self.assertNotEqual(self.notes("1x0x0").returncode, 0)

    def test_unknown_version_fails(self):
        self.assertNotEqual(self.notes("9.9.9").returncode, 0)


if __name__ == "__main__":
    unittest.main()
