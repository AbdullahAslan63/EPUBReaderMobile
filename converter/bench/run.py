"""Eski ve yeni hattı aynı altın kümede karşılaştırır.

Altın küme klasöründe her örnek iki dosyadır:
  ad.pdf  — en çok birkaç sayfalık kesit
  ad.md   — elle doğrulanmış metin: paragraflar arasında boş satır, başlık `# `,
            dipnot `[^1]: `, metindeki işaret `[^1]`

Kullanım: python3 bench/run.py KLASÖR [--only legacy|worker]
"""

import argparse
import difflib
import html
import json
import os
import re
import shutil
import subprocess
import sys
import time
import zipfile
from pathlib import Path
from xml.etree import ElementTree as ET

import numpy as np

HERE = Path(__file__).resolve().parent
LETTERS = set("ıiİIşŞğĞ")


def read_epub(path):
    """Okuma sırasındaki bloklar: (tür, metin)."""
    ns = {"o": "http://www.idpf.org/2007/opf"}
    blocks, refs = [], 0
    with zipfile.ZipFile(path) as book:
        container = ET.fromstring(book.read("META-INF/container.xml"))
        opf = next(e for e in container.iter() if e.tag.endswith("rootfile")).get("full-path")
        package = ET.fromstring(book.read(opf))
        items = {i.get("id"): i.get("href") for i in package.iterfind(".//o:item", ns)}
        for ref in package.iterfind(".//o:itemref", ns):
            name = os.path.normpath(os.path.join(os.path.dirname(opf), items[ref.get("idref")]))
            page = book.read(name.replace("\\", "/")).decode("utf-8", "replace")
            body = page.split("<body", 1)[-1]
            refs += len(re.findall(r'epub:type="noteref"', body))
            for tag, inner in re.findall(r"<(h[1-6]|p|td|li)\b[^>]*>(.*?)</\1>", body, re.S):
                inner = re.sub(r'<a [^>]*epub:type="noteref".*?</a>', "", inner, flags=re.S)
                text = html.unescape(re.sub(r"<[^>]+>", "", inner))
                text = " ".join(text.split())
                if text:
                    blocks.append(("h" if tag[0] == "h" else "p", text))
    return blocks, refs


def read_truth(path):
    blocks, refs = [], 0
    for part in re.split(r"\n\s*\n", path.read_text(encoding="utf-8")):
        text = " ".join(part.split())
        if not text:
            continue
        kind = "h" if text.startswith("#") else "p"
        text = re.sub(r"^#+\s*|^\[\^\w+\]:\s*", "", text)
        refs += len(re.findall(r"\[\^\w+\]", text))
        blocks.append((kind, re.sub(r"\[\^\w+\]", "", text)))
    return blocks, refs


def distance(a, b):
    target = np.array([ord(c) for c in b])
    row = np.arange(len(b) + 1)
    steps = np.arange(len(b) + 1)
    for i, char in enumerate(a, 1):
        new = np.concatenate([[i], np.minimum(row[1:] + 1, row[:-1] + (target != ord(char)))])
        row = np.minimum.accumulate(new - steps) + steps
    return int(row[-1])


def score(truth, refs, got, got_refs):
    want, have = (" ".join(t for _, t in blocks) for blocks in (truth, got))
    kept = letters = 0
    matcher = difflib.SequenceMatcher(None, want, have, autojunk=False)
    matched = [False] * len(want)
    for block in matcher.get_matching_blocks():
        for i in range(block.a, block.a + block.size):
            matched[i] = True
    for char, ok in zip(want, matched):
        if char in LETTERS:
            letters += 1
            kept += ok
    heads = {t.casefold() for k, t in truth if k == "h"}
    found = {t.casefold() for k, t in got if k == "h"}
    hit = len(heads & found)
    # Okuma sırası: doğru paragrafların bulunduğu yerlerin artan olması.
    places = [have.find(t[:40]) for k, t in truth if k == "p" and len(t) >= 40]
    places = [p for p in places if p >= 0]
    pairs = list(zip(places, places[1:]))
    return {
        "karakter hatası": distance(want, have) / max(len(want), 1),
        "ı i ş ğ doğru": kept / letters if letters else None,
        "başlık F1": 2 * hit / (len(heads) + len(found)) if heads or found else None,
        "okuma sırası": sum(a < b for a, b in pairs) / len(pairs) if pairs else None,
        "dipnot bağı": min(got_refs, refs) / refs if refs else None,
    }


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("golden", type=Path)
    parser.add_argument("--only", choices=["legacy", "worker"])
    args = parser.parse_args()
    out = Path(os.environ.get("BENCH_OUT", HERE / "out"))
    out.mkdir(parents=True, exist_ok=True)
    lanes = [args.only] if args.only else ["legacy", "worker"]
    totals = {lane: {} for lane in lanes}
    checker = shutil.which("epubcheck")
    for pdf in sorted(args.golden.glob("*.pdf")):
        truth, refs = read_truth(pdf.with_suffix(".md"))
        for lane in lanes:
            target = out / f"{pdf.stem}.{lane}.epub"
            target.unlink(missing_ok=True)
            started = time.monotonic()
            run = subprocess.run(
                ["node", str(HERE / "convert.js"), lane, str(pdf), str(target)],
                capture_output=True, encoding="utf-8", errors="replace",
            )  # fmt: skip
            seconds = time.monotonic() - started
            if run.returncode:
                print(f"{pdf.stem} [{lane}] başarısız: {run.stderr[-300:]}", file=sys.stderr)
                result = {"karakter hatası": 1.0}
            else:
                result = score(truth, refs, *read_epub(target))
                if checker:
                    check = subprocess.run([checker, "-q", str(target)], capture_output=True)
                    result["geçerli EPUB"] = float(check.returncode == 0)
            result["saniye"] = seconds
            print(json.dumps({"örnek": pdf.stem, "hat": lane, **result}, ensure_ascii=False))
            for name, value in result.items():
                if value is not None:
                    totals[lane].setdefault(name, []).append(value)
    print("\n| Ölçü | " + " | ".join(lanes) + " |\n|---|" + "---|" * len(lanes))
    for name in dict.fromkeys(n for lane in lanes for n in totals[lane]):
        cells = []
        for lane in lanes:
            values = totals[lane].get(name)
            if not values:
                cells.append("yok")
            elif name == "saniye":
                cells.append(f"{sum(values):.1f}")
            else:
                cells.append(f"%{100 * sum(values) / len(values):.2f}")
        print(f"| {name} | " + " | ".join(cells) + " |")


if __name__ == "__main__":
    main()
