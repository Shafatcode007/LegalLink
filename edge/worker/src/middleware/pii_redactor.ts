export interface RedactionResult {
  redacted: string;
  restore: (text: string) => string;
}

const UUID_RE = /[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}/g;
const PHONE_RE = /(?:\+?8801\d{9}|01[3-9]\d{8})/g;
const NID_RE = /\b\d{10,}\b/g;
const UUID_SLOT_RE = /\u0001(\d+)\u0001/g;

function escapeRegExp(value: string): string {
  return value.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
}

/**
 * Redacts Bangladeshi phone numbers, NIDs, and caller-supplied names before any
 * external model call, keeping an ordered placeholder map for re-hydration.
 * Full UUIDs are slot-protected first so their digit groups never look like
 * NIDs, while hyphen-labelled runs such as NID-1234567890123 still redact.
 */
export function redactPii(text: string, names: string[] = []): RedactionResult {
  const buckets = new Map<string, string[]>();

  const remember = (token: string, original: string): void => {
    const existing = buckets.get(token);
    if (existing) existing.push(original);
    else buckets.set(token, [original]);
  };

  const uuids: string[] = [];
  let redacted = text.replace(PHONE_RE, (match) => {
    remember('[PHONE]', match);
    return '[PHONE]';
  });

  redacted = redacted.replace(UUID_RE, (match) => {
    uuids.push(match);
    return `\u0001${uuids.length - 1}\u0001`;
  });

  redacted = redacted.replace(NID_RE, (match) => {
    remember('[NID]', match);
    return '[NID]';
  });

  names.forEach((name, index) => {
    if (!name) return;
    const token = `[NAME_${index + 1}]`;
    const pattern = new RegExp(escapeRegExp(name), 'g');
    redacted = redacted.replace(pattern, () => {
      remember(token, name);
      return token;
    });
  });

  redacted = redacted.replace(UUID_SLOT_RE, (_slot, index: string) => uuids[Number(index)] ?? '');

  const restore = (value: string): string => {
    let output = value;
    for (const [token, originals] of buckets) {
      const pattern = new RegExp(escapeRegExp(token), 'g');
      let cursor = 0;
      output = output.replace(pattern, () => originals[cursor++] ?? token);
    }
    return output;
  };

  return { redacted, restore };
}
