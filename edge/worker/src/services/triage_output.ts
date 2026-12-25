import {
  ChecklistItemSchema,
  DISCLAIMER_TRIAGE,
  MAX_ACTIONS,
  TriageResponseSchema,
  filterChecklist,
  hasBannedPhrase,
  type CaseType,
  type ChecklistItem,
  type TriageResponseBody,
} from '../schemas/triage';
import { resolveCitations, type StatuteRow } from './statutes';

export type TriageFailure = 'timeout' | 'provider_error' | 'invalid_json' | 'schema_invalid';

export class TriageOutputError extends Error {
  constructor(readonly reason: TriageFailure) {
    super(reason);
  }
}

const strings = (value: unknown): string[] =>
  Array.isArray(value) ? value.filter((v): v is string => typeof v === 'string' && v.trim() !== '') : [];

function checklistOf(caseType: CaseType, value: unknown): ChecklistItem[] {
  const items = Array.isArray(value) ? value : [];
  const valid = items.flatMap((item) => {
    const parsed = ChecklistItemSchema.safeParse(item);
    return parsed.success ? [parsed.data] : [];
  });
  return filterChecklist(caseType, valid);
}

/**
 * Model JSON → validated response (TRD §7.2): invalid items dropped,
 * template membership enforced, caps applied, disclaimer injected, then the
 * whole body checked against TriageResponseSchema.
 *
 * PR #84: when `statuteRows` are supplied, model-returned `cited_act_ids`
 * are resolved STRICTLY against those server-fetched rows (titles/years/
 * URLs never come from model text); without rows, citations stay [].
 */
export function parseTriageOutput(
  raw: string,
  caseType: CaseType,
  model: string,
  promptVersion: string,
  statuteRows: StatuteRow[] = [],
): TriageResponseBody {
  let parsed: Record<string, unknown>;
  try {
    const value: unknown = JSON.parse(raw);
    if (!value || typeof value !== 'object' || Array.isArray(value)) throw new Error('not an object');
    parsed = value as Record<string, unknown>;
  } catch {
    throw new TriageOutputError('invalid_json');
  }

  const disclaimer = typeof parsed.disclaimer_bn === 'string' ? parsed.disclaimer_bn.trim() : '';
  // S6-3 hardening: tolerate case/whitespace variants of the urgency enum
  // (e.g. " HIGH "); unknown values still fail the schema and trigger the
  // stricter-prompt retry / template fallback.
  const urgency = typeof parsed.urgency === 'string' ? parsed.urgency.trim().toLowerCase() : parsed.urgency;
  const result = TriageResponseSchema.safeParse({
    case_type: caseType,
    urgency,
    overview_bn: parsed.overview_bn,
    actions_bn: strings(parsed.actions_bn).slice(0, MAX_ACTIONS),
    checklist: checklistOf(caseType, parsed.checklist),
    questions_to_ask_lawyer_bn: strings(parsed.questions_to_ask_lawyer_bn),
    disclaimer_bn: disclaimer || DISCLAIMER_TRIAGE,
    model,
    prompt_version: promptVersion,
    cached: false,
    fallback_used: false,
    citations: resolveCitations(parsed.cited_act_ids, statuteRows),
  });
  if (!result.success) throw new TriageOutputError('schema_invalid');
  return result.data;
}

export function containsBannedPhrase(body: TriageResponseBody): boolean {
  return [
    body.overview_bn,
    ...body.actions_bn,
    ...(body.questions_to_ask_lawyer_bn ?? []),
    ...body.checklist.flatMap((item) => [item.item_name_bn, item.reason_bn]),
  ].some(hasBannedPhrase);
}

/** Re-hydrates redaction placeholders in the free-text fields. */
export function restoreTriage(body: TriageResponseBody, restore: (text: string) => string): TriageResponseBody {
  return {
    ...body,
    overview_bn: restore(body.overview_bn),
    actions_bn: body.actions_bn.map(restore),
    questions_to_ask_lawyer_bn: (body.questions_to_ask_lawyer_bn ?? []).map(restore),
    checklist: body.checklist.map((item) => ({ ...item, reason_bn: restore(item.reason_bn) })),
  };
}
