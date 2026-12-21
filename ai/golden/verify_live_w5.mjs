#!/usr/bin/env node
/**
 * Live smoke test for W5 T6: POST /v1/ai/summarize + GET /v1/ai/health
 */
const WORKER_URL = 'https://legallink-llm-gateway-prod.atauz-shafat.workers.dev';
const SUPABASE_URL = 'https://pxfbrapkosgwvplztfxk.supabase.co';
const ANON_KEY = 'sb_publishable_5lxPh8zNP_2GoqdzddaeIg_1ecpXW_p';

let failures = [];
let passes = 0;

function fail(test, detail) {
  failures.push({ test, detail });
  console.error(`  ✗ ${test}: ${detail}`);
}
function pass(test) {
  passes++;
  console.log(`  ✓ ${test}`);
}

async function fetchWithTimeout(url, opts, ms = 10000) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), ms);
  try {
    return await fetch(url, { ...opts, signal: controller.signal });
  } finally {
    clearTimeout(timer);
  }
}

async function getJwt() {
  const testEmail = `test.live.${Date.now()}@example.com`;
  const res = await fetch(`${SUPABASE_URL}/auth/v1/signup`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', apikey: ANON_KEY },
    body: JSON.stringify({ email: testEmail, password: 'LegalLink@Test2026!' }),
  });
  const data = await res.json();
  if (!data.access_token) throw new Error(`signup failed: ${res.status} ${JSON.stringify(data)}`);
  return data.access_token;
}

async function main() {
  console.log('\n🔍 Live Smoke Test — T6\n');

  // [T6-a] Health endpoint
  console.log('\n[1/6] GET /v1/ai/health');
  try {
    const res = await fetchWithTimeout(`${WORKER_URL}/v1/ai/health`, { method: 'GET' });
    const body = await res.json();
    if (res.status !== 200) fail('health status 200', `got ${res.status}`);
    else if (body.provider !== 'gemini') fail('health provider', `got ${body.provider}`);
    else if (body.reachable !== true) fail('health reachable', `got ${body.reachable}`);
    else if (body.latency_ms >= 2000) fail('health latency', `${body.latency_ms}ms >= 2000ms`);
    else {
      pass('health status 200 + provider=gemini + reachable=true + latency<2000ms');
      console.log(`     latency_ms: ${body.latency_ms}`);
    }
  } catch (err) { fail('health request', err.message); }

  // [T6-b] Summarize without JWT → 401
  console.log('\n[2/6] POST /v1/ai/summarize (no JWT) → 401');
  try {
    const res = await fetchWithTimeout(`${WORKER_URL}/v1/ai/summarize`, {
      method: 'POST', headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ raw_notes: 'test', case_type: 'bail', language: 'bn' }),
    });
    if (res.status !== 401) fail('summarize no-jwt 401', `got ${res.status}`);
    else pass('summarize no-jwt 401');
  } catch (err) { fail('summarize no-jwt request', err.message); }

  // [T6-c] Fresh JWT call → 200, fallback_used=false, cached=false
  console.log('\n[3/6] POST /v1/ai/summarize (valid JWT) → 200');
  let jwt;
  try { jwt = await getJwt(); } catch (err) { fail('jwt acquisition', err.message); jwt = null; }
  if (jwt) {
    try {
      const res = await fetchWithTimeout(`${WORKER_URL}/v1/ai/summarize`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${jwt}` },
        body: JSON.stringify({ raw_notes: 'க höchst sicher', case_type: 'bail', language: 'bn' }),
      });
      const body = await res.json();
      if (res.status !== 200) fail('summarize jwt 200', `got ${res.status}: ${JSON.stringify(body).slice(0,200)}`);
      else if (body.fallback_used !== false) fail('summarize jwt fallback_used=false', `got ${body.fallback_used}`);
      else if (body.cached !== false) fail('summarize jwt cached=false', `got ${body.cached}`);
      else if (!body.draft_bn || !body.model || !body.prompt_version || !body.disclaimer_bn) fail('summarize jwt schema', 'missing fields');
      else {
        pass('summarize jwt 200 + fallback_used=false + cached=false + schema valid');
        console.log(`     model: ${body.model}, draft_bn: ${body.draft_bn.slice(0,60)}...`);
      }
    } catch (err) { fail('summarize jwt request', err.message); }
  }

  // [T6-d] Identical repeat call → cached=true
  console.log('\n[4/6] POST /v1/ai/summarize (identical repeat) → cached=true');
  if (jwt) {
    try {
      const res = await fetchWithTimeout(`${WORKER_URL}/v1/ai/summarize`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${jwt}` },
        body: JSON.stringify({ raw_notes: 'க højst sicher', case_type: 'bail', language: 'bn' }),
      });
      const body = await res.json();
      if (res.status !== 200) fail('summarize cached 200', `got ${res.status}`);
      else if (body.cached !== true) fail('summarize cached=true', `got ${body.cached}`);
      else pass('summarize cached=true');
    } catch (err) { fail('summarize cached request', err.message); }
  }

  // [T6-d] Different input → cached=false
  console.log('\n[5/6] POST /v1/ai/summarize (different input) → cached=false');
  if (jwt) {
    try {
      const res = await fetchWithTimeout(`${WORKER_URL}/v1/ai/summarize`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${jwt}` },
        body: JSON.stringify({ raw_notes: 'different test input for cache', case_type: 'criminal', language: 'bn' }),
      });
      const body = await res.json();
      if (res.status !== 200) fail('summarize diff 200', `got ${res.status}`);
      else if (body.cached !== false) fail('summarize diff cached=false', `got ${body.cached}`);
      else pass('summarize different input cached=false');
    } catch (err) { fail('summarize diff request', err.message); }
  }

  // [T6-e] Synthetic NID+phone → no raw PII in output
  console.log('\n[6/6] POST /v1/ai/summarize (PII note) → no raw PII');
  if (jwt) {
    try {
      const res = await fetchWithTimeout(`${WORKER_URL}/v1/ai/summarize`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${jwt}` },
        body: JSON.stringify({ raw_notes: 'Phone 01712345678 and NID 1234567890123', case_type: 'bail', language: 'bn' }),
      });
      const body = await res.json();
      if (res.status !== 200) fail('summarize pii 200', `got ${res.status}`);
      else if (body.draft_bn.includes('01712345678') || body.draft_bn.includes('1234567890123')) {
        fail('summarize pii no leak', 'raw PII found in output');
      } else pass('summarize PII note — no raw PII in output');
    } catch (err) { fail('summarize pii request', err.message); }
  }

  console.log(`\n━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━`);
  console.log(`  T6 Results: ${passes} passed, ${failures.length} failed\n`);
  if (failures.length > 0) {
    for (const f of failures) console.log(`    - ${f.test}: ${f.detail}`);
    process.exit(1);
  } else {
    console.log('  ✅ ALL T6 CHECKS PASSED');
    process.exit(0);
  }
}

main().catch((err) => { console.error(`Fatal: ${err.message}`); process.exit(1); });
