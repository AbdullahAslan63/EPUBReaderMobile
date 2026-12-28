import { PipelineError, run } from './run.js';

const HOUR = 60 * 60 * 1000;

/** ocrmypdf çıkış kodları → kullanıcı mesajı. */
const OCR_ERRORS = {
  2: 'PDF okunamadı. Dosya bozuk olabilir.',
  8: 'PDF parola korumalı. Parolayı kaldırıp yeniden deneyin.',
};

/** Eski hat: ocrmypdf + Calibre. */
export function createPipeline({
  langs = 'tur+eng',
  ocrmypdf = 'ocrmypdf',
  ebookConvert = 'ebook-convert',
  timeoutMs = 3 * HOUR,
} = {}) {
  return async function pipeline(paths, { onStatus, signal, title }) {
    const step = async (command, args, message, messages = {}) => {
      const { code, stderr } = await run(command, args, { timeoutMs, signal });
      if (code === 0) return;
      throw new PipelineError(messages[code] ?? message, {
        detail: `${command} çıkış kodu ${code}. ${stderr}`,
      });
    };
    await onStatus('ocr');
    await step(
      ocrmypdf,
      ['--skip-text', '-l', langs, '--output-type', 'pdf', paths.input, paths.ocr],
      'PDF’teki metin okunamadı.',
      OCR_ERRORS,
    );
    await onStatus('converting');
    await step(
      ebookConvert,
      [paths.ocr, paths.epub, ...(title ? ['--title', title] : [])],
      'EPUB oluşturulamadı.',
    );
  };
}
