"""Тесты текста релиза: раздел версии из CHANGELOG.md и CHANGELOG.en.md."""

import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

RU = """# Changelog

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

EN = """# Changelog

## [1.1.0] - 2027-01-01

### Added
- new

## [1.0.0] - 2026-11-30

### Added
- first release

[1.1.0]: https://example.com/v1.1.0
[1.0.0]: https://example.com/v1.0.0
"""


class ReleaseNotes(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        d = Path(self.tmp.name)
        self.ru, self.en = d / "CHANGELOG.md", d / "CHANGELOG.en.md"
        self.ru.write_text(RU, encoding="utf-8")
        self.en.write_text(EN, encoding="utf-8")

    def tearDown(self):
        self.tmp.cleanup()

    def notes(self, version):
        return subprocess.run([str(ROOT / "tools/release-notes.sh"), version,
                               str(self.ru), str(self.en)], capture_output=True, text=True)

    def blocks(self, out):
        """Непустые строки вывода — порядок и содержимое без лишних пробелов."""
        return [line for line in out.splitlines() if line.strip()]

    def test_bilingual_sections(self):
        r = self.notes("1.1.0")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(self.blocks(r.stdout),
                         ["## Русский", "### Добавлено", "- новое",
                          "## English", "### Added", "- new"])

    def test_last_section_without_link_refs(self):
        r = self.notes("1.0.0")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(self.blocks(r.stdout),
                         ["## Русский", "### Добавлено", "- первый выпуск",
                          "## English", "### Added", "- first release"])

    def test_dots_are_literal(self):
        self.assertNotEqual(self.notes("1x0x0").returncode, 0)

    def test_unknown_version_fails(self):
        self.assertNotEqual(self.notes("9.9.9").returncode, 0)

    def test_missing_english_fails(self):
        # релиз не должен выйти на одном языке
        self.en.write_text(EN.replace("## [1.1.0] - 2027-01-01\n\n### Added\n- new\n\n", ""),
                           encoding="utf-8")
        r = self.notes("1.1.0")
        self.assertNotEqual(r.returncode, 0)
        self.assertIn("CHANGELOG.en.md", r.stderr)


if __name__ == "__main__":
    unittest.main()
