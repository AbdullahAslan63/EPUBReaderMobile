/**
 * Adres başına yükleme sınırı. Uçlar herkese açık olduğundan tek bir
 * kaynağın kuyruğu doldurmasını engeller. Bellekte tutulur.
 */
export function createUploadLimiter({
  perHour = 60,
  maxActive = 20,
  now = () => Date.now(),
} = {}) {
  const HOUR = 60 * 60 * 1000;
  const seen = new Map();

  function entry(ip) {
    const cutoff = now() - HOUR;
    const known = seen.get(ip) ?? { times: [], jobs: [] };
    known.times = known.times.filter((time) => time > cutoff);
    return known;
  }

  return {
    /** İzin varsa `null`, yoksa kaç saniye bekleneceği. */
    check(ip, isActive) {
      const known = entry(ip);
      known.jobs = known.jobs.filter(isActive);
      if (known.jobs.length >= maxActive) return 60;
      if (known.times.length >= perHour) {
        return Math.ceil((known.times[0] + HOUR - now()) / 1000);
      }
      known.times.push(now());
      seen.set(ip, known);
      return null;
    },
    record(ip, jobId) {
      const known = entry(ip);
      known.jobs.push(jobId);
      seen.set(ip, known);
    },
    prune() {
      for (const ip of seen.keys()) {
        if (entry(ip).times.length === 0) seen.delete(ip);
      }
    },
  };
}
