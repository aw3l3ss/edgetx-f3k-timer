"""Тесты архивов релиза. Официальные паки подменяются маленькими фикстурами,
а sdcard/ — временной копией, чтобы не трогать рабочее дерево."""

import hashlib
import os
import shutil
import subprocess
import tempfile
import unittest
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SCRIPTS = ["f3k.lua", "f3kscr.lua", "f3kcfg.lua"]
LANGS = ["ru", "en"]


class Package(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.dir = Path(self.tmp.name)
        self.env = dict(os.environ, DIST_DIR=str(self.dir / "dist"))
        for lang in LANGS:
            z = self.dir / f"official-{lang}.zip"
            with zipfile.ZipFile(z, "w") as f:
                f.writestr(f"SOUNDS/{lang}/SYSTEM/0000.wav", b"RIFF")
                f.writestr(f"SOUNDS/{lang}/._0000.wav", b"junk")
                f.writestr("SOUNDS/.DS_Store", b"junk")
                f.writestr("README.txt", b"not for the sd card")
            self.env[f"EDGETX_{lang.upper()}_ZIP"] = str(z)
            self.env[f"EDGETX_{lang.upper()}_SHA256"] = hashlib.sha256(z.read_bytes()).hexdigest()
        # копия sdcard/ с мусором macOS и кэшем прошивки
        sd = self.dir / "sdcard"
        shutil.copytree(ROOT / "sdcard", sd)
        for junk in ("SOUNDS/ru/f3k/.DS_Store", "SOUNDS/en/f3k/._tur.wav",
                     "SCRIPTS/TELEMETRY/f3k.luac"):
            (sd / junk).write_bytes(b"junk")
        self.env["SDCARD_DIR"] = str(sd)

    def tearDown(self):
        self.tmp.cleanup()

    def package(self, *args, **env):
        return subprocess.run([str(ROOT / "tools/package.sh"), "v9.9.9", *args],
                              env=dict(self.env, **env), capture_output=True, text=True)

    def zip_path(self, lang):
        return self.dir / "dist" / f"edgetx-f3k-timer-v9.9.9-{lang}.zip"

    def names(self, lang):
        with zipfile.ZipFile(self.zip_path(lang)) as z:
            return [n for n in z.namelist() if not n.endswith("/")]

    def test_zip_names_per_language(self):
        r = self.package()
        self.assertEqual(r.returncode, 0, r.stderr)
        for lang in LANGS:
            names = self.names(lang)
            for s in SCRIPTS:
                self.assertIn(f"SCRIPTS/TELEMETRY/{s}", names)
            self.assertEqual(len([n for n in names if n.startswith(f"SOUNDS/{lang}/f3k/")
                                  and n.endswith(".wav")]), 10)
            for n in (f"SOUNDS/{lang}/SYSTEM/0000.wav", "LICENSE.txt", "NOTICE.txt"):
                self.assertIn(n, names)

    def test_language_archives_are_separate(self):
        self.assertEqual(self.package().returncode, 0)
        self.assertFalse([n for n in self.names("ru") if n.startswith("SOUNDS/en/")])
        self.assertFalse([n for n in self.names("en") if n.startswith("SOUNDS/ru/")])

    def test_single_language(self):
        self.assertEqual(self.package("en").returncode, 0)
        self.assertTrue(self.zip_path("en").exists())
        self.assertFalse(self.zip_path("ru").exists())

    def test_entries_only_known_roots(self):
        self.assertEqual(self.package().returncode, 0)
        for lang in LANGS:
            for n in self.names(lang):
                self.assertTrue(n.startswith(("SCRIPTS/TELEMETRY/", f"SOUNDS/{lang}/"))
                                or n in ("LICENSE.txt", "NOTICE.txt"), n)

    def test_no_macos_junk(self):
        self.assertEqual(self.package().returncode, 0)
        for lang in LANGS:
            for n in self.names(lang):
                base = n.rsplit("/", 1)[-1]
                self.assertFalse(base.startswith("._") or base == ".DS_Store"
                                 or base.endswith(".luac"), n)

    def test_notice_carries_gpl_text(self):
        self.assertEqual(self.package().returncode, 0)
        for lang in LANGS:
            with zipfile.ZipFile(self.zip_path(lang)) as z:
                notice = z.read("NOTICE.txt").decode("utf-8")
            self.assertIn("edgetx-sdcard-sounds", notice)
            self.assertIn("GNU GENERAL PUBLIC LICENSE", notice)

    def test_sha_mismatch_fails(self):
        # проверка всех паков идёт до сборки: не появляется ни один архив
        r = self.package(EDGETX_EN_SHA256="0" * 64)
        self.assertNotEqual(r.returncode, 0)
        self.assertFalse(self.zip_path("ru").exists())
        self.assertFalse(self.zip_path("en").exists())

    def test_unknown_language_fails(self):
        r = self.package("de")
        self.assertNotEqual(r.returncode, 0)
        dist = self.dir / "dist"
        self.assertFalse(dist.exists() and any(dist.iterdir()))


if __name__ == "__main__":
    unittest.main()
