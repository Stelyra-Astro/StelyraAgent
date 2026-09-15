import test from 'node:test';
import assert from 'node:assert/strict';
import { createTestDatabase } from '../src/db/sqlite-database.ts';
import { SqliteCreditRepository } from '../src/repositories/sqlite-credit-repository.ts';
import { SqliteAccountRepository } from '../src/repositories/sqlite-account-repository.ts';
import { SqliteRunRepository } from '../src/repositories/sqlite-run-repository.ts';
import { RunService } from '../src/run/run-service.ts';
import { AstrologyAgentRuntime } from '../src/agent/astrology-agent-runtime.ts';
import type { ModelProvider, ModelProviderRequest, ProviderDecision } from '../src/providers/model-provider.ts';

class QueueProvider implements ModelProvider {
  readonly name = 'fake';
  readonly model = 'fake-model';
  requests: ModelProviderRequest[] = [];
  private readonly decisions: Array<ProviderDecision | Error>;

  constructor(decisions: Array<ProviderDecision | Error>) {
    this.decisions = [...decisions];
  }

  async generate(request: ModelProviderRequest): Promise<ProviderDecision> {
    this.requests.push(request);
    const next = this.decisions.shift();
    if (!next) throw new Error('No fake decision left');
    if (next instanceof Error) throw next;
    return next;
  }
}

function runtime(
  provider: ModelProvider,
  maxToolRounds = 2,
  draftContext: Array<Record<string, unknown>> = [],
  clientCapabilities = ['you.natal', 'you.transit', 'you.secondary', 'relationship.synastry'],
  aiDataConsent = false,
  language = 'en',
  creditsRequired = 0,
  localMemory: Record<string, unknown> | null = null,
  question = 'What is changing in my career?',
) {
  const db = createTestDatabase();
  const credits = new SqliteCreditRepository(db);
  const accounts = new SqliteAccountRepository(db);
  const runs = new SqliteRunRepository(db);
  const service = new RunService(runs, credits);
  const wallet = creditsRequired > 0
    ? credits.createWallet(accounts.createAccount(accounts.findOrCreateIdentity('agent_runtime_helper').identityId, 1).accountId, creditsRequired)
    : null;
  service.createRun({
    runId: 'run_1',
    walletId: wallet?.walletId ?? null,
    creditsRequired,
    payload: {
      question,
      clientCapabilities,
      evidence: [],
      draftContext,
      localMemory,
      aiDataConsent,
      language,
    },
  });
  service.startReasoning('run_1');
  return { service, agent: new AstrologyAgentRuntime(service, provider, { maxToolRounds }) };
}

test('agent pauses on a valid astrology evidence request', async () => {
  const provider = new QueueProvider([{
    kind: 'astrology_tool',
    requests: [{ capability: 'you.transit', subjects: ['primary'] }],
    reason: 'Check current career activations.',
  }]);
  const { service, agent } = runtime(provider);

  const result = await agent.advance('run_1');
  assert.equal(result.status, 'requires_action');
  assert.equal(service.getRun('run_1').pendingAction?.tool, 'request_astrology_evidence');
});

test('agent rejects a capability outside the client/server intersection', async () => {
  const provider = new QueueProvider([{
    kind: 'astrology_tool',
    requests: [{ capability: 'relationship.davison', subjects: ['primary', 'person_2'] }],
    reason: 'Use an unsupported advanced chart.',
  }]);
  const { agent } = runtime(provider);

  await assert.rejects(() => agent.advance('run_1'), /not available for this client/i);
});

test('agent can return an interaction instead of a chart request', async () => {
  const provider = new QueueProvider([{
    kind: 'interaction',
    interaction: {
      kind: 'analysis_choice',
      prompt: 'Which area should I focus on?',
      options: ['Overall', 'Career', 'Relationships'],
    },
  }]);
  const { agent } = runtime(provider);
  const result = await agent.advance('run_1');
  assert.equal(result.status, 'requires_action');
  assert.equal(result.action?.type, 'interaction');
});

test('a multi-turn user answer is forwarded and does not cause the same question to repeat', async () => {
  const provider = new QueueProvider([
    {
      kind: 'interaction',
      interaction: {
        kind: 'analysis_choice',
        purpose: 'focus',
        prompt: 'Which area should I focus on?',
        options: ['Career', 'Relationships'],
      },
    },
    {
      kind: 'astrology_tool',
      requests: [{ capability: 'you.transit', subjects: ['primary'] }],
      reason: 'Use the selected career focus with the current transit chart.',
    },
    {
      kind: 'final',
      text: 'The collected transit evidence supports a measured career adjustment.',
      structured: {
        answer: 'The collected transit evidence supports a measured career adjustment.',
        keyFactors: [{ title: 'Adjustment', summary: 'The selected focus is reflected in the collected evidence.', supportingEvidenceRefs: ['ev_multi_turn'] }],
        timingWindows: [], chartRefs: [], limitations: [], followUps: [],
      },
    },
  ]);
  const { service, agent } = runtime(provider, 2, [], ['you.transit'], true, 'en', 1);

  const choice = await agent.advance('run_1');
  assert.equal(choice.action?.type, 'interaction');
  service.submitAction('run_1', choice.action!.id, { approved: true, selection: 'Career' });

  const chart = await agent.advance('run_1');
  assert.equal(chart.action?.type, 'astrology_tool');
  assert.equal(provider.requests.length, 2);
  assert.deepEqual(provider.requests[1]?.actionResults[0]?.result, { approved: true, selection: 'Career' });
  assert.doesNotMatch(JSON.stringify(chart.action?.payload), /Which area should I focus on/);

  service.submitAction('run_1', chart.action!.id, {
    facts: [{ id: 'ev_multi_turn', fact_type: 'transit', source_chart: 'you.transit', data: {} }],
  });
  const completed = await agent.advance('run_1');
  assert.equal(completed.status, 'completed');
  assert.equal(provider.requests.length, 3);
  service.acknowledge('run_1');
  assert.equal(service.getRun('run_1').status, 'acknowledged');
});

test('agent completes a run when provider returns a final answer', async () => {
  const provider = new QueueProvider([{
    kind: 'final',
    text: 'Career changes are concentrated around the strongest transit windows.',
  }]);
  const { service, agent } = runtime(provider);
  const result = await agent.advance('run_1');
  assert.equal(result.status, 'completed');
  assert.match(JSON.stringify(service.getRun('run_1').payload), /Career changes/);
});

test('tool budget forces a finalization request and still completes with an answer', async () => {
  const provider = new QueueProvider([
    {
      kind: 'astrology_tool',
      requests: [{ capability: 'you.transit', subjects: ['primary'] }],
      reason: 'Need more evidence.',
    },
    {
      kind: 'final',
      text: 'Using the evidence already collected, the strongest pattern is a concentrated change window.',
      budgetLimited: true,
    },
  ]);
  const { service, agent } = runtime(provider, 0);
  const result = await agent.advance('run_1');
  assert.equal(result.status, 'completed');
  assert.equal(provider.requests.at(-1)?.forceFinal, true);
  assert.match(JSON.stringify(service.getRun('run_1').payload), /evidence already collected/);
});

test('provider failure during forced finalization produces a non-empty fallback answer', async () => {
  const provider = new QueueProvider([
    {
      kind: 'astrology_tool',
      requests: [{ capability: 'you.transit', subjects: ['primary'] }],
      reason: 'Need more evidence.',
    },
    new Error('provider unavailable'),
  ]);
  const { service, agent } = runtime(provider, 0);
  const result = await agent.advance('run_1');
  assert.equal(result.status, 'completed');
  const payload = JSON.stringify(service.getRun('run_1').payload);
  assert.match(payload, /analysis budget/i);
  assert.doesNotMatch(payload, /quota error/i);
});

test('structured interactions do not consume local astrology tool-round budget', async () => {
  const provider = new QueueProvider([{
    kind: 'interaction',
    interaction: {
      kind: 'analysis_choice',
      prompt: 'Which area should I focus on?',
      options: ['Overall', 'Career'],
    },
  }]);
  const { service, agent } = runtime(provider, 1);
  await agent.advance('run_1');
  assert.equal(service.getRun('run_1').toolRounds, 0);
});

test('a local missing-subject result becomes a native required-input handoff without another provider call', async () => {
  const provider = new QueueProvider([{ kind: 'final', text: 'This must not be used.' }]);
  const { service, agent } = runtime(provider);
  service.requireAction('run_1', {
    id: 'tool_1',
    type: 'astrology_tool',
    tool: 'request_astrology_evidence',
    payload: { requests: [{ capability: 'relationship.synastry', subjects: ['primary', 'partner'] }] },
  });
  service.submitAction('run_1', 'tool_1', {
    error: { code: 'missing_subject', subject: 'partner', message: 'A required profile is missing.' },
  });

  const result = await agent.advance('run_1');
  assert.equal(result.status, 'requires_action');
  assert.equal(result.action?.type, 'interaction');
  assert.match(JSON.stringify(result.action?.payload), /required_input/);
  assert.equal(provider.requests.length, 0);
});

test('completing required input resumes the same local action without spending another tool round', async () => {
  const provider = new QueueProvider([{ kind: 'final', text: 'The provider must not be called for a local retry.' }]);
  const { service, agent } = runtime(provider, 1);
  service.requireAction('run_1', {
    id: 'tool_missing_profile',
    type: 'astrology_tool',
    tool: 'request_astrology_evidence',
    payload: { requests: [{ capability: 'relationship.synastry', subjects: ['primary', 'partner'] }] },
  });
  service.submitAction('run_1', 'tool_missing_profile', {
    error: { code: 'missing_subject', subject: 'partner', message: 'A required profile is missing.' },
  });

  const required = await agent.advance('run_1');
  const interactionID = required.action?.id;
  assert.equal(required.action?.type, 'interaction');
  assert.ok(interactionID);
  service.submitAction('run_1', interactionID!, {
    approved: true,
    fields: { relationship_person: 'Bill' },
    resolved_subjects: { secondary: 'person_bill' },
  });

  const resumed = await agent.advance('run_1');
  assert.equal(resumed.action?.type, 'astrology_tool');
  assert.equal(service.getRun('run_1').toolRounds, 1);
  assert.deepEqual((resumed.action?.payload as any).requests[0].subjects, ['primary', 'person_bill']);
  assert.equal((resumed.action?.payload as any).retry_of, 'tool_missing_profile');
  assert.equal((resumed.action?.payload as any).evidence_round, 1);
  assert.equal(provider.requests.length, 0);
});

test('a structured local missing-input error can request profile, location, and date range together', async () => {
  const provider = new QueueProvider([{ kind: 'final', text: 'The provider must not be called while local inputs are missing.' }]);
  const { service, agent } = runtime(provider);
  service.requireAction('run_1', {
    id: 'tool_missing_inputs',
    type: 'astrology_tool',
    tool: 'request_astrology_evidence',
    payload: { requests: [{ capability: 'you.transit', subjects: ['primary'], locations: ['analysis_location'], time_scope: { end: '2027-01-01' } }] },
  });
  service.submitAction('run_1', 'tool_missing_inputs', {
    error: {
      code: 'missing_required_input',
      requirements: [
        { id: 'primary_profile', type: 'profile', required: true },
        { id: 'analysis_location', type: 'location', required: true },
        { id: 'analysis_time_range', type: 'date_range', required: true },
      ],
    },
  });

  const result = await agent.advance('run_1');
  const requirements = (result.action?.payload as any).interaction.requirements;
  assert.equal(result.action?.type, 'interaction');
  assert.deepEqual(requirements.map((item: any) => item.type), ['profile', 'location', 'date_range']);
  assert.equal(provider.requests.length, 0);
});

test('a paid unselected question without astrology intent gets a non-billable prompt', async () => {
  const db = createTestDatabase();
  const credits = new SqliteCreditRepository(db);
  const accounts = new SqliteAccountRepository(db);
  const identity = accounts.findOrCreateIdentity('agent_runtime_paid_fixture');
  const account = accounts.createAccount(identity.identityId, 1);
  const wallet = credits.createWallet(account.accountId, 1);
  const runs = new SqliteRunRepository(db);
  const service = new RunService(runs, credits);
  service.createRun({
    runId: 'run_paid_no_evidence', walletId: wallet.walletId, creditsRequired: 1,
    payload: { question: 'career?', clientCapabilities: ['you.transit'], draftContext: [] },
  });
  service.startReasoning('run_paid_no_evidence');
  const agent = new AstrologyAgentRuntime(
    service,
    new QueueProvider([
      { kind: 'final', text: 'Hi' },
      { kind: 'final', text: 'Still no astrology intent.' },
    ]),
    { maxToolRounds: 2 },
  );

  const result = await agent.advance('run_paid_no_evidence');
  assert.equal(result.status, 'completed');
  assert.match(JSON.stringify(service.getRun('run_paid_no_evidence').payload), /astrology analysis/i);
  service.acknowledge('run_paid_no_evidence');
  assert.equal(service.getRun('run_paid_no_evidence').status, 'acknowledged');
  assert.equal(credits.getReservationByRun('run_paid_no_evidence')?.status, 'released');
  assert.equal(credits.getWallet(wallet.walletId)?.availableBalance, 1);
});

test('a model clarify-intent decision is shown as a localized non-billable prompt', async () => {
  const db = createTestDatabase();
  const credits = new SqliteCreditRepository(db);
  const accounts = new SqliteAccountRepository(db);
  const identity = accounts.findOrCreateIdentity('agent_runtime_intent_fixture');
  const account = accounts.createAccount(identity.identityId, 1);
  const wallet = credits.createWallet(account.accountId, 1);
  const runs = new SqliteRunRepository(db);
  const service = new RunService(runs, credits);
  service.createRun({
    runId: 'run_intent_clarify', walletId: wallet.walletId, creditsRequired: 1,
    payload: { question: 'hello', clientCapabilities: ['you.transit'], draftContext: [], language: 'zh-Hans' },
  });
  service.startReasoning('run_intent_clarify');
  const provider = new QueueProvider([{
    kind: 'interaction',
    interaction: { kind: 'clarify_intent', purpose: 'astrology_intent', prompt: 'Please ask about astrology.' },
  }]);
  const agent = new AstrologyAgentRuntime(service, provider, { maxToolRounds: 2 });

  const result = await agent.advance('run_intent_clarify');

  assert.equal(result.status, 'completed');
  assert.match(JSON.stringify(service.getRun('run_intent_clarify').payload), /占星分析/);
  service.acknowledge('run_intent_clarify');
  assert.equal(credits.getReservationByRun('run_intent_clarify')?.status, 'released');
  assert.equal(provider.requests.length, 1);
});

test('a no-evidence final is re-evaluated and can become an astrology tool request', async () => {
  const provider = new QueueProvider([
    { kind: 'final', text: 'I need to understand your request first.' },
    { kind: 'astrology_tool', requests: [{ capability: 'you.transit', subjects: ['primary'] }], reason: 'The question asks about current astrology timing.' },
  ]);
  const { service, agent } = runtime(provider, 2, [], undefined, false, 'en', 1);

  const result = await agent.advance('run_1');

  assert.equal(result.action?.type, 'astrology_tool');
  assert.equal(provider.requests.length, 2);
  assert.match(provider.requests[1]?.repairInstruction ?? '', /clear astrology intent/i);
  assert.equal(service.getRun('run_1').toolRounds, 1);
});

test('a paid ungrounded final after evidence is rejected so the route can release the reservation', async () => {
  const db = createTestDatabase();
  const credits = new SqliteCreditRepository(db);
  const accounts = new SqliteAccountRepository(db);
  const identity = accounts.findOrCreateIdentity('agent_runtime_paid_fallback_fixture');
  const account = accounts.createAccount(identity.identityId, 1);
  const wallet = credits.createWallet(account.accountId, 1);
  const runs = new SqliteRunRepository(db);
  const service = new RunService(runs, credits);
  service.createRun({
    runId: 'run_paid_fallback', walletId: wallet.walletId, creditsRequired: 1,
    payload: { question: 'career?', clientCapabilities: ['you.transit'], draftContext: [] },
  });
  service.startReasoning('run_paid_fallback');
  service.requireAction('run_paid_fallback', {
    id: 'evidence_1',
    type: 'astrology_tool',
    tool: 'request_astrology_evidence',
    payload: { requests: [{ capability: 'you.transit', subjects: ['primary'] }] },
  });
  service.submitAction('run_paid_fallback', 'evidence_1', {
    facts: [{ id: 'ev_1', fact_type: 'transit', data: {} }],
  });
  const agent = new AstrologyAgentRuntime(
    service,
    new QueueProvider([{
      kind: 'final',
      text: 'I could not safely validate the model output for this run.',
      structured: {
        answer: 'I could not safely validate the model output for this run.',
        keyFactors: [], timingWindows: [], chartRefs: [], limitations: ['Retry this analysis'], followUps: [],
      },
    }]),
    { maxToolRounds: 2 },
  );

  await assert.rejects(() => agent.advance('run_paid_fallback'), /usable|grounded|interpretation/i);
  service.fail('run_paid_fallback', 'non_billable_final');
  assert.equal(service.getRun('run_paid_fallback').status, 'failed');
  assert.equal(credits.getReservationByRun('run_paid_fallback')?.status, 'released');
  assert.equal(credits.getWallet(wallet.walletId)?.availableBalance, 1);
});


test('runtime preserves an explicitly selected Chart Mode capability and reviews autonomous expansion', async () => {
  const provider = new QueueProvider([{
    kind: 'astrology_tool',
    requests: [{ capability: 'you.secondary', subjects: ['primary'] }],
    reason: 'Model proposed a different technique.',
  }]);
  const { service, agent } = runtime(provider, 2, [
    { kind: 'chart', value: 'you.transit', title: 'Chart · Transit' },
  ]);
  await agent.advance('run_1');
  const action = service.getRun('run_1').pendingAction;
  assert.equal(action?.type, 'interaction');
  assert.match(JSON.stringify(action?.payload), /plan_review/);
  assert.match(JSON.stringify(action?.payload), /Transit/);
  assert.match(JSON.stringify(action?.payload), /Secondary/);
});

test('approved plan review resumes the original requests without another model question', async () => {
  const provider = new QueueProvider([{
    kind: 'astrology_tool',
    requests: [{ capability: 'you.current_sky', subjects: ['primary'] }],
    reason: 'The current sky is conditional and needs confirmation.',
  }]);
  const { service, agent } = runtime(provider, 2, [], ['you.current_sky']);

  const review = await agent.advance('run_1');
  assert.equal(review.action?.type, 'interaction');
  assert.equal((review.action?.payload as any).interaction.kind, 'plan_review');

  service.submitAction('run_1', review.action!.id, { approved: true });
  const resumed = await agent.advance('run_1');

  assert.equal(resumed.action?.type, 'astrology_tool');
  assert.equal(provider.requests.length, 1);
  assert.deepEqual((resumed.action?.payload as any).requests, [
    { capability: 'you.current_sky', subjects: ['primary'] },
  ]);
});

test('runtime forwards the Run AI data consent to the provider request', async () => {
  const provider = new QueueProvider([{ kind: 'final', text: 'A response.' }]);
  const { agent } = runtime(provider, 2, [], undefined, true);

  await agent.advance('run_1');

  assert.equal((provider.requests[0] as any).aiDataConsent, true);
});

test('runtime forwards the selected response language to the provider request', async () => {
  const provider = new QueueProvider([{ kind: 'final', text: '一个有依据的回答。' }]);
  const { agent } = runtime(provider, 2, [], undefined, false, 'zh-Hans');

  await agent.advance('run_1');

  assert.equal((provider.requests[0] as any).language, 'zh-Hans');
});

test('complete multi-step analysis keeps prior scope, collects local evidence, and acknowledges the paid run', async () => {
  const provider = new QueueProvider([
    {
      kind: 'astrology_tool',
      requests: [{ capability: 'you.transit', subjects: ['primary'] }],
      reason: 'Continue the previously selected transit analysis.',
    },
    {
      kind: 'final',
      text: 'The current pattern emphasizes deliberate adjustment.',
      structured: {
        answer: 'The current pattern emphasizes deliberate adjustment.',
        keyFactors: [{ title: 'Adjustment', summary: 'The collected evidence supports a measured response.', supportingEvidenceRefs: ['ev_transit'] }],
        timingWindows: [], chartRefs: [], limitations: [], followUps: [],
      },
    },
  ]);
  const { service, agent } = runtime(
    provider,
    2,
    [],
    ['you.natal', 'you.transit'],
    true,
    'en',
    1,
    {
      conversationHistory: [
        { role: 'user', kind: 'userMessage', text: 'Analyze the next three months. Selected context: Transit chart.' },
        { role: 'system', kind: 'chartReference', text: '1 chart analyzed' },
      ],
      recentChartContext: [{ chartKind: 'you.transit' }],
    },
  );

  const first = await agent.advance('run_1');
  assert.equal(first.action?.type, 'astrology_tool');
  assert.deepEqual(provider.requests[0]?.localMemory, (service.getRun('run_1').payload as any).localMemory);

  service.submitAction('run_1', first.action!.id, {
    facts: [{ id: 'ev_transit', fact_type: 'aspect', source_chart: 'you.transit', data: { kind: 'square' } }],
  });
  const completed = await agent.advance('run_1');
  assert.equal(completed.status, 'completed');
  assert.equal((service.getRun('run_1').payload as any).finalAnswer.structured.keyFactors[0].supportingEvidenceRefs[0], 'ev_transit');

  service.acknowledge('run_1');
  assert.equal(service.getRun('run_1').status, 'acknowledged');
});

test('an explicit chart draft context makes a greeting an analysis request', async () => {
  const provider = new QueueProvider([{ kind: 'final', text: 'Hi' }]);
  const { service, agent } = runtime(provider, 2, [
    { kind: 'chart', value: 'you.transit', title: 'Chart · Transit' },
  ]);

  const result = await agent.advance('run_1');

  assert.equal(result.status, 'requires_action');
  assert.equal(result.action?.type, 'astrology_tool');
});

test('runtime does not rewrite the chart scope selected by AI just because the question is a continuation', async () => {
  const provider = new QueueProvider([{
    kind: 'astrology_tool',
    requests: [{ capability: 'you.natal', subjects: ['primary'] }],
    reason: 'The model incorrectly switched scope.',
  }]);
  const { agent } = runtime(
    provider,
    2,
    [],
    ['you.natal', 'you.transit'],
    true,
    'en',
    1,
    {
      conversationHistory: [
        { role: 'user', kind: 'userMessage', text: 'Analyze my current transit chart.' },
        { role: 'system', kind: 'chartReference', text: '1 chart analyzed' },
      ],
      recentChartContext: [{ chartKind: 'you.transit', subjects: ['primary'], timeSummary: '2026-09-04' }],
    },
    'Continue',
  );

  const result = await agent.advance('run_1');

  assert.equal(result.action?.type, 'astrology_tool');
  assert.deepEqual((result.action?.payload as any).requests, [{ capability: 'you.natal', subjects: ['primary'] }]);
});

test('AI-selected timing follow-up keeps its transit year scope for local calculation', async () => {
  const provider = new QueueProvider([{
    kind: 'astrology_tool',
    requests: [{
      capability: 'you.transit',
      subjects: ['primary'],
      time_scope: { start: '2026-01-01', end: '2026-12-31' },
    }],
    reason: 'The previous answer offered a current-year timing follow-up.',
  }]);
  const { agent } = runtime(
    provider,
    2,
    [],
    ['you.natal', 'you.transit'],
    true,
    'zh-Hans',
    1,
    {
      conversationHistory: [
        { role: 'assistant', kind: 'assistantMessage', text: '如果你愿意，可以结合现实推运，看看今年哪些阶段会被触发。' },
      ],
      recentChartContext: [{ chartKind: 'you.natal', subjects: ['primary'] }],
    },
    '看看',
  );

  const result = await agent.advance('run_1');

  assert.equal(result.action?.type, 'astrology_tool');
  assert.deepEqual((result.action?.payload as any).requests, [{
    capability: 'you.transit',
    subjects: ['primary'],
    time_scope: {
      start: '2026-01-01',
      end: '2026-12-31',
      resolution: 'two_weeks',
    },
  }]);
});

test('AI-selected lunar return uses the structured capability request for local calculation', async () => {
  const provider = new QueueProvider([{
    kind: 'astrology_tool',
    requests: [{
      capability: 'you.lunar_return',
      subjects: ['primary'],
      time_scope: { date: '2026-09-07' },
      locations: ['analysis_location'],
    }],
    reason: 'The user selected a lunar return analysis.',
  }]);
  const { agent } = runtime(
    provider,
    2,
    [],
    ['you.natal', 'you.lunar_return'],
    true,
    'zh-Hans',
    1,
    null,
    '做月亮回归',
  );

  const result = await agent.advance('run_1');

  assert.equal(result.action?.type, 'astrology_tool');
  assert.deepEqual((result.action?.payload as any).requests, [{
    capability: 'you.lunar_return',
    subjects: ['primary'],
    time_scope: { date: '2026-09-07' },
    locations: ['analysis_location'],
  }]);
});

test('explicit natal continuation remains a valid scope change', async () => {
  const provider = new QueueProvider([{
    kind: 'astrology_tool',
    requests: [{ capability: 'you.natal', subjects: ['primary'] }],
    reason: 'The user explicitly asked for natal context.',
  }]);
  const { agent } = runtime(
    provider,
    2,
    [],
    ['you.natal', 'you.transit'],
    true,
    'en',
    1,
    { recentChartContext: [{ chartKind: 'you.transit', subjects: ['primary'] }] },
    'Continue with my natal chart',
  );

  const result = await agent.advance('run_1');

  assert.equal(result.action?.type, 'astrology_tool');
  assert.deepEqual((result.action?.payload as any).requests, [{ capability: 'you.natal', subjects: ['primary'] }]);
});

test('runtime forces a grounded final when the model repeats an already collected chart request', async () => {
  const request = { capability: 'you.transit', subjects: ['primary'] };
  const provider = new QueueProvider([
    { kind: 'astrology_tool', requests: [request], reason: 'Collect transit evidence.' },
    { kind: 'astrology_tool', requests: [request], reason: 'Collect transit evidence again.' },
    {
      kind: 'final',
      text: 'The supplied transit evidence points to a concentrated period of change.',
      structured: {
        answer: 'The supplied transit evidence points to a concentrated period of change.',
        keyFactors: [{ title: 'Change', summary: 'The supplied evidence is active.', supportingEvidenceRefs: ['ev_1'] }],
        timingWindows: [], chartRefs: [], limitations: [], followUps: [],
      },
    },
  ]);
  const { service, agent } = runtime(provider);

  const first = await agent.advance('run_1');
  service.submitAction('run_1', first.action!.id, {
    facts: [{ id: 'ev_1', fact_type: 'transit', data: {} }],
  });
  const result = await agent.advance('run_1');

  assert.equal(result.status, 'completed');
  assert.equal(provider.requests.length, 3);
  assert.equal(provider.requests[2]?.forceFinal, true);
  assert.match(provider.requests[2]?.repairInstruction ?? '', /already collected/i);
  assert.equal(service.getRun('run_1').pendingAction, null);
});

test('runtime asks the model to re-evaluate an answered interaction instead of repeating it', async () => {
  const repeatedInteraction = {
    kind: 'interaction' as const,
    interaction: {
      kind: 'analysis_choice' as const,
      purpose: 'focus',
      prompt: 'Which area should I focus on?',
      options: ['Career', 'Relationships'],
    },
  };
  const provider = new QueueProvider([
    repeatedInteraction,
    repeatedInteraction,
    {
      kind: 'interaction',
      interaction: {
        kind: 'clarify_intent',
        prompt: 'What time horizon should I use for the career analysis?',
        options: ['Next year', 'Longer term'],
      },
    },
  ]);
  const { service, agent } = runtime(provider);

  const first = await agent.advance('run_1');
  assert.equal(first.action?.type, 'interaction');
  service.submitAction('run_1', first.action!.id, { approved: true, selection: 'Career' });

  const result = await agent.advance('run_1');

  assert.equal(result.status, 'requires_action');
  assert.equal(provider.requests.length, 3);
  assert.equal(provider.requests[1]?.forceFinal, false);
  assert.match(provider.requests[2]?.repairInstruction ?? '', /already answered/i);
  assert.equal((result.action?.payload as any).interaction.kind, 'clarify_intent');
});

test('runtime completes safely when the model repeats an answered interaction after one correction', async () => {
  const repeatedInteraction = {
    kind: 'interaction' as const,
    interaction: {
      kind: 'analysis_choice' as const,
      purpose: 'focus',
      prompt: 'Which area should I focus on?',
      options: ['Career', 'Relationships'],
    },
  };
  const provider = new QueueProvider([
    repeatedInteraction,
    repeatedInteraction,
    repeatedInteraction,
  ]);
  const { service, agent } = runtime(provider, 2, [], ['you.transit'], true, 'en', 1);

  const first = await agent.advance('run_1');
  service.submitAction('run_1', first.action!.id, { approved: true, selection: 'Career' });

  const result = await agent.advance('run_1');

  assert.equal(result.status, 'completed');
  assert.match(JSON.stringify(service.getRun('run_1').payload), /could not produce a verifiable result/i);
  assert.equal(service.getRun('run_1').pendingAction, null);
  service.acknowledge('run_1');
  assert.equal(creditsStatus(service, 'run_1'), 'released');
});

test('runtime completes safely when the model repeats an already collected chart after one correction', async () => {
  const request = { capability: 'you.transit', subjects: ['primary'] };
  const provider = new QueueProvider([
    { kind: 'astrology_tool' as const, requests: [request], reason: 'Collect transit evidence.' },
    { kind: 'astrology_tool' as const, requests: [request], reason: 'Collect transit evidence again.' },
    { kind: 'astrology_tool' as const, requests: [request], reason: 'Still repeat the same chart.' },
  ]);
  const { service, agent } = runtime(provider, 2, [], ['you.transit'], true, 'en', 1);

  const first = await agent.advance('run_1');
  service.submitAction('run_1', first.action!.id, {
    facts: [{ id: 'ev_1', fact_type: 'transit', source_chart: 'you.transit', data: {} }],
  });

  const result = await agent.advance('run_1');

  assert.equal(result.status, 'completed');
  assert.match(JSON.stringify(service.getRun('run_1').payload), /could not produce a verifiable result/i);
  assert.equal(service.getRun('run_1').pendingAction, null);
  service.acknowledge('run_1');
  assert.equal(creditsStatus(service, 'run_1'), 'released');
});

function creditsStatus(service: RunService, runId: string): string | undefined {
  return (service as any).credits.getReservationByRun(runId)?.status;
}
