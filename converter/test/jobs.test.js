import assert from 'node:assert/strict';
import fs from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';
import { createApp } from '../src/app.js';
import { createJobManager } from '../src/jobs.js';
import { createUploadLimiter } from '../src/limits.js';
import { PipelineError } from '../src/run.js';

async function waitFor(check) {
  for (let i = 0; i < 150; i += 1) {
    if (await check()) return;
    await new Promise((resolve) => setTimeout(resolve, 20));
  }
  throw new Error('zaman aşımı');
}

async function serve(t, pipeline, options = {}) {
  const root = await fs.mkdtemp(path.join(os.tmpdir(), 'conv-jobs-'));
  const jobs = createJobManager({ root, pipeline, log: () => {} });
  const server = createApp({ jobs, apiKey: '', ...options }).listen(0, '127.0.0.1');
  await new Promise((resolve) => server.once('listening', resolve));
  t.after(async () => {
    await new Promise((resolve) => server.close(resolve));
    await fs.rm(root, { recursive: true, force: true });
  });
  const base = `http://127.0.0.1:${server.address().port}/v1/conversions`;
  return {
    jobs,
    root,
    upload: (content = '%PDF-1.7 test', fields = {}) => {
      const form = new FormData();
      for (const [key, value] of Object.entries(fields)) form.append(key, value);
      form.append('file', new Blob([content], { type: 'application/pdf' }), 'a.pdf');
      return fetch(base, { method: 'POST', body: form });
    },
    status: async (id) => (await fetch(`${base}/${id}`)).json(),
    get: (id) => fetch(`${base}/${id}`),
    remove: (id) => fetch(`${base}/${id}`, { method: 'DELETE' }),
  };
}

const untilAborted = (signal) =>
  new Promise((_, reject) => {
    signal.addEventListener('abort', () => reject(new PipelineError('İptal.')));
  });

test('çalışan iş silinince durur, dosyaları gider, sıradaki başlar', async (t) => {
  let started = 0;
  const api = await serve(t, async (paths, { onStatus, signal }) => {
    started += 1;
    await onStatus('ocr');
    if (started === 1) await untilAborted(signal);
    await fs.writeFile(paths.epub, 'E');
  });
  const first = await (await api.upload()).json();
  const second = await (await api.upload()).json();
  await waitFor(async () => (await api.status(first.id)).status === 'ocr');

  assert.equal((await api.remove(first.id)).status, 204);
  assert.equal((await api.get(first.id)).status, 404);
  await assert.rejects(fs.stat(path.join(api.root, first.id)));
  await waitFor(async () => (await api.status(second.id)).status === 'ready');
  assert.equal((await api.remove(first.id)).status, 404);
});

test('kuyruktaki iş silinince hiç çalışmaz', async (t) => {
  let release;
  const gate = new Promise((resolve) => (release = resolve));
  const ran = [];
  const api = await serve(t, async (paths) => {
    ran.push(path.basename(paths.dir));
    await gate;
  });
  const first = await (await api.upload()).json();
  const second = await (await api.upload()).json();
  assert.equal((await api.remove(second.id)).status, 204);
  release();
  await waitFor(() => api.jobs.idle());
  assert.deepEqual(ran, [first.id]);
});

test('sayfa ilerlemesi, kalite ve başlık taşınır', async (t) => {
  let release;
  const gate = new Promise((resolve) => (release = resolve));
  let seenTitle;
  const api = await serve(t, async (paths, { onStatus, onProgress, title }) => {
    seenTitle = title;
    await onStatus('ocr');
    onProgress(3, 12);
    await gate;
    return { quality: { reviewPages: 2 } };
  });
  const { id } = await (await api.upload('%PDF-1.7', { title: 'Işık\nOyunu' })).json();
  await waitFor(async () => (await api.status(id)).progress?.page === 3);
  assert.deepEqual((await api.status(id)).progress, { stage: 'ocr', page: 3, total: 12 });
  release();
  await waitFor(async () => (await api.status(id)).status === 'ready');
  const done = await api.status(id);
  assert.equal(done.progress, undefined);
  assert.equal(done.quality.reviewPages, 2);
  assert.equal(seenTitle, 'Işık Oyunu');
});

test('PDF imzası olmayan dosya reddedilir', async (t) => {
  const api = await serve(t, async () => {});
  const response = await api.upload('<html>değil</html>');
  assert.equal(response.status, 400);
  assert.match((await response.json()).error, /geçerli bir PDF/);
});

test('bilinen hata mesajı kullanıcıya, ayrıntı yalnızca günlüğe gider', async (t) => {
  const api = await serve(t, async () => {
    throw new PipelineError('PDF parola korumalı.', { detail: '/data/gizli/yol' });
  });
  const { id } = await (await api.upload()).json();
  await waitFor(async () => (await api.status(id)).status === 'failed');
  assert.equal((await api.status(id)).error, 'PDF parola korumalı.');
});

test('adres başına saatlik ve eşzamanlı sınır uygulanır', async (t) => {
  let time = 0;
  const limiter = createUploadLimiter({ perHour: 2, maxActive: 5, now: () => time });
  const api = await serve(t, async () => {}, { limiter });
  assert.equal((await api.upload()).status, 202);
  assert.equal((await api.upload()).status, 202);
  const blocked = await api.upload();
  assert.equal(blocked.status, 429);
  assert.equal(blocked.headers.get('retry-after'), '3600');
  time = 60 * 60 * 1000 + 1;
  assert.equal((await api.upload()).status, 202);

  const active = createUploadLimiter({ maxActive: 1 });
  assert.equal(active.check('a', () => true), null);
  active.record('a', 'iş');
  assert.equal(active.check('a', () => true), 60);
  assert.equal(active.check('b', () => true), null);
  assert.equal(active.check('a', () => false), null);
});

test('kısa iş uzun taramayı beklemez', async (t) => {
  let release;
  const gate = new Promise((resolve) => (release = resolve));
  const pipeline = async (paths) => {
    const pdf = await fs.readFile(paths.input, 'utf8');
    if (pdf.includes('tarama')) await gate;
  };
  pipeline.lane = async (paths) =>
    (await fs.readFile(paths.input, 'utf8')).includes('tarama') ? 'slow' : 'fast';
  const api = await serve(t, pipeline);
  const scan = await (await api.upload('%PDF-1.7 tarama')).json();
  const digital = await (await api.upload('%PDF-1.7 dijital')).json();
  await waitFor(async () => (await api.status(digital.id)).status === 'ready');
  assert.notEqual((await api.status(scan.id)).status, 'ready');
  release();
  await waitFor(async () => (await api.status(scan.id)).status === 'ready');
});

test('aynı PDF ikinci kez çevrilmez; başka ad veya içerik çevrilir', async (t) => {
  let runs = 0;
  const pipeline = async (paths) => {
    runs += 1;
    await fs.writeFile(paths.epub, `E${runs}`);
    return { quality: { reviewPages: 2 } };
  };
  pipeline.version = 'v1';
  const api = await serve(t, pipeline);
  const first = await (await api.upload('%PDF-1.7 a', { title: 'Ad' })).json();
  await waitFor(async () => (await api.status(first.id)).status === 'ready');
  const again = await (await api.upload('%PDF-1.7 a', { title: 'Ad' })).json();
  await waitFor(async () => (await api.status(again.id)).status === 'ready');
  assert.equal(runs, 1);
  assert.notEqual(again.id, first.id);
  assert.equal((await api.status(again.id)).quality.reviewPages, 2);
  assert.equal(await fs.readFile(api.jobs.epubPath(again.id), 'utf8'), 'E1');
  for (const [content, title] of [['%PDF-1.7 a', 'Başka'], ['%PDF-1.7 b', 'Ad']]) {
    const other = await (await api.upload(content, { title })).json();
    await waitFor(async () => (await api.status(other.id)).status === 'ready');
  }
  assert.equal(runs, 3);
});
