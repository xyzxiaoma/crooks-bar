export interface RateLimitRule {
  windowMs: number;
  max: number;
}

export interface RateLimitCheck {
  allowed: boolean;
  remaining: number;
  retryAfterSec: number;
}

interface BucketEntry {
  count: number;
  resetAtMs: number;
}

/**
 * Lightweight zero-dependency fixed-window rate limiter keyed by bucket + IP.
 * Automatically prunes expired buckets on an unref'd interval so memory stays bounded.
 */
export class InMemoryRateLimiter {
  private readonly enabled: boolean;
  private readonly buckets = new Map<string, BucketEntry>();
  private readonly maxTrackedKeys: number;
  private pruneTimer: ReturnType<typeof setInterval> | null = null;

  constructor(options: { enabled?: boolean; pruneIntervalMs?: number; maxTrackedKeys?: number } = {}) {
    this.enabled = options.enabled ?? true;
    this.maxTrackedKeys = options.maxTrackedKeys ?? 50_000;
    const pruneIntervalMs = options.pruneIntervalMs ?? 60_000;
    if (this.enabled && pruneIntervalMs > 0) {
      this.pruneTimer = setInterval(() => {
        this.prune();
      }, pruneIntervalMs);
      this.pruneTimer.unref();
    }
  }

  consume(bucket: string, key: string, rule: RateLimitRule, nowMs = Date.now()): RateLimitCheck {
    if (!this.enabled || rule.max <= 0 || rule.windowMs <= 0) {
      return { allowed: true, remaining: rule.max, retryAfterSec: 0 };
    }

    const compositeKey = `${bucket}:${key}`;
    let entry = this.buckets.get(compositeKey);
    if (!entry || entry.resetAtMs <= nowMs) {
      // Bound map growth under distributed IP floods.
      if (this.buckets.size >= this.maxTrackedKeys) {
        this.prune(nowMs);
        if (this.buckets.size >= this.maxTrackedKeys) {
          const firstKey = this.buckets.keys().next().value;
          if (firstKey !== undefined) {
            this.buckets.delete(firstKey);
          }
        }
      }
      entry = { count: 1, resetAtMs: nowMs + rule.windowMs };
      this.buckets.set(compositeKey, entry);
      return {
        allowed: true,
        remaining: Math.max(0, rule.max - 1),
        retryAfterSec: 0,
      };
    }

    if (entry.count >= rule.max) {
      const retryAfterSec = Math.max(1, Math.ceil((entry.resetAtMs - nowMs) / 1000));
      return {
        allowed: false,
        remaining: 0,
        retryAfterSec,
      };
    }

    entry.count += 1;
    return {
      allowed: true,
      remaining: Math.max(0, rule.max - entry.count),
      retryAfterSec: 0,
    };
  }

  prune(nowMs = Date.now()): number {
    let removed = 0;
    for (const [k, entry] of this.buckets.entries()) {
      if (entry.resetAtMs <= nowMs) {
        this.buckets.delete(k);
        removed += 1;
      }
    }
    return removed;
  }

  close(): void {
    if (this.pruneTimer) {
      clearInterval(this.pruneTimer);
      this.pruneTimer = null;
    }
    this.buckets.clear();
  }
}
