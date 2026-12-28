import assert from 'node:assert/strict';
import test from 'node:test';
import { run } from '../src/run.js';

const node = process.execPath;

test('çok çıktı veren süreç kilitlenmez', async () => {
  const script = "process.stdout.write('x'.repeat(4 * 1024 * 1024))";
  const { code } = await run(node, ['-e', script], { timeoutMs: 15_000 });
  assert.equal(code, 0);
});

test('çok hata yazan süreç kilitlenmez, sonu saklanır', async () => {
  const script = "process.stderr.write('x'.repeat(4 * 1024 * 1024) + 'SON')";
  const { code, stderr } = await run(node, ['-e', script], { timeoutMs: 15_000 });
  assert.equal(code, 0);
  assert.ok(stderr.endsWith('SON'));
  assert.ok(stderr.length <= 4000);
});

test('satırlar parçalanmadan gelir', async () => {
  const lines = [];
  await run(node, ['-e', "for (let i = 0; i < 5000; i++) console.log('ığüş' + i)"], {
    onLine: (line) => lines.push(line),
    timeoutMs: 15_000,
  });
  assert.equal(lines.length, 5000);
  assert.equal(lines[4999], 'ığüş4999');
});

test('süre dolunca süreç ağacı sonlanır', async () => {
  // Çocuk da stderr'i açık tutar: yalnızca ebeveyn ölürse "close" gelmez.
  const script = `
    require('child_process').spawn(process.execPath,
      ['-e', 'setInterval(() => {}, 1000)'], { stdio: 'inherit' });
    setInterval(() => {}, 1000);`;
  const started = Date.now();
  await assert.rejects(run(node, ['-e', script], { timeoutMs: 700 }), /çok uzun/);
  assert.ok(Date.now() - started < 10_000);
});

test('iptal çalışan süreci durdurur', async () => {
  const abort = new AbortController();
  setTimeout(() => abort.abort(), 200);
  await assert.rejects(
    run(node, ['-e', 'setInterval(() => {}, 1000)'], { signal: abort.signal }),
    /iptal/,
  );
});

test('olmayan komut Türkçe hata verir', async () => {
  await assert.rejects(run('boyle-bir-komut-yok', []), /başlatılamadı/);
});
