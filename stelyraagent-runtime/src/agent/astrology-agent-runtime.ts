import { randomUUID } from 'node:crypto';
import type { AstrologyEvidenceRequest, InteractionDecision, InteractionRequirement, ModelProvider, ModelProviderRequest, ProviderDecision, ProviderUsage } from '../providers/model-provider.ts';
import type { ModelProviderResolver } from '../providers/provider-registry.ts';
import type { ModelPolicy } from '../policy/model-catalog.ts';
import type { RunService, RuntimeAction } from '../run/run-service.ts';
import { AnalysisPlanCompiler, type DraftContextValue } from './analysis-plan-compiler.ts';
import { EvidenceRoundPolicy } from '../planning/evidence-round-policy.ts';
import { ThemePolicyCatalog } from '../themes/theme-policy.ts';
import { capabilityPolicy } from '../capabilities/catalog.ts';
import { localizedAgentCopy, normalizeOutputLanguage } from '../policy/output-language.ts';
import { formatStructuredFinalAnswer } from '../policy/final-answer-format.ts';

export interface AgentRuntimeOptions {
  maxToolRounds: number;
  maxOutputTokens?: number;
  evidenceTargetTokens?: number;
  finalizationReserveTokens?: number;
}

export interface AgentAdvanceResult {
  status: 'requires_action' | 'completed';
  action?: RuntimeAction;
}

export class AstrologyAgentRuntime {
  private readonly runs: RunService;
  private readonly provider: ModelProvider | null;
  private readonly providerResolver: ModelProviderResolver | null;
  private readonly compiler: AnalysisPlanCompiler;
  private readonly evidenceRounds = new EvidenceRoundPolicy();
  private readonly themes = new ThemePolicyCatalog();
  private readonly options: Required<AgentRuntimeOptions>;

  constructor(
    runs: RunService,
    provider: ModelProvider | ModelProviderResolver,
    options: AgentRuntimeOptions,
    compiler = new AnalysisPlanCompiler(),
  ) {
    this.runs = runs;
    if ('generate' in provider && typeof provider.generate === 'function') {
      this.provider = provider as ModelProvider;
      this.providerResolver = null;
    } else {
      this.provider = null;
      this.providerResolver = provider as ModelProviderResolver;
    }
    this.compiler = compiler;
    this.options = {
      maxToolRounds: options.maxToolRounds,
      maxOutputTokens: options.maxOutputTokens ?? 8_192,
      evidenceTargetTokens: options.evidenceTargetTokens ?? 16_000,
      finalizationReserveTokens: options.finalizationReserveTokens ?? 2_000,
    };
  }

  async advance(runId: string): Promise<AgentAdvanceResult> {
    const run = this.runs.getRun(runId);
    if (!['reasoning', 'resuming'].includes(run.status)) {
      throw new Error(`Run cannot advance from status ${run.status}`);
    }

    const payload = run.payload ?? {};
    const question = typeof payload.question === 'string' ? payload.question : '';
    const clientCapabilities = Array.isArray(payload.clientCapabilities)
      ? payload.clientCapabilities.filter((v): v is string => typeof v === 'string')
      : [];
    const draftContext = Array.isArray(payload.draftContext)
      ? payload.draftContext.filter(isDraftContextValue)
      : [];
    const actionResults = Array.isArray(payload.actionResults)
      ? payload.actionResults.filter((v): v is Record<string, unknown> => !!v && typeof v === 'object')
      : [];
    const creditsRequired = typeof payload.creditsRequired === 'number' ? payload.creditsRequired : 1;
    const localMemory = asRecord(payload.localMemory);
    const aiDataConsent = payload.aiDataConsent === true;
    const language = normalizeOutputLanguage(payload.language);
    const resumedInteraction = this.resumeAfterInteraction({
      runId,
      question,
      clientCapabilities,
      draftContext,
      actionResults,
      creditsRequired,
      toolRounds: run.toolRounds,
      language,
    });
    if (resumedInteraction) return resumedInteraction;

    const resumedLocalFailure = this.resumeAfterLocalToolFailure({
      runId,
      question,
      clientCapabilities,
      draftContext,
      actionResults,
      creditsRequired,
      toolRounds: run.toolRounds,
      language,
    });
    if (resumedLocalFailure) return resumedLocalFailure;

    const selection = this.resolveProvider(payload);
    const provider = selection.provider;
    const limits = selection.policy;
    this.runs.recordProvider(runId, provider.name, provider.model);

    const request = {
      runId,
      question,
      clientCapabilities,
      draftContext,
      actionResults,
      orchestrationPolicy: this.buildOrchestrationPolicy(draftContext, clientCapabilities, limits),
      localMemory,
      aiDataConsent,
      language,
      forceFinal: run.toolRounds >= limits.maxToolRounds,
      maxOutputTokens: limits.maxOutputTokens,
      maxInputTokens: Math.max(0, limits.maxInputTokens - run.inputTokens),
      maxProviderCost: Math.max(0, limits.maxProviderCost - run.providerCost),
      inputCostPerMillion: limits.inputCostPerMillion,
      outputCostPerMillion: limits.outputCostPerMillion,
      reasoningEffort: limits.reasoningEffort,
    };

    let decision = await provider.generate(request);
    if (decision.usage) this.runs.recordUsage(runId, decision.usage);

    // A chart/theme chip is explicit user intent. Keep the model in the loop
    // so autonomous expansion can still receive a deterministic plan review,
    // but do not allow a greeting/final response to discard the selected plan.
    if (actionResults.length === 0 && hasExplicitAnalysisDraft(draftContext) && decision.kind !== 'astrology_tool') {
      const explicitPlan = this.compiler.compile({
        question,
        clientCapabilities,
        draftContext,
        candidateRequests: [],
        actionResults,
        creditsRequired,
        language,
      });
      if (explicitPlan.kind === 'interaction') {
        return this.requireInteraction(runId, explicitPlan.interaction, explicitPlan.resumeRequests);
      }
      if (explicitPlan.requests.length > 0) {
        decision = {
          kind: 'astrology_tool',
          requests: explicitPlan.requests,
          reason: 'Execute the explicitly selected chart or theme before interpreting the result.',
          usage: decision.usage,
        };
      }
    }

    // With no selected chart/theme, the question still needs an intent
    // decision. The model receives greetings, auxiliary text, unrelated
    // requests, and profanity as data, but a no-evidence final must never be
    // treated as a paid astrology answer. Give the model one bounded
    // re-evaluation; unresolved intent becomes a non-billable prompt.
    if (
      this.requiresAuthoritativeEvidence(runId, creditsRequired)
      && actionResults.length === 0
      && !hasExplicitAnalysisDraft(draftContext)
    ) {
      decision = await this.resolveUnselectedIntent({
        runId,
        provider,
        request,
        decision,
        language,
      });
    }

    if (decision.kind === 'astrology_tool' && hasCollectedEquivalentAstrologyRequest(decision.requests, actionResults)) {
      const correctionRequest = subtractProviderUsage(request, decision.usage);
      decision = await provider.generate({
        ...correctionRequest,
        forceFinal: true,
        repairInstruction: 'The requested astrology evidence is already collected with the same scope. Re-evaluate the existing authoritative evidence and return a grounded final answer or request only a genuinely new authorized scope. Do not repeat the same astrology calculation.',
      });
      if (decision.usage) this.runs.recordUsage(runId, decision.usage);
      if (decision.kind === 'astrology_tool' && hasCollectedEquivalentAstrologyRequest(decision.requests, actionResults)) {
        decision = this.repeatedLoopFallbackFinal(language);
      }
    }

    if (decision.kind === 'astrology_tool' && run.toolRounds >= limits.maxToolRounds) {
      try {
        decision = await provider.generate({
          ...subtractProviderUsage(request, decision.usage),
          forceFinal: true,
        });
        if (decision.usage) this.runs.recordUsage(runId, decision.usage);
      } catch {
        decision = this.fallbackBudgetFinal(language);
      }
      if (decision.kind !== 'final') {
        if (decision.kind === 'astrology_tool' && hasCollectedEquivalentAstrologyRequest(decision.requests, actionResults)) {
          throw new Error('Model repeated an already collected astrology calculation at the tool-round limit');
        }
        decision = this.fallbackBudgetFinal(language);
      }
    }

    if (decision.kind === 'interaction' && hasAnsweredEquivalentInteraction(decision.interaction, actionResults, localMemory)) {
      const correctionRequest = subtractProviderUsage(request, decision.usage);
      decision = await provider.generate({
        ...correctionRequest,
        repairInstruction: 'The proposed interaction repeats a question that is already answered in interaction_history. Re-evaluate the cumulative answers and either request only a genuinely unresolved item, request an authorized astrology calculation, or return a final answer. Do not repeat the answered interaction.',
      });
      if (decision.usage) this.runs.recordUsage(runId, decision.usage);
      if (decision.kind === 'interaction' && hasAnsweredEquivalentInteraction(decision.interaction, actionResults, localMemory)) {
        decision = this.repeatedLoopFallbackFinal(language);
      }
    }

    return this.applyDecision(
      runId,
      decision,
      clientCapabilities,
      draftContext,
      actionResults,
      creditsRequired,
      question,
      run.toolRounds,
      language,
    );
  }

  private applyDecision(
    runId: string,
    decision: ProviderDecision,
    clientCapabilities: string[],
    draftContext: DraftContextValue[],
    actionResults: Array<Record<string, unknown>>,
    creditsRequired: number,
    question: string,
    toolRounds: number,
    language: string,
  ): AgentAdvanceResult {
    if (decision.kind === 'final') {
      if (decision.nonBillable === true) {
        this.runs.complete(runId, {
          text: decision.text,
          structured: decision.structured ?? null,
          title: decision.title ?? null,
          budgetLimited: decision.budgetLimited ?? false,
          nonBillable: true,
        });
        return { status: 'completed' };
      }
      if (this.requiresAuthoritativeEvidence(runId, creditsRequired)) {
        if (!hasUsableEvidence(actionResults)) {
          throw new Error('No usable authoritative astrology evidence is available for this paid run');
        }
        if (!hasGroundedFinal(decision, actionResults)) {
          throw new Error('No usable grounded final answer is available for this paid run');
        }
      }
      const structured = decision.structured ?? null;
      this.runs.complete(runId, {
        text: structured ? formatStructuredFinalAnswer(structured, language, 12_000, decision.title) : decision.text,
        structured,
        title: decision.title ?? null,
        budgetLimited: decision.budgetLimited ?? false,
      });
      return { status: 'completed' };
    }

    if (decision.kind === 'interaction') {
      return this.requireInteraction(runId, decision.interaction);
    }

    const compiled = this.compiler.compile({
      question,
      clientCapabilities,
      draftContext,
      candidateRequests: decision.requests,
      actionResults,
      creditsRequired,
      language,
    });
    if (compiled.kind === 'interaction') {
      return this.requireInteraction(runId, compiled.interaction, compiled.resumeRequests);
    }

    return this.applyCompiledRequests(runId, compiled.requests, decision.reason, actionResults, toolRounds);
  }

  private async resolveUnselectedIntent(input: {
    runId: string;
    provider: ModelProvider;
    request: ModelProviderRequest;
    decision: ProviderDecision;
    language: string;
  }): Promise<ProviderDecision> {
    const { decision, language } = input;
    if (decision.kind === 'interaction' && isAstrologyIntentClarification(decision.interaction)) {
      return this.intentPromptFinal(language);
    }
    if (decision.kind !== 'final') return decision;
    if (decision.nonBillable === true) return this.intentPromptFinal(language);

    const reevaluated = await input.provider.generate({
      ...subtractProviderUsage(input.request, decision.usage),
      forceFinal: input.request.forceFinal,
      repairInstruction: [
        'No authoritative astrology evidence has been collected and no chart or theme was selected.',
        'Re-evaluate the user question as data: if it contains a clear astrology intent, return one authorized astrology_tool request; otherwise return clarify_intent with purpose=astrology_intent and a short prompt in the requested language asking for an astrology-related question.',
        'Do not return a final astrology answer without evidence.',
      ].join(' '),
    });
    if (reevaluated.usage) this.runs.recordUsage(input.runId, reevaluated.usage);
    if (reevaluated.kind === 'interaction' && isAstrologyIntentClarification(reevaluated.interaction)) {
      return this.intentPromptFinal(language);
    }
    if (reevaluated.kind === 'final') return this.intentPromptFinal(language);
    return reevaluated;
  }

  private applyCompiledRequests(
    runId: string,
    requests: AstrologyEvidenceRequest[],
    reason: string,
    actionResults: Array<Record<string, unknown>>,
    toolRounds: number,
    retryOf?: string,
  ): AgentAdvanceResult {
    const isRetry = typeof retryOf === 'string' && retryOf.length > 0;
    const evidenceRound = isRetry ? Math.max(1, toolRounds) : toolRounds + 1;
    this.evidenceRounds.assertAllowed({
      round: evidenceRound,
      actionResults,
      requests,
    });

    const action: RuntimeAction = {
      id: randomUUID(),
      type: 'astrology_tool',
      tool: 'request_astrology_evidence',
      payload: {
        requests,
        reason,
        evidence_round: evidenceRound,
        ...(isRetry ? { retry_of: retryOf } : {}),
      },
    };
    this.runs.requireAction(runId, action);
    return { status: 'requires_action', action };
  }

  private requireInteraction(
    runId: string,
    interaction: InteractionDecision,
    resumeRequests: AstrologyEvidenceRequest[] = [],
    retryOf?: string,
  ): AgentAdvanceResult {
    const action: RuntimeAction = {
      id: randomUUID(),
      type: 'interaction',
      payload: {
        interaction,
        ...(resumeRequests.length > 0 ? { resume_requests: resumeRequests } : {}),
        ...(retryOf ? { retry_of: retryOf } : {}),
      },
    };
    this.runs.requireAction(runId, action);
    return { status: 'requires_action', action };
  }

  private resumeAfterInteraction(input: {
    runId: string;
    question: string;
    clientCapabilities: string[];
    draftContext: DraftContextValue[];
    actionResults: Array<Record<string, unknown>>;
    creditsRequired: number;
    toolRounds: number;
    language: string;
  }): AgentAdvanceResult | null {
    const record = input.actionResults.at(-1);
    const action = asRecord(record?.action);
    const payload = asRecord(action?.payload);
    const interaction = asRecord(payload?.interaction);
    if (action?.type !== 'interaction' || !interaction || !Array.isArray(payload?.resume_requests)) return null;

    const result = asRecord(record?.result);
    const kind = typeof interaction.kind === 'string' ? interaction.kind : '';
    if (result?.declined === true && (kind === 'required_input' || kind === 'plan_review')) {
      throw new Error(`The ${kind.replace('_', ' ')} was declined before the paid analysis could continue`);
    }

    const compiled = this.compiler.compile({
      question: input.question,
      clientCapabilities: input.clientCapabilities,
      draftContext: input.draftContext,
      candidateRequests: runtimeRequests(payload.resume_requests),
      actionResults: input.actionResults,
      creditsRequired: input.creditsRequired,
      language: input.language,
    });
    if (compiled.kind === 'interaction') {
      return this.requireInteraction(
        input.runId,
        compiled.interaction,
        compiled.resumeRequests,
        typeof payload.retry_of === 'string' ? payload.retry_of : undefined,
      );
    }
    return this.applyCompiledRequests(
      input.runId,
      compiled.requests,
      'Resume the authorized astrology calculation after receiving the required input.',
      input.actionResults,
      input.toolRounds,
      typeof payload.retry_of === 'string' ? payload.retry_of : undefined,
    );
  }

  private resumeAfterLocalToolFailure(input: {
    runId: string;
    question: string;
    clientCapabilities: string[];
    draftContext: DraftContextValue[];
    actionResults: Array<Record<string, unknown>>;
    creditsRequired: number;
    toolRounds: number;
    language: string;
  }): AgentAdvanceResult | null {
    const failure = latestLocalToolFailure(input.actionResults);
    if (!failure) return null;

    const action = asRecord(failure.record.action);
    const actionPayload = asRecord(action?.payload);
    const requests = runtimeRequests(actionPayload?.requests);
    const laterRequiredInput = input.actionResults
      .slice(failure.index + 1)
      .some((record) => interactionKind(record) === 'required_input');

    if (!laterRequiredInput) {
      const interaction = interactionForLocalFailure(failure.code, failure.value, failure.details, input.language);
      if (interaction) {
        return this.requireInteraction(input.runId, interaction, requests, failure.actionID);
      }
      throw new Error(`Local astrology calculation failed: ${failure.message}`);
    }

    const latestRequired = [...input.actionResults]
      .slice(failure.index + 1)
      .reverse()
      .find((record) => interactionKind(record) === 'required_input');
    if (asRecord(latestRequired?.result)?.declined === true) {
      throw new Error('Required astrology input was declined before calculation could continue');
    }

    const compiled = this.compiler.compile({
      question: input.question,
      clientCapabilities: input.clientCapabilities,
      draftContext: input.draftContext,
      candidateRequests: requests,
      actionResults: input.actionResults,
      creditsRequired: input.creditsRequired,
      language: input.language,
    });
    if (compiled.kind === 'interaction') {
      return this.requireInteraction(input.runId, compiled.interaction, compiled.resumeRequests ?? requests, failure.actionID);
    }
    return this.applyCompiledRequests(
      input.runId,
      compiled.requests,
      'Resume the local astrology calculation after receiving the required input.',
      input.actionResults,
      input.toolRounds,
      failure.actionID,
    );
  }

  private requiresAuthoritativeEvidence(runId: string, creditsRequired: number): boolean {
    return creditsRequired > 0 && this.runs.getRun(runId).walletId !== null;
  }

  private buildOrchestrationPolicy(
    draftContext: DraftContextValue[],
    clientCapabilities: string[],
    limits: Pick<ModelPolicy, 'evidenceTargetTokens' | 'maxToolRounds' | 'maxInputTokens' | 'maxOutputTokens' | 'maxProviderCost' | 'inputCostPerMillion' | 'outputCostPerMillion' | 'reasoningEffort'>,
  ): Record<string, unknown> {
    const themeChip = draftContext.find((item) => item.kind === 'theme');
    let theme = undefined as ReturnType<ThemePolicyCatalog['definition']> | undefined;
    if (themeChip && typeof themeChip.value === 'string') theme = this.themes.definition(themeChip.value);
    if (!theme && themeChip && typeof themeChip.title === 'string') {
      theme = this.themes.definition(themeChip.title.replace(/^Theme\s*·\s*/i, '').trim());
    }
    return {
      theme: theme ? {
        id: theme.id,
        title: theme.title,
        people: theme.people,
        reportSections: theme.reportSections,
        safetyBoundary: theme.safetyBoundary ?? null,
        allowedCapabilities: [...this.themes.allowedAutonomousCapabilities(theme.id)],
      } : null,
      capabilityPolicies: clientCapabilities
        .map((id) => capabilityPolicy(id))
        .filter((value): value is NonNullable<typeof value> => !!value)
        .map((value) => ({
          id: value.id,
          autonomy: value.agentAutonomy,
          userSelectable: value.userSelectable,
          defaultThemeRecipe: value.defaultThemeRecipe,
        })),
      evidence: {
        targetTokens: limits.evidenceTargetTokens,
        finalizationReserveTokens: this.options.finalizationReserveTokens,
        maxLocalRounds: limits.maxToolRounds,
        maxInputTokens: limits.maxInputTokens,
        maxOutputTokens: limits.maxOutputTokens,
        maxProviderCost: limits.maxProviderCost,
        inputCostPerMillion: limits.inputCostPerMillion,
        outputCostPerMillion: limits.outputCostPerMillion,
        reasoningEffort: limits.reasoningEffort ?? null,
      },
    };
  }


  private resolveProvider(payload: Record<string, unknown>): { provider: ModelProvider; policy: ModelPolicy } {
    if (this.providerResolver) {
      const modelId = typeof payload.modelId === 'string' ? payload.modelId : '';
      if (!modelId) throw new Error('Run is missing server-selected model policy');
      return this.providerResolver.resolve(modelId);
    }
    if (!this.provider) throw new Error('No model provider configured');
    return {
      provider: this.provider,
      policy: {
        id: 'legacy-static', label: 'Legacy Static', provider: 'deepseek', providerModel: this.provider.model,
        creditsRequired: 1, maxInputTokens: 64_000, maxOutputTokens: this.options.maxOutputTokens,
        maxToolRounds: this.options.maxToolRounds, evidenceTargetTokens: this.options.evidenceTargetTokens,
        maxProviderCost: 1, inputCostPerMillion: 1, outputCostPerMillion: 4, enabled: true, agentEligible: true,
      },
    };
  }

  private fallbackBudgetFinal(language = 'en'): ProviderDecision {
    const answer = localizedAgentCopy('budgetFallbackPrompt', language);
    return {
      kind: 'final',
      budgetLimited: true,
      nonBillable: true,
      text: answer,
    };
  }

  private repeatedLoopFallbackFinal(language = 'en'): ProviderDecision {
    const answer = localizedAgentCopy('safeFallbackPrompt', language);
    return {
      kind: 'final',
      text: answer,
      structured: {
        answer,
        keyFactors: [],
        timingWindows: [],
        chartRefs: [],
        limitations: [],
        followUps: [],
      },
      nonBillable: true,
    };
  }

  private intentPromptFinal(language = 'en'): ProviderDecision {
    const answer = localizedAgentCopy('astrologyIntentPrompt', language);
    return {
      kind: 'final',
      text: answer,
      structured: {
        answer,
        keyFactors: [],
        timingWindows: [],
        chartRefs: [],
        limitations: [],
        followUps: [],
      },
      nonBillable: true,
    };
  }
}

function isDraftContextValue(value: unknown): value is DraftContextValue {
  return !!value && typeof value === 'object';
}

function asRecord(value: unknown): Record<string, unknown> | null {
  return value && typeof value === 'object' && !Array.isArray(value)
    ? value as Record<string, unknown>
    : null;
}

function runtimeRequests(value: unknown): AstrologyEvidenceRequest[] {
  if (!Array.isArray(value) || value.length === 0) throw new Error('Local astrology action did not contain usable requests');
  return value.map((raw) => {
    const request = asRecord(raw);
    if (!request) throw new Error('Local astrology action contained a malformed request');
    const capability = typeof request?.capability === 'string' ? request.capability : '';
    const subjects = Array.isArray(request?.subjects)
      ? request.subjects.filter((item): item is string => typeof item === 'string' && item.trim().length > 0)
      : [];
    if (!capability || subjects.length === 0) throw new Error('Local astrology action contained a malformed request');
    const timeScope = asRecord(request.time_scope);
    const locations = Array.isArray(request.locations)
      ? request.locations.filter((item): item is string => typeof item === 'string' && item.trim().length > 0)
      : undefined;
    return {
      capability,
      subjects,
      ...(timeScope ? { time_scope: timeScope } : {}),
      ...(locations && locations.length > 0 ? { locations } : {}),
    };
  });
}

function latestLocalToolFailure(actionResults: Array<Record<string, unknown>>): {
  index: number;
  record: Record<string, unknown>;
  actionID: string;
  code: string;
  value?: string;
  message: string;
  details: Record<string, unknown>;
} | null {
  for (let index = actionResults.length - 1; index >= 0; index -= 1) {
    const record = actionResults[index];
    const action = asRecord(record?.action);
    if (action?.type !== 'astrology_tool') continue;
    if (typeof action.id !== 'string' || !action.id) return null;
    const result = asRecord(record.result);
    const error = asRecord(result?.error);
    if (!error || typeof error.code !== 'string') return null;
    return {
      index,
      record,
      actionID: action.id,
      code: error.code,
      value: typeof error.subject === 'string'
        ? error.subject
        : typeof error.location === 'string'
          ? error.location
          : undefined,
      message: typeof error.message === 'string' ? error.message : error.code,
      details: error,
    };
  }
  return null;
}

function interactionKind(record: Record<string, unknown> | undefined): string | null {
  const action = asRecord(record?.action);
  const payload = asRecord(action?.payload);
  const interaction = asRecord(payload?.interaction);
  return typeof interaction?.kind === 'string' ? interaction.kind : null;
}

function interactionForLocalFailure(
  code: string,
  value?: string,
  details: Record<string, unknown> = {},
  language = 'en',
): InteractionDecision | null {
  if (code === 'missing_required_input') {
    const requirements = parseMissingInputRequirements(details.requirements);
    if (requirements.length === 0) return null;
    return requiredInputInteraction(requirements, localizedAgentCopy('missingInformationPrompt', language));
  }
  let requirement;
  let prompt: string;
  switch (code) {
    case 'missing_subject': {
      const primary = value === 'primary';
      requirement = {
        id: primary ? 'primary_profile' : 'relationship_person',
        type: 'profile' as const,
        role: (primary ? 'primary' : 'secondary') as 'primary' | 'secondary',
        label: primary
          ? localizedAgentCopy('primaryProfileLabel', language)
          : localizedAgentCopy('secondaryProfileLabel', language),
        required: true,
        allowCreate: true,
        ...(value ? { requestedId: value } : {}),
      };
      prompt = primary
        ? localizedAgentCopy('completePrimaryProfilePrompt', language)
        : localizedAgentCopy('completeSecondaryProfilePrompt', language);
      break;
    }
    case 'relationship_needs_two_subjects':
      requirement = {
        id: 'relationship_person', type: 'profile' as const, role: 'secondary' as const,
        label: localizedAgentCopy('secondaryProfileLabel', language), required: true, allowCreate: true,
      };
      prompt = localizedAgentCopy('requiredProfilePrompt', language);
      break;
    case 'missing_location':
      requirement = {
        id: 'analysis_location', type: 'location' as const, role: 'target' as const,
        label: localizedAgentCopy('analysisLocationLabel', language), required: true, allowCreate: true,
        ...(value ? { requestedId: value } : {}),
      };
      prompt = localizedAgentCopy('chooseLocationPrompt', language);
      break;
    case 'missing_date':
      requirement = {
        id: 'analysis_date', type: 'date' as const, role: 'target' as const,
        label: localizedAgentCopy('analysisDateLabel', language), required: true,
      };
      prompt = localizedAgentCopy('chooseDatePrompt', language);
      break;
    case 'missing_time_scope':
      requirement = {
        id: 'analysis_time_range', type: 'date_range' as const, role: 'target' as const,
        label: localizedAgentCopy('analysisPeriodLabel', language), required: true,
      };
      prompt = localizedAgentCopy('choosePeriodPrompt', language);
      break;
    default:
      return null;
  }
  return requiredInputInteraction([requirement], prompt);
}

function requiredInputInteraction(
  requirements: InteractionRequirement[],
  prompt: string,
): InteractionDecision {
  return {
    kind: 'required_input',
    prompt,
    requirements,
    fields: requirements.map((requirement) => ({
      id: requirement.id,
      type: requirement.type,
      label: requirement.label,
      required: requirement.required,
    })),
  };
}

function parseMissingInputRequirements(value: unknown): InteractionRequirement[] {
  if (!Array.isArray(value)) return [];
  const result: InteractionRequirement[] = [];
  const seen = new Set<string>();
  for (const raw of value.slice(0, 4)) {
    const item = asRecord(raw);
    const id = typeof item?.id === 'string' ? item.id : '';
    const type = typeof item?.type === 'string' ? item.type : '';
    if (!id || seen.has(`${type}|${id}`)) continue;
    let requirement: InteractionRequirement | null = null;
    if (type === 'profile') {
      const primary = id === 'primary_profile';
      const role = primary ? 'primary' : id.startsWith('subject_profile_') ? 'subject' : 'secondary';
      requirement = {
        id,
        type: 'profile',
        role,
        label: primary ? 'Your profile' : 'Other person',
        required: true,
        allowCreate: true,
      };
    } else if (type === 'location') {
      requirement = {
        id,
        type: 'location',
        role: 'target',
        label: 'Analysis location',
        required: true,
        allowCreate: true,
      };
    } else if (id === 'analysis_date' && type === 'date') {
      requirement = { id, type: 'date', role: 'target', label: 'Analysis date', required: true };
    } else if (id === 'analysis_time_range' && type === 'date_range') {
      requirement = { id, type: 'date_range', role: 'target', label: 'Analysis period', required: true };
    }
    if (requirement) {
      result.push(requirement);
      seen.add(`${type}|${id}`);
    }
  }
  return result;
}

function hasUsableEvidence(actionResults: Array<Record<string, unknown>>): boolean {
  return actionResults.some((record) => {
    const result = asRecord(record.result);
    if (!Array.isArray(result?.facts) || result.facts.length === 0) return false;
    return result.facts.some((fact) => !!asRecord(fact));
  });
}

function hasExplicitAnalysisDraft(draftContext: DraftContextValue[]): boolean {
  return draftContext.some((item) => item.kind === 'chart' || item.kind === 'theme');
}

function isAstrologyIntentClarification(interaction: InteractionDecision): boolean {
  return interaction.kind === 'clarify_intent'
    && (interaction.purpose === 'astrology_intent' || (
      (!interaction.options || interaction.options.length === 0)
      && (!interaction.fields || interaction.fields.length === 0)
    ));
}

function hasCollectedEquivalentAstrologyRequest(
  requests: AstrologyEvidenceRequest[],
  actionResults: Array<Record<string, unknown>>,
): boolean {
  if (requests.length === 0) return false;
  const collected = new Set<string>();
  for (const record of actionResults) {
    const action = asRecord(record.action);
    if (action?.type !== 'astrology_tool') continue;
    if (!hasUsableEvidence([record])) continue;
    const payload = asRecord(action.payload);
    const rawRequests = payload?.requests;
    if (!Array.isArray(rawRequests)) continue;
    try {
      for (const request of runtimeRequests(rawRequests)) collected.add(requestFingerprint(request));
    } catch {
      // A malformed historical action cannot authorize or block a new request.
    }
  }
  return requests.every((request) => collected.has(requestFingerprint(request)));
}

function requestFingerprint(request: AstrologyEvidenceRequest): string {
  return JSON.stringify({
    capability: request.capability,
    subjects: [...request.subjects].sort(),
    time_scope: stableValue(request.time_scope ?? null),
    locations: request.locations ? [...request.locations].sort() : null,
  });
}

function stableValue(value: unknown): unknown {
  if (Array.isArray(value)) return value.map(stableValue);
  const record = asRecord(value);
  if (!record) return value;
  return Object.fromEntries(Object.keys(record).sort().map((key) => [key, stableValue(record[key])]));
}

function hasGroundedFinal(
  decision: Extract<ProviderDecision, { kind: 'final' }>,
  actionResults: Array<Record<string, unknown>>,
): boolean {
  const structured = decision.structured;
  if (!structured || !structured.answer.trim()) return false;
  const evidenceIDs = new Set<string>();
  for (const record of actionResults) {
    const result = asRecord(record.result);
    const facts = Array.isArray(result?.facts) ? result.facts : [];
    for (const raw of facts) {
      const fact = asRecord(raw);
      if (typeof fact?.id === 'string' && fact.id.trim()) evidenceIDs.add(fact.id);
    }
  }
  const refs = [
    ...structured.keyFactors.flatMap((item) => item.supportingEvidenceRefs),
    ...structured.timingWindows.flatMap((item) => item.supportingEvidenceRefs ?? []),
  ];
  return refs.some((ref) => evidenceIDs.has(ref));
}

function hasAnsweredEquivalentInteraction(
  interaction: InteractionDecision,
  actionResults: Array<Record<string, unknown>>,
  localMemory: Record<string, unknown> | null,
): boolean {
  const fingerprint = interactionFingerprint(interaction);
  if (actionResults.some((record) => {
    const action = asRecord(record.action);
    const payload = asRecord(action?.payload);
    const previous = asRecord(payload?.interaction);
    const result = asRecord(record.result);
    return action?.type === 'interaction'
      && !!previous
      && interactionFingerprint(previous) === fingerprint
      && isSubmittedInteractionResult(result);
  })) return true;

  // Local memory is scoped to this conversation. Catch an identical prompt
  // answered in an earlier Run without sharing that state across chats.
  const history = Array.isArray(localMemory?.conversationHistory) ? localMemory.conversationHistory : [];
  for (let index = 0; index < history.length - 1; index += 1) {
    const previous = asRecord(history[index]);
    if (previous?.kind !== 'interaction'
      || normalizeInteractionText(previous.text) !== normalizeInteractionText(interaction.prompt)) continue;
    const next = asRecord(history[index + 1]);
    if (next?.kind === 'interactionResponse' && normalizeInteractionText(next.text)) return true;
  }
  return false;
}

function isSubmittedInteractionResult(result: Record<string, unknown> | null): boolean {
  if (!result) return false;
  return result.declined === true
    || typeof result.approved === 'boolean'
    || typeof result.selection === 'string'
    || !!asRecord(result.fields);
}

function interactionFingerprint(interaction: InteractionDecision | Record<string, unknown>): string {
  const requirements = Array.isArray(interaction.requirements)
    ? interaction.requirements
      .map((raw) => {
        const requirement = asRecord(raw);
        if (!requirement) return null;
        return {
          id: normalizeInteractionText(requirement.id),
          type: normalizeInteractionText(requirement.type),
          role: normalizeInteractionText(requirement.role),
          required: requirement.required === true,
        };
      })
      .filter((value): value is NonNullable<typeof value> => !!value)
      .sort((a, b) => JSON.stringify(a).localeCompare(JSON.stringify(b)))
    : [];
  const options = Array.isArray(interaction.options)
    ? interaction.options
      .filter((value): value is string => typeof value === 'string')
      .map(normalizeInteractionText)
      .sort()
    : [];
  return JSON.stringify({
    kind: normalizeInteractionText(interaction.kind),
    purpose: normalizeInteractionText(interaction.purpose),
    prompt: requirements.length > 0 || options.length > 0 ? '' : normalizeInteractionText(interaction.prompt),
    options,
    requirements,
  });
}

function normalizeInteractionText(value: unknown): string {
  return typeof value === 'string' ? value.trim().toLocaleLowerCase().replace(/\s+/g, ' ') : '';
}

function subtractProviderUsage(request: ModelProviderRequest, usage?: ProviderUsage): ModelProviderRequest {
  if (!usage) return request;
  return {
    ...request,
    maxInputTokens: request.maxInputTokens == null
      ? undefined
      : Math.max(0, request.maxInputTokens - usage.inputTokens),
    maxProviderCost: request.maxProviderCost == null
      ? undefined
      : Math.max(0, request.maxProviderCost - usage.providerCost),
  };
}
