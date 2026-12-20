export class RateLimiter {
  constructor({ limit, windowMs, now = () => Date.now() }) {
    this.limit = limit;
    this.windowMs = windowMs;
    this.now = now;
    this.hits = new Map();
  }

  allow(key) {
    const now = this.now();
    const cutoff = now - this.windowMs;
    const hits = (this.hits.get(key) ?? []).filter((t) => t > cutoff);
    if (hits.length >= this.limit) {
      this.hits.set(key, hits);
      return false;
    }
    hits.push(now);
    this.hits.set(key, hits);
    if (this.hits.size > 10_000) {
      for (const [k, v] of this.hits) if (!v.some((t) => t > cutoff)) this.hits.delete(k);
    }
    return true;
  }
}
