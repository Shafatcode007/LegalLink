// Shared local kill-switch Worker harness (S6-3 drill / S6-2 evidence).
// Spins up `wrangler dev` with the Gemini provider key overridden to blank
// via --var flags (deterministic template fallback) plus a throwaway
// in-memory drill JWKS so authenticated routes can be probed end-to-end.
// An existing `.dev.vars` (real dev secrets) is NEVER read, modified, moved,
// or deleted by this harness — CLI --var bindings take precedence for the
// drill run. The drill keypair never leaves memory; zero secrets are written
// to any transcript.

import { spawn } from 'node:child_process';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { SignJWT, exportJWK, generateKeyPair } from 'jose';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
export const WORKER_DIR = path.resolve(__dirname, '..');
const WRANGLER_JS = path.join(WORKER_DIR, 'node_modules', 'wrangler', 'bin', 'wrangler.js');

export const DRILL_SUPABASE_URL = 'https://drill.local.supabase.co';

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

/** Generates a per-run ES256 keypair + static JWKS; mints drill JWTs in memory. */
export async function createDrillIdentity() {
  const pair = await generateKeyPair('ES256');
  const publicJwk = { ...(await exportJWK(pair.publicKey)), kid: 'drill-key', alg: 'ES256' };
  const jwks = JSON.stringify({ keys: [publicJwk] });
  const jwt = (sub) =>
    new SignJWT({ role: 'authenticated' })
      .setProtectedHeader({ alg: 'ES256', kid: 'drill-key' })
      .setSubject(sub)
      .setAudience('authenticated')
      .setIssuer(`${DRILL_SUPABASE_URL}/auth/v1`)
      .setIssuedAt()
      .setExpirationTime('15m')
      .sign(pair.privateKey);
  return { jwks, jwt };
}

export async function startDrillWorker({ port, jwks, readyTimeoutMs = 90000 }) {
  const child = spawn(
    process.execPath,
    [
      WRANGLER_JS,
      'dev',
      '--port',
      String(port),
      '--ip',
      '127.0.0.1',
      '--var',
      `SUPABASE_URL:${DRILL_SUPABASE_URL}`,
      '--var',
      `SUPABASE_JWKS:${jwks}`,
      '--var',
      'GOOGLE_API_KEY:',
      '--var',
      'GEMINI_API_KEY:',
    ],
    { cwd: WORKER_DIR, stdio: ['ignore', 'pipe', 'pipe'] },
  );
  const output = [];
  child.stdout.on('data', (d) => output.push(String(d)));
  child.stderr.on('data', (d) => output.push(String(d)));

  const base = `http://127.0.0.1:${port}`;
  const deadline = Date.now() + readyTimeoutMs;
  let ready = false;
  while (Date.now() < deadline) {
    try {
      const res = await fetch(`${base}/v1/ai/health`);
      if (res.ok) {
        ready = true;
        break;
      }
    } catch {
      // not up yet
    }
    await sleep(500);
  }
  if (!ready) {
    child.kill();
    throw new Error(
      `wrangler dev not ready on port ${port} within ${readyTimeoutMs}ms\n${output.slice(-20).join('')}`,
    );
  }

  const stop = async () => {
    child.kill();
    await sleep(700);
    if (child.exitCode === null && process.platform === 'win32') {
      try {
        spawn('taskkill', ['/F', '/T', '/PID', String(child.pid)], { stdio: 'ignore' });
      } catch {
        // already gone
      }
    }
  };

  return { base, child, stop };
}