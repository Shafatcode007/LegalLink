import { redactPii } from '../middleware/pii_redactor';

// Never matched by the phone/NID patterns, so leaves cannot merge.
const SEPARATOR = '\u0000';

export interface RedactedAnswers {
  answers: Record<string, unknown>;
  restore: (text: string) => string;
}

function collect(value: unknown, leaves: string[]): void {
  if (typeof value === 'string') leaves.push(value);
  else if (Array.isArray(value)) value.forEach((v) => collect(v, leaves));
  else if (value && typeof value === 'object') Object.values(value).forEach((v) => collect(v, leaves));
}

function rebuild(value: unknown, next: () => string): unknown {
  if (typeof value === 'string') return next();
  if (Array.isArray(value)) return value.map((v) => rebuild(v, next));
  if (value && typeof value === 'object') {
    return Object.fromEntries(Object.entries(value).map(([k, v]) => [k, rebuild(v, next)]));
  }
  return value;
}

/**
 * Redacts every string inside `answers` in one pass (one placeholder map),
 * leaving numbers, booleans and structure untouched (TRD §6.4 step 4).
 */
export function redactAnswers(answers: Record<string, unknown>, names: string[]): RedactedAnswers {
  const leaves: string[] = [];
  collect(answers, leaves);
  const { redacted, restore } = redactPii(leaves.join(SEPARATOR), names);
  const parts = redacted.split(SEPARATOR);
  let index = 0;
  return {
    answers: rebuild(answers, () => parts[index++] ?? '') as Record<string, unknown>,
    restore,
  };
}
