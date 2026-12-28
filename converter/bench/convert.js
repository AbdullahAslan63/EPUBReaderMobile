// Tek PDF'i seçilen hatla çevirir: node bench/convert.js legacy|worker girdi.pdf çıktı.epub
import fs from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { createPipeline } from '../src/pipeline.js';
import { createWorkerPipeline } from '../src/worker.js';

const [name, source, target] = process.argv.slice(2);
const langs = process.env.OCR_LANGS || 'tur+eng';
const pipeline = name === 'worker' ? createWorkerPipeline({ langs }) : createPipeline({ langs });
const dir = await fs.mkdtemp(path.join(os.tmpdir(), 'bench-'));
try {
  const paths = {
    dir,
    input: path.join(dir, 'input.pdf'),
    ocr: path.join(dir, 'ocr.pdf'),
    epub: path.join(dir, 'out.epub'),
  };
  await fs.copyFile(source, paths.input);
  const result = await pipeline(paths, { title: null, onStatus: async () => {} });
  await fs.copyFile(paths.epub, target);
  process.stdout.write(`${JSON.stringify(result ?? {})}\n`);
} finally {
  await fs.rm(dir, { recursive: true, force: true });
}
