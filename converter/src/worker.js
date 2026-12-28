import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { PipelineError, run } from './run.js';

const WORKER_DIR = path.join(path.dirname(fileURLToPath(import.meta.url)), '..', 'worker');
const HOUR = 60 * 60 * 1000;

/** İşçinin JSON satırlarını okur; son `result` veya `error` satırını döndürür. */
async function callWorker([program, ...lead], args, { timeoutMs, signal, onMessage }) {
  let last = {};
  const { code, stderr } = await run(program, [...lead, ...args], {
    timeoutMs,
    signal,
    env: {
      PYTHONPATH: WORKER_DIR,
      PYTHONIOENCODING: 'utf-8',
      ...(process.env.WORKER_TESSDATA ? { TESSDATA_PREFIX: process.env.WORKER_TESSDATA } : {}),
    },
    onLine: (line) => {
      try {
        const message = JSON.parse(line);
        if (message.result || message.error) last = message;
        else onMessage?.(message);
      } catch {
        // JSON olmayan satır kitaplık uyarısıdır.
      }
    },
  });
  if (code === 0 && last.result) return last.result;
  if (last.error) throw new PipelineError(last.error, { detail: stderr });
  throw new Error(`epubworker çıkış kodu ${code}. ${stderr}`);
}

/**
 * Yeni hat: sayfa düzenini anlayan Python işçisi.
 *
 * İşçi beklenmedik biçimde çökerse ve [fallback] verilmişse iş eski hatla
 * tamamlanır; parola gibi kullanıcı hatalarında denenmez.
 */
export function createWorkerPipeline({
  command = [process.env.WORKER_PYTHON || 'python3', '-m', 'epubworker'],
  langs = 'tur+eng',
  workers = 0,
  timeoutMs = 6 * HOUR,
  fallback = null,
  log = (message) => process.stderr.write(`${message}\n`),
} = {}) {
  async function pipeline(paths, hooks) {
    const { onStatus, onProgress, signal, title } = hooks;
    let stage = 'ocr';
    await onStatus(stage);
    try {
      const result = await callWorker(
        command,
        [
          paths.input,
          paths.epub,
          '--work-dir',
          path.join(paths.dir, 'pages'),
          '--langs',
          langs,
          '--workers',
          String(workers),
          ...(title ? [`--title=${title}`] : []),
        ],
        {
          timeoutMs,
          signal,
          onMessage: (message) => {
            if (message.total) onProgress?.(message.page, message.total);
            if (message.stage && message.stage !== stage) {
              stage = message.stage;
              void onStatus(stage).catch(() => {});
            }
          },
        },
      );
      return { quality: { reviewPages: result.reviewPages, pages: result.pages } };
    } catch (error) {
      if (!fallback || error instanceof PipelineError) throw error;
      log(`yeni hat başarısız, eski hat deneniyor: ${error.message}`);
      return fallback(paths, hooks);
    }
  }

  /** Aynı PDF bu sürümle çevrildiyse sonuç yeniden kullanılır. */
  pipeline.version = 'worker-1';

  /** Dijital PDF'ler ayrı kuyruğa girer; uzun bir tarama onları bekletmez. */
  pipeline.lane = async (paths) => {
    try {
      const result = await callWorker(command, ['--probe', paths.input], {
        timeoutMs: 2 * 60 * 1000,
      });
      return result.scan ? 'slow' : 'fast';
    } catch {
      return 'slow';
    }
  };
  return pipeline;
}
