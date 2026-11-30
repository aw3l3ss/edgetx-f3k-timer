"""Тесты растеризатора экрана. Синтетический шрифт вместо PNG EdgeTX."""

import contextlib
import io
import unittest

import render as r

T, F_ = True, False
# символ "A": три столбца, средний залит целиком — это «нет столбца»;
# высота 3, в ячейке 4 строки (последняя — интервал под строкой)
FONT = r.Font(height=3, small=False, glyphs={
    "A": [[T, F_, T, F_], [T, T, T, T], [F_, T, F_, F_]],
    " ": [[F_, F_, F_, F_]],
})
FONTS = {0: FONT}


def px(bmp, x, y):
    return bmp[y][x]


class Fill(unittest.TestCase):
    def test_filled_rect_default_is_xor(self):
        bmp = r.render([("F", 0, 0, 4, 4, 0), ("F", 0, 0, 4, 4, 0)], FONTS)
        self.assertFalse(any(any(row) for row in bmp))

    def test_force_and_erase(self):
        bmp = r.render([("F", 2, 2, 3, 3, r.FORCE)], FONTS)
        self.assertEqual(px(bmp, 2, 2), 1)
        self.assertEqual(px(bmp, 4, 4), 1)
        self.assertEqual(px(bmp, 5, 5), 0)
        bmp = r.render([("F", 2, 2, 3, 3, r.FORCE), ("F", 2, 2, 3, 3, r.ERASE)], FONTS)
        self.assertEqual(px(bmp, 3, 3), 0)

    def test_fill_clips_to_screen(self):
        bmp = r.render([("F", 120, 60, 20, 20, r.FORCE)], FONTS)
        self.assertEqual(px(bmp, 127, 63), 1)
        self.assertEqual(len(bmp), 64)
        self.assertEqual(len(bmp[0]), 128)


class Line(unittest.TestCase):
    def test_line_force_draws_points(self):
        bmp = r.render([("L", 0, 8, 3, 8, r.SOLID, r.FORCE)], FONTS)
        self.assertEqual([px(bmp, x, 8) for x in range(5)], [1, 1, 1, 1, 0])


class Text(unittest.TestCase):
    def test_char_width_skips_solid_columns(self):
        # "A" = 2 рабочих столбца + 1 интервал -> второй "A" начинается с x+3
        bmp = r.render([("T", 10, 5, 0, "AA")], FONTS)
        self.assertEqual(px(bmp, 10, 5), 1)
        self.assertEqual(px(bmp, 11, 5), 0)
        self.assertEqual(px(bmp, 13, 5), 1)

    def test_text_erases_background_under_cell(self):
        bmp = r.render([("F", 0, 0, 20, 20, r.FORCE), ("T", 5, 5, 0, "A")], FONTS)
        self.assertEqual(px(bmp, 5, 6), 0)   # пустая точка глифа стирает фон
        self.assertEqual(px(bmp, 7, 5), 0)   # столбец интервала тоже
        self.assertEqual(px(bmp, 5, 8), 0)   # и строка под глифом
        self.assertEqual(px(bmp, 4, 5), 1)   # слева без INVERS не трогается

    def test_text_invers_has_left_column_and_top_row(self):
        bmp = r.render([("T", 5, 5, r.INVERS, "A")], FONTS)
        self.assertEqual([px(bmp, 4, y) for y in range(4, 9)], [1, 1, 1, 1, 1])
        self.assertEqual([px(bmp, x, 4) for x in (5, 6, 7)], [1, 1, 1])
        self.assertEqual(px(bmp, 5, 5), 0)   # точка глифа в инверсии светлая
        self.assertEqual(px(bmp, 5, 6), 1)   # фон глифа тёмный

    def test_blink_off_phase_draws_plain(self):
        bmp = r.render([("T", 5, 5, r.BLINK + r.INVERS, "A")], FONTS)
        self.assertEqual(px(bmp, 5, 5), 1)
        self.assertEqual(px(bmp, 4, 5), 0)


class Frames(unittest.TestCase):
    def test_parse_frames_roundtrip(self):
        text = ("FRAME a\nT 1 2 16 HELLO WORLD\nF 0 0 3 3 128\n"
                "L 0 8 127 8 64 128\nEND\nFRAME b\nEND\n")
        self.assertEqual(r.parse_frames(text), {
            "a": [("T", 1, 2, 16, "HELLO WORLD"), ("F", 0, 0, 3, 3, 128),
                  ("L", 0, 8, 127, 8, 64, 128)],
            "b": [],
        })


class Cli(unittest.TestCase):
    def test_main_without_args_prints_usage(self):
        err = io.StringIO()
        with contextlib.redirect_stderr(err):
            code = r.main([])
        self.assertEqual(code, 2)
        self.assertIn("render.py", err.getvalue())
        self.assertIn("frames.txt", err.getvalue())


if __name__ == "__main__":
    unittest.main()
