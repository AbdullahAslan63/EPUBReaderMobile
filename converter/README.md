# PDF → EPUB dönüşüm servisi

Express uygulaması PDF'i alır, diskteki kuyruğa koyar ve EPUB döndürür.

| Uç | İş |
|---|---|
| `POST /v1/conversions` | `file` (PDF) ve isteğe bağlı `title`; `202 {id, status}` |
| `GET /v1/conversions/:id` | `status`, `error`, `progress {stage, page, total}`, `quality {reviewPages}` |
| `GET /v1/conversions/:id/epub` | Hazır EPUB |
| `DELETE /v1/conversions/:id` | İşi durdurur ve dosyalarını siler |
| `GET /health` | `{ok, queue}` |

## İki hat

- **legacy** (varsayılan): `ocrmypdf` + Calibre.
- **worker**: `worker/` içindeki Python işçisi. Sayfa sayfa çalışır:
  1. `extract.py` harfleri konumlarıyla okur. Bozuk kodlu veya taranmış sayfayı ayırır,
     eski Türkçe yazı tiplerindeki `ý þ ð` harflerini düzeltir.
  2. `ocr.py` taranmış sayfayı düzeltip Tesseract ile okur. Eğrilik, gölge, yan duran
     sayfa ve tek karedeki iki sayfa burada çözülür; zayıf satırlar Arapça modelle
     yeniden denenir.
  3. `layout.py` sütunları, okuma sırasını ve tabloları bulur.
  4. `structure.py` üst/alt bilgiyi çıkarır; paragrafları, başlıkları ve dipnotları kurar.
  5. `epub.py` EPUB 3 yazar.

  İşçi beklenmedik biçimde çökerse iş kendiliğinden eski hatla tamamlanır. Biten
  sayfalar diske yazılır; yeniden başlatmada kaldığı yerden sürer.

Hat `CONVERTER_PIPELINE=worker` ile açılır. **Önce ölçün, sonra açın.**

## Ölçüm

Altın küme klasörüne `ad.pdf` ve elle doğrulanmış `ad.md` çiftleri konur (biçim
`bench/run.py` başındadır). Klasör depoya girmez.

```bash
python3 bench/run.py bench/golden
```

Çıktı iki hattın karakter hatası, `ı i ş ğ` doğruluğu, başlık, okuma sırası, dipnot,
EPUBCheck ve süre tablosudur.

## Docker

```bash
cp .env.example .env
docker compose up -d --build
```

## systemd

```bash
sudo apt install python3-venv tesseract-ocr epubcheck
python3 -m venv /opt/epub-worker
/opt/epub-worker/bin/pip install -r worker/requirements.txt
```

`Dockerfile` içindeki dört modeli `/opt/tessdata` klasörüne indirip özetlerini
doğrulayın, sonra birime şunları ekleyin:

```ini
Environment=WORKER_PYTHON=/opt/epub-worker/bin/python
Environment=WORKER_TESSDATA=/opt/tessdata
Environment=CONVERTER_PIPELINE=worker
MemoryMax=6G
NoNewPrivileges=yes
```

`numpy` ve `pillow` sürümleri Python 3.11 ve üzerini ister.

## Testler

```bash
npm test
pip install -r worker/requirements-dev.txt
npm run test:worker
```
