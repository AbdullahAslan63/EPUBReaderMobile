"""PDF sayfasından konumlu metin parçaları (pdfium)."""

import ctypes
import statistics
import unicodedata

import pypdfium2 as pdfium
import pypdfium2.raw as raw

from .text import ARABIC_RE, arabic_ratio, fix_legacy, garbage_ratio, is_legacy_turkish, normalize_char

BOLD, ITALIC, SUP = "b", "i", "s"
_HYPHENS = {"\u00ad", "\u2010", "\u2011", "\x02", "\ufffe"}


class Segment(dict):
    """Aynı satırda kesintisiz metin.

    Alanlar: x0 y0 x1 y1 (sol üst köken, punto), base, size, conf ve
    runs = [[metin, biçim], …].
    """

    __getattr__ = dict.__getitem__
    __setattr__ = dict.__setitem__

    @property
    def text(self):
        return "".join(run[0] for run in self["runs"])


def _font_style(textpage, index):
    flags = ctypes.c_int()
    buffer = ctypes.create_string_buffer(256)
    raw.FPDFText_GetFontInfo(textpage, index, buffer, 256, ctypes.byref(flags))
    name = buffer.value.decode("utf-8", "ignore").lower()
    weight = raw.FPDFText_GetFontWeight(textpage, index)
    style = ""
    if weight >= 600 or any(k in name for k in ("bold", "black", "heavy", "-bd")):
        style += BOLD
    if flags.value & 64 or "italic" in name or "oblique" in name:
        style += ITALIC
    return style


def _object_info(textpage, index, obj):
    matrix = raw.FS_MATRIX()
    raw.FPDFText_GetMatrix(textpage, index, ctypes.byref(matrix))
    # Yazı boyutu çoğu PDF'te metin matrisinin içindedir.
    scale = (matrix.c**2 + matrix.d**2) ** 0.5 or 1.0
    size = raw.FPDFText_GetFontSize(textpage, index) * scale
    hidden = (
        raw.FPDFTextObj_GetTextRenderMode(obj) == raw.FPDF_TEXTRENDERMODE_INVISIBLE
    )
    return size, _font_style(textpage, index), hidden


def read_chars(page):
    """pdfium okuma sırasındaki karakterler. Satır sonu için `None` verir."""
    textpage = page.get_textpage()
    height = page.get_height()
    left, right, bottom, top = (ctypes.c_double() for _ in range(4))
    ox, oy = ctypes.c_double(), ctypes.c_double()
    info = {}
    for i in range(raw.FPDFText_CountChars(textpage)):
        code = raw.FPDFText_GetUnicode(textpage, i)
        if code in (10, 13):
            yield None
            continue
        # Yazı tipinin karşılıksız bıraktığı glifler; \x02 satır sonu tiresidir.
        if code < 32 and code not in (2, 9):
            continue
        char = chr(code)
        if char.isspace():
            yield (" ", 0, 0, 0, 0, 0, 0, "", False)
            continue
        obj = raw.FPDFText_GetTextObject(textpage, i)
        key = ctypes.cast(obj, ctypes.c_void_p).value
        if key not in info:
            info[key] = _object_info(textpage, i, obj)
        size, style, hidden = info[key]
        raw.FPDFText_GetCharBox(textpage, i, left, right, bottom, top)
        raw.FPDFText_GetCharOrigin(textpage, i, ox, oy)
        yield (
            char, left.value, height - top.value, right.value,
            height - bottom.value, height - oy.value, size, style, hidden,
        )  # fmt: skip


def order_arabic(chars):
    """Soldan sağa satırdaki Arapça kelimeleri okuma sırasına koyar.

    pdfium böyle satırlarda kelimeleri soldan sağa sıralar.
    """
    if arabic_ratio("".join(c[0] for c in chars)) > 0.5:
        return chars
    out, i = [], 0
    while i < len(chars):
        if not ARABIC_RE.match(chars[i][0]):
            out.append(chars[i])
            i += 1
            continue
        end = i
        for j in range(i, len(chars)):
            if ARABIC_RE.match(chars[j][0]):
                end = j + 1
            elif chars[j][0] != " ":
                break
        words = [[]]
        for item in chars[i:end]:
            if item[0] == " ":
                words.append([])
            else:
                words[-1].append(item)
        words = [w for w in words if w]
        words.sort(key=lambda w: -w[0][1])
        for n, word in enumerate(words):
            if n:
                out.append((" ", 0, 0, 0, 0, 0, 0, "", False))
            out.extend(word)
        i = end
    return out


def _close(chars):
    """Karakterleri tek parçaya çevirir; üs yazıları ayırır."""
    chars = order_arabic(chars)
    while chars and chars[-1][0] == " ":
        chars.pop()
    while chars and chars[0][0] == " ":
        chars.pop(0)
    inked = [c for c in chars if c[0] != " "]
    if not inked:
        return None
    size = statistics.mode(round(c[6], 1) for c in inked)
    size = max(size, statistics.median(c[6] for c in inked))
    bases = [c[5] for c in inked if c[6] > 0.8 * size]
    base = statistics.median(bases) if bases else inked[0][5]
    runs = []
    for char, _, _, _, _, origin, char_size, style, _ in chars:
        if char == " ":
            style = runs[-1][1] if runs else ""
            if SUP in style:
                style = style.replace(SUP, "")
        elif char_size < 0.8 * size and base - origin > 0.12 * size:
            style += SUP
        char = "\u00ad" if char in _HYPHENS else "".join(map(normalize_char, char))
        if runs and runs[-1][1] == style:
            if char != " " or not runs[-1][0].endswith(" "):
                runs[-1][0] += char
        else:
            runs.append([char, style])
    return Segment(
        x0=min(c[1] for c in inked),
        y0=min(min(c[2] for c in inked), base - 0.7 * size),
        x1=max(c[3] for c in inked),
        y1=max(max(c[4] for c in inked), base + 0.2 * size),
        base=base,
        size=size,
        conf=100,
        runs=runs,
    )


def _is_mark(item):
    return item is not None and unicodedata.category(item[0]) == "Mn"


def attach_marks(chars):
    """Harekeleri konumlarına en yakın harfe bağlar.

    pdfium, ayrı çizilen harekeyi satır sonu veya boşluk sanıp kelimeyi böler.
    """
    if not any(map(_is_mark, chars)):
        return chars
    bases, marks, doubtful = [], [], False
    for item in chars:
        if _is_mark(item):
            marks.append(item)
            # Harekeden hemen önce ve sonra gelen boşluklar kuşkuludur.
            while bases and (bases[-1] is None or bases[-1][0] == " "):
                bases.pop()
            bases.append("?")
            doubtful = True
        elif doubtful and (item is None or item[0] == " "):
            continue
        else:
            doubtful = False
            bases.append(item)
    out, last, gap = [], None, False
    for item in bases:
        if item == "?":
            gap = True
            continue
        if item is not None and item[0] != " ":
            if gap and last is not None:
                space = max(item[1] - last[3], last[1] - item[3])
                if space > 0.22 * item[6]:
                    out.append((" ", 0, 0, 0, 0, 0, 0, "", False))
            last = item
        gap = False
        out.append(item)
    added = {}
    for mark in marks:
        middle = (mark[1] + mark[3]) / 2
        near = [
            (max(c[1] - middle, middle - c[3], 0), abs((c[1] + c[3]) / 2 - middle), i)
            for i, c in enumerate(out)
            if c is not None and c[0] != " " and abs(c[5] - mark[5]) < 0.8 * c[6]
        ]
        if near:
            added.setdefault(min(near)[2], []).append(mark[0])
    for i, found in added.items():
        # Şedde, harekeden önce yazılır.
        found.sort(key=lambda c: c != "\u0651")
        out[i] = (out[i][0] + "".join(found), *out[i][1:])
    return out


def attach_superscripts(segments):
    """Ayrı parçaya düşen üs işaretini iki yanındaki metne ekler."""
    for mark in [s for s in segments if len(s.text.strip()) <= 3]:
        left = right = None
        for other in segments:
            size = other["size"]
            raised = other["base"] - mark["base"]
            if other is mark or not (
                mark["size"] < 0.8 * size
                or (mark["size"] < 1.05 * size and raised > 0.25 * size)
            ):
                continue
            if not 0.1 * size < raised < 0.7 * size:
                continue
            if -0.3 * size < mark["x0"] - other["x1"] < 0.8 * size:
                left = other
            elif -0.3 * size < other["x0"] - mark["x1"] < 1.8 * size:
                right = other
        if left is None and right is None:
            continue
        runs = [[mark.text.strip(), SUP]]
        if left:
            runs = [*left["runs"], *runs]
        if right:
            space = [] if right.text.startswith(" ") else [[" ", ""]]
            runs = [*runs, *space, *right["runs"]]
        if not left and len(right["runs"][0][0]) < 3:
            continue
        host = left or right
        parts = [p for p in (left, mark, right) if p]
        host.update(
            runs=runs,
            x0=min(p["x0"] for p in parts), y0=min(p["y0"] for p in parts),
            x1=max(p["x1"] for p in parts), y1=max(p["y1"] for p in parts),
        )  # fmt: skip
        gone = {id(mark)} | ({id(right)} if left and right else set())
        segments = [s for s in segments if id(s) not in gone]
    return segments


def build_segments(chars):
    """Karakterleri satır parçalarına böler; geniş boşlukta (sütun) keser."""
    chars = attach_marks(list(chars))
    segments, current, last = [], [], None

    def flush():
        nonlocal current, last
        segment = _close(current)
        if segment:
            segments.append(segment)
        current, last = [], None

    for item in chars:
        if item is None:
            flush()
            continue
        if item[0] != " " and last is not None:
            size = max(item[6], last[6], 1)
            # Sağdan sola metinde sonraki harf soldadır.
            gap = max(item[1] - last[3], last[1] - item[3])
            if gap > 1.8 * size or abs(item[5] - last[5]) > 0.6 * size:
                flush()
        current.append(item)
        if item[0] != " ":
            last = item
    flush()
    return attach_superscripts(segments)


def _image_boxes(page, height):
    boxes = []
    for obj in page.get_objects(filter=[raw.FPDF_PAGEOBJ_IMAGE], max_depth=4):
        x0, y0, x1, y1 = obj.get_bounds()
        boxes.append((x0, height - y1, x1, height - y0))
    return boxes


def read_page(page):
    """Sayfayı okur ve türünü belirler: `digital`, `scan` veya `blank`."""
    width, height = page.get_size()
    area = width * height or 1
    chars = [c for c in read_chars(page)]
    inked = [c for c in chars if c is not None and c[0] != " "]
    visible = [c for c in chars if c is None or c[0] == " " or not c[8]]
    text = "".join(c[0] for c in inked)
    images = _image_boxes(page, height)

    def share(box):
        w = min(box[2], width) - max(box[0], 0)
        h = min(box[3], height) - max(box[1], 0)
        return max(w, 0) * max(h, 0) / area

    covered = max((share(box) for box in images), default=0)
    hidden = sum(1 for c in inked if c[8])
    seen = len(inked) - hidden
    result = {"width": width, "height": height, "segments": [], "figures": []}
    # Tarama üstündeki eski gizli OCR katmanına güvenilmez; yeniden okunur.
    if covered > 0.7 and seen < 200:
        return {**result, "kind": "scan"}
    if not inked:
        # Harfleri çizgiye çevrilmiş sayfa da metinsizdir ama boş değildir.
        shapes = sum(1 for _ in page.get_objects(max_depth=1))
        return {**result, "kind": "scan" if shapes else "blank"}
    if garbage_ratio(text) > 0.03:
        return {**result, "kind": "scan"}

    segments = build_segments(visible)
    if is_legacy_turkish(text):
        for segment in segments:
            segment["runs"] = [[fix_legacy(t), s] for t, s in segment["runs"]]
    figures = [
        [max(b[0], 0), max(b[1], 0), min(b[2], width), min(b[3], height)]
        for b in images
        if 0.02 < share(b) <= 0.9 and b[2] - b[0] > 40 and b[3] - b[1] > 40
    ]
    return {**result, "kind": "digital", "segments": segments, "figures": figures}


def render(page, dpi, box=None):
    """Sayfayı (veya punto cinsinden [box] bölgesini) görüntüye çevirir."""
    crop = (0, 0, 0, 0)
    if box:
        width, height = page.get_size()
        crop = (box[0], height - box[3], width - box[2], box[1])
    return page.render(scale=dpi / 72, crop=crop).to_pil().convert("RGB")


def open_pdf(path):
    from . import UserError

    try:
        pdf = pdfium.PdfDocument(path)
    except pdfium.PdfiumError as error:
        if "password" in str(error).lower():
            raise UserError(
                "PDF parola korumalı. Parolayı kaldırıp yeniden deneyin."
            ) from error
        raise UserError("PDF okunamadı. Dosya bozuk olabilir.") from error
    if len(pdf) == 0:
        raise UserError("PDF’te sayfa yok.")
    return pdf
