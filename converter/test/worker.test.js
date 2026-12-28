import assert from 'node:assert/strict';
import fs from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';
import { PipelineError } from '../src/run.js';
import { createWorkerPipeline } from '../src/worker.js';

/** Python yerine aynı JSON satırlarını yazan küçük bir betik. */
async function fakePython(t, script) {
  const dir = await fs.mkdtemp(path.join(os.tmpdir(), 'conv-worker-'));
  t.after(() => fs.rm(dir, { recursive: true, force: true }));
  const file = path.join(dir, 'epubworker.cjs');
  await fs.writeFile(file, script);
  const steps = [];
  const pages = [];
  const hooks = {
    title: 'Ad',
    onStatus: async (status) => steps.push(status),
    onProgress: (page, total) => pages.push([page, total]),
  };
  const paths = { dir, input: 'a.pdf', epub: path.join(dir, 'out.epub') };
  return { hooks, paths, steps, pages, command: [process.execPath, file] };
}

const say = (...messages) =>
  messages.map((m) => `console.log(${JSON.stringify(JSON.stringify(m))});`).join('');

test('ilerleme, adım ve kalite işçiden gelir', async (t) => {
  const run = await fakePython(
    t,
    `${say(
      { stage: 'ocr', page: 1, total: 3 },
      { stage: 'ocr', page: 3, total: 3 },
      { stage: 'converting' },
      { result: { pages: 3, reviewPages: 1 } },
    )}process.exit(0)`,
  );
  const result = await createWorkerPipeline({ command: run.command })(run.paths, run.hooks);
  assert.deepEqual(run.steps, ['ocr', 'converting']);
  assert.deepEqual(run.pages, [[1, 3], [3, 3]]);
  assert.equal(result.quality.reviewPages, 1);
});

test('işçinin kullanıcı hatası olduğu gibi iletilir', async (t) => {
  const run = await fakePython(t, `${say({ error: 'PDF parola korumalı.' })}process.exit(3)`);
  const pipeline = createWorkerPipeline({ command: run.command });
  await assert.rejects(
    pipeline(run.paths, run.hooks),
    (error) => error instanceof PipelineError && error.message === 'PDF parola korumalı.',
  );
});

test('işçi çökerse iş başarısız olur', async (t) => {
  const run = await fakePython(t, 'process.exit(1)');
  const pipeline = createWorkerPipeline({ command: run.command });
  await assert.rejects(pipeline(run.paths, run.hooks), /çıkış kodu 1/);
});
