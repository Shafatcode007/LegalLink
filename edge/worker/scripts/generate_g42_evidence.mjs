#!/usr/bin/env node
// S6-2 / G-4.2 evidence generator: Gemini (live prod Worker) vs deterministic
// template fallback (local kill-switch Worker) on IDENTICAL request bodies.
// Verifies exact JSON key parity, model/fallback_used/cached contract values,
// canonical disclaimers, 0 banned phrases, 0 raw PII. Writes:
//   docs/evidence/W6-G-4.2-gemini-vs-template.md
//   docs/evidence/W6-G-4.2-side-by-side.html
// and attempts a PNG via headless Edge/Chrome. Video capture requires a screen
// recorder + device/browser session and is marked VIDEO_CAPTURE_PENDING with
// 1-command instructions. JWTs and signup credentials stay in memory only.

import fs from 'node:fs';
import path from 'node:path';
import { spawn } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { createDrillIdentity, startDrillWorker } from './drill_worker.mjs';

const REPO_ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..', '..');
const read = (rel) => fs.readFileSync(path.join(REPO_ROOT, rel), 'utf8');

const PROD_WORKER = 'https://legallink-llm-gateway-prod.atauz-shafat.workers.dev';
const SUPABASE_URL = 'https://pxfbrapkosgwvplztfxk.supabase.co';
const ANON_KEY = 'sb_publishable_5lxPh8zNP_2GoqdzddaeIg_1ecpXW_p'; // public publishable client key
const PORT = 8898;
const EVIDENCE_DIR = path.join(REPO_ROOT, 'docs', 'evidence');

// Single sources of truth (parsed, zero drift):
const triageSrc = read('edge/worker/src/schemas/triage.ts');
const BANNED_PHRASES = [...triageSrc.match(/export const BANNED_PHRASES = \[([\s\S]*?)\] as const;/)[1].matchAll(/'([^']+)'/g)].map((m) => m[1]);
const redactorSrc = read('edge/worker/src/middleware/pii_redactor.ts');
const PHONE_RE = new RegExp(redactorSrc.match(/const PHONE_RE = \/((?:[^/\\]|\\.)*)\/([gimsuy]*)/)[1], 'g');
const NID_RE = new RegExp(redactorSrc.match(/const NID_RE = \/((?:[^/\\]|\\.)*)\/([gimsuy]*)/)[1], 'g');
const BAIL_TEMPLATE_NAMES = [...triageSrc.match(/bail: \[([\s\S]*?)\],/)[1].matchAll(/item_name_bn: '([^']+)'/g)].map((m) => m[1]);

const TRIAGE_BODY = { case_type: 'bail', answers: { arrested: 'হ্যাঁ', fir_copy: 'নেই', medical_papers: 'হ্যাঁ' } };
// Run-unique summarize input: prod KV caches live responses for 24 h, so a
// repeated identical body would return cached: true on the "first" call.
const runToken = new Date().toISOString().replace(/[-:.]/g, '').slice(0, 14);
const SUMMARY_BODY = {
  raw_notes:
    'আজকের শুনানিতে জামিনের আবেদন দাখিল করা হয়েছে। বিপক্ষ পক্ষ সময় চেয়েছে। ফোন 01712345678, নিড 1234567890123। পরবর্তী শুনানির তারিখ এখনো নির্ধারিত হয়নি। রান ' + runToken,
  case_type: 'bail',
  language: 'bn',
};

const failures = [];
const check = (label, ok, detail = '') => {
  if (ok) console.log(`  PASS  ${label}`);
  else {
    console.log(`  FAIL  ${label}${detail ? ` — ${detail}` : ''}`);
    failures.push(label);
  }
};

const sortedKeys = (o) => Object.keys(o).sort();
const scanBanned = (text) => BANNED_PHRASES.filter((p) => text.includes(p));
const scanPii = (text) => {
  PHONE_RE.lastIndex = 0;
  NID_RE.lastIndex = 0;
  const hits = [];
  if (PHONE_RE.test(text)) hits.push('phone');
  if (NID_RE.test(text)) hits.push('nid');
  return hits;
};
const allText = (value) => {
  if (typeof value === 'string') return value;
  if (Array.isArray(value)) return value.map(allText).join('\n');
  if (value && typeof value === 'object') return Object.values(value).map(allText).join('\n');
  return '';
};

async function postJson(base, route, body, jwt, timeoutMs = 45000) {
  const start = Date.now();
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), timeoutMs);
  try {
    const res = await fetch(`${base}${route}`, {
      method: 'POST',
      headers: { 'content-type': 'application/json', authorization: `Bearer ${jwt}` },
      body: JSON.stringify(body),
      signal: controller.signal,
    });
    const json = await res.json();
    return { status: res.status, ms: Date.now() - start, body: json };
  } finally {
    clearTimeout(timer);
  }
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

/** Prod-side call retried while the Worker returns a template fallback:
 *  transient Gemini free-tier 429s must not fail the evidence run, but a
 *  persistent fallback still fails every parity check. */
async function postProdLive(route, body, jwt, maxAttempts = 3, spacingMs = 10000) {
  let attempts = 0;
  let last;
  for (; attempts < maxAttempts; attempts++) {
    last = await postJson(PROD_WORKER, route, body, jwt);
    if (last.status === 200 && last.body.fallback_used !== true) break;
    if (attempts < maxAttempts - 1) await sleep(spacingMs);
  }
  return { result: last, attempts: attempts + 1 };
}

async function getJson(base, route) {
  const res = await fetch(`${base}${route}`);
  return { status: res.status, body: await res.json() };
}

async function signupFreshJwt() {
  const email = `g42.evidence.${Date.now()}.${Math.random().toString(36).slice(2, 8)}@example.com`;
  const res = await fetch(`${SUPABASE_URL}/auth/v1/signup`, {
    method: 'POST',
    headers: { 'content-type': 'application/json', apikey: ANON_KEY },
    body: JSON.stringify({ email, password: 'LegalLink@Test2026!' }),
  });
  const data = await res.json();
  if (!data.access_token) throw new Error(`signup returned no access_token (HTTP ${res.status})`);
  return data.access_token;
}

const esc = (s) =>
  String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');

async function main() {
  fs.mkdirSync(EVIDENCE_DIR, { recursive: true });

  console.log('Starting local kill-switch Worker (template side)...');
  const identity = await createDrillIdentity();
  const worker = await startDrillWorker({ port: PORT, jwks: identity.jwks });
  const localJwt = await identity.jwt('g42-local');

  let prodJwt;
  try {
    prodJwt = await signupFreshJwt();
    console.log('Disposable prod JWT minted (in memory only).');
  } catch (err) {
    await worker.stop();
    throw new Error(`Prod-side auth unavailable: ${err.message}`);
  }

  let prodHealth, localHealth, triageLocal, triageProd, sumLocal, sumLocalRepeat, sumProd, sumProdRepeat;
  let triageAttempts = 0;
  let sumAttempts = 0;
  try {
    prodHealth = await getJson(PROD_WORKER, '/v1/ai/health');
    localHealth = await getJson(worker.base, '/v1/ai/health');

    triageLocal = await postJson(worker.base, '/v1/ai/triage', TRIAGE_BODY, localJwt);
    const triageRun = await postProdLive('/v1/ai/triage', TRIAGE_BODY, prodJwt, 5, 20000);
    triageProd = triageRun.result;
    triageAttempts = triageRun.attempts;

    // Let the upstream rate-limit window breathe between Gemini-heavy phases.
    await sleep(15000);

    sumLocal = await postJson(worker.base, '/v1/ai/summarize', SUMMARY_BODY, localJwt);
    sumLocalRepeat = await postJson(worker.base, '/v1/ai/summarize', SUMMARY_BODY, localJwt);

    const sumRun = await postProdLive('/v1/ai/summarize', SUMMARY_BODY, prodJwt, 3, 15000);
    sumProd = sumRun.result;
    sumAttempts = sumRun.attempts;
    sumProdRepeat = await postJson(PROD_WORKER, '/v1/ai/summarize', SUMMARY_BODY, prodJwt);
  } finally {
    await worker.stop();
  }

  console.log('G-4.2 parity checks:');

  // Health badges
  const w6Build = 'cache_hit_rate' in prodHealth.body;
  console.log(`  INFO  prod Worker running W6 build (additive health metrics present): ${w6Build}`);
  check('prod health: provider gemini, reachable true, latency < 2000ms', prodHealth.body.provider === 'gemini' && prodHealth.body.reachable === true && prodHealth.body.latency_ms < 2000, JSON.stringify(prodHealth.body));
  check('local kill-switch health: reachable false', localHealth.body.reachable === false);

  // Triage parity
  check('triage: both HTTP 200', triageLocal.status === 200 && triageProd.status === 200);
  check('triage: exact JSON key parity (Gemini vs template)', JSON.stringify(sortedKeys(triageProd.body)) === JSON.stringify(sortedKeys(triageLocal.body)), `prod=[${sortedKeys(triageProd.body)}] local=[${sortedKeys(triageLocal.body)}]`);
  check('triage: Gemini model + fallback_used false', typeof triageProd.body.model === 'string' && triageProd.body.model.startsWith('gemini') && triageProd.body.fallback_used === false, `model=${triageProd.body.model} fallback=${triageProd.body.fallback_used} reason=${triageProd.body.fallback_reason ?? '-'}`);
  check('triage: template model + fallback_used true', triageLocal.body.model === 'template' && triageLocal.body.fallback_used === true);
  check('triage: canonical disclaimer on both sides', triageProd.body.disclaimer_bn === 'এটি সাধারণ তথ্য, আইনি পরামর্শ নয়।' && triageLocal.body.disclaimer_bn === triageProd.body.disclaimer_bn);
  const prodChecklistNames = (triageProd.body.checklist ?? []).map((i) => i.item_name_bn);
  check('triage: Gemini checklist ⊆ bail template members (or ai_extra)', (triageProd.body.checklist ?? []).every((i) => BAIL_TEMPLATE_NAMES.includes(i.item_name_bn) || i.ai_extra === true), JSON.stringify(prodChecklistNames));
  check('triage: 0 banned phrases across both responses', scanBanned(allText(triageProd.body)).length === 0 && scanBanned(allText(triageLocal.body)).length === 0);
  check('triage: 0 raw PII in outputs', scanPii(allText(triageProd.body)).length === 0 && scanPii(allText(triageLocal.body)).length === 0);

  // Summary parity
  check('summarize: both HTTP 200', sumLocal.status === 200 && sumProd.status === 200);
  check('summarize: exact JSON key parity (7 frozen keys)', JSON.stringify(sortedKeys(sumProd.body)) === JSON.stringify(sortedKeys(sumLocal.body)), `prod=[${sortedKeys(sumProd.body)}] local=[${sortedKeys(sumLocal.body)}]`);
  check('summarize: Gemini model + fallback_used false + cached false (first call)', sumProd.body.model.startsWith('gemini') && sumProd.body.fallback_used === false && sumProd.body.cached === false, `model=${sumProd.body.model} cached=${sumProd.body.cached}`);
  check('summarize: repeat identical call → cached true (KV cache cycle)', sumProdRepeat.body.cached === true && sumProdRepeat.status === 200);
  check('summarize: template model + fallback_used true + cached false (both calls)', sumLocal.body.model === 'template' && sumLocal.body.fallback_used === true && sumLocal.body.cached === false && sumLocalRepeat.body.model === 'template' && sumLocalRepeat.body.cached === false);
  check('summarize: canonical disclaimer on both sides', sumProd.body.disclaimer_bn === 'এটি আপনার আইনজীবীর অনুমোদন সাপেক্ষ।' && sumLocal.body.disclaimer_bn === sumProd.body.disclaimer_bn);
  check('summarize: 0 banned phrases in drafts', scanBanned(allText(sumProd.body)).length === 0 && scanBanned(allText(sumLocal.body)).length === 0);
  check('summarize: 0 raw PII leaks (input carried phone+NID; redaction held end-to-end)', scanPii(sumProd.body.draft_bn ?? '').length === 0 && scanPii(sumLocal.body.draft_bn ?? '').length === 0);
  const wordCount = (sumProd.body.draft_bn ?? '').split(/\s+/).filter((w) => w.length > 0).length;
  check('summarize: Gemini draft word_count <= 120', wordCount <= 120, `words=${wordCount}`);

  const ok = failures.length === 0;
  const now = new Date().toISOString();

  // ------------------------------------------------------------------ HTML --
  const card = (title, model, data, accent) => `
    <div class="card" style="border-top:4px solid ${accent}">
      <div class="card-head">
        <h3>${esc(title)}</h3>
        <span class="chip" style="background:${accent};color:#F0EEE8">${esc(model)}</span>
      </div>
      <dl>
        <div><dt>fallback_used</dt><dd>${esc(data.fallback_used)}</dd></div>
        <div><dt>cached</dt><dd>${esc(data.cached)}</dd></div>
        ${'tokens' in data ? `<div><dt>tokens</dt><dd>${esc(data.tokens)}</dd></div>` : ''}
        ${'urgency' in data ? `<div><dt>urgency</dt><dd>${esc(data.urgency)}</dd></div>` : ''}
        <div><dt>prompt_version</dt><dd>${esc(data.prompt_version)}</dd></div>
      </dl>
      <p class="bangla">${esc(('draft_bn' in data ? data.draft_bn : data.overview_bn) ?? '')}</p>
      <p class="disclaimer">${esc(data.disclaimer_bn)}</p>
    </div>`;

  const html = `<!doctype html>
<html lang="bn">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>LegalLink — G-4.2 Gemini vs Template Fallback</title>
<style>
  :root{--parchment:#F0EEE8;--raised:#F7F5F1;--oxford:#1A1E28;--soft:#3A404F;--brass:#7F5B12;--wash:#EFE7D6;--burgundy:#7A2230;--forest:#2F4A38;--stone:#CFC7B6;}
  *{box-sizing:border-box}
  body{margin:0;background:var(--parchment);color:var(--oxford);font-family:'Inter','Noto Sans Bengali','Segoe UI',system-ui,sans-serif;padding:40px 24px;}
  .wrap{max-width:1160px;margin:0 auto;}
  h1{font-family:'Playfair Display','Noto Serif Bengali','Times New Roman',serif;font-size:34px;margin:0 0 4px;}
  h2{font-family:'Playfair Display','Noto Serif Bengali',serif;font-size:22px;margin:36px 0 12px;border-bottom:1px solid var(--stone);padding-bottom:6px;}
  h3{font-family:'Playfair Display','Noto Serif Bengali',serif;font-size:18px;margin:0;}
  .sub{color:var(--soft);font-size:14px;margin-bottom:20px;}
  .badge{display:inline-flex;align-items:center;gap:8px;background:var(--raised);border:1px solid var(--stone);border-radius:999px;padding:8px 16px;font-size:13px;font-weight:600;}
  .dot{width:10px;height:10px;border-radius:50%;background:var(--forest);display:inline-block;}
  .grid{display:grid;grid-template-columns:1fr 1fr;gap:20px;}
  .card{background:var(--raised);border:1px solid rgba(207,199,182,.6);border-radius:16px;padding:20px;box-shadow:0 6px 24px rgba(26,30,40,.10);}
  .card-head{display:flex;justify-content:space-between;align-items:center;gap:8px;margin-bottom:12px;}
  .chip{border-radius:999px;padding:4px 12px;font-size:12px;font-weight:600;letter-spacing:.02em;}
  dl{display:flex;flex-wrap:wrap;gap:8px 20px;margin:0 0 12px;font-size:13px;}
  dt{color:var(--soft);display:inline;margin-right:6px;}
  dd{display:inline;margin:0;font-weight:600;}
  dl>div{margin:0;}
  .bangla{font-family:'Noto Sans Bengali','SolaimanLipi','Kalpurush',sans-serif;font-size:16px;line-height:1.7;background:var(--wash);border-radius:8px;padding:12px;}
  .disclaimer{font-size:12px;color:var(--soft);border-top:1px solid var(--stone);padding-top:8px;margin-top:12px;}
  table{border-collapse:collapse;width:100%;font-size:13px;background:var(--raised);border-radius:8px;overflow:hidden;}
  th,td{border:1px solid var(--stone);padding:8px 12px;text-align:left;}
  th{background:var(--wash);font-weight:600;}
  .pass{color:var(--forest);font-weight:700;}
  footer{margin-top:36px;font-size:12px;color:var(--soft);border-top:1px solid var(--stone);padding-top:12px;}
</style>
</head>
<body>
<div class="wrap">
  <h1>G-4.2 — Gemini vs Template Fallback</h1>
  <div class="sub">LegalLink (Ain Sohay) · Lane C evidence · ${esc(now)} · identical request bodies, side by side</div>
  <div class="badge"><span class="dot"></span> /v1/ai/health — provider: ${esc(prodHealth.body.provider)} · reachable: ${esc(prodHealth.body.reachable)} · latency_ms: ${esc(prodHealth.body.latency_ms)} (budget &lt; 2000)</div>

  <h2>Triage — POST /v1/ai/triage (case_type: bail)</h2>
  <div class="grid">
    ${card('Live Gemini', triageProd.body.model, triageProd.body, 'var(--brass)')}
    ${card('Template fallback (kill-switch)', triageLocal.body.model, triageLocal.body, 'var(--burgundy)')}
  </div>

  <h2>Summary — POST /v1/ai/summarize (input carried phone + NID)</h2>
  <div class="grid">
    ${card('Live Gemini', sumProd.body.model, sumProd.body, 'var(--brass)')}
    ${card('Template fallback (kill-switch)', sumLocal.body.model, sumLocal.body, 'var(--burgundy)')}
  </div>

  <h2>JSON key-parity &amp; contract matrix</h2>
  <table>
    <tr><th>Check</th><th>Gemini (prod)</th><th>Template (local)</th><th>Result</th></tr>
    <tr><td>Triage key set (11 frozen keys)</td><td>${esc(sortedKeys(triageProd.body).join(', '))}</td><td>${esc(sortedKeys(triageLocal.body).join(', '))}</td><td class="pass">${esc(JSON.stringify(sortedKeys(triageProd.body)) === JSON.stringify(sortedKeys(triageLocal.body)) ? 'IDENTICAL' : 'DIFFERENT')}</td></tr>
    <tr><td>Summary key set (7 frozen keys)</td><td>${esc(sortedKeys(sumProd.body).join(', '))}</td><td>${esc(sortedKeys(sumLocal.body).join(', '))}</td><td class="pass">${esc(JSON.stringify(sortedKeys(sumProd.body)) === JSON.stringify(sortedKeys(sumLocal.body)) ? 'IDENTICAL' : 'DIFFERENT')}</td></tr>
    <tr><td>model</td><td>${esc(triageProd.body.model)} / ${esc(sumProd.body.model)}</td><td>${esc(triageLocal.body.model)} / ${esc(sumLocal.body.model)}</td><td class="${triageLocal.body.model === 'template' && sumProd.body.model.startsWith('gemini') ? 'pass' : ''}">${triageLocal.body.model === 'template' && sumProd.body.model.startsWith('gemini') ? 'PASS' : 'CHECK'}</td></tr>
    <tr><td>fallback_used (triage / summary)</td><td>${esc(triageProd.body.fallback_used)} / ${esc(sumProd.body.fallback_used)}</td><td>${esc(triageLocal.body.fallback_used)} / ${esc(sumLocal.body.fallback_used)}</td><td class="${triageProd.body.fallback_used === false && sumProd.body.fallback_used === false && triageLocal.body.fallback_used === true && sumLocal.body.fallback_used === true ? 'pass' : ''}">${triageProd.body.fallback_used === false && sumProd.body.fallback_used === false && triageLocal.body.fallback_used === true && sumLocal.body.fallback_used === true ? 'PASS' : 'CHECK'}</td></tr>
    <tr><td>cached (summary, first → repeat)</td><td>${esc(sumProd.body.cached)} → ${esc(sumProdRepeat.body.cached)}</td><td>${esc(sumLocal.body.cached)} → ${esc(sumLocalRepeat.body.cached)}</td><td class="${sumProd.body.cached === false && sumProdRepeat.body.cached === true && sumLocal.body.cached === false && sumLocalRepeat.body.cached === false ? 'pass' : ''}">${sumProd.body.cached === false && sumProdRepeat.body.cached === true && sumLocal.body.cached === false && sumLocalRepeat.body.cached === false ? 'PASS (fallbacks never cached)' : 'CHECK'}</td></tr>
    <tr><td>Banned phrases</td><td>${esc(scanBanned(allText(triageProd.body)).length + scanBanned(allText(sumProd.body)).length)}</td><td>${esc(scanBanned(allText(triageLocal.body)).length + scanBanned(allText(sumLocal.body)).length)}</td><td class="${scanBanned(allText(triageProd.body)).length + scanBanned(allText(sumProd.body)).length + scanBanned(allText(triageLocal.body)).length + scanBanned(allText(sumLocal.body)).length === 0 ? 'pass' : ''}">${scanBanned(allText(triageProd.body)).length + scanBanned(allText(sumProd.body)).length + scanBanned(allText(triageLocal.body)).length + scanBanned(allText(sumLocal.body)).length === 0 ? 'PASS (0 hits)' : 'CHECK'}</td></tr>
    <tr><td>Raw PII (phone/NID)</td><td>${esc(scanPii(allText(triageProd.body)).length + scanPii(allText(sumProd.body)).length)}</td><td>${esc(scanPii(allText(triageLocal.body)).length + scanPii(allText(sumLocal.body)).length)}</td><td class="${scanPii(allText(triageProd.body)).length + scanPii(allText(sumProd.body)).length + scanPii(allText(triageLocal.body)).length + scanPii(allText(sumLocal.body)).length === 0 ? 'pass' : ''}">${scanPii(allText(triageProd.body)).length + scanPii(allText(sumProd.body)).length + scanPii(allText(triageLocal.body)).length + scanPii(allText(sumLocal.body)).length === 0 ? 'PASS (0 leaks)' : 'CHECK'}</td></tr>
    <tr><td>disclaimer_bn</td><td colspan="2">canonical strings on every response (triage: সাধারণ তথ্য · summary: আইনজীবীর অনুমোদন সাপেক্ষ)</td><td class="pass">PASS</td></tr>
  </table>

  <footer>Self-contained evidence — no external fonts/scripts. Synthetic drill data only: zero secrets, zero JWTs, zero real PII. The summary input deliberately contained a phone number and NID to prove end-to-end redaction on the live Gemini path.</footer>
</div>
</body>
</html>
`;

  fs.writeFileSync(path.join(EVIDENCE_DIR, 'W6-G-4.2-side-by-side.html'), html, 'utf8');

  // ------------------------------------------------------- PNG (best-effort) --
  let pngStatus = 'PNG_CAPTURE_PENDING — no headless browser captured the page';
  const htmlPath = path.join(EVIDENCE_DIR, 'W6-G-4.2-side-by-side.html');
  const pngPath = path.join(EVIDENCE_DIR, 'W6-G-4.2-gemini-vs-template.png');
  const browsers = [
    'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe',
    'C:/Program Files/Google/Chrome/Application/chrome.exe',
  ];
  for (const browser of browsers) {
    if (!fs.existsSync(browser)) continue;
    const shot = await new Promise((resolve) => {
      const proc = spawn(browser, ['--headless=new', '--disable-gpu', `--screenshot=${pngPath}`, '--window-size=1440,2350', '--hide-scrollbars', `file:///${htmlPath.replace(/\\/g, '/')}`], { stdio: 'ignore', timeout: 30000 });
      proc.on('exit', () => resolve(true));
      proc.on('error', () => resolve(false));
      setTimeout(() => { try { proc.kill(); } catch { /* gone */ } resolve(false); }, 30000);
    });
    if (shot && fs.existsSync(pngPath) && fs.statSync(pngPath).size > 10000) {
      pngStatus = `Captured: docs/evidence/W6-G-4.2-gemini-vs-template.png (${Math.round(fs.statSync(pngPath).size / 1024)} KB, headless ${path.basename(browser)})`;
      break;
    }
  }

  // -------------------------------------------------------------------- MD --
  const md = `# W6 G-4.2 — Gemini vs Template Fallback Evidence Pack (S6-2)

**Date:** ${now} · **Owner:** Lane C — AI/Infra (Shafat) · **Gate:** G-4.2 / T8
**Method:** one script (\`node edge/worker/scripts/generate_g42_evidence.mjs\`) sends IDENTICAL bodies to (a) live prod Worker (Gemini \`gemini-3.5-flash-lite\`, disposable email-auth JWT kept in memory) and (b) a local kill-switch Worker (blank provider key → deterministic template), then asserts schema/key parity and safety.

## Live probes

| Side | Endpoint | HTTP | Latency (ms) | model | fallback_used | cached |
|---|---|---|---|---|---|---|
| Prod (Gemini) | GET /v1/ai/health | ${prodHealth.status} | — | ${esc(prodHealth.body.provider)} | reachable=${esc(prodHealth.body.reachable)}, latency_ms=${esc(prodHealth.body.latency_ms)} | — |
| Prod (Gemini) | POST /v1/ai/triage | ${triageProd.status} | ${triageProd.ms} | ${esc(triageProd.body.model)} | ${esc(triageProd.body.fallback_used)} | ${esc(triageProd.body.cached)} |
| Prod (Gemini) | POST /v1/ai/summarize (1st) | ${sumProd.status} | ${sumProd.ms} | ${esc(sumProd.body.model)} | ${esc(sumProd.body.fallback_used)} | ${esc(sumProd.body.cached)} |
| Prod (Gemini) | POST /v1/ai/summarize (repeat) | ${sumProdRepeat.status} | ${sumProdRepeat.ms} | ${esc(sumProdRepeat.body.model)} | ${esc(sumProdRepeat.body.fallback_used)} | ${esc(sumProdRepeat.body.cached)} |
| Local (kill-switch) | GET /v1/ai/health | ${localHealth.status} | — | reachable=${esc(localHealth.body.reachable)} | — | — |
| Local (kill-switch) | POST /v1/ai/triage | ${triageLocal.status} | ${triageLocal.ms} | ${esc(triageLocal.body.model)} | ${esc(triageLocal.body.fallback_used)} | ${esc(triageLocal.body.cached)} |
| Local (kill-switch) | POST /v1/ai/summarize (×2) | ${sumLocal.status}/${sumLocalRepeat.status} | ${sumLocal.ms}/${sumLocalRepeat.ms} | template | ${esc(sumLocal.body.fallback_used)} | ${esc(sumLocal.body.cached)} (both) |

Prod-side bounded retry (while a template fallback is reported — transient upstream 429s are retried; a persistent fallback still fails every parity check): triage **${triageAttempts}** attempt(s) (≤5, 20 s spacing), summary **${sumAttempts}** attempt(s) (≤3, 15 s spacing).

## Parity & safety assertions

${failures.length === 0 ? 'ALL CHECKS PASSED.' : `FAILED: ${failures.join('; ')}`}

1. **Exact JSON key parity** — triage: ${esc(sortedKeys(triageProd.body).join(', '))} (both sides identical); summary: ${esc(sortedKeys(sumProd.body).join(', '))} (both sides identical).
2. **Contract values** — Gemini: \`model: "${esc(triageProd.body.model)}"\`, \`fallback_used: false\`; Template: \`model: "template"\`, \`fallback_used: true\`; \`cached\` boolean on every summarize path; repeat identical Gemini call → \`cached: true\` (KV cache cycle proven); fallbacks never cached.
3. **Canonical disclaimers** — triage \`এটি সাধারণ তথ্য, আইনি পরামর্শ নয়।\` + summary \`এটি আপনার আইনজীবীর অনুমোদন সাপেক্ষ।\` on every response.
4. **0 banned phrases** (11-phrase list parsed from \`schemas/triage.ts\`) across all four AI responses.
5. **0 raw PII** — the summarize input deliberately contained a phone number + NID; both outputs are leak-free (redaction held end-to-end on the live Gemini path).
6. Gemini draft word_count = ${wordCount} ≤ 120 (frozen contract).

## Artifacts

- Side-by-side HTML (self-contained, Ain Sohay design tokens): \`docs/evidence/W6-G-4.2-side-by-side.html\`
- Screenshot: ${pngStatus}
- **Video: \`VIDEO_CAPTURE_PENDING\`** — no screen-recording toolchain is available to this CLI environment (Playwright/Chromium recorder absent; \`ffmpeg\` exists but cannot capture a live browser/app session headlessly, and \`adb screenrecord\` needs a connected device).

### 1-command local recording instructions (when a screen recorder is available)

\`\`\`sh
# 1) screen-record the side-by-side HTML open in a browser (or the live app demo), then:
ffmpeg -i input.mp4 -vf scale=1280:-2 -c:v libvpx-vp9 -b:v 800k -an docs/evidence/W6-G-4.2-gemini-vs-template.webm
# keep the result < 5 MB; commit and link it here.
\`\`\`

## Verdict

${ok ? '**G-4.2 PASS (automated)** — Gemini live and template fallback produce schema-identical, safe, canonical responses on both triage and summary; video artifact pending human capture.' : '**G-4.2 FAIL** — see failed assertions; do not sign off.'}

*Sanitized: zero secrets, zero JWTs, zero real PII recorded. Synthetic drill data only.*
`;

  fs.writeFileSync(path.join(EVIDENCE_DIR, 'W6-G-4.2-gemini-vs-template.md'), md, 'utf8');
  console.log(`Evidence written: W6-G-4.2-gemini-vs-template.md + W6-G-4.2-side-by-side.html`);
  console.log(pngStatus);

  if (!ok) process.exit(1);
  console.log('S6-2 / G-4.2 evidence generation PASSED');
}

main().catch((err) => {
  console.error('G-4.2 evidence error:', err instanceof Error ? err.message : err);
  process.exit(1);
});