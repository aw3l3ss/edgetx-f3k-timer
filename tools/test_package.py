"""Тесты архива релиза. Официальный пак подменяется маленьким фикстурным zip."""

import hashlib
import os
import subprocess
import tempfile
import unittest
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SCRIPTS = ["f3k.lua", "f3kscr.lua", "f3kcfg.lua"]


class Package(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.dir = Path(self.tmp.name)
        self.official = self.dir / "official-ru.zip"
        with zipfile.ZipFile(self.official, "w") as z:
            z.writestr("SOUNDS/ru/SYSTEM/0000.wav", b"RIFF")
            z.writestr("SOUNDS/ru/._0000.wav", b"junk")
            z.writestr("SOUNDS/.DS_Store", b"junk")
            z.writestr("README.txt", b"not for the sd card")
        self.sha = hashlib.sha256(self.official.read_bytes()).hexdigest()
        self.dist = self.dir / "dist"
        # мусор macOS и кэш прошивки прямо в sdcard/ — в архив попасть не должен
        self.junk = [ROOT / "sdcard/SOUNDS/ru/f3k/.DS_Store",
                     ROOT / "sdcard/SOUNDS/ru/f3k/._tur.wav",
                     ROOT / "sdcard/SCRIPTS/TELEMETRY/f3k.luac"]
        for j in self.junk:
            j.write_bytes(b"junk")

    def tearDown(self):
        for j in self.junk:
            j.unlink(missing_ok=True)
        self.tmp.cleanup()

    def package(self, version="v9.9.9", sha=None):
        env = dict(os.environ, EDGETX_RU_ZIP=str(self.official),
                   EDGETX_RU_SHA256=sha or self.sha, DIST_DIR=str(self.dist))
        return subprocess.run([str(ROOT / "tools/package.sh"), version], env=env,
                              capture_output=True, text=True)

    def names(self):
        with zipfile.ZipFile(self.dist / "edgetx-f3k-timer-v9.9.9.zip") as z:
            return [n for n in z.namelist() if not n.endswith("/")]

    def test_zip_name_and_layout(self):
        r = self.package()
        self.assertEqual(r.returncode, 0, r.stderr)
        names = self.names()
        for s in SCRIPTS:
            self.assertIn(f"SCRIPTS/TELEMETRY/{s}", names)
        self.assertEqual(len([n for n in names if n.startswith("SOUNDS/ru/f3k/")
                              and n.endswith(".wav")]), 10)
        for n in ("SOUNDS/ru/SYSTEM/0000.wav", "LICENSE.txt", "NOTICE.txt"):
            self.assertIn(n, names)

    def test_entries_only_known_roots(self):
        self.assertEqual(self.package().returncode, 0)
        for n in self.names():
            self.assertTrue(n.startswith(("SCRIPTS/TELEMETRY/", "SOUNDS/ru/"))
                            or n in ("LICENSE.txt", "NOTICE.txt"), n)

    def test_no_macos_junk(self):
        self.assertEqual(self.package().returncode, 0)
        for n in self.names():
            base = n.rsplit("/", 1)[-1]
            self.assertFalse(base.startswith("._") or base == ".DS_Store"
                             or base.endswith(".luac"), n)

    def test_notice_carries_gpl_text(self):
        self.assertEqual(self.package().returncode, 0)
        with zipfile.ZipFile(self.dist / "edgetx-f3k-timer-v9.9.9.zip") as z:
            notice = z.read("NOTICE.txt").decode("utf-8")
        self.assertIn("edgetx-sdcard-sounds", notice)
        self.assertIn("GNU GENERAL PUBLIC LICENSE", notice)

    def test_sha_mismatch_fails(self):
        r = self.package(sha="0" * 64)
        self.assertNotEqual(r.returncode, 0)
        self.assertFalse((self.dist / "edgetx-f3k-timer-v9.9.9.zip").exists())


if __name__ == "__main__":
    unittest.main()
