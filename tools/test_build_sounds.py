"""Тесты озвучки фраз скрипта. Без сети: синтез подменяется."""

import shutil
import tempfile
from array import array
import unittest
import wave
from pathlib import Path

import build_sounds as bs

ROOT = Path(__file__).resolve().parent.parent


def write_wav(path: Path, rate: int = 16000, channels: int = 1, frames: int = 160) -> None:
    with wave.open(str(path), "wb") as w:
        w.setnchannels(channels)
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes(b"\x00\x00" * channels * frames)


def write_padded(path: Path, lead_s: float, tone_s: float, tail_s: float,
                 rate: int = 16000, channels: int = 1) -> None:
    """Тишина, затем «голос» (меандр на трети шкалы), затем тишина."""
    loud = [10000 if (i // 20) % 2 else -10000 for i in range(int(tone_s * rate))]
    samples = [0] * int(lead_s * rate) + loud + [0] * int(tail_s * rate)
    data = array("h", [s for s in samples for _ in range(channels)])
    with wave.open(str(path), "wb") as w:
        w.setnchannels(channels)
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes(data.tobytes())


def frames_of(path: Path) -> int:
    with wave.open(str(path), "rb") as w:
        return w.getnframes()


def peak_of(path: Path) -> int:
    with wave.open(str(path), "rb") as w:
        return max(abs(v) for v in array("h", w.readframes(w.getnframes())))


# пик официальных паков EdgeTX ~0 dBFS; наши фразы приводятся к -0.1 dBFS
TARGET_PEAK = int(32767 * 10 ** (-0.1 / 20))


class LoadPhrases(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.dir = Path(self.tmp.name)

    def tearDown(self):
        self.tmp.cleanup()

    def csv(self, *rows: str) -> Path:
        p = self.dir / "p.csv"
        p.write_text("filename,text\n" + "\n".join(rows) + "\n", encoding="utf-8")
        return p

    def test_loads_all_phrases(self):
        phrases = bs.load_phrases(ROOT / "sounds" / "f3k-ru.csv")
        self.assertEqual(len(phrases), 10)
        self.assertEqual(
            {p.filename for p in phrases},
            {f"{n}.wav" for n in ("rstart", "rend", "tur", "fai", "train",
                                  "cruise", "start", "speed", "therm", "brake")},
        )

    def test_rejects_latin_and_digits(self):
        with self.assertRaises(ValueError):
            bs.load_phrases(self.csv("x.wav,режим FAI"))
        with self.assertRaises(ValueError):
            bs.load_phrases(self.csv("y.wav,10 секунд"))

    def test_rejects_bad_filename(self):
        for name in ("Start.wav", "toolong.wav", "start.mp3", "../x.wav"):
            with self.subTest(name=name), self.assertRaises(ValueError):
                bs.load_phrases(self.csv(f"{name},старт"))

    def test_rejects_duplicate(self):
        with self.assertRaises(ValueError):
            bs.load_phrases(self.csv("a.wav,один", "a.wav,два"))

    def test_rejects_empty_text(self):
        with self.assertRaises(ValueError):
            bs.load_phrases(self.csv("a.wav,  "))

    def test_langs_table(self):
        # голоса и темп как у официальных паков EdgeTX ru и en
        self.assertEqual(bs.LANGS["ru"].voice, "ru-RU-SvetlanaNeural")
        self.assertEqual(bs.LANGS["ru"].rate, "+0%")
        self.assertEqual(bs.LANGS["en"].voice, "en-IE-EmilyNeural")
        self.assertEqual(bs.LANGS["en"].rate, "+10%")

    def test_loads_all_phrases_en(self):
        phrases = bs.load_phrases(ROOT / "sounds" / "f3k-en.csv", "en")
        self.assertEqual(
            {p.filename for p in phrases},
            {p.filename for p in bs.load_phrases(ROOT / "sounds" / "f3k-ru.csv")},
        )

    def test_en_rejects_cyrillic_and_digits(self):
        with self.assertRaises(ValueError):
            bs.load_phrases(self.csv("x.wav,режим"), "en")
        with self.assertRaises(ValueError):
            bs.load_phrases(self.csv("y.wav,10 seconds"), "en")

    def test_en_accepts_latin(self):
        self.assertEqual(bs.load_phrases(self.csv("rstart.wav,Start of working time"), "en"),
                         [bs.Phrase("rstart.wav", "Start of working time")])

    def test_unknown_language(self):
        with self.assertRaises(ValueError):
            bs.load_phrases(self.csv("a.wav,abc"), "de")


class Formats(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.dir = Path(self.tmp.name)

    def tearDown(self):
        self.tmp.cleanup()

    def test_ffmpeg_cmd(self):
        self.assertEqual(
            bs.ffmpeg_cmd(Path("a.mp3"), Path("b.wav")),
            ["ffmpeg", "-loglevel", "error", "-y", "-i", "a.mp3",
             "-ar", "16000", "-ac", "1", "-c:a", "pcm_s16le", "b.wav"],
        )

    def test_check_wav_accepts_16k_mono(self):
        p = self.dir / "ok.wav"
        write_wav(p)
        bs.check_wav(p)

    def test_check_wav_rejects_32k(self):
        p = self.dir / "bad.wav"
        write_wav(p, rate=32000)
        with self.assertRaises(ValueError):
            bs.check_wav(p)

    def test_check_wav_rejects_empty(self):
        p = self.dir / "empty.wav"
        write_wav(p, frames=0)
        with self.assertRaises(ValueError):
            bs.check_wav(p)

    def test_trim_silence_matches_official_padding(self):
        # у edge-tts ~0.23 с тишины в начале и ~1 с в конце; у официального
        # пака EdgeTX ~0.07 и ~0.05 с — после обрезки должно быть как у него
        p = self.dir / "padded.wav"
        write_padded(p, lead_s=0.25, tone_s=0.5, tail_s=1.0)
        bs.trim_silence(p)
        self.assertEqual(frames_of(p), int(0.07 * 16000) + int(0.5 * 16000) + int(0.05 * 16000))
        bs.check_wav(p)

    def test_trim_silence_keeps_short_padding(self):
        # отступы короче целевых не растягиваются
        p = self.dir / "tight.wav"
        write_padded(p, lead_s=0.01, tone_s=0.3, tail_s=0.01)
        bs.trim_silence(p)
        self.assertEqual(frames_of(p), int(0.01 * 16000) + int(0.3 * 16000) + int(0.01 * 16000))

    def test_normalize_raises_quiet_phrase_to_official_peak(self):
        # edge-tts отдаёт речь на 5-8 дБ тише официальных файлов
        p = self.dir / "quiet.wav"
        write_padded(p, lead_s=0.0, tone_s=0.3, tail_s=0.0)   # пик 10000
        bs.normalize_peak(p)
        self.assertAlmostEqual(peak_of(p), TARGET_PEAK, delta=1)
        bs.check_wav(p)

    def test_normalize_lowers_hot_phrase(self):
        p = self.dir / "hot.wav"
        samples = array("h", [32767, -32768] * 800)
        with wave.open(str(p), "wb") as w:
            w.setnchannels(1); w.setsampwidth(2); w.setframerate(16000)
            w.writeframes(samples.tobytes())
        bs.normalize_peak(p)
        self.assertLessEqual(peak_of(p), TARGET_PEAK + 1)

    def test_trim_silence_rejects_all_silent(self):
        p = self.dir / "silent.wav"
        write_wav(p, frames=16000)
        with self.assertRaises(ValueError):
            bs.trim_silence(p)


class Build(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.out = Path(self.tmp.name) / "out"
        self.out.mkdir()
        self.phrases = [bs.Phrase("tur.wav", "до конца тура")]

    def tearDown(self):
        self.tmp.cleanup()

    def test_failed_synth_leaves_no_file(self):
        def synth(text, mp3):
            mp3.write_bytes(b"partial")
            raise RuntimeError("network down")

        with self.assertRaises(RuntimeError):
            bs.build(self.phrases, self.out, synth)
        self.assertEqual(list(self.out.iterdir()), [])

    def test_skips_existing_without_force(self):
        write_wav(self.out / "tur.wav")
        calls = []
        written = bs.build(self.phrases, self.out, lambda t, p: calls.append(t))
        self.assertEqual(calls, [])
        self.assertEqual(written, [])

    @unittest.skipUnless(shutil.which("ffmpeg"), "нужен ffmpeg")
    def test_builds_valid_wav(self):
        # синтез отдаёт 48 кГц стерео с длинной тишиной — на выходе
        # 16 кГц моно с отступами официального пака
        written = bs.build(self.phrases, self.out,
                           lambda t, p: write_padded(p, 0.25, 0.5, 1.0, rate=48000, channels=2))
        self.assertEqual(written, [self.out / "tur.wav"])
        bs.check_wav(self.out / "tur.wav")
        self.assertAlmostEqual(frames_of(self.out / "tur.wav") / 16000, 0.62, delta=0.01)
        self.assertAlmostEqual(peak_of(self.out / "tur.wav"), TARGET_PEAK, delta=TARGET_PEAK * 0.02)


if __name__ == "__main__":
    unittest.main()
