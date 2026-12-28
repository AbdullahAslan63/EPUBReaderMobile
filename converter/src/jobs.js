import { createHash, randomUUID } from 'node:crypto';
import { createReadStream } from 'node:fs';
import fs from 'node:fs/promises';
import path from 'node:path';

const ACTIVE = new Set(['queued', 'ocr', 'converting']);
export const ID_RE =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

async function moveFile(from, to) {
  try {
    await fs.rename(from, to);
  } catch (err) {
    if (err.code !== 'EXDEV') throw err;
    await fs.copyFile(from, to);
    await fs.unlink(from);
  }
}

async function digest(file) {
  const hash = createHash('sha256');
  for await (const chunk of createReadStream(file)) hash.update(chunk);
  return hash.digest('hex');
}

/**
 * Disk kuyruğu. Her işin klasöründe `status.json`, `input.pdf` ve sonunda
 * `out.epub` durur; yeniden başlatmada yarım işler kuyruğa döner.
 */
export function createJobManager({
  root,
  pipeline,
  ttlMs = 24 * 60 * 60 * 1000,
  now = () => Date.now(),
  log = (message) => process.stderr.write(`${message}\n`),
}) {
  /** İki kuyruk yan yana yürür: kısa (dijital) ve uzun (tarama) işler. */
  const lanes = { fast: [], slow: [] };
  const pumping = { fast: false, slow: false };
  /** Çalışan işler: id → { abort, done }. */
  const running = new Map();
  const removed = new Set();
  /** Sayfa sayacı sık değişir; diske değil belleğe yazılır. */
  const progress = new Map();
  /** Türüne bakılan, henüz kuyruğa girmemiş işler. */
  const sorting = new Set();

  function jobDir(id) {
    if (!ID_RE.test(id)) throw new Error('Geçersiz iş numarası.');
    return path.join(path.resolve(root), id.toLowerCase());
  }

  async function readStored(id) {
    const raw = await fs.readFile(path.join(jobDir(id), 'status.json'), 'utf8');
    return JSON.parse(raw);
  }

  async function readStatus(id) {
    const status = await readStored(id);
    const live = ACTIVE.has(status.status) ? progress.get(id) : null;
    return live ? { ...status, progress: { stage: status.status, ...live } } : status;
  }

  async function writeStatus(status) {
    const file = path.join(jobDir(status.id), 'status.json');
    const next = { ...status, updatedAt: now() };
    await fs.writeFile(`${file}.tmp`, JSON.stringify(next));
    await fs.rename(`${file}.tmp`, file);
    return next;
  }

  async function patch(id, values) {
    if (removed.has(id)) throw new Error('İş silindi.');
    return writeStatus({ ...(await readStored(id)), ...values });
  }

  function pathsOf(id) {
    const dir = jobDir(id);
    return {
      dir,
      input: path.join(dir, 'input.pdf'),
      ocr: path.join(dir, 'ocr.pdf'),
      epub: path.join(dir, 'out.epub'),
    };
  }

  function enqueue(id) {
    if (!pipeline.lane) {
      push('slow', id);
      return;
    }
    sorting.add(id);
    void pipeline
      .lane(pathsOf(id))
      .catch(() => 'slow')
      .then((lane) => {
        // Bu arada silindiyse kuyruğa girmez.
        if (sorting.delete(id)) push(lane, id);
      });
  }

  function push(lane, id) {
    lanes[lane].push(id);
    void pump(lane);
  }

  async function create(inputPdfPath, { title = null } = {}) {
    const id = randomUUID();
    await fs.mkdir(jobDir(id), { recursive: true });
    await moveFile(inputPdfPath, path.join(jobDir(id), 'input.pdf'));
    // Sürümsüz hatta (Calibre) önbellek yoktur.
    const key = pipeline.version
      ? [pipeline.version, await digest(pathsOf(id).input), title ?? ''].join('|')
      : null;
    const status = await writeStatus({
      id,
      status: 'queued',
      error: null,
      title,
      key,
      createdAt: now(),
    });
    const same = key && (await findReady(key));
    if (same) {
      try {
        await fs.copyFile(pathsOf(same.id).epub, pathsOf(id).epub);
        const ready = await patch(id, { status: 'ready', quality: same.quality });
        await fs.rm(pathsOf(id).input, { force: true });
        return ready;
      } catch (err) {
        // Kaynak iş o sırada temizlenmiş olabilir; normal yoldan çevrilir.
        log(`önbellek kullanılamadı: ${err.message}`);
      }
    }
    enqueue(id);
    return status;
  }

  async function findReady(key) {
    for (const id of await jobIds()) {
      const status = await readStored(id).catch(() => null);
      if (status?.status === 'ready' && status.key === key) return status;
    }
    return null;
  }

  async function pump(lane) {
    if (pumping[lane]) return;
    pumping[lane] = true;
    try {
      while (lanes[lane].length > 0) await runOne(lanes[lane].shift());
    } finally {
      pumping[lane] = false;
    }
  }

  async function runOne(id) {
    if (removed.has(id)) return;
    const paths = pathsOf(id);
    const abort = new AbortController();
    let settle;
    running.set(id, { abort, done: new Promise((resolve) => (settle = resolve)) });
    try {
      const { title } = await readStored(id);
      const result = await pipeline(paths, {
        title,
        signal: abort.signal,
        onStatus: async (status) => {
          progress.delete(id);
          await patch(id, { status, error: null });
        },
        onProgress: (page, total) => progress.set(id, { page, total }),
      });
      await patch(id, {
        status: 'ready',
        error: null,
        quality: { reviewPages: 0, ...result?.quality },
      });
      // Kaynak PDF ve ara dosyalar artık gerekmez.
      await fs.rm(paths.input, { force: true });
      await fs.rm(paths.ocr, { force: true });
      await fs.rm(path.join(paths.dir, 'pages'), { recursive: true, force: true });
    } catch (err) {
      if (!removed.has(id)) {
        log(`iş ${id}: ${err.message}${err.detail ? ` | ${err.detail}` : ''}`);
        await patch(id, {
          status: 'failed',
          error:
            err.name === 'PipelineError'
              ? err.message
              : 'Dönüştürme sırasında beklenmeyen bir hata oluştu.',
        }).catch(() => {});
      }
    } finally {
      progress.delete(id);
      running.delete(id);
      settle();
    }
  }

  /** İşi durdurur ve dosyalarını siler. İş yoksa `false`. */
  async function remove(id) {
    try {
      await readStored(id);
    } catch {
      return false;
    }
    removed.add(id);
    sorting.delete(id);
    for (const lane of Object.values(lanes)) {
      const at = lane.indexOf(id);
      if (at >= 0) lane.splice(at, 1);
    }
    const active = running.get(id);
    active?.abort.abort();
    await active?.done;
    await fs.rm(jobDir(id), { recursive: true, force: true, maxRetries: 3 });
    removed.delete(id);
    return true;
  }

  async function jobIds() {
    const entries = await fs.readdir(root).catch(() => []);
    return entries.filter((name) => ID_RE.test(name));
  }

  async function recover() {
    await fs.mkdir(root, { recursive: true });
    const waiting = [];
    for (const id of await jobIds()) {
      try {
        const status = await readStored(id);
        if (ACTIVE.has(status.status)) waiting.push(status);
      } catch {
        // Bozuk klasör atlanır.
      }
    }
    waiting.sort((a, b) => a.createdAt - b.createdAt);
    for (const status of waiting) {
      await writeStatus({ ...status, status: 'queued', error: null });
      enqueue(status.id);
    }
  }

  async function cleanup() {
    for (const id of await jobIds()) {
      try {
        const status = await readStored(id);
        if (!ACTIVE.has(status.status) && now() - status.updatedAt > ttlMs) {
          await fs.rm(jobDir(id), { recursive: true, force: true });
        }
      } catch {
        // Yok say.
      }
    }
  }

  /** Bekleyen ve çalışan iş sayısı. */
  function load() {
    return lanes.fast.length + lanes.slow.length + sorting.size + running.size;
  }

  return {
    create,
    readStatus,
    remove,
    recover,
    cleanup,
    epubPath: (id) => path.join(jobDir(id), 'out.epub'),
    idle: () => load() === 0 && !pumping.fast && !pumping.slow,
    load,
    isActive: (id) =>
      running.has(id) || sorting.has(id) || Object.values(lanes).some((l) => l.includes(id)),
  };
}
