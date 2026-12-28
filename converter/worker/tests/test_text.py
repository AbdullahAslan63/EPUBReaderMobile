import os
import sys
import unittest
from collections import Counter

sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))

from epubworker import ocr, text  # noqa: E402
from epubworker.extract import Segment, build_segments  # noqa: E402
from epubworker.structure import Builder  # noqa: E402


class TextTest(unittest.TestCase):
    def test_legacy_turkish(self):
        broken = "Iþýk söndü, çocuk aðladý. Yaðmur baþladý."
        self.assertTrue(text.is_legacy_turkish(broken))
        self.assertEqual(
            text.fix_legacy(broken), "Işık söndü, çocuk ağladı. Yağmur başladı."
        )
        self.assertFalse(text.is_legacy_turkish("Işık söndü, þ harfi İzlandacadır."))

    def test_garbage(self):
        self.assertGreater(text.garbage_ratio("\ue001\ue002 abc"), 0.3)
        self.assertEqual(text.garbage_ratio("بسم الله ışık"), 0)

    def test_presentation_forms(self):
        self.assertEqual(text.normalize_char("\ufedf"), "ل")
        self.assertEqual(text.normalize_char("\ufb01"), "fi")

    def test_correction_needs_single_candidate(self):
        vocab = Counter({"ışık": 5, "sokak": 4, "kar": 3, "kör": 3})
        self.assertEqual(text.correct_word("ışik", vocab), "ışık")
        self.assertEqual(text.correct_word("Işik", vocab), "Işık")
        self.assertEqual(text.correct_word("sokak", vocab), "sokak")
        self.assertEqual(text.correct_word("bambaşka", vocab), "bambaşka")

    def test_language(self):
        self.assertEqual(text.detect_language(["Bu bir kitap ve çok güzel."]), "tr")
        self.assertEqual(text.detect_language(["This is the end of the book."]), "en")
        self.assertEqual(text.detect_language(["بسم الله الرحمن الرحيم"]), "ar")


HOCR = """<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE html PUBLIC "-//W3C//DTD XHTML 1.0 Transitional//EN" "http://www.w3.org/TR/xhtml1/DTD/xhtml1-transitional.dtd">
<html xmlns="http://www.w3.org/1999/xhtml"><head><title></title></head><body>
<div class='ocr_page' title='image "p.png"; bbox 0 0 1000 1500'>
<span class='ocr_line' title="bbox 100 200 900 240; baseline 0.001 -8; x_size 42; x_descenders 9; x_ascenders 10">
<span class='ocrx_word' title='bbox 100 200 300 240; x_wconf 96'>Işık</span>
<span class='ocrx_word' title='bbox 320 200 500 240; x_wconf 40'><strong>söndii</strong></span>
</span>
<span class='ocr_line' title="bbox 100 300 900 302; baseline 0 0; x_size 3">
<span class='ocrx_word' title='bbox 100 300 900 302; x_wconf 10'>—</span></span>
</div></body></html>"""


class OcrTest(unittest.TestCase):
    def test_hocr(self):
        lines = ocr.parse_hocr(HOCR)
        self.assertEqual(len(lines), 1)
        self.assertEqual([w[0] for w in lines[0]["words"]], ["Işık", "söndii"])
        self.assertEqual(lines[0]["size"], 42)

    def test_deskew(self):
        from PIL import Image, ImageDraw

        page = Image.new("L", (1000, 1400), 255)
        draw = ImageDraw.Draw(page)
        for y in range(100, 1300, 40):
            draw.rectangle((100, y, 900, y + 14), fill=0)
        tilted = page.rotate(2, fillcolor=255)
        self.assertAlmostEqual(ocr.deskew_angle(tilted), -2, delta=0.3)
        self.assertEqual(ocr.deskew_angle(page), 0)

    def test_spread(self):
        from PIL import Image, ImageDraw

        page = Image.new("L", (2000, 1400), 255)
        draw = ImageDraw.Draw(page)
        for y in range(100, 1300, 40):
            draw.rectangle((100, y, 920, y + 20), fill=0)
            draw.rectangle((1080, y, 1900, y + 20), fill=0)
        self.assertAlmostEqual(ocr.split_spread(page), 1000, delta=80)
        self.assertIsNone(ocr.split_spread(page.crop((0, 0, 1000, 1400))))


def glyph(char, x0, x1, base=100, size=10):
    return (char, x0, base - 7, x1, base, base, size, "", False)


SPACE = (" ", 0, 0, 0, 0, 0, 0, "", False)


def scan_line(value, y, size=10, x1=350):
    return Segment(
        x0=50, x1=x1, y0=y - 8, y1=y + 2, base=y, size=size, conf=90, runs=[[value, ""]]
    )


class ScanTest(unittest.TestCase):
    def build(self, *lines):
        page = {"width": 400, "height": 600, "kind": "scan", "figures": [], "segments": list(lines)}
        builder = Builder([page])
        return builder, builder.build([])

    def test_table_cells_split_at_wide_gaps(self):
        words = [("1927", 90, 50, 90), ("Ankara", 90, 200, 260), ("ili", 90, 268, 285)]
        line = {"x0": 50, "x1": 285, "size": 20, "words": words}
        cells = ocr.split_cells(line)
        self.assertEqual([[w[0] for w in c["words"]] for c in cells], [["1927"], ["Ankara", "ili"]])

    def test_misread_note_mark_is_linked(self):
        builder, blocks = self.build(
            scan_line("Bu görüş uzun süre tartışıldı.! Sonra herkes", 100),
            scan_line("kendi yoluna gitti ve konu kapandı burada", 114),
            scan_line("1 Bkz. Yılmaz, Şehirler, s. 12.", 500, size=8),
        )
        self.assertEqual([r[0] for r in blocks[0]["runs"]][1], "1")
        self.assertEqual(builder.used_notes, {(0, "1")})

    def test_unequal_marks_are_not_guessed(self):
        builder, _ = self.build(
            scan_line("Ne dedi.! Sonra ne oldu.? Kimse bilmiyor", 100),
            scan_line("kendi yoluna gitti ve konu kapandı burada", 114),
            scan_line("1 Bkz. Yılmaz, Şehirler, s. 12.", 500, size=8),
        )
        self.assertEqual(builder.used_notes, set())


class GlyphTest(unittest.TestCase):
    def texts(self, chars):
        return [s.text for s in build_segments(chars)]

    def test_marks_join_nearest_letter(self):
        # Hareke ayrı çizilince pdfium satır sonu ve boşluk uydurur.
        chars = [
            glyph("ب", 30, 34), None, glyph("\u0650", 31, 33, base=102), None,
            glyph("س", 24, 30), SPACE, glyph("\u0652", 26, 28), SPACE, glyph("م", 19, 24),
        ]  # fmt: skip
        self.assertEqual(self.texts(chars), ["بِسْم"])

    def test_shadda_comes_first(self):
        chars = [glyph("ر", 30, 34), glyph("\u064e", 31, 33), glyph("\u0651", 31, 33)]
        self.assertEqual(self.texts(chars), ["ر\u0651\u064e"])

    def test_arabic_words_in_turkish_line(self):
        chars = [glyph(c, 5 * i, 5 * i + 5) for i, c in enumerate("sözün")]
        chars += [SPACE, glyph("ل", 34, 38), glyph("ا", 30, 34), SPACE]
        chars += [glyph("ب", 45, 49), glyph("م", 41, 45)]
        self.assertEqual(self.texts(chars), ["sözün بم لا"])

    def test_superscript_between_two_parts(self):
        chars = [glyph(c, 5 * i, 5 * i + 5) for i, c in enumerate("tartışmalı.")]
        chars += [None, glyph("2", 56, 59, base=96, size=6), None]
        chars += [glyph(c, 62 + 5 * i, 67 + 5 * i) for i, c in enumerate("Bununla")]
        (line,) = build_segments(chars)
        self.assertEqual(
            line["runs"], [["tartışmalı.", ""], ["2", "s"], [" ", ""], ["Bununla", ""]]
        )


class HyphenTest(unittest.TestCase):
    def build(self, first, second, elsewhere):
        def line(value, y):
            return Segment(
                x0=50, x1=350, y0=y - 8, y1=y + 2, base=y, size=10, conf=100, runs=[[value, ""]]
            )

        page = {
            "width": 400, "height": 600, "kind": "digital", "figures": [],
            "segments": [line(first, 200), line(second, 214), line(elsewhere, 228)],
        }  # fmt: skip
        blocks = Builder([page]).build([])
        return "".join(r[0] for r in blocks[0]["runs"])

    def test_joins_broken_word(self):
        out = self.build("uzun yoldan sonra kapı-", "nın önünde durdu ve", "bekledi sessizce orada")
        self.assertIn("sonra kapının önünde", out)

    def test_keeps_real_hyphen(self):
        out = self.build("okuduğum kitap Aşk-", "ı Memnu adlı eserdi", "çünkü Aşk-ı güzel bir roman")
        self.assertIn("Aşk-ı Memnu", out)


if __name__ == "__main__":
    unittest.main()
