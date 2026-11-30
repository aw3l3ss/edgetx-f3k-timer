#!/usr/bin/env python3
"""Растеризация записанных вызовов lcd.* в PNG 128 x 64, как на ч/б EdgeTX.

    lua tools/screenshots/capture.lua > build/frames.txt
    python tools/screenshots/render.py build/frames.txt docs/images

Шрифты — штатные PNG EdgeTX (radio/src/fonts/std), скачиваются в
.cache/fonts/ при первом запуске и в репозиторий не попадают. Правила
рисования повторяют EdgeTX stdlcd: lcdMaskPoint (FORCE / ERASE / XOR),
lcdPutPattern (пропорциональный текст, рамка инверсии), lcdDrawLine.
Нужен Pillow (tools/requirements.txt).
"""

from __future__ import annotations

import sys
import urllib.request
from pathlib import Path
from typing import NamedTuple

W, H = 128, 64

# значения флагов заглушек test/harness.lua — их пишет capture.lua
SMLSIZE, MIDSIZE, DBLSIZE, XXLSIZE = 1, 2, 4, 8
INVERS, BLINK, SOLID, FORCE, ERASE = 16, 32, 64, 128, 256

FONT_URL = "https://raw.githubusercontent.com/EdgeTX/edgetx/v2.11.7/radio/src/fonts/std/"
# размер -> (файл, ширина ячейки, высота ячейки, высота шрифта в EdgeTX)
FONT_SPECS = {
    0: ("font_05x07.png", 5, 8, 7),
    SMLSIZE: ("font_04x06.png", 5, 7, 6),
    MIDSIZE: ("font_08x10.png", 8, 12, 12),
}

USAGE = "usage: python tools/screenshots/render.py build/frames.txt docs/images"

BG = (0xC7, 0xD3, 0xB2)
FG = (0x1F, 0x2A, 0x1F)


class Font(NamedTuple):
    height: int        # высота шрифта, как fontHeight[] в EdgeTX
    small: bool        # SMLSIZE: строка под глифом берётся из ячейки
    glyphs: dict       # символ -> столбцы; столбец = list[bool] по строкам ячейки


Bitmap = list  # H строк по W значений 0/1


def parse_frames(text: str) -> dict[str, list[tuple]]:
    frames: dict[str, list[tuple]] = {}
    ops: list[tuple] | None = None
    for line in text.splitlines():
        if line.startswith("FRAME "):
            ops = frames.setdefault(line[6:].strip(), [])
        elif line == "END":
            ops = None
        elif ops is not None and line:
            kind = line[0]
            if kind == "T":
                _, x, y, f, s = line.split(" ", 4)
                ops.append(("T", int(x), int(y), int(f), s))
            elif kind in "FL":
                ops.append((kind, *map(int, line.split()[1:])))
            else:
                raise ValueError(f"неизвестная операция: {line!r}")
    return frames


def _font_for(flags: int, fonts: dict[int, Font]) -> Font:
    if flags & (DBLSIZE | XXLSIZE):
        raise ValueError("DBLSIZE/XXLSIZE скрипт не использует — не поддержано")
    if flags & MIDSIZE:
        return fonts[MIDSIZE]
    if flags & SMLSIZE:
        return fonts[SMLSIZE]
    return fonts[0]


def _mask(bmp: Bitmap, x: int, y: int, flags: int) -> None:
    if 0 <= x < W and 0 <= y < H:
        if flags & FORCE:
            bmp[y][x] = 1
        elif flags & ERASE:
            bmp[y][x] = 0
        else:
            bmp[y][x] ^= 1


def _set(bmp: Bitmap, x: int, y: int, on: bool) -> None:
    if 0 <= x < W and 0 <= y < H:
        bmp[y][x] = 1 if on else 0


def _text(bmp: Bitmap, x: int, y: int, flags: int, s: str,
          fonts: dict[int, Font], blink_on: bool) -> None:
    font = _font_for(flags, fonts)
    inv = blank = False
    if flags & BLINK:
        if blink_on:
            inv, blank = bool(flags & INVERS), not flags & INVERS
    elif flags & INVERS:
        inv = True

    def column(cx: int, col: list[bool] | None) -> None:
        for j in range(-1, font.height + 1):
            if j < 0 or (j == font.height and not font.small):
                plot = False
                if font.height >= 12 or (j < 0 and not inv) or y + j < 0:
                    continue
            else:
                plot = bool(col and j < len(col) and col[j])
            if inv:
                plot = not plot
            if not blank:
                _set(bmp, cx, y + j, plot)

    for ch in s:
        if ch not in font.glyphs:
            raise ValueError(f"нет символа {ch!r} в шрифте")
        if inv and x > 0:
            column(x - 1, None)            # рамка инверсии слева
        for col in font.glyphs[ch]:
            if all(col):                   # залитый столбец = «нет столбца»
                continue
            column(x, col)
            x += 1
        column(x, None)                    # межсимвольный интервал
        x += 1


def _line(bmp: Bitmap, x1: int, y1: int, x2: int, y2: int, flags: int) -> None:
    # Брезенхэм из lcdDrawLine; скрипт рисует только сплошные линии
    dx, dy = x2 - x1, y2 - y1
    sdx, sdy = (dx > 0) - (dx < 0), (dy > 0) - (dy < 0)
    dxabs, dyabs = abs(dx), abs(dy)
    ex, ey, px, py = dyabs >> 1, dxabs >> 1, x1, y1
    if dxabs >= dyabs:
        for _ in range(dxabs + 1):
            _mask(bmp, px, py, flags)
            ey += dyabs
            if ey >= dxabs:
                ey -= dxabs
                py += sdy
            px += sdx
    else:
        for _ in range(dyabs + 1):
            _mask(bmp, px, py, flags)
            ex += dxabs
            if ex >= dyabs:
                ex -= dyabs
                px += sdx
            py += sdy


def render(ops: list[tuple], fonts: dict[int, Font], blink_on: bool = False) -> Bitmap:
    bmp = [[0] * W for _ in range(H)]
    for op in ops:
        if op[0] == "F":
            _, x, y, w, h, flags = op
            for yy in range(y, y + h):
                for xx in range(x, x + w):
                    _mask(bmp, xx, yy, flags)
        elif op[0] == "L":
            _, x1, y1, x2, y2, _pattern, flags = op
            _line(bmp, x1, y1, x2, y2, flags)
        elif op[0] == "T":
            _, x, y, flags, s = op
            _text(bmp, x, y, flags, s, fonts, blink_on)
    return bmp


def load_fonts(cache: Path) -> dict[int, Font]:
    from PIL import Image

    cache.mkdir(parents=True, exist_ok=True)
    fonts: dict[int, Font] = {}
    for size, (name, cw, ch, height) in FONT_SPECS.items():
        path = cache / name
        if not path.exists():
            urllib.request.urlretrieve(FONT_URL + name, path)
        im = Image.open(path).convert("L")
        glyphs = {}
        for idx in range(96):                      # ASCII 32..127, 16 в строке
            ox, oy = (idx % 16) * cw, (idx // 16) * ch
            glyphs[chr(32 + idx)] = [[im.getpixel((ox + x, oy + y)) == 0 for y in range(ch)]
                                     for x in range(cw)]
        fonts[size] = Font(height, size == SMLSIZE, glyphs)
    return fonts


def save_png(bmp: Bitmap, path: Path, scale: int = 4, border: int = 2) -> None:
    from PIL import Image

    im = Image.new("RGB", (W + 2 * border, H + 2 * border), BG)
    for y, row in enumerate(bmp):
        for x, v in enumerate(row):
            if v:
                im.putpixel((x + border, y + border), FG)
    im = im.resize((im.width * scale, im.height * scale), Image.NEAREST)
    path.parent.mkdir(parents=True, exist_ok=True)
    im.save(path, optimize=True)


def main(argv: list[str]) -> int:
    if len(argv) != 2:
        print(USAGE, file=sys.stderr)
        return 2
    frames = parse_frames(Path(argv[0]).read_text(encoding="utf-8"))
    fonts = load_fonts(Path(".cache/fonts"))
    for name, ops in frames.items():
        out = Path(argv[1]) / f"{name}.png"
        save_png(render(ops, fonts), out)
        print(f"  ok  {out}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
