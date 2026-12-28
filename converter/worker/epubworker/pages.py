"""Tek sayfanın işlenmesi. Alt süreçlerde çalışır; sonuç diske yazılır."""

import json
import os
import sys

from . import PIPELINE_VERSION, extract, ocr

_state = {}


def start(pdf_path, work_dir, langs):
    """Alt süreç açılışı: PDF ve OCR motoru bir kez yüklenir."""
    _state.update(pdf=extract.open_pdf(pdf_path), dir=work_dir, langs=langs)


def _engine():
    if "engine" not in _state:
        _state["engine"] = ocr.Tesseract(langs=_state["langs"])
    return _state["engine"]


def cache_path(work_dir, index):
    return os.path.join(work_dir, f"{index:05d}.v{PIPELINE_VERSION}.json")


def save(work_dir, index, pages):
    path = cache_path(work_dir, index)
    with open(f"{path}.tmp", "w", encoding="utf-8") as file:
        json.dump(pages, file, ensure_ascii=False)
    os.replace(f"{path}.tmp", path)


def load(work_dir, index):
    try:
        with open(cache_path(work_dir, index), encoding="utf-8") as file:
            pages = json.load(file)
    except (OSError, ValueError):
        return None
    for page in pages:
        page["segments"] = [extract.Segment(s) for s in page["segments"]]
    return pages


def kind_of(index):
    page = _state["pdf"][index]
    try:
        return extract.read_page(page)["kind"]
    finally:
        page.close()


def _write_image(page, index, name, dpi, box=None):
    image = extract.render(page, dpi, box)
    image.thumbnail((1600, 2200))
    file = f"{index:05d}-{name}.jpg"
    image.save(os.path.join(_state["dir"], file), quality=82, optimize=True)
    return file


def process(index):
    """Sayfayı okur, sonucu önbelleğe yazar."""
    page = _state["pdf"][index]
    try:
        result = extract.read_page(page)
        result["conf"], result["weak"] = 100, []
        if result["kind"] == "scan":
            pages = _scan(page, index, result)
        else:
            result["figures"] = [
                {"y0": box[1], "src": _write_image(page, index, f"g{n}", 170, box)}
                for n, box in enumerate(result["figures"])
            ]
            pages = [result]
    finally:
        page.close()
    save(_state["dir"], index, pages)
    return index


def _scan(page, index, blank):
    image = extract.render(page, ocr.DPI)
    try:
        pages = ocr.recognize(_engine(), image)
    except ocr.OcrUnavailable:
        raise
    except Exception as error:  # noqa: BLE001 — tek sayfa bütün kitabı düşürmez
        print(f"sayfa {index + 1} okunamadı: {error!r}", file=sys.stderr, flush=True)
        pages = []
    letters = sum(len(s.text) for p in pages for s in p["segments"])
    sure = pages and min(p["conf"] for p in pages) >= 40
    if letters >= 12 and sure:
        return pages
    # Okunamayan ya da resim olan sayfa görüntü olarak korunur.
    gray = image.convert("L").resize((64, 64))
    if min(gray.getdata()) > 225:
        return [{**blank, "kind": "blank"}]
    return [
        {
            **blank,
            "image": _write_image(page, index, "sayfa", 150),
            "conf": 0 if letters >= 12 or not pages else 100,
        }
    ]
