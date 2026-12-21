#!/usr/bin/env node
/**
 * LegalLink — S6-1 freeze manifest verifier.
 * Recomputes SHA-256 + byte size for every frozen golden-set file and exits 0
 * only if all files exist and match docs/golden_set/FREEZE_MANIFEST.md
 * byte-for-byte. Exit 1 on any missing file, hash mismatch, or size drift.
 */

import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { fileURLToPath } from 'node:url';

const REPO_ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..');

const MANIFEST = [
  { file: 'docs/golden_set/W4-results.md', sha256: 'ff6e8856d4ab64c6bd0f79e7d8a5b1c47e660bea9c52f6630cb5483c3b6b856b', bytes: 5189 },
  { file: 'docs/golden_set/W5-results.md', sha256: 'e0bff17df536fffb5f93df5cd0563e628f2936c135a178b8e5be5c29d399a5af', bytes: 3576 },
  { file: 'ai/golden/golden_set_v2.json', sha256: '8983bc9b0803a4ac8e3055f0cc635e3dd1607e44e58663bbafc505824237930b', bytes: 72308 },
  { file: 'ai/golden/results/w5_gemini.json', sha256: 'f1a2b9423946bc33a9fe139e782ca52bcae14857051579feed426519477f53c7', bytes: 10742 },
  { file: 'ai/eval/results/local.json', sha256: '03ca351e021f179bea374cd1ca71ee4bc49674b617148e28f01be3ea70018ed2', bytes: 47021 },
  { file: 'ai/eval/results/huggingface.json', sha256: '6076943e00a7030040301fd726655271ff6c0eaaf3108edf20a758810613d64d', bytes: 62601 },
  { file: 'ai/eval/results/mock.json', sha256: '03dfd3f624a2602a2a317150515eaff64f62e02ab24c3d1da10a62f7bc96ea98', bytes: 38340 },
];

let ok = true;

for (const entry of MANIFEST) {
  const abs = path.join(REPO_ROOT, entry.file);
  if (!fs.existsSync(abs)) {
    console.error(`MISSING: ${entry.file}`);
    ok = false;
    continue;
  }
  const buf = fs.readFileSync(abs);
  const sha = crypto.createHash('sha256').update(buf).digest('hex');
  if (sha !== entry.sha256 || buf.length !== entry.bytes) {
    console.error(`MISMATCH: ${entry.file} (sha256=${sha}, bytes=${buf.length}; expected ${entry.sha256}, ${entry.bytes})`);
    ok = false;
  } else {
    console.log(`OK: ${entry.file} (${buf.length} bytes)`);
  }
}

if (!ok) {
  console.error('FREEZE MANIFEST VERIFICATION FAILED — frozen golden-set files drifted.');
  process.exit(1);
}

console.log(`FREEZE MANIFEST VERIFIED: ${MANIFEST.length}/${MANIFEST.length} files match byte-for-byte.`);