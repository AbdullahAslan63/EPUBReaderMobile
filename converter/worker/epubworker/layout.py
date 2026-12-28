"""Sayfa düzeni: sütunlar, okuma sırası ve tablo satırları."""

import statistics

from .text import arabic_ratio


def _gutter(segments, width):
    """İki sütun arasındaki boşluğun x'i; tek sütunda `None`."""
    if len(segments) < 12:
        return None
    best = None
    for step in range(30, 71):
        x = width * step / 100
        left = [s for s in segments if s["x1"] <= x]
        right = [s for s in segments if s["x0"] >= x]
        crossing = len(segments) - len(left) - len(right)
        if min(len(left), len(right)) < 5 or crossing > 0.2 * len(segments):
            continue
        # Sütunlar dolu olmalı: tablo hücreleri kısa ve dağınıktır.
        spans = []
        for side in (left, right):
            x0 = min(s["x0"] for s in side)
            x1 = max(s["x1"] for s in side)
            # Yaslı dar sütunda bir satır birkaç parçaya bölünebilir.
            rows = {}
            for s in side:
                key = round(s["base"])
                a, b = rows.get(key, (s["x0"], s["x1"]))
                rows[key] = (min(a, s["x0"]), max(b, s["x1"]))
            fill = statistics.median(b - a for a, b in rows.values()) / (x1 - x0 or 1)
            if len(rows) < 5:
                fill = 0
            spans.append((x1 - x0, fill))
        if any(w < 0.22 * width or fill < 0.6 for w, fill in spans):
            continue
        gap = min(s["x0"] for s in right) - max(s["x1"] for s in left)
        if gap <= 0:
            continue
        score = (-crossing, gap)
        if best is None or score > best[0]:
            best = (score, (min(s["x0"] for s in right) + max(s["x1"] for s in left)) / 2)
    return best[1] if best else None


def group_lines(segments):
    """Aynı taban çizgisindeki parçaları bir satırda toplar."""
    lines = []
    for segment in sorted(segments, key=lambda s: (s["base"], s["x0"])):
        for line in reversed(lines[-4:]):
            if abs(line[0]["base"] - segment["base"]) < 0.35 * max(
                line[0]["size"], segment["size"]
            ):
                line.append(segment)
                break
        else:
            lines.append([segment])
    for line in lines:
        rtl = arabic_ratio("".join(s.text for s in line)) > 0.5
        line.sort(key=lambda s: -s["x1"] if rtl else s["x0"])
    return lines


def regions(page):
    """Okuma sırasındaki bölgeler; her bölge üstten alta satır listesidir."""
    segments = page["segments"]
    if not segments:
        return []
    x = _gutter(segments, page["width"])
    if x is None:
        return [group_lines(segments)]
    wide = [s for s in segments if s["x0"] < x < s["x1"]]
    rest = [s for s in segments if not s["x0"] < x < s["x1"]]
    rtl = arabic_ratio(" ".join(s.text for s in segments)) > 0.5
    result = []
    # Sayfa enini kaplayan satırlar (başlık, dipnot çizgisi altı) bantları ayırır.
    cuts = group_lines(wide)
    tops = [float("-inf"), *(line[0]["base"] for line in cuts), float("inf")]
    for i in range(len(tops) - 1):
        band = [s for s in rest if tops[i] < s["base"] <= tops[i + 1]]
        left = [s for s in band if s["x1"] <= x]
        right = [s for s in band if s["x0"] >= x]
        for side in (right, left) if rtl else (left, right):
            if side:
                result.append(group_lines(side))
        if i < len(cuts):
            result.append([cuts[i]])
    return _merge_full_width(result, x)


def _merge_full_width(parts, x):
    """Art arda gelen tam enli satırları tek bölgede toplar."""
    merged = []
    for part in parts:
        full = all(line[0]["x0"] < x < line[-1]["x1"] for line in part)
        if merged and full and merged[-1][1]:
            merged[-1][0].extend(part)
        else:
            merged.append([list(part), full])
    return [part for part, _ in merged]


def find_tables(lines):
    """Hizalı hücreli en az üç satırı tablo sayar: [(başlangıç, bitiş), …]."""
    tables, start = [], None

    def aligned(a, b):
        # İlk hücrenin solu ve son hücrenin sağı yaslı metinde de hizalıdır;
        # bu yüzden iç hücrelere bakılır.
        size = a[0]["size"]
        hits = 0
        for cell in b[1:]:
            near = any(abs(cell["x0"] - other["x0"]) < size for other in a[1:])
            number = any(c.isdigit() for c in cell.text)
            near |= number and any(abs(cell["x1"] - other["x1"]) < size for other in a[1:])
            hits += near
        return hits >= max(1, len(b) - 2)

    def contents_row(line):
        # "Bölüm adı ........ 27" tablo değil, içindekiler satırıdır.
        return len(line) == 2 and line[1].text.strip(" .").isdigit()

    for i, line in enumerate(lines):
        row = len(line) >= 2 and not contents_row(line)
        if row and (start is None or aligned(lines[i - 1], line)):
            start = i if start is None else start
            continue
        if start is not None and i - start >= 3:
            tables.append((start, i))
        start = i if row else None
    if start is not None and len(lines) - start >= 3:
        tables.append((start, len(lines)))
    return tables


def table_cells(lines):
    """Tablo satırlarını ortak sütunlara yerleştirir."""
    size = statistics.median(s["size"] for line in lines for s in line)
    columns = []
    for segment in sorted((s for line in lines for s in line), key=lambda s: s["x0"]):
        for column in columns:
            if segment["x0"] < column[1] - 0.2 * size and segment["x1"] > column[0]:
                column[0] = min(column[0], segment["x0"])
                column[1] = max(column[1], segment["x1"])
                break
        else:
            columns.append([segment["x0"], segment["x1"]])
    columns.sort()
    rows = []
    for line in lines:
        row = [[] for _ in columns]
        for segment in line:
            middle = (segment["x0"] + segment["x1"]) / 2
            at = min(
                range(len(columns)),
                key=lambda c: abs((columns[c][0] + columns[c][1]) / 2 - middle),
            )
            if row[at]:
                row[at].append([" ", ""])
            row[at].extend(segment["runs"])
        rows.append(row)
    return rows
