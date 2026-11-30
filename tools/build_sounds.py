#!/usr/bin/env python3
"""Озвучка фраз скрипта голосом официального русского пака EdgeTX.

Фразы берутся из sounds/f3k-ru.csv и записываются в sdcard/SOUNDS/ru/f3k/
в формате официального пака: WAV PCM 16 бит, 16000 Гц, моно. Голос, темп и
высота те же, что у EdgeTX (ru-RU-SvetlanaNeural, по умолчанию), а тишина по
краям обрезается до отступов официального пака — поэтому на радио фразы
стыкуются с системными числами без шва и без лишних пауз.

Запуск из корня репозитория:
    pip install -r tools/requirements.txt
    python tools/build_sounds.py            # только отсутствующие файлы
    python tools/build_sounds.py --force    # перезаписать все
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

VOICE = "ru-RU-SvetlanaNeural"
RATE = 16000
DEFAULT_CSV = Path("sounds/f3k-ru.csv")
DEFAULT_OUT = Path("sdcard/SOUNDS/ru/f3k")

# отступы тишины как у официального пака EdgeTX (замерено по v2.11.4):
# ~50-100 мс в начале, ~40-60 мс в конце; у edge-tts 0.2 с и ~1 с
LEAD_MS = 70
TAIL_MS = 50
SILENCE = 104  # -50 dBFS для 16-битного звука

FILENAME_RE = re.compile(r"^[a-z0-9_]{1,6}\.wav$")  # EdgeTX: до 6 символов + .wav
# только кириллица и знаки препинания: латиницу и цифры синтез читает
# по-английски или не так, как надо на поле
TEXT_RE = re.compile(r"^[А-Яа-яЁё ,.!?:;\-]+$")


class Phrase(NamedTuple):
    filename: str
    text: str


Synth = Callable[[str, Path], None]


def load_phrases(path: Path) -> list[Phrase]:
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
            if not TEXT_RE.match(text):
                raise ValueError(f"{path}:{n}: только кириллица, без цифр и латиницы: {text!r}")
            if name in seen:
                raise ValueError(f"{path}:{n}: повтор имени {name}")
            seen.add(name)
            phrases.append(Phrase(name, text))
    return phrases


def ffmpeg_cmd(src: Path, dst: Path) -> list[str]:
    return ["ffmpeg", "-loglevel", "error", "-y", "-i", str(src),
            "-ar", str(RATE), "-ac", "1", "-c:a", "pcm_s16le", str(dst)]


def check_wav(path: Path) -> None:
    with wave.open(str(path), "rb") as w:
        rate, channels, width, frames = (w.getframerate(), w.getnchannels(),
                                         w.getsampwidth(), w.getnframes())
    if (rate, channels, width) != (RATE, 1, 2):
        raise ValueError(f"{path}: {rate} Гц, каналов {channels}, {8 * width} бит — "
                         f"нужно {RATE} Гц, моно, 16 бит")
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
            check_wav(wav)
            os.replace(wav, dst)
        written.append(dst)
    return written


def edge_synth(text: str, mp3: Path) -> None:
    import edge_tts  # только для реальной озвучки: тестам сеть не нужна

    asyncio.run(edge_tts.Communicate(text, VOICE).save(str(mp3)))


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--csv", type=Path, default=DEFAULT_CSV)
    ap.add_argument("--out", type=Path, default=DEFAULT_OUT)
    ap.add_argument("--force", action="store_true", help="перезаписать существующие файлы")
    ap.add_argument("--only", action="append", default=[], metavar="NAME",
                    help="озвучить только эту фразу (имя без .wav); можно повторять")
    args = ap.parse_args(argv)

    phrases = load_phrases(args.csv)
    if args.only:
        wanted = {n if n.endswith(".wav") else n + ".wav" for n in args.only}
        unknown = wanted - {p.filename for p in phrases}
        if unknown:
            ap.error("нет таких фраз: " + ", ".join(sorted(unknown)))
        phrases = [p for p in phrases if p.filename in wanted]

    for path in build(phrases, args.out, edge_synth, force=args.force):
        print(f"  ok  {path}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
