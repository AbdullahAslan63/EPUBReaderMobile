import json
import os
import re
import subprocess
import sys
import tempfile
import unittest
import xml.etree.ElementTree as ET
import zipfile

import samples
from samples import HEIGHT, WIDTH, Writer, paragraph
from reportlab.pdfgen import canvas

sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))


class Converted:
    """Üretilen EPUB'un metni ve yapısı."""

    def __init__(self, path):
        with zipfile.ZipFile(path) as book:
            self.names = book.namelist()
            self.files = {
                n: book.read(n).decode("utf-8")
                for n in self.names
                if n.endswith((".xhtml", ".opf", ".ncx", ".xml"))
            }
            first = book.infolist()[0]
            self.mimetype_first = first.filename == "mimetype" and first.compress_type == 0
        for name, content in self.files.items():
            ET.fromstring(content.encode("utf-8"))
        self.chapters = [
            self.files[n] for n in sorted(self.files) if "/bolum" in n
        ]
        self.body = "\n".join(self.chapters)

    def paragraphs(self):
        found = re.findall(r"<p[^>]*>(.*?)</p>", self.body, re.S)
        return [re.sub(r"<[^>]+>", "", p).replace("&amp;", "&") for p in found]

    def headings(self):
        return [
            (int(a), re.sub(r"<[^>]+>", "", b))
            for a, b in re.findall(r"<h(\d)[^>]*>(.*?)</h\d>", self.body, re.S)
        ]

    def nav(self):
        nav = self.files["OEBPS/icindekiler.xhtml"]
        return re.findall(r'<a href="([^"]+)">([^<]+)</a>', nav)


def run_worker(*args):
    result = subprocess.run(
        [sys.executable, "-m", "epubworker", *args],
        cwd=os.path.join(os.path.dirname(__file__), ".."),
        capture_output=True,
        encoding="utf-8",
        timeout=120,
    )
    lines = [json.loads(line) for line in result.stdout.splitlines()]
    return result.returncode, lines, result.stderr


class DigitalTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.dir = folder.name
        self.pdf = os.path.join(self.dir, "kaynak.pdf")
        self.epub = os.path.join(self.dir, "kitap.epub")

    def convert(self, *args):
        code, lines, errors = run_worker(self.pdf, self.epub, "--workers", "2", *args)
        self.assertEqual(code, 0, errors)
        self.lines = lines
        self.result = lines[-1]["result"]
        return Converted(self.epub)

    def test_novel(self):
        """Üst bilgi ve sayfa no gider; paragraf, tire ve başlıklar doğru birleşir."""
        writer = Writer(self.pdf, header="IŞIKLI SOKAK")
        source = []
        for chapter in range(3):
            if chapter:
                writer.new_page()
            writer.heading(f"{['Birinci', 'İkinci', 'Üçüncü'][chapter]} Bölüm")
            for i in range(9):
                text = paragraph(chapter * 10 + i)
                source.append(text)
                writer.text(text, hyphenate=True)
        writer.save()
        book = self.convert("--title", "Işıklı Sokak")

        self.assertEqual(book.paragraphs(), source)
        self.assertEqual(
            book.headings(), [(1, "Birinci Bölüm"), (1, "İkinci Bölüm"), (1, "Üçüncü Bölüm")]
        )
        self.assertEqual(len(book.chapters), 3)
        self.assertEqual([t for _, t in book.nav()], [t for _, t in book.headings()])
        self.assertTrue(book.mimetype_first)
        package = book.files["OEBPS/kitap.opf"]
        self.assertIn("<dc:title>Işıklı Sokak</dc:title>", package)
        self.assertIn("<dc:language>tr</dc:language>", package)
        self.assertIn('properties="cover-image"', package)
        self.assertEqual(self.result["reviewPages"], 0)
        steps = [ln["page"] for ln in self.lines if ln.get("stage") == "ocr"]
        self.assertEqual(steps, sorted(steps))
        self.assertEqual(steps[-1], self.result["pages"])

    def test_footnotes(self):
        writer = Writer(self.pdf)
        page = writer.canvas
        for number in (1, 2):
            if number == 2:
                writer.new_page()
            writer.text(paragraph(number, 4))
            y = writer.y + writer.size * 1.4
            page.setFont("Govde", 6)
            line_end = max(
                48, 48 + page.stringWidth(writer.wrap(paragraph(number, 4), writer.right - 48, 14, False)[-1], "Govde", 10.5)
            )
            page.drawString(line_end, y + 4, str(number))
            for i in range(6):
                writer.text(paragraph(number * 5 + i, 3))
            page.setFont("Govde", 5)
            page.drawString(48, 66, str(number))
            page.setFont("Govde", 8)
            page.drawString(54, 63, f"Bu, {number}. notun açıklamasıdır ve burada")
            page.drawString(48, 52, "ikinci satırda sürer.")
        writer.save()
        book = self.convert()
        self.assertEqual(book.body.count('epub:type="noteref"'), 2)
        self.assertEqual(book.body.count('epub:type="footnote"'), 2)
        self.assertIn("1. notun açıklamasıdır ve burada ikinci satırda sürer.", book.body)
        for number in (1, 2):
            self.assertRegex(book.body, rf'<a [^>]*href="#n{number}"[^>]*><sup>{number}</sup>')

    def test_two_columns(self):
        samples.fonts()
        page = canvas.Canvas(self.pdf, pagesize=samples.A5)
        page.setFont("Baslik", 18)
        page.drawCentredString(WIDTH / 2, HEIGHT - 60, "Gazete Yazısı")
        writer = Writer.__new__(Writer)
        writer.canvas, writer.header, writer.number, writer.size = page, None, 1, 9
        texts = [paragraph(n, 4) for n in range(6)]
        for column in range(2):
            writer.left = 40 + column * 175
            writer.right = writer.left + 160
            writer.y = HEIGHT - 95
            for text in texts[column * 3 : column * 3 + 3]:
                writer.text(text, indent=10, bottom=0)
        page.save()
        book = self.convert()
        self.assertEqual(book.paragraphs(), texts)

    def test_table(self):
        writer = Writer(self.pdf)
        writer.text(paragraph(1))
        rows = [["Yıl", "Şehir", "Nüfus"], ["1927", "Ankara", "74.553"], ["1935", "İzmir", "170.959"], ["1950", "Bursa", "103.812"]]
        writer.y -= 10
        for row in rows:
            for x, cell in zip((60, 150, 260), row):
                writer.canvas.setFont("Govde", 10.5)
                writer.canvas.drawString(x, writer.y, cell)
            writer.y -= 16
        writer.y -= 10
        writer.text(paragraph(2))
        writer.save()
        book = self.convert()
        table = re.search(r"<table>(.*?)</table>", book.body).group(1)
        cells = [re.findall(r"<td>(.*?)</td>", r) for r in table.split("</tr>")[:-1]]
        self.assertEqual(cells, rows)
        self.assertEqual(book.paragraphs(), [paragraph(1), paragraph(2)])

    def test_verse_keeps_lines(self):
        writer = Writer(self.pdf)
        verse = ["Akşam indi sulara", "Bir kuş geçti uzaktan ve sustu", "Yollar bomboş", "Kimse dönmedi o gece evine"]
        for line in verse:
            writer.text(line, indent=0)
        writer.save()
        book = self.convert()
        self.assertIn("<br/>".join(verse), book.body)

    def test_outline_sets_chapters(self):
        writer = Writer(self.pdf)
        for i, name in enumerate(("Yola Çıkış", "Dönüş")):
            if i:
                writer.new_page()
            writer.canvas.bookmarkPage(f"b{i}")
            writer.canvas.addOutlineEntry(name, f"b{i}", 0)
            writer.heading(name, size=12)
            for n in range(3):
                writer.text(paragraph(i * 4 + n))
        writer.save()
        book = self.convert()
        self.assertEqual(book.headings(), [(1, "Yola Çıkış"), (1, "Dönüş")])
        self.assertEqual(len(book.chapters), 2)

    def test_cached_pages_are_reused(self):
        writer = Writer(self.pdf)
        for i in range(12):
            writer.text(paragraph(i))
        writer.save()
        self.convert()
        self.convert()
        first = self.lines[0]
        self.assertEqual(first["page"], first["total"])

    def test_broken_file_has_turkish_message(self):
        with open(self.pdf, "wb") as file:
            file.write(b"%PDF-1.4 bozuk")
        code, lines, _ = run_worker(self.pdf, self.epub)
        self.assertEqual(code, 3)
        self.assertIn("okunamadı", lines[-1]["error"])
        self.assertFalse(os.path.exists(self.epub))

    def test_password(self):
        page = canvas.Canvas(self.pdf, encrypt="gizli")
        page.drawString(72, 700, "x")
        page.save()
        code, lines, _ = run_worker(self.pdf, self.epub)
        self.assertEqual(code, 3)
        self.assertIn("parola", lines[-1]["error"])

    def test_probe(self):
        writer = Writer(self.pdf)
        writer.text(paragraph(1))
        writer.save()
        code, lines, _ = run_worker("--probe", self.pdf)
        self.assertEqual((code, lines[-1]["result"]["scan"]), (0, False))


if __name__ == "__main__":
    unittest.main()
