import type { Bindings } from '../env';
import { CASE_TYPES, type CaseType } from '../schemas/triage';
import {
  BDLAWS_ACT_PRINT_URL_RE,
  MAX_CITATIONS,
  StatuteCitationSchema,
  type StatuteCitation,
} from '../schemas/citation';

/** One validated row of `get_statutes_for_case_type` (metadata only —
 *  the catalog carries NO statutory body text; licensing guard PR #83). */
export interface StatuteRow {
  act_id: number;
  title: string;
  year: number;
  language: string;
  needs_2026_review: boolean;
  amendment_note_en: string | null;
  amendment_note_bn: string | null;
  note_en: string | null;
  note_bn: string | null;
  source_url: string;
  source_attribution: string;
}

export interface StatuteFetchConfig {
  supabaseUrl?: string;
  anonKey?: string;
  userJwt?: string;
  caseType: string;
  limit?: number;
  fetchImpl?: typeof fetch;
}

const RPC_TIMEOUT_MS = 2500;
const DEFAULT_LIMIT = 6;

/** Prompt fragment instructing strict allowlist-only citation behaviour. */
export const CITATION_INSTRUCTIONS = `Citation rules:
- "cited_act_ids" must be an array of at most ${MAX_CITATIONS} act_id integers copied EXACTLY from the provided allowed_citations list.
- Never invent statute titles, section numbers, URLs or act ids that are absent from allowed_citations.
- When referencing an allowed act whose needs_2026_review is true, briefly mention verifying the latest consolidated text on bdlaws.minlaw.gov.bd.
- If allowed_citations is empty or absent, omit cited_act_ids entirely.`;

function strOrNull(value: unknown): string | null {
  return typeof value === 'string' && value.trim() !== '' ? value : null;
}

/** Strict whitelist validation of one RPC row. A row failing ANY check is
 *  rejected outright (fail-closed); forged/non-bdlaws URLs never pass. */
export function isValidStatuteRow(value: unknown): value is StatuteRow {
  if (!value || typeof value !== 'object' || Array.isArray(value)) return false;
  const r = value as Record<string, unknown>;
  if (typeof r['act_id'] !== 'number' || !Number.isInteger(r['act_id'])) return false;
  if ((r['act_id'] as number) <= 0) return false;
  if (typeof r['title'] !== 'string' || r['title'].trim().length < 2) return false;
  if (typeof r['year'] !== 'number' || !Number.isInteger(r['year'])) return false;
  if (typeof r['language'] !== 'string') return false;
  if (!['en', 'bn', 'mixed'].includes(r['language'] as string)) return false;
  if (typeof r['needs_2026_review'] !== 'boolean') return false;
  for (const key of ['amendment_note_en', 'amendment_note_bn', 'note_en', 'note_bn']) {
    const v = r[key];
    if (!(v === null || v === undefined || typeof v === 'string')) return false;
  }
  const url = r['source_url'];
  if (typeof url !== 'string' || !BDLAWS_ACT_PRINT_URL_RE.test(url)) return false;
  // The URL must point at THIS row's act id (no cross-row swaps).
  if (!url.endsWith(`/act-print-${r['act_id'] as number}.html`)) return false;
  if (typeof r['source_attribution'] !== 'string') return false;
  return true;
}

function toRow(value: unknown): StatuteRow {
  const r = value as Record<string, unknown>;
  return {
    act_id: r['act_id'] as number,
    title: (r['title'] as string).trim(),
    year: r['year'] as number,
    language: r['language'] as string,
    needs_2026_review: r['needs_2026_review'] as boolean,
    amendment_note_en: strOrNull(r['amendment_note_en']),
    amendment_note_bn: strOrNull(r['amendment_note_bn']),
    note_en: strOrNull(r['note_en']),
    note_bn: strOrNull(r['note_bn']),
    source_url: r['source_url'] as string,
    source_attribution: r['source_attribution'] as string,
  };
}

function toCitation(row: StatuteRow): StatuteCitation | null {
  const parsed = StatuteCitationSchema.safeParse({
    act_id: row.act_id,
    title: row.title,
    year: row.year,
    source_url: row.source_url,
    needs_2026_review: row.needs_2026_review,
    amendment_note_en: row.amendment_note_en,
    amendment_note_bn: row.amendment_note_bn,
    note_en: row.note_en,
    note_bn: row.note_bn,
  });
  return parsed.success ? parsed.data : null;
}

/** Fetch curated statutes for one case type. EVERY failure mode (missing
 *  config, HTTP error, timeout, malformed JSON) logs a sanitized non-PII
 *  event and returns [] so triage/summarize still succeed. Never throws,
 *  never logs JWTs/bodies; no service-role key is involved — the caller's
 *  own Supabase user JWT is forwarded as both apikey context and bearer. */
export async function fetchStatutes(config: StatuteFetchConfig): Promise<StatuteRow[]> {
  const caseType = (config.caseType ?? '').trim();
  if (!CASE_TYPES.includes(caseType as CaseType)) return [];
  const { supabaseUrl, anonKey, userJwt } = config;
  if (!supabaseUrl || !anonKey || !userJwt) {
    console.warn('statute_fetch_skipped', { reason: 'missing_config' });
    return [];
  }
  const limit = Math.min(Math.max(config.limit ?? DEFAULT_LIMIT, 1), 15);
  const fetchImpl = config.fetchImpl ?? ((input, init) => fetch(input, init));
  try {
    const response = await fetchImpl(
      `${supabaseUrl.replace(/\/+$/, '')}/rest/v1/rpc/get_statutes_for_case_type`,
      {
        method: 'POST',
        headers: {
          'content-type': 'application/json',
          apikey: anonKey,
          authorization: `Bearer ${userJwt}`,
        },
        body: JSON.stringify({ p_case_type: caseType, p_limit: limit }),
        signal: AbortSignal.timeout(RPC_TIMEOUT_MS),
      },
    );
    if (!response.ok) {
      console.warn('statute_fetch_failed', { reason: 'http_error', status: response.status });
      return [];
    }
    const payload: unknown = await response.json();
    if (!Array.isArray(payload)) {
      console.warn('statute_fetch_failed', { reason: 'malformed_json' });
      return [];
    }
    const rows: StatuteRow[] = [];
    let rejected = 0;
    for (const item of payload) {
      if (rows.length >= limit) break;
      if (isValidStatuteRow(item)) rows.push(toRow(item));
      else rejected += 1;
    }
    if (rejected > 0) {
      console.warn('statute_rows_rejected', { rejected });
    }
    return rows;
  } catch (err) {
    const reason = err instanceof Error ? err.name : 'unknown_error';
    console.warn('statute_fetch_failed', { reason });
    return [];
  }
}

/** Build the per-request fetcher closure from env bindings + the caller's
 *  Authorization header (requireAuth already validated it upstream). */
export function statuteFetcherFromRequest(
  env: Bindings,
  authorizationHeader: string | undefined,
): (caseType: CaseType) => Promise<StatuteRow[]> {
  const bearer = /^Bearer\s+(\S+)$/i.exec(authorizationHeader ?? '');
  const userJwt = bearer?.[1] ?? '';
  return (caseType: CaseType) =>
    fetchStatutes({
      supabaseUrl: env.SUPABASE_URL,
      anonKey: env.SUPABASE_ANON_KEY,
      userJwt,
      caseType,
    });
}

/** Anti-hallucination resolver: model-provided ids map back onto the exact
 *  server-fetched rows; model-supplied titles/URLs are discarded entirely.
 *  Drops unknown/non-integer/duplicate ids and caps at MAX_CITATIONS. */
export function resolveCitations(
  citedActIds: unknown,
  rows: StatuteRow[],
  max: number = MAX_CITATIONS,
): StatuteCitation[] {
  if (!Array.isArray(citedActIds) || rows.length === 0) return [];
  const byId = new Map<number, StatuteRow>();
  for (const row of rows) byId.set(row.act_id, row);
  const seen = new Set<number>();
  const out: StatuteCitation[] = [];
  for (const id of citedActIds) {
    if (typeof id !== 'number' || !Number.isInteger(id)) continue;
    if (seen.has(id)) continue;
    const row = byId.get(id);
    if (!row) continue;
    const citation = toCitation(row);
    if (!citation) continue;
    seen.add(id);
    out.push(citation);
    if (out.length >= Math.min(max, MAX_CITATIONS)) break;
  }
  return out;
}

/** Top-ranked rows straight from the RPC order (rank asc, year desc). */
export function topRankedCitations(rows: StatuteRow[], n = 3): StatuteCitation[] {
  const out: StatuteCitation[] = [];
  for (const row of rows) {
    const citation = toCitation(row);
    if (citation) out.push(citation);
    if (out.length >= n) break;
  }
  return out;
}

/** Compact prompt metadata block (no notes truncation games — fields are
 *  already capped by DB CHECKs). Returns undefined when nothing to ground. */
export function allowedCitationsPrompt(rows: StatuteRow[]): unknown {
  if (rows.length === 0) return undefined;
  return rows.map((r) => ({
    act_id: r.act_id,
    title: r.title,
    year: r.year,
    note_en: r.note_en,
    note_bn: r.note_bn,
    needs_2026_review: r.needs_2026_review,
    amendment_note_en: r.amendment_note_en,
    amendment_note_bn: r.amendment_note_bn,
  }));
}