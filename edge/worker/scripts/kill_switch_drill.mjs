#!/usr/bin/env node
// S6-3 live kill-switch drill: runs the Worker locally with NO Gemini
// provider key (the blank-key kill-switch condition) and an in-memory drill
// JWKS, then proves:
//   1. GET /v1/ai/health → reachable: false within the 2000 ms budget
//   2. POST /v1/ai/triage → HTTP 200, model "template", fallback_used: true
//   3. POST /v1/ai/summarize → HTTP 200, model "template", fallback_used: true,
//      cached: false, and fallbacks are never written to the KV cache
// Writes a sanitized transcript (zero secrets/JWTs/PII) to
// docs/evidence/W6-S6-3-kill-switch-drill.md. Exit 0 only if all hold.

import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { createDrillIdentity, startDrillWorker } from './drill_worker.mjs';

const REPO_ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..', '..');
const PORT = 8899;
const EVIDENCE_PATH = path.join(REPO_ROOT, 'docs', 'evidence', 'W6-S6-3-kill-switch-drill.md');

const TRIAGE_BODY = { case_type: 'bail', answers: { arrested: 'হ্যাঁ', fir_copy: 'নেই' } };
const SUMMARY_BODY = {
  raw_notes:
    'আজকের শুনানিতে জামিনের আবেদন দাখিল করা হয়েছে। বিপক্ষ সময় চেয়েছে। পরবর্তী শুনানির তারিখ নির্ধারিত হয়নি।',
  case_type: 'bail',
  language: 'bn',
};

const TRIAGE_KEYS = [
  'case_type', 'urgency', 'overview_bn', 'actions_bn', 'checklist',
  'questions_to_ask_lawyer_bn', 'disclaimer_bn', 'model', 'prompt_version',
  'cached', 'fallback_used',
];
const SUMMARY_KEYS = ['draft_bn', 'model', 'prompt_version', 'tokens', 'fallback_used', 'disclaimer_bn', 'cached'];

const failures = [];
function check(label, condition, detail = '') {
  if (condition) {
    console.log(`  PASS  ${label}`);
  } else {
    console.log(`  FAIL  ${label}${detail ? ` — ${detail}` : ''}`);
    failures.push(label);
  }
}

const sortedKeys = (obj) => Object.keys(obj).sort();

async function postJson(base, route, body, jwt) {
  const start = Date.now();
  const res = await fetch(`${base}${route}`, {
    method: 'POST',
    headers: { 'content-type': 'application/json', authorization: `Bearer ${jwt}` },
    body: JSON.stringify(body),
  });
  const json = await res.json();
  return { status: res.status, ms: Date.now() - start, body: json };
}

async function main() {
  console.log('S6-3 kill-switch drill — starting local Worker with blank provider keys...');
  const identity = await createDrillIdentity();
  const worker = await startDrillWorker({ port: PORT, jwks: identity.jwks });
  const jwt = await identity.jwt('drill-client-1');
  const rows = [];

  try {
    console.log(`Worker ready at ${worker.base}`);

    const hStart = Date.now();
    const hRes = await fetch(`${worker.base}/v1/ai/health`);
    const health = await hRes.json();
    const hMs = Date.now() - hStart;
    rows.push({
      endpoint: 'GET /v1/ai/health',
      status: hRes.status,
      ms: hMs,
      detail: `provider=${health.provider} reachable=${health.reachable} latency_ms=${health.latency_ms}`,
    });
    check('health HTTP 200', hRes.status === 200);
    check('health provider is "gemini"', health.provider === 'gemini');
    check('health reachable === false (kill-switch)', health.reachable === false);
    check('health latency_ms < 2000', health.latency_ms < 2000, `latency_ms=${health.latency_ms}`);

    const triage = await postJson(worker.base, '/v1/ai/triage', TRIAGE_BODY, jwt);
    rows.push({
      endpoint: 'POST /v1/ai/triage',
      status: triage.status,
      ms: triage.ms,
      detail: `model=${triage.body.model} fallback_used=${triage.body.fallback_used} keys=${sortedKeys(triage.body).length}`,
    });
    check('triage HTTP 200 (never 5xx/429)', triage.status === 200, `status=${triage.status}`);
    check('triage exact frozen key set', JSON.stringify(sortedKeys(triage.body)) === JSON.stringify([...TRIAGE_KEYS].sort()));
    check('triage model === "template"', triage.body.model === 'template');
    check('triage fallback_used === true', triage.body.fallback_used === true);
    check('triage disclaimer_bn canonical + non-empty', typeof triage.body.disclaimer_bn === 'string' && triage.body.disclaimer_bn.length > 0);
    check('triage bail checklist has 3 template items', Array.isArray(triage.body.checklist) && triage.body.checklist.length === 3);

    const summary = await postJson(worker.base, '/v1/ai/summarize', SUMMARY_BODY, jwt);
    rows.push({
      endpoint: 'POST /v1/ai/summarize',
      status: summary.status,
      ms: summary.ms,
      detail: `model=${summary.body.model} fallback_used=${summary.body.fallback_used} cached=${summary.body.cached}`,
    });
    check('summarize HTTP 200 (never 5xx/429)', summary.status === 200, `status=${summary.status}`);
    check('summarize exact frozen key set', JSON.stringify(sortedKeys(summary.body)) === JSON.stringify([...SUMMARY_KEYS].sort()));
    check('summarize model === "template"', summary.body.model === 'template');
    check('summarize fallback_used === true', summary.body.fallback_used === true);
    check('summarize cached === false', summary.body.cached === false);
    check('summarize disclaimer_bn canonical + non-empty', typeof summary.body.disclaimer_bn === 'string' && summary.body.disclaimer_bn.length > 0);
    check('summarize tokens === 0 on template', summary.body.tokens === 0);

    const repeat = await postJson(worker.base, '/v1/ai/summarize', SUMMARY_BODY, jwt);
    check('repeat identical request still template + cached: false (fallbacks never cached)', repeat.status === 200 && repeat.body.model === 'template' && repeat.body.cached === false);
    rows.push({
      endpoint: 'POST /v1/ai/summarize (repeat)',
      status: repeat.status,
      ms: repeat.ms,
      detail: `model=${repeat.body.model} cached=${repeat.body.cached}`,
    });
  } finally {
    await worker.stop();
    console.log('Local Worker stopped.');
  }

  const now = new Date().toISOString();
  const ok = failures.length === 0;
  const md = `# W6 S6-3 — AI Kill-Switch Drill (Gemini Down)

**Date:** ${now} · **Owner:** Lane C — AI/Infra (Shafat) · **Task:** S6-3 / gate T4
**Environment:** local \`wrangler dev\` (workerd, port ${PORT}); provider keys overridden to **blank** via \`--var GOOGLE_API_KEY:\` / \`--var GEMINI_API_KEY:\` CLI flags (the pre-existing git-ignored \`.dev.vars\` is never read, modified, or deleted by the harness); drill JWKS + ES256 keypair generated strictly in memory per run (zero secrets committed, zero secrets in this transcript).

## Procedure (reproducible)

\`\`\`sh
cd edge/worker
node scripts/kill_switch_drill.mjs
# internally runs:
#   node node_modules/wrangler/bin/wrangler.js dev --port ${PORT} --ip 127.0.0.1
#     --var SUPABASE_URL:https://drill.local.supabase.co
#     --var SUPABASE_JWKS:<in-memory drill JWKS>
#     --var GOOGLE_API_KEY:
#     --var GEMINI_API_KEY:
# probes GET /v1/ai/health, POST /v1/ai/triage, POST /v1/ai/summarize (×2)
\`\`\`

## Results

| Endpoint | HTTP | Latency (ms) | Observed |
|---|---|---|---|
${rows.map((r) => `| \`${r.endpoint}\` | ${r.status} | ${r.ms} | ${r.detail} |`).join('\n')}

## Assertions

${failures.length === 0 ? 'All drill assertions PASSED.' : `FAILED: ${failures.join('; ')}`}

1. \`GET /v1/ai/health\` → \`{ provider: "gemini", reachable: false, latency_ms < 2000 }\` — provider-down is reported, never guessed.
2. \`POST /v1/ai/triage\` → HTTP **200**, exact 11-key frozen schema, \`model: "template"\`, \`fallback_used: true\`, canonical \`disclaimer_bn\`, bail checklist = 3 template items. Zero unhandled 429/5xx.
3. \`POST /v1/ai/summarize\` → HTTP **200**, exact 7-key frozen schema, \`model: "template"\`, \`fallback_used: true\`, \`cached: false\`, \`tokens: 0\`, canonical \`disclaimer_bn\`.
4. Identical repeat request → still \`model: "template"\` + \`cached: false\`: **fallbacks are never written to the KV cache** (S5-6 rule holds under kill-switch).

## Conclusion

${ok ? 'PASS — with Gemini unreachable the Worker degrades to the deterministic template on every AI route; the core flow never crashes and never blocks (TRD P5 / PRD §8.2).' : 'FAIL — see assertions above; do not sign off S6-3 until green.'}

*Sanitized transcript: no API keys, JWTs, JWKS material, or user PII recorded. Request bodies used synthetic Bangla drill text only.*
`;

  fs.mkdirSync(path.dirname(EVIDENCE_PATH), { recursive: true });
  fs.writeFileSync(EVIDENCE_PATH, md, 'utf8');
  console.log(`Evidence written to ${EVIDENCE_PATH}`);

  if (!ok) process.exit(1);
  console.log('S6-3 drill PASSED');
}

main().catch((err) => {
  console.error('Drill error:', err instanceof Error ? err.message : err);
  process.exit(1);
});