"""Testler için PDF üretir (reportlab)."""

import os

from reportlab.lib.pagesizes import A5
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.pdfgen import canvas

_FONTS = os.path.join(os.path.dirname(__file__), "..", "..", "..", "assets", "fonts")
WIDTH, HEIGHT = A5
_WORDS = (
    "akşam ışık söndü çocuk kapının önünde bekledi yağmur dinmişti sokağın "
    "ucundan gelen ayak sesleri duyuldu annesi pencereyi açtı uzun süre konuştular"
).split()


def fonts():
    if "Govde" not in pdfmetrics.getRegisteredFontNames():
        pdfmetrics.registerFont(TTFont("Govde", os.path.join(_FONTS, "Literata.ttf")))
        pdfmetrics.registerFont(TTFont("Egik", os.path.join(_FONTS, "Literata-Italic.ttf")))
        pdfmetrics.registerFont(TTFont("Baslik", os.path.join(_FONTS, "SofiaSans.ttf")))


def sentence(seed, words=14):
    picked = [_WORDS[(seed * 7 + i * (3 + seed % 4)) % len(_WORDS)] for i in range(words)]
    text = " ".join(picked)
    return {"i": "İ", "ı": "I"}.get(text[0], text[0].upper()) + text[1:] + "."


def paragraph(seed, sentences=5):
    return " ".join(sentence(seed * 31 + i) for i in range(sentences))


class Writer:
    """Satır kırma ve tireleme yapan küçük dizgici."""

    def __init__(self, path, header=None):
        fonts()
        self.canvas = canvas.Canvas(path, pagesize=A5)
        self.header, self.number = header, 0
        self.left, self.right, self.size = 48, WIDTH - 48, 10.5
        self.new_page(first=True)

    def new_page(self, first=False):
        if not first:
            self.canvas.showPage()
        self.number += 1
        if self.header:
            self.canvas.setFont("Govde", 8)
            self.canvas.drawCentredString(WIDTH / 2, HEIGHT - 28, self.header)
        self.canvas.setFont("Govde", 8)
        self.canvas.drawCentredString(WIDTH / 2, 24, str(self.number))
        self.y = HEIGHT - 60

    def heading(self, text, size=19):
        self.y -= 14
        self.canvas.setFont("Baslik", size)
        self.canvas.drawCentredString(WIDTH / 2, self.y, text)
        self.y -= size + 16

    def wrap(self, text, width, first, hyphenate):
        lines, line, room = [], "", width - first
        measure = lambda t: self.canvas.stringWidth(t, "Govde", self.size)  # noqa: E731
        for word in text.split(" "):
            trial = f"{line} {word}".strip()
            if measure(trial) <= room:
                line = trial
                continue
            if hyphenate and len(word) > 6 and measure(f"{line} {word[:3]}-") <= room:
                lines.append(f"{line} {word[:3]}-")
                line = word[3:]
            else:
                lines.append(line)
                line = word
            room = width
        return [*lines, line]

    def text(self, text, indent=14, hyphenate=False, bottom=60):
        width = self.right - self.left
        lines = self.wrap(text, width, indent, hyphenate)
        for i, line in enumerate(lines):
            if self.y < bottom:
                self.new_page()
            x = self.left + (indent if i == 0 else 0)
            self.canvas.setFont("Govde", self.size)
            words = line.split(" ")
            if i < len(lines) - 1 and len(words) > 1:
                # İki yana yaslı satır.
                room = self.right - x - self.canvas.stringWidth(line, "Govde", self.size)
                extra = room / (len(words) - 1)
                pen = self.canvas.beginText(x, self.y)
                pen.setFont("Govde", self.size)
                space = self.canvas.stringWidth(" ", "Govde", self.size)
                for word in words:
                    pen.setTextOrigin(x, self.y)
                    pen.textOut(word + " ")
                    x += self.canvas.stringWidth(word, "Govde", self.size) + space + extra
                self.canvas.drawText(pen)
            else:
                self.canvas.drawString(x, self.y, line)
            self.y -= self.size * 1.4

    def save(self):
        self.canvas.save()
