// edge/worker/scripts/verify_live_triage.mjs
// Self-verification test for the Worker AI gateway.
// Exits 0 only when ALL checks pass; exits 1 with structured JSON diagnostics otherwise.
// Never logs or commits secrets.

import { readFileSync } from 'node:fs';

const WORKER_URL = process.env.WORKER_URL ?? 'https://legallink-llm-gateway-prod.atauz-shafat.workers.dev';
const SUPABASE_URL = process.env.SUPABASE_URL ?? 'https://pxfbrapkosgwvplztfxk.supabase.co';
const ANON_KEY = process.env.ANON_KEY ?? 'sb_publishable_5lxPh8zNP_2GoqdzddaeIg_1ecpXW_p';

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

async function fetchWithTimeout(url, opts, ms = 30000) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), ms);
  try {
    return await fetch(url, { ...opts, signal: controller.signal });
  } finally {
    clearTimeout(timer);
  }
}

async function getJwt() {
  const envJwt = process.env.TEST_JWT;
  if (envJwt) return envJwt;

  const email = process.env.TEST_EMAIL;
  const password = process.env.TEST_PASSWORD;

  if (email && password) {
    // Password grant
    const res = await fetch(`${SUPABASE_URL}/auth/v1/token?grant_type=password`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', apikey: ANON_KEY },
      body: JSON.stringify({ email, password }),
    });
    const data = await res.json();
    if (data.access_token) return data.access_token;
    throw new Error(`password grant failed: ${res.status} ${JSON.stringify(data)}`);
  }

  // Create a fresh test user via signup
  const testEmail = `test.live.${Date.now()}@example.com`;
  const res = await fetch(`${SUPABASE_URL}/auth/v1/signup`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', apikey: ANON_KEY },
    body: JSON.stringify({ email: testEmail, password: 'LegalLink@Test2026!' }),
  });
  const data = await res.json();
  if (!data.access_token) {
    throw new Error(`signup failed: ${res.status} ${JSON.stringify(data)}`);
  }
  return data.access_token;
}

async function stripFences(raw) {
  let content = raw.trim();
  if (content.startsWith('```json')) content = content.slice(7);
  if (content.startsWith('```')) content = content.slice(3);
  if (content.endsWith('```')) content = content.slice(0, -3);
  return content.trim();
}

async function main() {
  console.log(`\n🔍 Live Triage Verification\n  Worker: ${WORKER_URL}\n`);

  // ── Check 1: Health endpoint ──
  console.log('\n[1/3] GET /v1/ai/health');
  try {
    const res = await fetchWithTimeout(`${WORKER_URL}/v1/ai/health`, { method: 'GET' });
    const body = await res.json();
    if (res.status !== 200) {
      fail('health status 200', `got ${res.status}`);
    } else if (body.hasApiKey !== true) {
      fail('health hasApiKey === true', `got ${body.hasApiKey}`);
    } else {
      pass('health status 200 + hasApiKey === true');
    }
  } catch (err) {
    fail('health request', err.message);
  }

  // ── Check 2: Triage without JWT → 401 ──
  console.log('\n[2/3] POST /v1/ai/triage (no JWT) → 401');
  try {
    const res = await fetchWithTimeout(`${WORKER_URL}/v1/ai/triage`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ case_type: 'bail', answers: {} }),
    });
    if (res.status !== 401) {
      fail('triage no-jwt status 401', `got ${res.status}`);
    } else {
      pass('triage no-jwt status 401');
    }
  } catch (err) {
    fail('triage no-jwt request', err.message);
  }

  // ── Check 3: Triage with valid JWT → 200, fallback_used === false ──
  console.log('\n[3/3] POST /v1/ai/triage (valid JWT) → 200 + fallback_used === false');
  let jwt;
  try {
    jwt = await getJwt();
  } catch (err) {
    fail('jwt acquisition', err.message);
    jwt = null;
  }

  if (jwt) {
    try {
      const start = Date.now();
      const res = await fetchWithTimeout(`${WORKER_URL}/v1/ai/triage`, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          Authorization: `Bearer ${jwt}`,
        },
        body: JSON.stringify({
          case_type: 'property',
          answers: { story: 'আমার বাড়িওয়ালা কোনো নোটিশ ছাড়াই আমাকে বাসা থেকে বের করে দিতে চাচ্ছে, আমার আইনি অধিকার কী?' },
        }),
      });
      const latency = Date.now() - start;
      const body = await res.json();

      if (res.status !== 200) {
        fail('triage jwt status 200', `got ${res.status}: ${JSON.stringify(body).slice(0, 200)}`);
      } else if (body.fallback_used !== false) {
        fail('triage jwt fallback_used === false', `got fallback_used=${body.fallback_used}, model=${body.model}, fallback_reason=${body.fallback_reason}`);
      } else if (!body.case_type || !body.overview_bn || !body.disclaimer_bn || !body.model) {
        fail('triage jwt schema fields', `missing required fields in ${JSON.stringify(body).slice(0, 200)}`);
      } else {
        pass('triage jwt status 200 + fallback_used === false');
        console.log(`\n  📋 Response summary:`);
        console.log(`     model: ${body.model}`);
        console.log(`     fallback_used: ${body.fallback_used}`);
        console.log(`     latency_ms: ${latency}`);
        console.log(`     case_type: ${body.case_type}`);
        console.log(`     urgency: ${body.urgency}`);
        console.log(`     overview_bn: ${body.overview_bn.slice(0, 80)}...`);
        console.log(`     actions_bn: ${JSON.stringify(body.actions_bn)}`);
        console.log(`     checklist: ${body.checklist.length} items`);
        console.log(`     disclaimer_bn: ${body.disclaimer_bn.slice(0, 60)}...`);
      }
    } catch (err) {
      fail('triage jwt request', err.message);
    }
  }

  // ── Summary ──
  console.log(`\n━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n`);
  console.log(`  Results: ${passes} passed, ${failures.length} failed\n`);
  if (failures.length > 0) {
    console.log('  Failures:');
    for (const f of failures) {
      console.log(`    - ${f.test}: ${f.detail}`);
    }
    console.log('\n  ❌ EXIT 1\n');
    process.exit(1);
  } else {
    console.log('  ✅ ALL CHECKS PASSED\n');
    process.exit(0);
  }
}

main().catch((err) => {
  console.error(`Fatal: ${err.message}`);
  process.exit(1);
});
