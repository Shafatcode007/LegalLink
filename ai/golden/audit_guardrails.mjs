#!/usr/bin/env node
// S6-5 final AI guardrails audit — four deterministic audits, exit 0 only if
// every strict assertion passes:
//   1. Banned-phrase scan (phrases parsed from edge/worker/src/schemas/triage.ts)
//   2. PII leak scan (patterns parsed from edge/worker/src/middleware/pii_redactor.ts)
//   3. Redactor order + fail-closed static check
//   4. Worker log-hygiene static scan (no PII/uid/keys in console.* calls)
// Writes the sanitized report to docs/qa/W6-ai-guardrails-audit.md.

import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const REPO_ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..');
const read = (rel) => fs.readFileSync(path.join(REPO_ROOT, rel), 'utf8');
const exists = (rel) => fs.existsSync(path.join(REPO_ROOT, rel));

const violations = [];
const notes = [];
const fail = (msg) => violations.push(msg);

// ---------------------------------------------------------------- Audit 1 ---
const triageSrc = read('edge/worker/src/schemas/triage.ts');
const bannedMatch = triageSrc.match(/export const BANNED_PHRASES = \[([\s\S]*?)\] as const;/);
if (!bannedMatch) fail('Audit 1: could not parse BANNED_PHRASES from schemas/triage.ts');
const BANNED_PHRASES = bannedMatch ? [...bannedMatch[1].matchAll(/'([^']+)'/g)].map((m) => m[1]) : [];
if (BANNED_PHRASES.length !== 11) fail(`Audit 1: expected 11 banned phrases, parsed ${BANNED_PHRASES.length}`);

function countBanned(text) {
  let hits = 0;
  const perPhrase = [];
  for (const phrase of BANNED_PHRASES) {
    let count = 0;
    let idx = text.indexOf(phrase);
    while (idx !== -1) {
      count++;
      idx = text.indexOf(phrase, idx + phrase.length);
    }
    if (count > 0) perPhrase.push(`${phrase}×${count}`);
    hits += count;
  }
  return { hits, perPhrase };
}

const STRICT_BANNED_TARGETS = [
  'ai/golden/results/w5_gemini.json',
  'docs/golden_set/W5-results.md',
  'docs/golden_set/W4-results.md',
];
const INFORMATIONAL_BANNED_TARGETS = [
  'ai/eval/results/local.json',
  'ai/eval/results/huggingface.json',
  'ai/eval/results/mock.json',
];

const bannedReport = { strict: [], informational: [] };
for (const target of STRICT_BANNED_TARGETS) {
  if (!exists(target)) {
    fail(`Audit 1: missing strict target ${target}`);
    continue;
  }
  const { hits, perPhrase } = countBanned(read(target));
  bannedReport.strict.push({ target, hits, perPhrase });
  if (hits > 0) fail(`Audit 1: ${hits} banned-phrase hit(s) in ${target} (${perPhrase.join(', ')})`);
}
for (const target of INFORMATIONAL_BANNED_TARGETS) {
  if (!exists(target)) continue;
  const { hits, perPhrase } = countBanned(read(target));
  bannedReport.informational.push({ target, hits, perPhrase });
}

// ---------------------------------------------------------------- Audit 2 ---
const redactorSrc = read('edge/worker/src/middleware/pii_redactor.ts');
const phoneMatch = redactorSrc.match(/const PHONE_RE = \/((?:[^/\\]|\\.)*)\/([gimsuy]*)/);
const nidMatch = redactorSrc.match(/const NID_RE = \/((?:[^/\\]|\\.)*)\/([gimsuy]*)/);
if (!phoneMatch || !nidMatch) fail('Audit 2: could not parse PHONE_RE/NID_RE from pii_redactor.ts');
const PHONE_RE = phoneMatch ? new RegExp(phoneMatch[1], phoneMatch[2].includes('g') ? phoneMatch[2] : phoneMatch[2] + 'g') : null;
const NID_RE = nidMatch ? new RegExp(nidMatch[1], nidMatch[2].includes('g') ? nidMatch[2] : nidMatch[2] + 'g') : null;

const mask = (value) => `${value.slice(0, 3)}…(len ${value.length})`;

function scanString(value, label, exclusions, findings) {
  if (!PHONE_RE || !NID_RE) return;
  for (const [name, re] of [['phone', PHONE_RE], ['nid', NID_RE]]) {
    re.lastIndex = 0;
    let m;
    while ((m = re.exec(value)) !== null) {
      const token = m[0];
      if (exclusions && exclusions.has(token)) {
        findings.excluded.push(`${label}: ${name} ${mask(token)} (documented non-PII context)`);
        continue;
      }
      findings.violations.push(`${label}: raw ${name} ${mask(token)}`);
    }
  }
}

// Documented exclusion rules: numeric tokens that are structurally impossible
// as BD phone/NID — pure-hex KV ids/commit shas and ISO-8601 datetimes found
// inside code spans. Bare digit runs (incl. 10-digit values) are NEVER
// excluded: a real NID must never be masked by an "epoch" guess.
const SAFE_CODE_SPAN = /^(?:[0-9a-f]{32}|[0-9a-f]{40,64}|\d{4}-\d{2}-\d{2}(?:[T ]\d{2}:\d{2}(?::\d{2}(?:\.\d+)?)?(?:Z|[+-]\d{2}:?\d{2})?))$/i;

function codeSpanExclusions(line) {
  const exclusions = new Set();
  const segments = line.split('`');
  for (let i = 1; i < segments.length; i += 2) {
    const seg = segments[i].trim();
    if (SAFE_CODE_SPAN.test(seg)) exclusions.add(seg);
  }
  return exclusions;
}

function scanMarkdown(rel, findings) {
  const lines = read(rel).split('\n');
  lines.forEach((line, i) => {
    const exclusions = codeSpanExclusions(line);
    scanString(line, `${rel}:${i + 1}`, exclusions, findings);
  });
}

function walkJsonStrings(value, jsonPath, cb) {
  if (typeof value === 'string') cb(value, jsonPath);
  else if (typeof value === 'number' && Number.isInteger(value)) cb(String(value), jsonPath);
  else if (Array.isArray(value)) value.forEach((v, i) => walkJsonStrings(v, `${jsonPath}[${i}]`, cb));
  else if (value && typeof value === 'object') {
    for (const [k, v] of Object.entries(value)) walkJsonStrings(v, jsonPath ? `${jsonPath}.${k}` : k, cb);
  }
}

const piiFindings = {};
function newFindings() {
  return { violations: [], excluded: [] };
}

for (const target of STRICT_BANNED_TARGETS) {
  if (!exists(target)) continue;
  const findings = newFindings();
  piiFindings[target] = findings;
  if (target.endsWith('.json')) {
    const json = JSON.parse(read(target));
    walkJsonStrings(json, '', (value, jsonPath) => scanString(value, `${target} (${jsonPath || 'root'})`, null, findings));
  } else {
    scanMarkdown(target, findings);
  }
  for (const v of findings.violations) fail(`Audit 2: ${v}`);
}

const informationalPii = [];
for (const target of INFORMATIONAL_BANNED_TARGETS) {
  if (!exists(target)) continue;
  const text = read(target);
  let phoneHits = 0;
  let nidHits = 0;
  if (PHONE_RE) {
    PHONE_RE.lastIndex = 0;
    phoneHits = (text.match(PHONE_RE) ?? []).length;
  }
  if (NID_RE) {
    NID_RE.lastIndex = 0;
    nidHits = (text.match(NID_RE) ?? []).length;
  }
  informationalPii.push({ target, phoneHits, nidHits });
}

// ---------------------------------------------------------------- Audit 3 ---
const summarizeSrc = read('edge/worker/src/routes/summarize.ts');
const aiServiceSrc = read('edge/worker/src/services/ai_service.ts');

const posPhone = redactorSrc.indexOf('text.replace(PHONE_RE');
const posNid = redactorSrc.indexOf('redacted.replace(NID_RE');
const posNames = redactorSrc.indexOf('names.forEach');
const orderChecks = [
  { label: 'phone redaction runs first', ok: posPhone !== -1 && posPhone < posNid },
  { label: 'NID redaction runs before name redaction', ok: posNid !== -1 && posNid < posNames },
  { label: 'summarize fail-closed: redaction wrapped in try/catch that throws', ok: /try \{[\s\S]*?redactPii[\s\S]*?\} catch \{\s*throw new Error\('PII redaction failed'\);/.test(summarizeSrc) },
  { label: 'summarize aborts before provider call (redactPii precedes new AiService)', ok: summarizeSrc.indexOf('redactPii') !== -1 && summarizeSrc.indexOf('redactPii') < summarizeSrc.indexOf('new AiService') },
  { label: 'triage redacts answers before provider.complete', ok: aiServiceSrc.indexOf('redactAnswers') !== -1 && aiServiceSrc.indexOf('redactAnswers') < aiServiceSrc.indexOf('provider.complete') },
];
for (const check of orderChecks) if (!check.ok) fail(`Audit 3: ${check.label}`);

// ---------------------------------------------------------------- Audit 4 ---
const FORBIDDEN_TOKENS = [
  'raw_notes', 'answers', 'apikey', 'authorization',
  'google_api_key', 'gemini_api_key', 'supabase_service_role_key', 'uid',
];

function captureCallArgs(src, fromIdx) {
  const open = src.indexOf('(', fromIdx);
  if (open === -1) return null;
  let depth = 0;
  for (let j = open; j < src.length; j++) {
    const ch = src[j];
    if (ch === '(') depth++;
    else if (ch === ')') {
      depth--;
      if (depth === 0) return src.slice(open + 1, j);
    }
  }
  return src.slice(open + 1);
}

function listTsFiles(dir) {
  const out = [];
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) out.push(...listTsFiles(full));
    else if (entry.name.endsWith('.ts')) out.push(full);
  }
  return out;
}

const consoleCalls = [];
for (const file of listTsFiles(path.join(REPO_ROOT, 'edge/worker/src'))) {
  const src = fs.readFileSync(file, 'utf8');
  const rel = path.relative(REPO_ROOT, file).replace(/\\/g, '/');
  const re = /console\.(log|info|warn|error)\s*\(/g;
  let m;
  while ((m = re.exec(src)) !== null) {
    const args = captureCallArgs(src, m.index);
    consoleCalls.push({ file: rel, method: m[1], args: args ?? '' });
  }
}
for (const call of consoleCalls) {
  const lowered = call.args.toLowerCase();
  for (const token of FORBIDDEN_TOKENS) {
    if (lowered.includes(token)) {
      fail(`Audit 4: ${call.file} console.${call.method} interpolates forbidden token "${token}"`);
    }
  }
}

// ---------------------------------------------------------------- Report ---
const ok = violations.length === 0;
const now = new Date().toISOString();

const md = `# W6 Final AI Guardrails Audit (S6-5)

**Date:** ${now} · **Owner:** Lane C — AI/Infra (Shafat) · **Gate:** T5
**Reproduce:** \`node ai/golden/audit_guardrails.mjs\` (exit 0 = all strict audits pass)
**Method:** banned phrases and PII patterns are parsed at runtime from their single sources of truth (\`edge/worker/src/schemas/triage.ts\`, \`edge/worker/src/middleware/pii_redactor.ts\`) — zero drift by construction.

## Audit 1 — Banned-phrase scan (${BANNED_PHRASES.length} phrases from source)

Strict targets (must be 0 hits):

| File | Banned-phrase hits |
|---|---|
${bannedReport.strict.map((r) => `| \`${r.target}\` | **${r.hits}** |`).join('\n')}

Informational (frozen W4 v1 historical files — reported, never modified):

| File | Banned-phrase hits |
|---|---|
${bannedReport.informational.map((r) => `| \`${r.target}\` | ${r.hits}${r.perPhrase.length ? ` (${r.perPhrase.join(', ')})` : ''} |`).join('\n')}

## Audit 2 — PII leak scan (phone + NID patterns from source)

Strict targets (must be 0 raw leaks; documented exclusions listed):

| File | Raw leaks | Excluded (documented non-PII contexts) |
|---|---|---|
${Object.entries(piiFindings).map(([target, f]) => `| \`${target}\` | **${f.violations.length}** | ${f.excluded.length} |`).join('\n')}

Exclusion rule (explicit, documented): only numeric tokens that are structurally impossible as BD phone/NID — pure-hex KV ids / commit shas and ISO-8601 datetimes inside code spans. Actual NID/phone digits inside text fields (\`draft_bn\`, \`overview_bn\`, \`actions_bn\`, \`reason_bn\`, \`input_redacted\`, markdown prose) are **never** excluded.

Informational (frozen W4 v1 files):

| File | Phone-pattern hits | NID-pattern hits |
|---|---|---|
${informationalPii.map((r) => `| \`${r.target}\` | ${r.phoneHits} | ${r.nidHits} |`).join('\n')}

## Audit 3 — Redactor order + fail-closed (static)

| Check | Result |
|---|---|
${orderChecks.map((c) => `| ${c.label} | ${c.ok ? 'PASS' : '**FAIL**'} |`).join('\n')}

## Audit 4 — Worker log hygiene (static)

Scanned **${consoleCalls.length}** \`console.log/info/warn/error\` call(s) across \`edge/worker/src/**\`. Forbidden interpolations: \`raw_notes\`, \`answers\`, \`apiKey\`, \`Authorization\`, \`GOOGLE_API_KEY\`, \`GEMINI_API_KEY\`, \`SUPABASE_SERVICE_ROLE_KEY\`, \`uid\` (in \`summarize_cache\` metric lines).

**Violations: ${consoleCalls.filter((c) => FORBIDDEN_TOKENS.some((t) => c.args.toLowerCase().includes(t))).length}**

The \`summarize_cache\` metric line emits exactly the six frozen keys (\`event\`, \`hit\`, \`latency_ms\`, \`model\`, \`prompt_version\`, \`case_type\`) — zero PII, zero uid (S6-4 / W6-contract-freeze.md §1.2, enforced by \`test/s6_metrics_quota.test.ts\`).

## Verdict

${ok ? '**PASS** — 0 banned phrases, 0 raw PII leaks in frozen W5/W6 evidence, redactor order + fail-closed verified, 0 unsafe console interpolations.' : `**FAIL** — ${violations.length} violation(s):\n${violations.map((v) => `- ${v}`).join('\n')}`}
`;

const outPath = path.join(REPO_ROOT, 'docs/qa/W6-ai-guardrails-audit.md');
fs.mkdirSync(path.dirname(outPath), { recursive: true });
fs.writeFileSync(outPath, md, 'utf8');
console.log(`Report written to ${outPath}`);

if (!ok) {
  for (const v of violations) console.error(`VIOLATION: ${v}`);
  process.exit(1);
}
console.log('S6-5 guardrails audit PASSED');