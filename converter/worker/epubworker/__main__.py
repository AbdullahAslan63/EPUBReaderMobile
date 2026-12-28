"""Komut satırı: ilerlemeyi ve sonucu stdout'a JSON satırları olarak yazar."""

import argparse
import json
import os
import re
import sys
import traceback
from concurrent.futures import FIRST_COMPLETED, ProcessPoolExecutor, wait
from concurrent.futures.process import BrokenProcessPool
from multiprocessing import get_context

from . import UserError, extract, ocr, pages, text
from .epub import Book
from .structure import Builder

MAX_PAGES = 3000


def emit(**values):
    print(json.dumps(values, ensure_ascii=False), flush=True)


def worker_count(requested=0):
    """Çekirdek ve belleğe göre alt süreç sayısı (sayfa başına ~700 MB pay)."""
    if requested > 0:
        return requested
    try:
        cores = len(os.sched_getaffinity(0))
    except AttributeError:
        cores = os.cpu_count() or 2
    limits = [cores]
    for path in ("/sys/fs/cgroup/memory.max", "/proc/meminfo"):
        try:
            with open(path, encoding="ascii") as file:
                raw = file.read()
        except OSError:
            continue
        match = re.search(r"MemAvailable:\s+(\d+)", raw)
        size = int(match.group(1)) * 1024 if match else int(raw) if raw.strip().isdigit() else 0
        if size:
            limits.append(max(1, size // (700 * 1024 * 1024)))
    return max(1, min(limits))


def run_pages(pdf_path, work_dir, langs, count, workers):
    """Sayfaları paralel işler; önbellekteki sayfalar yeniden okunmaz."""
    todo = [i for i in range(count) if pages.load(work_dir, i) is None]
    done = count - len(todo)
    emit(stage="ocr", page=done, total=count)
    failed = set()
    while todo:
        try:
            with ProcessPoolExecutor(
                min(workers, len(todo)),
                mp_context=get_context("spawn"),
                initializer=pages.start,
                initargs=(pdf_path, work_dir, langs),
            ) as pool:
                queue = iter(todo)
                active = {}
                for index in queue:
                    active[pool.submit(pages.process, index)] = index
                    if len(active) < workers * 2:
                        continue
                    done += _collect(active, failed, count, done)
                while active:
                    done += _collect(active, failed, count, done)
            return failed
        except BrokenProcessPool:
            # Bir sayfa süreci çökertti. Kalanlar tek tek denenir; tek başına
            # çöken sayfa işaretlenip geçilir.
            todo = [
                i for i in todo if i not in failed and pages.load(work_dir, i) is None
            ]
            done = count - len(todo)
            if workers == 1 and todo:
                failed.add(todo.pop(0))
            workers = 1
    return failed


def _collect(active, failed, count, done):
    finished, _ = wait(active, return_when=FIRST_COMPLETED)
    for future in finished:
        index = active.pop(future)
        error = future.exception()
        if isinstance(error, (BrokenProcessPool, ocr.OcrUnavailable, UserError)):
            raise error
        if error is not None:
            print(f"sayfa {index + 1}: {error!r}", file=sys.stderr)
            failed.add(index)
    emit(stage="ocr", page=min(done + len(finished), count), total=count)
    return len(finished)


def _metadata(pdf, title):
    meta = pdf.get_metadata_dict()
    found = (meta.get("Title") or "").strip()
    # Word ve tarayıcılar buraya dosya adı yazar.
    useless = re.search(r"\.(docx?|pdf|indd|qxd|rtf|tiff?)$|^(microsoft word|untitled|adsız|scan)", found, re.I)
    if text.is_legacy_turkish(found):
        found = text.fix_legacy(found)
    author = (meta.get("Author") or "").strip()
    if len(author) > 80 or re.fullmatch(r"(user|anonymous|unknown|admin|administrator|pc|hp|acer|lenovo|\W*)", author, re.I):
        author = ""
    if len(found) < 3 or useless:
        found = ""
    return title or found or "Adsız kitap", author


def _outline(pdf):
    entries = []
    try:
        for item in pdf.get_toc(max_depth=4):
            dest = item.get_dest()
            page = dest.get_index() if dest else None
            title = " ".join((item.get_title() or "").split())
            if page is not None and title:
                entries.append({"title": title, "level": item.level, "page": page})
    except Exception as error:  # noqa: BLE001 — bozuk yer imi kitabı düşürmez
        print(f"yer imleri okunamadı: {error!r}", file=sys.stderr)
    return entries


def convert(source, target, work_dir, title=None, langs="tur+eng", workers=0):
    os.makedirs(work_dir, exist_ok=True)
    pdf = extract.open_pdf(source)
    count = len(pdf)
    if count > MAX_PAGES:
        raise UserError(f"PDF {MAX_PAGES} sayfa sınırını aşıyor.")
    title, author = _metadata(pdf, title)
    outline = _outline(pdf)
    failed = run_pages(source, work_dir, langs, count, worker_count(workers))
    if len(failed) == count:
        raise RuntimeError("hiçbir sayfa işlenemedi")

    emit(stage="converting")
    book_pages, first_of, review = [], {}, 0
    for index in range(count):
        first_of[index] = len(book_pages)
        loaded = pages.load(work_dir, index) or []
        weak = sum(len(p.get("weak", [])) for p in loaded)
        words = sum(len(s.text.split()) for p in loaded for s in p["segments"])
        if (
            index in failed
            or any(p["conf"] < 75 for p in loaded)
            or weak > max(4, 0.12 * words)
        ):
            review += 1
        book_pages += loaded
    outline = [{**e, "page": first_of.get(e["page"], 0)} for e in outline]
    fix_words(book_pages)

    builder = Builder(book_pages)
    blocks = builder.build(outline)
    # Bağlanamayan dipnot kaybolmaz; bulunduğu sayfanın sonuna yazılır.
    blocks = _place_loose_notes(blocks, builder)
    if not blocks:
        raise UserError("PDF’te okunabilir içerik bulunamadı.")
    language = text.detect_language(
        s.text for p in book_pages for s in p["segments"]
    )
    cover = os.path.join(work_dir, "kapak.jpg")
    first = pdf[0]
    image = extract.render(first, 150)
    image.thumbnail((1200, 1600))
    image.save(cover, quality=85, optimize=True)
    book = Book(title, author, language, work_dir).add_chapters(blocks, builder.notes)
    book.write(f"{target}.tmp", cover)
    os.replace(f"{target}.tmp", target)
    return {
        "pages": count,
        "scanned": sum(p["kind"] == "scan" for p in book_pages),
        "reviewPages": review,
        "language": language,
    }


def fix_words(book_pages):
    """OCR'ın emin olmadığı kelimeleri belgenin kendi sözcükleriyle düzeltir."""
    weak = {w.strip(".,;:!?\"'()“”’") for p in book_pages for w in p.get("weak", [])}
    weak.discard("")
    if not weak:
        return
    vocab = text.vocabulary(
        " ".join(w for w in s.text.split() if w.strip(".,;:!?\"'()“”’") not in weak)
        for p in book_pages
        for s in p["segments"]
    )
    fixes = {w: text.correct_word(w, vocab) for w in weak}
    fixes = {a: b for a, b in fixes.items() if a != b}
    if not fixes:
        return
    pattern = re.compile(
        r"(?<!\w)(" + "|".join(map(re.escape, sorted(fixes, key=len, reverse=True))) + r")(?!\w)"
    )
    for page in book_pages:
        if not page.get("weak"):
            continue
        for segment in page["segments"]:
            for run in segment["runs"]:
                run[0] = pattern.sub(lambda m: fixes[m.group()], run[0])


def _place_loose_notes(blocks, builder):
    loose = {}
    for key, note in builder.notes.items():
        if key not in builder.used_notes:
            loose.setdefault(note["page"], []).append(note)
    if not loose:
        return blocks
    out = []
    for i, block in enumerate(blocks):
        out.append(block)
        following = blocks[i + 1]["page"] if i + 1 < len(blocks) else float("inf")
        for page in [p for p in loose if block["page"] <= p < following]:
            for note in loose.pop(page):
                mark = f"{note['mark']} " if note["mark"] else ""
                out.append(
                    {
                        "type": "p", "page": page, "small": True, "hang": True,
                        "rtl": False, "runs": [[mark, "s"], *note["runs"]],
                    }
                )  # fmt: skip
    return out


def probe(source):
    """Dijital PDF'ler kısa kuyruğa girer: örnek sayfalara bakılır."""
    pdf = extract.open_pdf(source)
    count = len(pdf)
    sample = sorted({round(i * (count - 1) / 11) for i in range(12)})
    scans = 0
    for index in sample:
        page = pdf[index]
        scans += extract.read_page(page)["kind"] == "scan"
        page.close()
    return {"pages": count, "scan": scans > 0.2 * len(sample) or count > 1200}


def main():
    parser = argparse.ArgumentParser(prog="epubworker")
    parser.add_argument("source")
    parser.add_argument("target", nargs="?")
    parser.add_argument("--work-dir")
    parser.add_argument("--title")
    parser.add_argument("--langs", default="tur+eng")
    parser.add_argument("--workers", type=int, default=0)
    parser.add_argument("--probe", action="store_true")
    args = parser.parse_args()
    sys.stdout.reconfigure(encoding="utf-8")
    sys.stderr.reconfigure(encoding="utf-8")
    try:
        if args.probe:
            emit(result=probe(args.source))
            return 0
        work_dir = args.work_dir or f"{args.target}.pages"
        result = convert(
            args.source, args.target, work_dir, args.title, args.langs, args.workers
        )
        emit(result=result)
        return 0
    except UserError as error:
        emit(error=str(error))
        return 3
    except Exception:  # noqa: BLE001
        traceback.print_exc()
        return 1


if __name__ == "__main__":
    sys.exit(main())
