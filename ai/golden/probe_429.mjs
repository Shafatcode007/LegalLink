#!/usr/bin/env node
const WORKER_URL = 'https://legallink-llm-gateway-prod.atauz-shafat.workers.dev';
const SUPABASE_URL = 'https://pxfbrapkosgwvplztfxk.supabase.co';
const ANON_KEY = 'sb_publishable_5lxPh8zNP_2GoqdzddaeIg_1ecpXW_p';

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
  const jwt = await getJwt();
  
  const res = await fetch(`${WORKER_URL}/v1/ai/summarize`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${jwt}`,
    },
    body: JSON.stringify({
      raw_notes: 'শ্রমিক বকেয়া মজুরি সংক্রান্ত শুনানি। পরবর্তী তারিখ 12 জানুয়ারি 2027।',
      case_type: 'labor',
      language: 'bn',
    }),
  });
  
  const body = await res.json();
  console.log(`Status: ${res.status}`);
  console.log(`Body: ${JSON.stringify(body, null, 2)}`);
}

main().catch((err) => console.error(`Fatal: ${err.message}`));