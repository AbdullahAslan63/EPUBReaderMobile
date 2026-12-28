"""Sayfalardan kitaba: üst/alt bilgi, dipnot, paragraf ve başlıklar."""

import re
import statistics
from collections import Counter, defaultdict

from . import layout
from .extract import BOLD, SUP
from .text import arabic_ratio, fold, lower_tr, vocabulary

_ROMAN = r"[ivxlcdm]{1,7}"
_PAGE_NUMBER = re.compile(rf"^[\W_]*(\d{{1,4}}|{_ROMAN})[\W_]*$", re.I)
_NOTE_START = re.compile(r"^\s*(\d{1,3}|\*{1,3}|[†‡])\s*[.)\]]?\s*(?=\S)")
_CHAPTER = re.compile(
    r"^(\d+\s*[.)]?\s*)?("
    r"(birinci|ikinci|üçüncü|dördüncü|beşinci|altıncı|yedinci|sekizinci|dokuzuncu|onuncu)"
    r"\s+(bölüm|kısım|kitap|fasıl|perde|cilt|söz|mektup|lem'a|şua)"
    r"|(bölüm|kısım|fasıl|chapter|part)\s+(\d+|[ivxlc]+)"
    r"|önsöz|sunuş|giriş|sonsöz|sonuç|kaynakça|dizin|mukaddime|hatime|takdim|epilog|prolog)"
    r"\b"
)
_NUMBERED = re.compile(r"^\d{1,2}(\.\d{1,2}){1,3}\.?\s+[A-ZÇĞİÖŞÜ]\S*\s?")
_LIST = re.compile(r"^\s*([-–—•▪●]|\d{1,2}[.)]|[a-zçğıöşü]\))\s+\S")
_ENDS = tuple(".!?…:;\"”»’)")
_LEADERS = re.compile(r"\s*(?:\.\s?){4,}\s*")


class Line:
    __slots__ = ("segments", "x0", "x1", "y0", "y1", "base", "size", "text", "page")

    def __init__(self, segments, page):
        self.segments = segments
        self.x0 = min(s["x0"] for s in segments)
        self.x1 = max(s["x1"] for s in segments)
        self.y0 = min(s["y0"] for s in segments)
        self.y1 = max(s["y1"] for s in segments)
        longest = max(segments, key=lambda s: len(s.text))
        self.base = longest["base"]
        self.size = longest["size"]
        self.text = " ".join(s.text for s in segments).strip()
        self.page = page

    @property
    def runs(self):
        out = []
        for segment in self.segments:
            if out:
                out.append([" ", ""])
            out.extend([list(run) for run in segment["runs"]])
        return out

    @property
    def bold(self):
        letters = sum(len(t) for s in self.segments for t, _ in s["runs"])
        heavy = sum(len(t) for s in self.segments for t, f in s["runs"] if BOLD in f)
        return heavy > 0.8 * letters


def body_size(pages):
    sizes = Counter()
    for page in pages:
        for segment in page["segments"]:
            sizes[round(segment["size"] * 2) / 2] += len(segment.text)
    return sizes.most_common(1)[0][0] if sizes else 11.0


def _roman(text):
    values = {"i": 1, "v": 5, "x": 10, "l": 50, "c": 100, "d": 500, "m": 1000}
    total = 0
    for a, b in zip(text, [*text[1:], None]):
        value = values[a]
        total += -value if b and values[b] > value else value
    return total


def strip_running_heads(pages):
    """Yinelenen üst/alt bilgileri ve sayfa numaralarını çıkarır."""
    repeated, numbers = defaultdict(set), defaultdict(set)
    zones = []
    for index, page in enumerate(pages):
        lines = layout.group_lines(page["segments"])
        height = page["height"]
        edge = []
        for line in [*lines[:2], *lines[max(len(lines) - 2, 2) :]]:
            y = line[0]["base"] / height
            if 0.14 < y < 0.86:
                continue
            text = " ".join(s.text for s in line).strip()
            slot = round(y * 50)
            key = re.sub(r"\d+", "#", lower_tr(text))
            edge.append((line, text, slot, key))
            for near in (slot - 1, slot, slot + 1):
                repeated[(near, fold(key))].add(index)
            match = _PAGE_NUMBER.match(text)
            if match:
                value = match.group(1).lower()
                kind = "d" if value.isdigit() else "r"
                number = int(value) if kind == "d" else _roman(value)
                numbers[(kind, number - index)].add(index)
        zones.append(edge)
    for index, (page, edge) in enumerate(zip(pages, zones)):
        drop = set()
        for line, text, slot, key in edge:
            match = _PAGE_NUMBER.match(text)
            if match:
                value = match.group(1).lower()
                kind = "d" if value.isdigit() else "r"
                number = int(value) if kind == "d" else _roman(value)
                if len(numbers[(kind, number - index)]) >= min(3, len(pages)):
                    drop.update(id(s) for s in line)
                    continue
            # Yakın sayfalarda aynı yerde aynı metin: bölüm adı da olabilir.
            near = [p for p in repeated[(slot, fold(key))] if abs(p - index) <= 12]
            if len(near) >= 3 and fold(key):
                drop.update(id(s) for s in line)
        if drop:
            page["segments"] = [s for s in page["segments"] if id(s) not in drop]


def split_footnotes(lines, body):
    """Sayfa altındaki küçük puntolu, işaretle başlayan notları ayırır."""
    small = [i for i, line in enumerate(lines) if line.size < 0.93 * body]
    start = len(lines)
    while start > 0 and start - 1 in small:
        start -= 1
    if start == len(lines) or start == 0:
        return lines, []
    notes, lead = [], []
    for line in lines[start:]:
        match = _NOTE_START.match(line.text)
        first = line.segments[0]["runs"][0]
        if match and (SUP in first[1] or match.group(1) != line.text.strip()):
            notes.append({"mark": match.group(1), "lines": [line]})
        elif notes:
            notes[-1]["lines"].append(line)
        else:
            lead.append(line)
    if not notes and not lead:
        return lines, []
    # İşaretsiz ilk satırlar önceki sayfadaki notun devamıdır.
    if lead:
        if not notes:
            return lines, []
        notes.insert(0, {"mark": None, "lines": lead})
    return lines[:start], notes


class Builder:
    """Satırları bloklara çevirir."""

    def __init__(self, pages):
        self.pages = pages
        strip_running_heads(pages)
        self.body = body_size(pages)
        self.scanned = sum(p["kind"] == "scan" for p in pages) > len(pages) / 2
        texts = [s.text for p in pages for s in p["segments"]]
        self.vocab = vocabulary(texts)
        self.arabic = arabic_ratio(" ".join(texts)) > 0.5
        self.blocks = []
        self.notes = {}

    # --- metin birleştirme ---

    def join(self, runs, more):
        """Satırı paragrafa ekler; satır sonu tiresini çözer."""
        if not runs:
            return more
        tail, head = runs[-1][0], more[0][0]
        before = re.search(r"([^\W\d_]+)[-\u00ad]$", tail)
        after = re.match(r"[^\W\d_]+(?:[-'’][^\W\d_]+)*", head)
        if before and after and head[0].islower():
            left, right = lower_tr(before.group(1)), lower_tr(after.group())
            keep = (
                not tail.endswith("\u00ad")
                and self.vocab[f"{left}-{right}"] > self.vocab[left + right]
            )
            runs[-1][0] = tail if keep else tail[:-1]
        elif not tail.endswith((" ", "—", "/")):
            if SUP in runs[-1][1]:
                runs.append([" ", ""])
            else:
                runs[-1][0] = tail + " "
        for text, style in more:
            if runs[-1][1] == style:
                runs[-1][0] += text
            else:
                runs.append([text, style])
        return runs

    # --- başlık ---

    def heading_level(self, line, column, above, below):
        text = line.text
        if len(text) > 120 or text.endswith((",", ";", "-")) or not re.search(r"\w\w|^\W*[IVXLC\d]+\W*$", text):
            return None
        # Türkçe kitaptaki ortalı besmele veya ayet başlık değildir.
        if not self.arabic and arabic_ratio(text) > 0.5:
            return None
        ratio = line.size / self.body
        # OCR'da punto satırdan satıra oynar.
        noise = 1.12 if self.scanned else 1.0
        known = bool(_CHAPTER.match(lower_tr(text))) and len(text) < 60
        width = column[1] - column[0]
        centered = (
            line.x1 - line.x0 < 0.8 * width
            and abs((line.x0 + line.x1) / 2 - sum(column) / 2) < 0.05 * width
            and line.x0 > column[0] + 0.08 * width
        )
        # Sayfa enini dolduran satır, büyük puntolu bir paragrafın parçasıdır.
        if line.x1 - line.x0 > 0.93 * width and ratio < 1.55 * noise and not known:
            return None
        alone = above > 1.5 * line.size and below > 1.2 * line.size
        if ratio > 1.55 * noise:
            return 1
        if ratio > 1.15 * noise and (alone or centered or line.bold):
            return 1 if known else 2
        if known and (alone or centered) and (centered or line.bold or text.isupper()):
            return 1
        if _NUMBERED.match(text) and len(text) < 90 and alone and not text.endswith("."):
            return min(1 + len(re.findall(r"\d+", text.split()[0])), 4) - 1
        if len(text) < 80 and alone and not text.endswith((".", ":")):
            if line.bold and ratio > 0.97:
                return 3 if not centered else 2
            if centered and text.isupper() and len(text) > 3:
                return 3
        return None

    # --- sayfa ---

    def add_page(self, index, page):
        figures = sorted(page["figures"], key=lambda f: f["y0"])
        for part in layout.regions(page):
            lines = [Line(segments, index) for segments in part]
            lines, notes = split_footnotes(lines, self.body)
            self.add_lines(index, lines, figures)
            self.add_notes(index, notes)
        for figure in figures:
            self.blocks.append({"type": "img", "page": index, "src": figure["src"]})

    def add_notes(self, index, notes):
        for note in notes:
            runs = []
            for i, line in enumerate(note["lines"]):
                more = line.runs
                if i == 0 and note["mark"]:
                    more = _drop_prefix(more, _NOTE_START.match(line.text).end())
                if more:
                    runs = self.join(runs, more)
            if note["mark"] is None:
                last = next(reversed(self.notes.values()), None)
                if last and last["page"] == index - 1:
                    last["runs"] = self.join(last["runs"], runs)
                    continue
            key = (index, note["mark"])
            if key in self.notes:
                self.notes[key]["runs"] = self.join(self.notes[key]["runs"], runs)
            else:
                self.notes[key] = {"page": index, "mark": note["mark"], "runs": runs}

    def add_lines(self, index, lines, figures):
        if not lines:
            return
        tables = {a: b for a, b in layout.find_tables([ln.segments for ln in lines])}
        wide = sorted(ln.x1 for ln in lines)
        column = (
            _common_left(lines),
            wide[int(0.9 * (len(wide) - 1))],
        )
        gaps = [b.base - a.base for a, b in zip(lines, lines[1:]) if b.base > a.base]
        leading = statistics.median(gaps) if gaps else 1.4 * self.body
        verse = _is_verse(lines, column)
        current, previous, i = None, None, 0
        while i < len(lines):
            line = lines[i]
            while figures and figures[0]["y0"] < line.y0:
                figure = figures.pop(0)
                self.blocks.append({"type": "img", "page": index, "src": figure["src"]})
                current = None
            if i in tables:
                rows = layout.table_cells([ln.segments for ln in lines[i : tables[i]]])
                self.blocks.append({"type": "table", "page": index, "rows": rows})
                i, current, previous = tables[i], None, None
                continue
            above = line.base - previous.base if previous else 99
            below = lines[i + 1].base - line.base if i + 1 < len(lines) else 99
            level = self.heading_level(line, column, above, below)
            if level:
                last = self.blocks[-1] if self.blocks else None
                same = (
                    last
                    and last["type"] == "h"
                    and last["page"] == index
                    and previous is not None
                    and abs(previous.size - line.size) < 0.08 * line.size
                    and above < 2 * line.size
                )
                if same:
                    last["runs"] = self.join(last["runs"], line.runs)
                else:
                    self.blocks.append(
                        {"type": "h", "level": level, "page": index, "runs": line.runs}
                    )
                current = None
            else:
                current = self.add_text(
                    index, line, previous, current, column, leading, above,
                    verse, i == 0,
                )  # fmt: skip
            previous = line
            i += 1

    def add_text(
        self, index, line, previous, current, column, leading, above, verse, first
    ):
        runs = line.runs
        for run in runs:
            run[0] = _LEADERS.sub(" … ", run[0])
        rtl = arabic_ratio(line.text) > 0.5
        width = column[1] - column[0] or 1
        # Paragraf girintisi ve kısa kalan satır okuma yönüne göre bakılır.
        indent = column[1] - line.x1 if rtl else line.x0 - column[0]
        indented = 0.8 * line.size < indent < 0.35 * width
        if current is not None:
            short = (
                previous.x0 - column[0] if rtl else column[1] - previous.x1
            ) > 0.12 * width
            changed = abs(line.size - previous.size) > 0.12 * line.size
            starts = (
                above > (1.45 if self.scanned else 1.3) * leading
                or (changed and not self.scanned)
                or rtl != current["rtl"]
                or bool(_LIST.match(line.text))
                or (indented and not current["hang"])
                or (short and previous.text.endswith(_ENDS))
            )
            if verse and not starts:
                current["runs"].append(["\n", ""])
                current["runs"].extend(runs)
                return current
            if not starts:
                current["runs"] = self.join(current["runs"], runs)
                if indented:
                    current["hang"] = True
                return current
        elif first and not indented and not verse:
            joined = self.continue_previous(index, line, runs, rtl)
            if joined:
                return joined
        centered = (
            abs((line.x0 + line.x1) / 2 - sum(column) / 2) < 0.03 * width
            and line.x1 - line.x0 < 0.75 * width
        )
        block = {
            "type": "p", "page": index, "runs": runs, "rtl": rtl,
            "hang": bool(_LIST.match(line.text)), "center": centered,
            "small": line.size < 0.9 * self.body and not self.scanned,
        }  # fmt: skip
        self.blocks.append(block)
        return block

    def continue_previous(self, index, line, runs, rtl):
        """Önceki sayfada veya sütunda yarım kalan paragrafı sürdürür."""
        for block in reversed(self.blocks):
            if block["type"] == "img":
                continue
            break
        else:
            return None
        if block["type"] != "p" or block["rtl"] != rtl:
            return None
        if block["page"] not in (index, index - 1):
            return None
        text = "".join(t for t, _ in block["runs"]).rstrip()
        word = next((c for c in line.text if c.isalpha()), "")
        open_end = not text.endswith(_ENDS)
        # Aynı sayfadaki yeni bölge ayrı bir kutu da olabilir; küçük harf aranır.
        if block["page"] == index and not (word.islower() or rtl):
            return None
        if not (open_end or (word.islower() and not text.endswith((".", "!", "?")))):
            return None
        block["runs"] = self.join(block["runs"], runs)
        return block

    # --- belge ---

    def build(self, outline):
        for index, page in enumerate(self.pages):
            if page.get("image"):
                self.blocks.append({"type": "img", "page": index, "src": page["image"], "full": True})
            else:
                self.add_page(index, page)
        self.apply_outline(outline)
        self.level_headings()
        self.link_notes()
        return self.blocks

    def apply_outline(self, outline):
        """PDF yer imleri varsa başlık düzeyleri onlardan alınır."""
        entries = [e for e in outline if fold(e["title"])]
        if len(entries) < 2:
            return
        top = min(e["level"] for e in entries)
        matched = set()
        for entry in entries:
            key = fold(entry["title"])
            level = min(entry["level"] - top + 1, 4)
            at = None
            for i, block in enumerate(self.blocks):
                if block["page"] < entry["page"]:
                    continue
                if block["page"] > entry["page"]:
                    at = i if at is None else at
                    break
                if at is None:
                    at = i
                if block["type"] not in ("h", "p") or i in matched:
                    continue
                text = fold("".join(t for t, _ in block["runs"]))
                if text and (text == key or (len(text) > 4 and (key.endswith(text) or text.endswith(key)) and abs(len(text) - len(key)) < 12)):
                    block.update(type="h", level=level, nav=entry["title"])
                    matched.add(i)
                    break
            else:
                i = None
            if at is not None and (i is None or i not in matched):
                # Sayfada yazılı başlık yok (ör. kapak resmi): yalnızca bağlantı.
                self.blocks[at].setdefault("anchor", []).append((level, entry["title"]))
        for i, block in enumerate(self.blocks):
            if block["type"] == "h" and i not in matched:
                block["level"] = min(max(block["level"], 2) + 1, 5)
                block["minor"] = True

    def level_headings(self):
        """En büyük başlık her zaman birinci düzeydir."""
        heads = [b for b in self.blocks if b["type"] == "h" and not b.get("minor")]
        if any("anchor" in b for b in self.blocks) or not heads:
            return
        shift = min(b["level"] for b in heads) - 1
        for block in heads:
            block["level"] -= shift

    def link_notes(self):
        """Metindeki işaretleri aynı sayfanın notlarına bağlar."""
        used = set()
        for block in self.blocks:
            if block["type"] not in ("p", "h"):
                continue
            pages = (block["page"], block["page"] + 1)
            out = []
            for text, style in block["runs"]:
                mark = text.strip().strip(".,)(")
                key = next(
                    (
                        (p, mark)
                        for p in pages
                        if (p, mark) in self.notes and (p, mark) not in used
                    ),
                    None,
                )
                if SUP in style and key:
                    used.add(key)
                    out.append([text.strip(), "note", key])
                else:
                    out.append([text, style])
            block["runs"] = out
        # Üs olarak ayırt edilemeyen işaret (OCR): "kelime12" → not 12.
        for key, note in self.notes.items():
            if key in used or not note["mark"]:
                continue
            pattern = re.compile(rf"(?<=[^\W\d_][.,;:!?”\"’)])({re.escape(note['mark'])})(?=\s|$)|(?<=[^\W\d_])({re.escape(note['mark'])})(?=[\s.,;:]|$)")
            for block in self.blocks:
                if block["type"] != "p" or block["page"] != note["page"]:
                    continue
                for i, run in enumerate(block["runs"]):
                    match = pattern.search(run[0]) if len(run) == 2 else None
                    if match:
                        block["runs"][i : i + 1] = [
                            [run[0][: match.start()], run[1]],
                            [note["mark"], "note", key],
                            [run[0][match.end() :], run[1]],
                        ]
                        used.add(key)
                        break
                if key in used:
                    break
        self.guess_marks(used)
        self.used_notes = used

    def guess_marks(self, used):
        """OCR küçük üs rakamını çoğu kez `!` veya `?` okur: "bekliyordu.!".

        Yalnızca sayfadaki böyle işaretlerin sayısı bağsız not sayısına eşitse
        sırayla bağlanır; aksi hâlde tahmin yapılmaz.
        """
        odd = re.compile(r"(?<=[^\W\d_][.,;”])[!?'*°](?=\s|$)")
        for page_index, page in enumerate(self.pages):
            if page["kind"] != "scan":
                continue
            keys = [k for k in self.notes if k[0] == page_index and k[1] and k not in used]
            blocks = [b for b in self.blocks if b["type"] == "p" and b["page"] == page_index]
            spots = [
                (block, match.start())
                for block in blocks
                for run in block["runs"][:1]
                for match in odd.finditer(run[0])
            ]
            if not keys or len(spots) != len(keys):
                continue
            for (block, at), key in reversed(list(zip(spots, keys))):
                text, style = block["runs"][0]
                block["runs"][:1] = [
                    [text[:at], style], [key[1], "note", key], [text[at + 1 :], style],
                ]  # fmt: skip
                used.add(key)


def _drop_prefix(runs, count):
    out = []
    for text, style in runs:
        cut = min(count, len(text))
        count -= cut
        if text[cut:]:
            out.append([text[cut:], style.replace(SUP, "") if not out else style])
    return out


def _common_left(lines):
    """Gövdenin sol kenarı: girintili ilk satırlar hesaba katılmaz."""
    starts = sorted(line.x0 for line in lines)
    size = lines[0].size
    best = max(starts, key=lambda x: (sum(abs(x - y) < 0.4 * size for y in starts), -x))
    return best if starts.count(best) > 1 or len(starts) > 4 else starts[0]


def _is_verse(lines, column):
    """Hiçbiri sağ kenara dayanmayan, büyük harfle başlayan satırlar: şiir."""
    if len(lines) < 4:
        return False
    widths = [line.x1 - line.x0 for line in lines]
    longest = max(widths)
    if longest > 45 * 0.5 * lines[0].size:
        return False
    ragged = statistics.pstdev(widths) > 0.08 * longest
    capital = sum(line.text[:1].isupper() for line in lines)
    return ragged and capital > 0.8 * len(lines)
