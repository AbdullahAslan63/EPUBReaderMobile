// Tek PDF'i çevirir: node bench/convert.js girdi.pdf çıktı.epub
import fs from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { createWorkerPipeline } from '../src/worker.js';

const [source, target] = process.argv.slice(2);
const langs = process.env.OCR_LANGS || 'tur+eng';
const pipeline = createWorkerPipeline({ langs });
const dir = await fs.mkdtemp(path.join(os.tmpdir(), 'bench-'));
try {
  const paths = {
    dir,
    input: path.join(dir, 'input.pdf'),
    epub: path.join(dir, 'out.epub'),
  };
  await fs.copyFile(source, paths.input);
  const result = await pipeline(paths, { title: null, onStatus: async () => {} });
  await fs.copyFile(paths.epub, target);
  process.stdout.write(`${JSON.stringify(result ?? {})}\n`);
} finally {
  await fs.rm(dir, { recursive: true, force: true });
}
