import type { RunRecord, RunStatus } from '../domain/types.ts';
import type { SqliteCreditRepository } from '../repositories/sqlite-credit-repository.ts';
import type { SqliteRunRepository } from '../repositories/sqlite-run-repository.ts';
import { assertRunTransition } from './run-state-machine.ts';

export interface RuntimeAction {
  id: string;
  type: 'astrology_tool' | 'interaction';
  tool?: 'request_astrology_evidence';
  payload: Record<string, unknown>;
}

export interface RunView extends RunRecord {
  pendingAction: RuntimeAction | null;
}

export class InvalidActionResultError extends Error {
  readonly code = 'invalid_action_result';

  constructor(message: string) {
    super(message);
    this.name = 'InvalidActionResultError';
  }
}

export class RunService {
  private readonly runs: SqliteRunRepository;
  private readonly credits: SqliteCreditRepository;

  constructor(runs: SqliteRunRepository, credits: SqliteCreditRepository) {
    this.runs = runs;
    this.credits = credits;
  }

  createRun(input: {
    runId: string;
    walletId: string | null;
    payload: Record<string, unknown>;
    creditsRequired: number;
  }): RunView {
    const run = this.runs.create({
      runId: input.runId,
      walletId: input.walletId,
      payload: {
        ...input.payload,
        creditsRequired: input.creditsRequired,
        pendingAction: null,
        actionResults: [],
      },
    });
    if (input.walletId && input.creditsRequired > 0) {
      try {
        this.credits.reserve(input.walletId, input.runId, input.creditsRequired);
      } catch (error) {
        this.runs.setStatus(input.runId, 'failed');
        this.runs.updatePayload(input.runId, null);
        throw error;
      }
    }
    return this.toView(run);
  }

  getRun(runId: string): RunView {
    const run = this.runs.get(runId);
    if (!run) throw new Error('Run not found');
    return this.toView(run);
  }

  recordProvider(runId: string, provider: string, model: string): RunView {
    return this.toView(this.runs.updateUsage(runId, { provider, model }));
  }

  recordUsage(runId: string, usage: { inputTokens: number; outputTokens: number; reasoningTokens: number; providerCost: number }): RunView {
    return this.toView(this.runs.addUsage(runId, usage));
  }

  startReasoning(runId: string): RunView {
    return this.transition(runId, 'reasoning');
  }

  requireAction(runId: string, action: RuntimeAction): RunView {
    const run = this.getRun(runId);
    assertRunTransition(run.status, 'requires_action');
    const payload = { ...(run.payload ?? {}), pendingAction: action };
    this.runs.updatePayload(runId, payload);
    if (action.type === 'astrology_tool') {
      // A missing-input handoff resumes the same deterministic local request.
      // It must not consume another model/tool round or count the same chart
      // twice merely because the user completed a native form.
      const isRetry = typeof action.payload.retry_of === 'string' && action.payload.retry_of.length > 0;
      if (!isRetry) {
        this.runs.incrementToolRounds(runId);
        const requests = Array.isArray(action.payload.requests) ? action.payload.requests.length : 0;
        this.runs.incrementChartRequestCount(runId, requests);
      }
    } else {
      this.runs.incrementInteractionCount(runId);
    }
    this.runs.setStatus(runId, 'requires_action');
    return this.getRun(runId);
  }

  submitAction(
    runId: string,
    actionId: string,
    result: Record<string, unknown>,
  ): { result: Record<string, unknown>; wasDuplicate: boolean; run: RunView } {
    const existing = this.runs.getActionResult(runId, actionId);
    if (existing) {
      return { result: existing, wasDuplicate: true, run: this.getRun(runId) };
    }

    const run = this.getRun(runId);
    if (run.status !== 'requires_action' && run.status !== 'waiting_for_client') {
      throw new Error(`Run is not waiting for an action: ${run.status}`);
    }
    if (!run.pendingAction || run.pendingAction.id !== actionId) {
      throw new Error('Action ID does not match the pending action');
    }
    validateActionResult(run.pendingAction, result);

    const stored = this.runs.storeActionResult(runId, actionId, result);
    const currentPayload = run.payload ?? {};
    const previous = Array.isArray(currentPayload.actionResults) ? currentPayload.actionResults : [];
    this.runs.updatePayload(runId, {
      ...currentPayload,
      pendingAction: null,
      actionResults: [...previous, { actionId, action: run.pendingAction, result: stored.result }],
    });
    this.runs.setStatus(runId, 'resuming');
    return { ...stored, run: this.getRun(runId) };
  }

  complete(runId: string, finalAnswer: Record<string, unknown>): RunView {
    let run = this.getRun(runId);
    if (run.status !== 'finalizing') {
      assertRunTransition(run.status, 'finalizing');
      this.runs.setStatus(runId, 'finalizing');
    }
    run = this.getRun(runId);
    this.runs.updatePayload(runId, { ...(run.payload ?? {}), finalAnswer, pendingAction: null });
    this.runs.setBudgetLimited(runId, finalAnswer.budgetLimited === true);
    this.runs.setStatus(runId, 'completed');
    return this.getRun(runId);
  }

  fail(runId: string, errorCode: string): RunView {
    const run = this.getRun(runId);
    if (!['completed', 'acknowledged', 'failed', 'cancelled', 'expired'].includes(run.status)) {
      this.runs.setStatus(runId, 'failed');
      this.runs.setFailureReason(runId, errorCode);
      this.releaseReservation(runId);
      this.runs.updatePayload(runId, null);
    }
    return this.getRun(runId);
  }

  cancel(runId: string): RunView {
    const run = this.getRun(runId);
    if (['cancelled', 'expired', 'failed', 'acknowledged'].includes(run.status)) return run;
    if (run.status === 'completed') throw new Error('Completed run must be acknowledged, not cancelled');
    this.runs.setStatus(runId, 'cancelled');
    this.releaseReservation(runId);
    this.runs.updatePayload(runId, null);
    return this.getRun(runId);
  }

  expire(runId: string): RunView {
    const run = this.getRun(runId);
    if (['expired', 'cancelled', 'failed', 'acknowledged'].includes(run.status)) return run;
    // ACK is the delivery boundary. If a run expires before the iOS client confirms
    // that the final answer was persisted locally, the reservation must be released.
    this.releaseReservation(runId);
    this.runs.setStatus(runId, 'expired');
    this.runs.updatePayload(runId, null);
    return this.getRun(runId);
  }

  cancelActiveRunsForWallet(walletId: string): number {
    let cancelled = 0;
    for (const run of this.runs.listActiveByWallet(walletId)) {
      this.cancel(run.runId);
      cancelled += 1;
    }
    return cancelled;
  }

  acknowledge(runId: string): RunView {
    const run = this.getRun(runId);
    if (run.status === 'acknowledged') return run;
    if (run.status !== 'completed') throw new Error('Only completed runs can be acknowledged');
    const reservation = this.credits.getReservationByRun(runId);
    const finalAnswer = asRecord(run.payload?.finalAnswer);
    if (reservation?.status === 'reserved') {
      if (finalAnswer?.nonBillable === true) this.credits.release(reservation.reservationId);
      else this.credits.commit(reservation.reservationId);
    }
    this.runs.acknowledge(runId);
    return this.getRun(runId);
  }

  private transition(runId: string, status: RunStatus): RunView {
    const current = this.getRun(runId);
    assertRunTransition(current.status, status);
    this.runs.setStatus(runId, status);
    return this.getRun(runId);
  }

  private releaseReservation(runId: string): void {
    const reservation = this.credits.getReservationByRun(runId);
    if (reservation?.status === 'reserved') this.credits.release(reservation.reservationId);
  }

  private toView(run: RunRecord): RunView {
    const pendingAction = run.payload?.pendingAction;
    return {
      ...run,
      pendingAction: pendingAction && typeof pendingAction === 'object'
        ? pendingAction as RuntimeAction
        : null,
    };
  }
}

function validateActionResult(action: RuntimeAction, result: Record<string, unknown>): void {
  if (action.type !== 'interaction') return;
  const interaction = asRecord(action.payload.interaction);
  if (!interaction) throw new InvalidActionResultError('Interaction metadata is missing');
  if (result.declined === true) return;

  const kind = interaction.kind;
  if (kind === 'plan_review') {
    if (typeof result.approved !== 'boolean') throw new InvalidActionResultError('Plan review requires an approved choice');
    return;
  }
  const options = Array.isArray(interaction.options)
    ? interaction.options.filter((value): value is string => typeof value === 'string')
    : [];
  if (options.length > 0) {
    if (typeof result.selection !== 'string' || !options.includes(result.selection)) {
      throw new InvalidActionResultError('Interaction requires one of the listed choices');
    }
  }
  if (kind !== 'required_input') return;

  const requirements = Array.isArray(interaction.requirements)
    ? interaction.requirements.filter((value): value is Record<string, unknown> => !!value && typeof value === 'object')
    : [];
  for (const requirement of requirements) {
    if (requirement.required !== true) continue;
    const type = typeof requirement.type === 'string' ? requirement.type : '';
    const id = typeof requirement.id === 'string' ? requirement.id : '';
    const role = typeof requirement.role === 'string' ? requirement.role : '';
    const structuredKey = role === 'primary' || role === 'secondary' ? role : id || role;
    if (type === 'profile' && !hasResolvedValue(result.resolved_subjects, structuredKey, role)) {
      throw new InvalidActionResultError('Required input is missing: profile');
    }
    if (type === 'location' && !hasResolvedValue(result.resolved_locations, id || role, role)) {
      throw new InvalidActionResultError('Required input is missing: location');
    }
    if (type === 'date' && !hasResolvedDate(result.resolved_time_scope, false)) {
      throw new InvalidActionResultError('Required input is missing: date');
    }
    if (type === 'date_range' && !hasResolvedDate(result.resolved_time_scope, true)) {
      throw new InvalidActionResultError('Required input is missing: date range');
    }
    if (type === 'resolution') {
      const selection = typeof result.selection === 'string' ? result.selection : '';
      const requirementOptions = Array.isArray(requirement.options)
        ? requirement.options.filter((value): value is string => typeof value === 'string')
        : [];
      if (!selection.trim() || (requirementOptions.length > 0 && !requirementOptions.includes(selection))) {
        throw new InvalidActionResultError('Required input is missing: resolution');
      }
    }
  }

  const fields = asRecord(result.fields);
  for (const field of Array.isArray(interaction.fields) ? interaction.fields : []) {
    const item = asRecord(field);
    if (item?.required !== true) continue;
    const id = typeof item.id === 'string' ? item.id : '';
    const value = fields?.[id];
    if (typeof value !== 'string' || !value.trim()) throw new InvalidActionResultError('Required input is missing');
  }
}

function hasResolvedValue(value: unknown, key: string, fallbackKey?: string): boolean {
  const record = asRecord(value);
  if (!record) return false;
  const direct = record[key];
  if (typeof direct === 'string' && direct.trim()) return true;
  if (fallbackKey && fallbackKey !== key) {
    const fallback = record[fallbackKey];
    if (typeof fallback === 'string' && fallback.trim()) return true;
  }
  return false;
}

function hasResolvedDate(value: unknown, range: boolean): boolean {
  const record = asRecord(value);
  if (!record || typeof record.start !== 'string' || !record.start.trim()) return false;
  return !range || (typeof record.end === 'string' && record.end.trim().length > 0);
}

function asRecord(value: unknown): Record<string, unknown> | null {
  return value && typeof value === 'object' && !Array.isArray(value) ? value as Record<string, unknown> : null;
}
