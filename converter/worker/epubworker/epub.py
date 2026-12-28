"""EPUB 3 yazımı."""

import datetime
import html
import os
import uuid
import zipfile

from .text import ARABIC_RE, ARABIC_SPAN_RE, arabic_ratio

_CSS = """\
body { margin: 0; line-height: 1.5; }
p { margin: 0; text-indent: 1.3em; }
h1, h2, h3, h4, h5 { line-height: 1.25; margin: 1.6em 0 0.8em; text-align: center;
  page-break-after: avoid; break-after: avoid; }
h1 + p, h2 + p, h3 + p, h4 + p, .duz, .orta, .madde { text-indent: 0; }
.orta { text-align: center; margin: 0.6em 0; }
.siir { text-indent: 0; margin: 0.8em 0 0.8em 1.5em; }
.madde { margin: 0.2em 0 0.2em 1em; }
.kucuk { font-size: 0.9em; }
[dir="rtl"] { font-family: "Amiri", "Noto Naskh Arabic", serif; line-height: 1.9; }
sup { line-height: 0; }
figure { margin: 1em 0; text-align: center; }
img { max-width: 100%; max-height: 95vh; }
table { border-collapse: collapse; margin: 1em 0; width: 100%; }
td { border: 1px solid; padding: 0.25em 0.5em; vertical-align: top; }
.dipnotlar { border-top: 1px solid; margin-top: 2em; font-size: 0.9em; }
"""


def esc(text):
    clean = "".join(c for c in text if c in "\n\t" or c >= " " and c not in "\ufffe\uffff")
    return html.escape(clean.replace("\u00ad", ""), quote=False)


def _arabic(text):
    """Latin satırdaki Arapça parçayı yönü ve diliyle işaretler."""
    out, at = [], 0
    for match in ARABIC_SPAN_RE.finditer(text):
        out.append(esc(text[at : match.start()]))
        out.append(f'<span lang="ar" xml:lang="ar" dir="rtl">{esc(match.group())}</span>')
        at = match.end()
    out.append(esc(text[at:]))
    return "".join(out)


class Book:
    def __init__(self, title, author, language, work_dir):
        self.title = title
        self.author = author
        self.language = language
        self.dir = work_dir
        self.chapters = []
        self.nav = []
        self.images = {}

    # --- içerik ---

    def runs(self, runs, rtl, chapter):
        out = []
        for run in runs:
            text = run[0]
            if len(run) == 3:
                key = run[2]
                number = chapter["notes"].setdefault(key, len(chapter["notes"]) + 1)
                out.append(
                    f'<a epub:type="noteref" role="doc-noteref" href="#n{number}" '
                    f'id="r{number}"><sup>{esc(text)}</sup></a>'
                )
                continue
            if text == "\n":
                out.append("<br/>")
                continue
            body = _arabic(text) if not rtl and ARABIC_RE.search(text) else esc(text)
            for flag, tag in (("i", "em"), ("b", "strong"), ("s", "sup")):
                if flag in run[1] and text.strip():
                    body = f"<{tag}>{body}</{tag}>"
            out.append(body)
        return "".join(out).strip()

    def image(self, source):
        if source not in self.images:
            self.images[source] = f"gorsel/{source}"
        return self.images[source]

    def add_chapters(self, blocks, notes):
        """Blokları bölümlere ayırır; her bölüm ayrı dosyadır."""
        nav_heads = [b for b in blocks if b["type"] == "h" and not b.get("minor")]
        levels = [b["level"] for b in nav_heads]
        levels += [level for b in blocks for level, _ in b.get("anchor", [])]
        split = next((n for n in (1, 2, 3) if levels.count(n) >= 2), min(levels, default=0))
        current, size = None, 0
        for block in blocks:
            starts = (
                block["type"] == "h" and not block.get("minor") and block["level"] <= split
            ) or any(level <= split for level, _ in block.get("anchor", []))
            # Başlıksız kitap da tek dev dosya olmaz; okuyucu onu yavaş açar.
            if current is None or starts and current["body"] or size > 250_000:
                current = {"body": [], "notes": {}, "title": None}
                self.chapters.append(current)
                size = 0
            markup = self.block(block, current)
            size += len(markup)
            current["body"].append(markup)
        for number, chapter in enumerate(self.chapters):
            if not chapter["notes"]:
                continue
            items = []
            for key, n in chapter["notes"].items():
                note = notes[key]
                text = self.runs(note["runs"], False, {"notes": {}})
                items.append(
                    f'<aside epub:type="footnote" role="doc-footnote" id="n{n}">'
                    f'<p class="duz"><a href="#r{n}">{esc(note["mark"])}</a> {text}</p></aside>'
                )
            chapter["body"].append(f'<section class="dipnotlar">{"".join(items)}</section>')
        return self

    def _nav_entry(self, chapter, level, title):
        anchor = f"b{len(self.nav)}"
        index = self.chapters.index(chapter)
        self.nav.append((level, title, f"bolum{index:04d}.xhtml#{anchor}"))
        chapter["title"] = chapter["title"] or title
        return anchor

    def block(self, block, chapter):
        before = "".join(
            f'<span id="{self._nav_entry(chapter, level, title)}"></span>'
            for level, title in block.get("anchor", [])
        )
        if before:
            before = f"<div>{before}</div>"
        kind = block["type"]
        if kind == "img":
            return f'{before}<figure><img src="{self.image(block["src"])}" alt=""/></figure>'
        if kind == "table":
            rows = "".join(
                "<tr>" + "".join(f"<td>{self.runs(c, False, chapter)}</td>" for c in row) + "</tr>"
                for row in block["rows"]
            )
            return f"{before}<table>{rows}</table>"
        text = "".join(run[0] for run in block["runs"])
        rtl = arabic_ratio(text) > 0.5
        direction = ' lang="ar" xml:lang="ar" dir="rtl"' if rtl and self.language != "ar" else ""
        if kind == "h":
            level = min(block["level"], 5)
            # Başlığın tamamı kalınsa etiketi yinelemeye gerek yok.
            runs = [[r[0], "", *r[2:]] if len(r) == 3 else [r[0], r[1].replace("b", "")] for r in block["runs"]]
            body = self.runs(runs, rtl, chapter)
            anchor = ""
            if not block.get("minor"):
                title = block.get("nav") or " ".join(text.split())
                anchor = f' id="{self._nav_entry(chapter, block["level"], title)}"'
            return f"{before}<h{level}{anchor}{direction}>{body}</h{level}>"
        names = []
        if any(run[0] == "\n" for run in block["runs"]):
            names.append("siir")
        elif block.get("center"):
            names.append("orta")
        elif block.get("hang"):
            names.append("madde")
        if block.get("small"):
            names.append("kucuk")
        css = f' class="{" ".join(names)}"' if names else ""
        return f"{before}<p{css}{direction}>{self.runs(block['runs'], rtl, chapter)}</p>"

    # --- dosyalar ---

    def _page(self, title, body, lang=None):
        lang = lang or self.language
        rtl = ' dir="rtl"' if lang == "ar" else ""
        return (
            '<?xml version="1.0" encoding="utf-8"?>\n<!DOCTYPE html>\n'
            '<html xmlns="http://www.w3.org/1999/xhtml" '
            f'xmlns:epub="http://www.idpf.org/2007/ops" lang="{lang}" xml:lang="{lang}"{rtl}>'
            f"<head><title>{esc(title)}</title>"
            '<link rel="stylesheet" type="text/css" href="stil.css"/></head>'
            f"<body>{body}</body></html>"
        )

    def _toc_tree(self):
        entries = self.nav or [(1, self.title, "bolum0000.xhtml")]
        root = []
        stack = [(0, root)]
        for level, title, href in entries:
            while stack[-1][0] >= level:
                stack.pop()
            node = (title, href, [])
            stack[-1][1].append(node)
            stack.append((level, node[2]))
        return root

    def _nav_list(self, nodes):
        items = "".join(
            f'<li><a href="{href}">{esc(title)}</a>{self._nav_list(kids) if kids else ""}</li>'
            for title, href, kids in nodes
        )
        return f"<ol>{items}</ol>"

    def _ncx(self, uid, nodes):
        order = 0

        def points(items):
            nonlocal order
            out = []
            for title, href, kids in items:
                order += 1
                n = order
                out.append(
                    f'<navPoint id="p{n}" playOrder="{n}"><navLabel><text>{esc(title)}</text>'
                    f'</navLabel><content src="{href}"/>{points(kids)}</navPoint>'
                )
            return "".join(out)

        return (
            '<?xml version="1.0" encoding="utf-8"?>\n'
            '<ncx xmlns="http://www.daisy.org/z3986/2005/ncx/" version="2005-1"><head>'
            f'<meta name="dtb:uid" content="{uid}"/></head><docTitle><text>{esc(self.title)}'
            f"</text></docTitle><navMap>{points(nodes)}</navMap></ncx>"
        )

    def write(self, target, cover=None):
        uid = f"urn:uuid:{uuid.uuid4()}"
        now = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
        tree = self._toc_tree()
        manifest = [
            ("nav", "icindekiler.xhtml", "application/xhtml+xml", "nav"),
            ("ncx", "toc.ncx", "application/x-dtbncx+xml", ""),
            ("stil", "stil.css", "text/css", ""),
        ]
        spine = []
        if cover:
            manifest.append(("kapakresmi", "gorsel/kapak.jpg", "image/jpeg", "cover-image"))
        for i in range(len(self.chapters)):
            manifest.append((f"b{i}", f"bolum{i:04d}.xhtml", "application/xhtml+xml", ""))
            spine.append(f"b{i}")
        for i, name in enumerate(self.images.values()):
            manifest.append((f"g{i}", name, "image/jpeg", ""))
        items = "".join(
            f'<item id="{i}" href="{href}" media-type="{kind}"'
            + (f' properties="{props}"' if props else "")
            + "/>"
            for i, href, kind, props in manifest
        )
        refs = "".join(f'<itemref idref="{i}"/>' for i in spine)
        creator = f"<dc:creator>{esc(self.author)}</dc:creator>" if self.author else ""
        legacy_cover = '<meta name="cover" content="kapakresmi"/>' if cover else ""
        direction = ' page-progression-direction="rtl"' if self.language == "ar" else ""
        package = (
            '<?xml version="1.0" encoding="utf-8"?>\n'
            '<package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="id" '
            f'xml:lang="{self.language}"><metadata xmlns:dc="http://purl.org/dc/elements/1.1/">'
            f'<dc:identifier id="id">{uid}</dc:identifier><dc:title>{esc(self.title)}</dc:title>'
            f"{creator}<dc:language>{self.language}</dc:language>"
            f'<meta property="dcterms:modified">{now}</meta>{legacy_cover}</metadata>'
            f'<manifest>{items}</manifest><spine toc="ncx"{direction}>{refs}</spine></package>'
        )
        nav = f'<nav epub:type="toc" id="toc"><h1>İçindekiler</h1>{self._nav_list(tree)}</nav>'
        with zipfile.ZipFile(target, "w", zipfile.ZIP_DEFLATED) as out:
            out.writestr(
                zipfile.ZipInfo("mimetype"), "application/epub+zip", zipfile.ZIP_STORED
            )
            out.writestr(
                "META-INF/container.xml",
                '<?xml version="1.0"?>\n<container version="1.0" '
                'xmlns="urn:oasis:names:tc:opendocument:xmlns:container"><rootfiles>'
                '<rootfile full-path="OEBPS/kitap.opf" '
                'media-type="application/oebps-package+xml"/></rootfiles></container>',
            )
            out.writestr("OEBPS/kitap.opf", package)
            out.writestr("OEBPS/icindekiler.xhtml", self._page("İçindekiler", nav))
            out.writestr("OEBPS/toc.ncx", self._ncx(uid, tree))
            out.writestr("OEBPS/stil.css", _CSS)
            for i, chapter in enumerate(self.chapters):
                page = self._page(chapter["title"] or self.title, "\n".join(chapter["body"]))
                out.writestr(f"OEBPS/bolum{i:04d}.xhtml", page)
            if cover:
                out.write(cover, "OEBPS/gorsel/kapak.jpg", zipfile.ZIP_STORED)
            for source, name in self.images.items():
                out.write(os.path.join(self.dir, source), f"OEBPS/{name}", zipfile.ZIP_STORED)
