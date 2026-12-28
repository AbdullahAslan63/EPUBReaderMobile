import path from 'node:path';
import { createApp } from './app.js';
import { createJobManager } from './jobs.js';
import { createUploadLimiter } from './limits.js';
import { createPipeline } from './pipeline.js';
import { createWorkerPipeline } from './worker.js';

const root = process.env.CONVERTER_DATA_DIR || path.join(process.cwd(), 'data');
const apiKey = process.env.CONVERTER_API_KEY || '';
const langs = process.env.OCR_LANGS || 'tur+eng';
const ttlHours = Number(process.env.CONVERTER_JOB_TTL_HOURS || 24);
const host = process.env.HOST || '0.0.0.0';
const port = Number(process.env.PORT || 8080);

// Yeni hat, kendi sunucunuzdaki ölçümde (bench/) eskisini geçince açılır:
// CONVERTER_PIPELINE=worker
const legacy = createPipeline({ langs });
const pipeline =
  process.env.CONVERTER_PIPELINE === 'worker'
    ? createWorkerPipeline({
        langs,
        workers: Number(process.env.CONVERTER_WORKERS || 0),
        fallback: legacy,
      })
    : legacy;

const jobs = createJobManager({
  root,
  pipeline,
  ttlMs: ttlHours * 60 * 60 * 1000,
});

await jobs.recover();

const limiter = createUploadLimiter({
  perHour: Number(process.env.CONVERTER_UPLOADS_PER_HOUR || 60),
  maxActive: Number(process.env.CONVERTER_ACTIVE_PER_IP || 20),
});
setInterval(() => {
  jobs.cleanup().catch(() => {});
  limiter.prune();
}, 60 * 60 * 1000);

const app = createApp({
  jobs,
  apiKey,
  limiter,
  ...(process.env.TRUST_PROXY ? { trustProxy: process.env.TRUST_PROXY } : {}),
});
app.listen(port, host, () => {
  process.stdout.write(`converter listening on ${host}:${port}\n`);
});
