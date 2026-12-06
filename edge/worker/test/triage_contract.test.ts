import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';
import app from '../src/index';
import { TemplateAIService } from '../src/services/ai_service';
import { TriageResponseSchema } from '../src/schemas/triage';
import { authEnv, token } from './helpers';
import fallbackFixture from './fixtures/triage_fallback_bail.json';
import mockFixture from './fixtures/triage_mock_bail.json';

const FIXTURES: Record<string, unknown> = {
  'triage_mock_bail.json': mockFixture,
  'triage_fallback_bail.json': fallbackFixture,
};

/** JSON blocks in docs/contracts/W3_ai_triage.md tagged `<!-- fixture: name -->`. */
function docExamples(): Map<string, unknown> {
  const doc = readFileSync(new URL('../../../docs/contracts/W3_ai_triage.md', import.meta.url), 'utf8');
  const examples = new Map<string, unknown>();
  for (const [, name, json] of doc.matchAll(/<!-- fixture: (\S+) -->\s*```json\n([\s\S]*?)\n```/g)) {
    examples.set(name, JSON.parse(json));
  }
  return examples;
}

describe('W3 triage contract (docs/contracts/W3_ai_triage.md)', () => {
  it.each(Object.keys(FIXTURES))('%s parses with TriageResponseSchema', (name) => {
    expect(() => TriageResponseSchema.parse(FIXTURES[name])).not.toThrow();
  });

  it('every fixture is embedded verbatim in the contract doc', () => {
    const examples = docExamples();
    expect([...examples.keys()].sort()).toEqual(Object.keys(FIXTURES).sort());
    for (const [name, example] of examples) expect(example).toEqual(FIXTURES[name]);
  });

  it('the live mock route returns exactly the mock fixture', async () => {
    const res = await app.request(
      '/v1/ai/triage',
      {
        method: 'POST',
        headers: { 'content-type': 'application/json', authorization: `Bearer ${await token('contract')}` },
        body: JSON.stringify({ case_type: 'bail', answers: {} }),
      },
      await authEnv(),
    );
    expect(res.status).toBe(200);
    expect(await res.json()).toEqual(mockFixture);
  });

  it('the template fallback returns exactly the fallback fixture', () => {
    expect(new TemplateAIService().triage('bail')).toEqual(fallbackFixture);
  });
});
