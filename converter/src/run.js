import { spawn } from 'node:child_process';

/** Kullanıcıya gösterilebilecek Türkçe hata; ayrıntı yalnızca günlüğe yazılır. */
export class PipelineError extends Error {
  constructor(message, { detail = '', cause } = {}) {
    super(message, { cause });
    this.name = 'PipelineError';
    this.detail = detail;
  }
}

/** Süreci çocuklarıyla birlikte sonlandırır (ocrmypdf birçok tesseract açar). */
function killTree(child) {
  if (child.pid === undefined) return;
  if (process.platform === 'win32') {
    spawn('taskkill', ['/pid', String(child.pid), '/T', '/F'], {
      stdio: 'ignore',
    }).on('error', () => child.kill());
    return;
  }
  try {
    process.kill(-child.pid, 'SIGKILL');
  } catch {
    child.kill('SIGKILL');
  }
}

/**
 * Komutu çalıştırır ve çıkış kodunu döndürür.
 *
 * stdout ya satır satır okunur ya da hiç bağlanmaz: okunmayan bir boru
 * dolunca süreç sonsuza dek bekler ve bütün kuyruğu durdurur.
 */
export function run(command, args, { timeoutMs, signal, onLine, env } = {}) {
  return new Promise((resolve, reject) => {
    if (signal?.aborted) {
      reject(new PipelineError('İş iptal edildi.'));
      return;
    }
    const child = spawn(command, args, {
      stdio: ['ignore', onLine ? 'pipe' : 'ignore', 'pipe'],
      detached: process.platform !== 'win32',
      env: env ? { ...process.env, ...env } : process.env,
    });
    let stderr = '';
    let stopped = null;
    const stop = (error) => {
      if (stopped) return;
      stopped = error;
      killTree(child);
    };
    const timer = timeoutMs
      ? setTimeout(
          () => stop(new PipelineError('Dönüştürme çok uzun sürdü ve durduruldu.')),
          timeoutMs,
        )
      : null;
    const onAbort = () => stop(new PipelineError('İş iptal edildi.'));
    signal?.addEventListener('abort', onAbort, { once: true });

    child.stderr.setEncoding('utf8');
    child.stderr.on('data', (chunk) => {
      stderr = (stderr + chunk).slice(-4000);
    });
    if (onLine) {
      let rest = '';
      child.stdout.setEncoding('utf8');
      child.stdout.on('data', (chunk) => {
        const lines = (rest + chunk).split('\n');
        rest = lines.pop().slice(-65536);
        for (const line of lines) onLine(line);
      });
    }
    const finish = (action) => {
      clearTimeout(timer);
      signal?.removeEventListener('abort', onAbort);
      action();
    };
    child.on('error', (cause) => {
      finish(() =>
        reject(
          new PipelineError('Dönüştürme aracı başlatılamadı.', {
            detail: `${command}: ${cause.message}`,
            cause,
          }),
        ),
      );
    });
    child.on('close', (code) => {
      finish(() => (stopped ? reject(stopped) : resolve({ code, stderr: stderr.trim() })));
    });
  });
}
