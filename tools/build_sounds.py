#!/usr/bin/env python3
"""Озвучка фраз скрипта голосом официального пака EdgeTX своего языка.

Фразы берутся из sounds/f3k-<язык>.csv и записываются в
sdcard/SOUNDS/<язык>/f3k/ в формате официального пака: WAV PCM 16 бит,
16000 Гц, моно. Голос и темп те же, что у паков EdgeTX (ru — Svetlana,
en — Emily, +10 %), а тишина по краям обрезается до отступов официальных
файлов, а пик — до их уровня. Поэтому на радио фразы стыкуются с системными
числами без шва, лишних пауз и перепада громкости.

Запуск из корня репозитория:
    pip install -r tools/requirements.txt
    python tools/build_sounds.py                # ru, только отсутствующие файлы
    python tools/build_sounds.py --lang en      # английские фразы
    python tools/build_sounds.py --force        # перезаписать все
    python tools/build_sounds.py --only tur --force
Нужны ffmpeg и доступ в интернет.
"""

from __future__ import annotations

import argparse
import asyncio
import csv
import os
import re
from array import array
import subprocess
import sys
import tempfile
import wave
from pathlib import Path
from typing import Callable, NamedTuple

SAMPLE_RATE = 16000

# отступы тишины как у официального пака EdgeTX (замерено по v2.11.4):
# ~50-100 мс в начале, ~40-60 мс в конце; у edge-tts 0.2 с и ~1 с
LEAD_MS = 70
TAIL_MS = 50
SILENCE = 104  # -50 dBFS для 16-битного звука
# громкость как у официальных паков: они нормализованы по пику почти до 0 dBFS,
# а edge-tts отдаёт речь на 5-8 дБ тише — без этого числа радио громче фраз
PEAK_DBFS = -0.1

FILENAME_RE = re.compile(r"^[a-z0-9_]{1,6}\.wav$")  # EdgeTX: до 6 символов + .wav


class Lang(NamedTuple):
    voice: str               # голос официального пака EdgeTX этого языка
    rate: str                # темп, как в voice_generation_config.py EdgeTX
    text_re: re.Pattern      # допустимый текст: только буквы языка и знаки
    alphabet: str            # для сообщения об ошибке


# цифры запрещены везде: синтез читает их не так, как скрипт говорит числа
LANGS = {
    "ru": Lang("ru-RU-SvetlanaNeural", "+0%",
               re.compile(r"^[А-Яа-яЁё ,.!?:;\-]+$"), "кириллица"),
    "en": Lang("en-IE-EmilyNeural", "+10%",
               re.compile(r"^[A-Za-z ,.!?:;'\-]+$"), "латиница"),
}


class Phrase(NamedTuple):
    filename: str
    text: str


Synth = Callable[[str, Path], None]


def load_phrases(path: Path, lang: str = "ru") -> list[Phrase]:
    if lang not in LANGS:
        raise ValueError(f"неизвестный язык {lang!r}, есть: {', '.join(LANGS)}")
    text_re, alphabet = LANGS[lang].text_re, LANGS[lang].alphabet
    phrases: list[Phrase] = []
    seen: set[str] = set()
    with open(path, encoding="utf-8", newline="") as f:
        for n, row in enumerate(csv.DictReader(f), start=2):
            name = (row.get("filename") or "").strip()
            text = (row.get("text") or "").strip()
            if not FILENAME_RE.match(name):
                raise ValueError(f"{path}:{n}: недопустимое имя файла {name!r}")
            if not text:
                raise ValueError(f"{path}:{n}: пустой текст для {name}")
            if not text_re.match(text):
                raise ValueError(f"{path}:{n}: только {alphabet}, без цифр: {text!r}")
            if name in seen:
                raise ValueError(f"{path}:{n}: повтор имени {name}")
            seen.add(name)
            phrases.append(Phrase(name, text))
    return phrases


def ffmpeg_cmd(src: Path, dst: Path) -> list[str]:
    return ["ffmpeg", "-loglevel", "error", "-y", "-i", str(src),
            "-ar", str(SAMPLE_RATE), "-ac", "1", "-c:a", "pcm_s16le", str(dst)]


def check_wav(path: Path) -> None:
    with wave.open(str(path), "rb") as w:
        rate, channels, width, frames = (w.getframerate(), w.getnchannels(),
                                         w.getsampwidth(), w.getnframes())
    if (rate, channels, width) != (SAMPLE_RATE, 1, 2):
        raise ValueError(f"{path}: {rate} Гц, каналов {channels}, {8 * width} бит — "
                         f"нужно {SAMPLE_RATE} Гц, моно, 16 бит")
    if frames == 0:
        raise ValueError(f"{path}: пустой файл")


def trim_silence(path: Path, lead_ms: int = LEAD_MS, tail_ms: int = TAIL_MS) -> None:
    """Обрезать тишину по краям 16-битного моно WAV, оставив отступы."""
    with wave.open(str(path), "rb") as w:
        params = w.getparams()
        samples = array("h", w.readframes(w.getnframes()))
    if sys.byteorder == "big":
        samples.byteswap()
    loud = [i for i, v in enumerate(samples) if abs(v) > SILENCE]
    if not loud:
        raise ValueError(f"{path}: одна тишина")
    rate = params.framerate
    start = max(0, loud[0] - rate * lead_ms // 1000)
    end = min(len(samples), loud[-1] + 1 + rate * tail_ms // 1000)
    out = samples[start:end]
    if sys.byteorder == "big":
        out.byteswap()
    with wave.open(str(path), "wb") as w:
        w.setparams(params)
        w.writeframes(out.tobytes())


def normalize_peak(path: Path, peak_dbfs: float = PEAK_DBFS) -> None:
    """Привести пик 16-битного моно WAV к peak_dbfs."""
    with wave.open(str(path), "rb") as w:
        params = w.getparams()
        samples = array("h", w.readframes(w.getnframes()))
    if sys.byteorder == "big":
        samples.byteswap()
    peak = max((abs(v) for v in samples), default=0)
    if peak == 0:
        raise ValueError(f"{path}: одна тишина")
    gain = 32767 * 10 ** (peak_dbfs / 20) / peak
    out = array("h", (max(-32768, min(32767, round(v * gain))) for v in samples))
    if sys.byteorder == "big":
        out.byteswap()
    with wave.open(str(path), "wb") as w:
        w.setparams(params)
        w.writeframes(out.tobytes())


def build(phrases: list[Phrase], out_dir: Path, synth: Synth,
          force: bool = False) -> list[Path]:
    """Озвучить фразы. Файл появляется в out_dir только целым и проверенным."""
    out_dir.mkdir(parents=True, exist_ok=True)
    written: list[Path] = []
    for p in phrases:
        dst = out_dir / p.filename
        if dst.exists() and not force:
            continue
        # временная папка внутри out_dir: os.replace остаётся атомарным,
        # а при любой ошибке папка удаляется целиком
        with tempfile.TemporaryDirectory(dir=out_dir) as td:
            src, wav = Path(td) / "in.mp3", Path(td) / "out.wav"
            synth(p.text, src)
            subprocess.run(ffmpeg_cmd(src, wav), check=True)
            trim_silence(wav)
            normalize_peak(wav)
            check_wav(wav)
            os.replace(wav, dst)
        written.append(dst)
    return written


def edge_synth(text: str, mp3: Path, voice: str, rate: str) -> None:
    import edge_tts  # только для реальной озвучки: тестам сеть не нужна

    asyncio.run(edge_tts.Communicate(text, voice, rate=rate).save(str(mp3)))


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--lang", choices=sorted(LANGS), default="ru")
    ap.add_argument("--csv", type=Path, help="по умолчанию sounds/f3k-<lang>.csv")
    ap.add_argument("--out", type=Path, help="по умолчанию sdcard/SOUNDS/<lang>/f3k")
    ap.add_argument("--force", action="store_true", help="перезаписать существующие файлы")
    ap.add_argument("--only", action="append", default=[], metavar="NAME",
                    help="озвучить только эту фразу (имя без .wav); можно повторять")
    args = ap.parse_args(argv)

    lang = LANGS[args.lang]
    csv_path = args.csv or Path(f"sounds/f3k-{args.lang}.csv")
    out_dir = args.out or Path(f"sdcard/SOUNDS/{args.lang}/f3k")
    phrases = load_phrases(csv_path, args.lang)
    if args.only:
        wanted = {n if n.endswith(".wav") else n + ".wav" for n in args.only}
        unknown = wanted - {p.filename for p in phrases}
        if unknown:
            ap.error("нет таких фраз: " + ", ".join(sorted(unknown)))
        phrases = [p for p in phrases if p.filename in wanted]

    def synth(text: str, mp3: Path) -> None:
        edge_synth(text, mp3, lang.voice, lang.rate)

    for path in build(phrases, out_dir, synth, force=args.force):
        print(f"  ok  {path}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
