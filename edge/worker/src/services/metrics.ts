// S6-4 structured telemetry (W6-contract-freeze.md §1.2): one summarize_cache
// log line per request, in-memory hit-rate + daily counters (no KV write
// amplification), and deduplicated 80% quota alerts (TRD §12.2).
// Metric lines carry zero PII and zero uid — only the six frozen keys.

export interface SummarizeCacheLogInput {
  hit: boolean;
  latency_ms: number;
  model: string;
  prompt_version: string;
  case_type: string;
}

export interface MetricsSnapshot {
  day: string;
  summarize_total: number;
  summarize_hits: number;
  hit_rate: number;
  kv_writes_today: number;
  gemini_calls_today: number;
  fallbacks_today: number;
}

export interface QuotaThresholds {
  warnPct: number;
  geminiDailyQuota: number;
  kvDailyWriteQuota: number;
}

export interface QuotaEnvLike {
  QUOTA_WARN_PCT?: string;
  GEMINI_DAILY_QUOTA?: string;
  KV_DAILY_WRITE_QUOTA?: string;
}

const DEFAULT_WARN_PCT = 80;
const DEFAULT_GEMINI_DAILY_QUOTA = 1500;
const DEFAULT_KV_DAILY_WRITE_QUOTA = 1000;

interface MetricsState {
  day: string;
  summarizeTotal: number;
  summarizeHits: number;
  kvWrites: number;
  geminiCalls: number;
  fallbacks: number;
  alerted: Set<string>;
}

const utcDay = (now: number): string => new Date(now).toISOString().slice(0, 10);

function freshState(now: number): MetricsState {
  return {
    day: utcDay(now),
    summarizeTotal: 0,
    summarizeHits: 0,
    kvWrites: 0,
    geminiCalls: 0,
    fallbacks: 0,
    alerted: new Set(),
  };
}

let state: MetricsState = freshState(Date.now());

function ensureDay(now: number): void {
  if (utcDay(now) !== state.day) state = freshState(now);
}

export function logSummarizeCache(input: SummarizeCacheLogInput): void {
  console.log(
    JSON.stringify({
      event: 'summarize_cache',
      hit: input.hit,
      latency_ms: input.latency_ms,
      model: input.model,
      prompt_version: input.prompt_version,
      case_type: input.case_type,
    }),
  );
}

export function recordSummarizeOutcome(hit: boolean, now: number = Date.now()): void {
  ensureDay(now);
  state.summarizeTotal += 1;
  if (hit) state.summarizeHits += 1;
}

export function recordKvWrite(now: number = Date.now()): void {
  ensureDay(now);
  state.kvWrites += 1;
}

export function recordGeminiCall(now: number = Date.now()): void {
  ensureDay(now);
  state.geminiCalls += 1;
}

export function recordFallback(now: number = Date.now()): void {
  ensureDay(now);
  state.fallbacks += 1;
}

export function getHitRate(now: number = Date.now()): number {
  ensureDay(now);
  return state.summarizeTotal === 0 ? 0 : state.summarizeHits / state.summarizeTotal;
}

export function getMetricsSnapshot(now: number = Date.now()): MetricsSnapshot {
  ensureDay(now);
  return {
    day: state.day,
    summarize_total: state.summarizeTotal,
    summarize_hits: state.summarizeHits,
    hit_rate: state.summarizeTotal === 0 ? 0 : state.summarizeHits / state.summarizeTotal,
    kv_writes_today: state.kvWrites,
    gemini_calls_today: state.geminiCalls,
    fallbacks_today: state.fallbacks,
  };
}

function positiveOr(raw: string | undefined, fallback: number): number {
  const n = Number(raw);
  return Number.isFinite(n) && n > 0 ? n : fallback;
}

export function quotaThresholdsFrom(env: QuotaEnvLike | undefined): QuotaThresholds {
  return {
    warnPct: positiveOr(env?.QUOTA_WARN_PCT, DEFAULT_WARN_PCT),
    geminiDailyQuota: positiveOr(env?.GEMINI_DAILY_QUOTA, DEFAULT_GEMINI_DAILY_QUOTA),
    kvDailyWriteQuota: positiveOr(env?.KV_DAILY_WRITE_QUOTA, DEFAULT_KV_DAILY_WRITE_QUOTA),
  };
}

/** Emits at most one quota_alert per (resource, utc_day, threshold_pct). */
export function maybeAlertQuota(env: QuotaEnvLike | undefined, now: number = Date.now()): void {
  ensureDay(now);
  const thresholds = quotaThresholdsFrom(env);
  const checks = [
    { resource: 'summarize_kv', used: state.kvWrites, limit: thresholds.kvDailyWriteQuota },
    { resource: 'gemini_daily', used: state.geminiCalls, limit: thresholds.geminiDailyQuota },
  ];
  for (const check of checks) {
    if (check.limit <= 0) continue;
    const usagePct = (check.used / check.limit) * 100;
    if (usagePct < thresholds.warnPct) continue;
    const key = `${check.resource}|${state.day}|${thresholds.warnPct}`;
    if (state.alerted.has(key)) continue;
    state.alerted.add(key);
    console.log(
      JSON.stringify({
        event: 'quota_alert',
        severity: 'warning',
        resource: check.resource,
        used: check.used,
        limit: check.limit,
        usage_pct: Math.round(usagePct * 10) / 10,
        threshold_pct: thresholds.warnPct,
      }),
    );
  }
}

export function resetMetricsForTests(): void {
  state = freshState(Date.now());
}