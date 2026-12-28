"""Taranmış sayfalar: görüntü hazırlığı ve metin tanıma."""

import os
import re
import shutil
import subprocess
import tempfile
import xml.etree.ElementTree as ET

import numpy as np
from PIL import Image, ImageFilter, ImageOps

from .extract import Segment
from .text import ARABIC_RE

DPI = 300
PAGE_TIMEOUT = 180


class OcrUnavailable(RuntimeError):
    pass


class Tesseract:
    """Tesseract komut satırı. Başka motor aynı `lines` arayüzünü sağlar."""

    def __init__(self, langs="tur+eng", arabic="ara", command="tesseract"):
        self.command = shutil.which(command)
        if not self.command:
            raise OcrUnavailable("tesseract bulunamadı")
        self.langs = langs
        listed = subprocess.run(
            [self.command, "--list-langs"], capture_output=True, text=True, timeout=30
        ).stdout.split()
        self.arabic = arabic if arabic in listed else None

    def _run(self, image, langs, psm):
        with tempfile.TemporaryDirectory() as folder:
            source = os.path.join(folder, "p.png")
            image.save(source, dpi=(DPI, DPI), compress_level=1)
            result = subprocess.run(
                [
                    self.command, source, "stdout", "-l", langs, "--psm", str(psm),
                    "--dpi", str(DPI),
                    # Ayar dosyası (`hocr`) her model klasöründe bulunmaz.
                    "-c", f"tessedit_create_hocr={int(psm != 0)}",
                ],
                capture_output=True,
                timeout=PAGE_TIMEOUT,
                # Paralellik sayfa düzeyindedir; iç iş parçacıkları yavaşlatır.
                env={**os.environ, "OMP_THREAD_LIMIT": "1"},
            )  # fmt: skip
        if result.returncode != 0:
            raise RuntimeError(result.stderr.decode("utf-8", "replace")[-500:])
        return result.stdout.decode("utf-8", "replace")

    def rotation(self, image):
        """Sayfanın saat yönünde kaç derece çevrilmesi gerektiği."""
        try:
            out = self._run(image, "osd", 0)
        except (RuntimeError, subprocess.TimeoutExpired):
            return 0
        turn = re.search(r"Rotate: (\d+)", out)
        sure = re.search(r"Orientation confidence: ([\d.]+)", out)
        return int(turn.group(1)) if turn and sure and float(sure.group(1)) > 3 else 0

    def lines(self, image):
        lines = parse_hocr(self._run(image, self.langs, 3))
        if not self.arabic:
            return lines
        weak = [line for line in lines if line["conf"] < 62]
        if lines and len(weak) > 0.6 * len(lines):
            whole = parse_hocr(self._run(image, self.arabic, 3))
            if mean_conf(whole) > mean_conf(lines) + 5 and _is_arabic(whole):
                return whole
            return lines
        # Türkçe sayfadaki tek tük Arapça satır ayrıca okunur.
        for line in weak[:12]:
            pad = 8
            box = (
                max(line["x0"] - pad, 0), max(line["y0"] - pad, 0),
                min(line["x1"] + pad, image.width), min(line["y1"] + pad, image.height),
            )  # fmt: skip
            again = parse_hocr(self._run(image.crop(box), self.arabic, 7))
            if again and _is_arabic(again) and mean_conf(again) > line["conf"] + 5:
                line["words"] = [
                    (w[0], w[1], w[2] + box[0], w[3] + box[0])
                    for part in again
                    for w in part["words"]
                ]
                line["conf"] = mean_conf(again)
        return lines


def _is_arabic(lines):
    text = "".join(w[0] for line in lines for w in line["words"])
    letters = [c for c in text if c.isalpha()]
    return bool(letters) and sum(map(bool, map(ARABIC_RE.match, letters))) > 0.6 * len(
        letters
    )


def mean_conf(lines):
    words = [w for line in lines for w in line["words"]]
    weight = sum(len(w[0]) for w in words)
    return sum(w[1] * len(w[0]) for w in words) / weight if weight else 0


def _props(title):
    found = {}
    for part in title.split(";"):
        name, _, value = part.strip().partition(" ")
        found[name] = value
    return found


def parse_hocr(markup):
    """hOCR → satırlar: kutu, x_size, taban çizgisi ve (kelime, güven)."""
    markup = re.sub(r"<!DOCTYPE[^>]*>", "", markup)
    root = ET.fromstring(markup)
    lines = []
    for node in root.iter():
        kind = node.get("class", "")
        if kind not in ("ocr_line", "ocr_header", "ocr_caption", "ocr_textfloat"):
            continue
        props = _props(node.get("title", ""))
        x0, y0, x1, y1 = map(int, props["bbox"].split()[:4])
        words = []
        for word in node.iter():
            if word.get("class") != "ocrx_word":
                continue
            text = "".join(word.itertext()).strip()
            if text:
                own = _props(word.get("title", ""))
                left, _, right, _ = map(int, own["bbox"].split())
                words.append((text, float(own.get("x_wconf", 0)), left, right))
        # Leke ve çizgi artıkları.
        if not any(c.isalnum() for w in words for c in w[0]):
            continue
        size = float(props.get("x_size", y1 - y0))
        offset = props.get("baseline", "0 0").split()
        base = y1 + float(offset[1]) + float(offset[0]) * (x1 - x0) / 2
        line = {"x0": x0, "y0": y0, "x1": x1, "y1": y1, "base": base, "size": size}
        line["words"] = words
        line["conf"] = mean_conf([line])
        lines.append(line)
    return lines


# --- görüntü hazırlığı ---


def deskew_angle(gray):
    """Satır izdüşümü en keskin olan açı (−4…4 derece)."""
    small = gray.copy()
    small.thumbnail((900, 900))
    ink = ImageOps.invert(small).point(lambda v: 255 if v > 90 else 0)

    def sharpness(angle):
        rows = np.asarray(ink.rotate(angle, fillcolor=0), dtype=np.float32).sum(axis=1)
        return float(((rows[1:] - rows[:-1]) ** 2).sum())

    best = max(np.arange(-4, 4.1, 0.5), key=sharpness)
    fine = max(np.arange(best - 0.4, best + 0.41, 0.1), key=sharpness)
    # Kazanç küçükse dokunma: döndürmek de yazıyı yumuşatır.
    return float(fine) if sharpness(fine) > 1.05 * sharpness(0) else 0.0


def split_spread(gray):
    """Tek karede çekilmiş iki sayfanın kesim yeri; yoksa `None`."""
    width, height = gray.size
    if width < 1.2 * height:
        return None
    data = 255 - np.asarray(gray.resize((400, 300)), dtype=np.float32)
    columns = data[30:270].mean(axis=0)
    middle = columns[170:230]
    # Cilt ağzı ya bembeyaz boşluktur ya da koyu gölgedir.
    usual = float(np.median(columns[40:360]))
    low, high = int(middle.argmin()), int(middle.argmax())
    if middle[low] < 0.35 * usual:
        return round((170 + low) / 400 * width)
    if middle[high] > 2.5 * usual + 10:
        return round((170 + high) / 400 * width)
    return None


def prepare(image):
    """Aydınlatmayı eşitler ve eğriliği düzeltir."""
    gray = ImageOps.grayscale(image)
    # Zemin tahmini: güçlü bulanıklaştırma; gölgeli sayfa kenarları düzelir.
    small = gray.resize((max(gray.width // 16, 1), max(gray.height // 16, 1)))
    ground = small.filter(ImageFilter.MaxFilter(5)).filter(ImageFilter.GaussianBlur(4))
    ground = np.asarray(ground.resize(gray.size), dtype=np.float32)
    flat = np.asarray(gray, dtype=np.float32) / np.maximum(ground, 40) * 245
    gray = Image.fromarray(np.clip(flat, 0, 255).astype(np.uint8))
    angle = deskew_angle(gray)
    if angle:
        gray = gray.rotate(angle, resample=Image.BICUBIC, expand=False, fillcolor=255)
    return gray


def recognize(engine, image):
    """Görüntüyü sayfalara ayırıp okur. Her biri `read_page` biçimindedir."""
    gray = prepare(image)
    lines = engine.lines(gray)
    if mean_conf(lines) < 55:
        turn = engine.rotation(gray)
        source = gray
        for angle in (turn, (turn + 180) % 360) if turn else ():
            turned = source.rotate(-angle, expand=True, fillcolor=255)
            again = engine.lines(turned)
            if mean_conf(again) > mean_conf(lines) + 10:
                gray, lines = turned, again
            if mean_conf(lines) > 75:
                break
    cut = split_spread(gray)
    if cut is None:
        return [_page(gray, lines)]
    halves = [gray.crop((0, 0, cut, gray.height)), gray.crop((cut, 0, gray.width, gray.height))]
    pages = [_page(half, engine.lines(half)) for half in halves]
    arabic = sum(_is_arabic([line]) for line in lines) > len(lines) / 2
    return pages[::-1] if arabic else pages


def split_cells(line):
    """Geniş boşlukla ayrılmış kelimeleri (tablo hücresi) ayrı parçalara böler."""
    parts, edge = [], None
    for word in line["words"]:
        gap = max(word[2] - edge[1], edge[0] - word[3]) if edge else 0
        if not parts or gap > 1.8 * line["size"]:
            parts.append([])
        parts[-1].append(word)
        edge = (word[2], word[3])
    if len(parts) == 1:
        return [line]
    return [
        {
            **line,
            "words": part,
            "x0": min(w[2] for w in part),
            "x1": max(w[3] for w in part),
        }
        for part in parts
    ]


def _page(gray, lines):
    scale = 72 / DPI
    segments = []
    weak = []
    for line in [cell for line in lines for cell in split_cells(line)]:
        text = " ".join(w[0] for w in line["words"])
        weak += [w[0] for w in line["words"] if w[1] < 60 and len(w[0]) > 2]
        segments.append(
            Segment(
                x0=line["x0"] * scale, y0=line["y0"] * scale,
                x1=line["x1"] * scale, y1=line["y1"] * scale,
                base=line["base"] * scale,
                # x_size, harf gövdesidir; punto karşılığı yaklaşık aynıdır.
                size=line["size"] * scale,
                conf=line["conf"],
                runs=[[text, ""]],
            )
        )  # fmt: skip
    return {
        "width": gray.width * scale, "height": gray.height * scale,
        "segments": segments, "figures": [], "kind": "scan",
        "conf": mean_conf(lines), "weak": weak,
    }  # fmt: skip
