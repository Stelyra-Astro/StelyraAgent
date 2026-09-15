import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { serializeRun } from '../src/http/helpers.ts';

test('run creation accepts server model id and no longer accepts client credits_required', () => {
  const source = readFileSync(new URL('../src/http/agent-routes.ts', import.meta.url), 'utf8');
  assert.match(source, /model_id/);
  assert.doesNotMatch(source, /credits_required/);
  assert.match(source, /admission\.admit/);
  assert.match(source, /creditsRequired:\s*admission\.model\.creditsRequired/);
});

test('config routes expose only server-approved public models and phase three policy versions', () => {
  const source = readFileSync(new URL('../src/http/config-routes.ts', import.meta.url), 'utf8');
  assert.match(source, /routes\.get\('\/models'/);
  assert.match(source, /modelCatalog\.listPublic/);
  assert.match(source, /enabled_phase:\s*3/);
  assert.match(source, /prompt_policy_version/);
  assert.match(source, /output_policy_version/);
});

test('serialized run exposes the server-owned credit amount for local history', () => {
  const response = serializeRun({
    runId: 'history_run',
    walletId: 'wallet_1',
    status: 'completed',
    payload: { creditsRequired: 3 },
    provider: null,
    model: null,
    inputTokens: 0,
    outputTokens: 0,
    reasoningTokens: 0,
    providerCost: 0,
    toolRounds: 0,
    interactionCount: 0,
    chartRequestCount: 0,
    budgetLimited: false,
    failureReason: null,
    createdAt: '2026-09-04T00:00:00.000Z',
    completedAt: '2026-09-04T00:01:00.000Z',
    pendingAction: null,
  });
  assert.equal(response.credits_required, 3);
});
