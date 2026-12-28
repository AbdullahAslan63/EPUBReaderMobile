import { createHash, randomUUID, timingSafeEqual } from 'node:crypto';
import fs from 'node:fs/promises';
import os from 'node:os';
import express from 'express';
import multer from 'multer';
import { ID_RE } from './jobs.js';
import { createUploadLimiter } from './limits.js';

const MAX_PDF = 150 * 1024 * 1024;
const NOT_FOUND = { error: 'İş bulunamadı.' };

function requireAuth(apiKey) {
  const digest = (value) => createHash('sha256').update(value).digest();
  return (req, res, next) => {
    // Boş anahtar: herkese açık (uygulama kullanıcılarından gizli anahtar istemez).
    if (!apiKey) return next();
    const header = req.get('authorization') || '';
    const token = header.startsWith('Bearer ') ? header.slice(7) : '';
    if (!timingSafeEqual(digest(token), digest(apiKey))) {
      return res.status(401).json({ error: 'Yetkisiz.' });
    }
    return next();
  };
}

/** PDF imzası ilk 1024 baytta olabilir. */
async function looksLikePdf(file) {
  const handle = await fs.open(file);
  try {
    const { buffer, bytesRead } = await handle.read(Buffer.alloc(1024), 0, 1024, 0);
    return buffer.subarray(0, bytesRead).includes('%PDF-');
  } finally {
    await handle.close();
  }
}

function cleanTitle(value) {
  if (typeof value !== 'string') return null;
  // eslint-disable-next-line no-control-regex
  const title = value.replace(/[\u0000-\u001f\u007f]+/g, ' ').trim().slice(0, 300);
  return title || null;
}

export function createApp({
  jobs,
  apiKey,
  limiter = createUploadLimiter(),
  maxQueue = 200,
  trustProxy = 'loopback, linklocal, uniquelocal',
}) {
  const app = express();
  app.disable('x-powered-by');
  // Ters vekil arkasında gerçek istemci adresi; yalnızca özel ağdaki vekile güvenilir.
  app.set('trust proxy', trustProxy);
  const upload = multer({
    storage: multer.diskStorage({
      destination: (req, file, cb) => cb(null, os.tmpdir()),
      filename: (req, file, cb) => cb(null, `${randomUUID()}.pdf`),
    }),
    limits: { fileSize: MAX_PDF, files: 1, fields: 4, fieldSize: 4096 },
  });

  app.get('/health', (req, res) => {
    res.json({ ok: true, queue: jobs.load() });
  });

  app.use('/v1', requireAuth(apiKey));

  // Sınır, dosya gövdesi okunmadan önce uygulanır.
  const admit = (req, res, next) => {
    if (jobs.load() >= maxQueue) {
      res.set('Retry-After', '300');
      return res
        .status(503)
        .json({ error: 'Sunucu şu an çok yoğun. Biraz sonra yeniden deneyin.' });
    }
    const wait = limiter.check(req.ip, jobs.isActive);
    if (wait !== null) {
      res.set('Retry-After', String(wait));
      return res
        .status(429)
        .json({ error: 'Çok sayıda PDF gönderdiniz. Biraz sonra yeniden deneyin.' });
    }
    return next();
  };

  app.post('/v1/conversions', admit, (req, res) => {
    upload.single('file')(req, res, async (err) => {
      const file = req.file?.path;
      const reject = async (message) => {
        if (file) await fs.rm(file, { force: true });
        res.status(400).json({ error: message });
      };
      try {
        if (err) {
          return await reject(
            err.code === 'LIMIT_FILE_SIZE'
              ? 'PDF 150 MB sınırını aşıyor.'
              : 'PDF alınamadı. Yeniden deneyin.',
          );
        }
        if (!file) return await reject('PDF dosyası gerekli.');
        if (!(await looksLikePdf(file))) {
          return await reject('Bu dosya geçerli bir PDF değil.');
        }
        const status = await jobs.create(file, {
          title: cleanTitle(req.body?.title),
        });
        limiter.record(req.ip, status.id);
        return res.status(202).json({ id: status.id, status: status.status });
      } catch {
        if (file) await fs.rm(file, { force: true }).catch(() => {});
        return res.status(500).json({ error: 'İş oluşturulamadı.' });
      }
    });
  });

  app.param('id', (req, res, next, id) => {
    if (!ID_RE.test(id)) return res.status(404).json(NOT_FOUND);
    return next();
  });

  app.get('/v1/conversions/:id', async (req, res) => {
    try {
      const { id, status, error, progress, quality } = await jobs.readStatus(
        req.params.id,
      );
      res.json({ id, status, error, progress, quality });
    } catch {
      res.status(404).json(NOT_FOUND);
    }
  });

  app.get('/v1/conversions/:id/epub', async (req, res) => {
    try {
      const status = await jobs.readStatus(req.params.id);
      if (status.status !== 'ready') {
        res.status(409).json({ error: 'EPUB henüz hazır değil.' });
        return;
      }
      res.download(jobs.epubPath(req.params.id), `${status.id}.epub`);
    } catch {
      res.status(404).json(NOT_FOUND);
    }
  });

  app.delete('/v1/conversions/:id', async (req, res) => {
    try {
      const found = await jobs.remove(req.params.id);
      if (found) res.status(204).end();
      else res.status(404).json(NOT_FOUND);
    } catch {
      res.status(500).json({ error: 'İş silinemedi.' });
    }
  });

  return app;
}
