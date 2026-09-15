from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
APP = ROOT / "ios" / "App" / "Agent"

def source(name: str) -> str:
    return (APP / name).read_text()


def test_local_memory_builder_is_structured_bounded_and_does_not_upload_full_conversation():
    text = source("AgentLocalMemoryBuilder.swift")
    for field in ["conversationGoal", "chartAssetRefs", "previousConclusions", "analysisRefs"]:
        assert field in text
    assert "conversationHistory" in text
    assert "recentChartContext" in text
    assert "subjects: [String]" in text
    assert "maxHistoryEntries = 20" in text
    assert "prefix(3)" in text or "prefix(3" in text
    assert "prefix(600)" in text or "600" in text
    assert "conversation.messages" not in text or ".map(\\.text)" not in text
    assert "systemInstruction" not in text


def test_create_run_sends_only_structured_local_memory_snapshot():
    text = source("AgentAPIClient.swift")
    request_slice = text.split("private struct AgentCreateRunRequest", 1)[1].split("private struct AgentSubmitActionRequest", 1)[0]
    assert "localMemory" in request_slice
    assert 'case localMemory = "local_memory"' in request_slice
    create_slice = text.split("func createRun(", 1)[1].split("func models()", 1)[0]
    assert "localMemory:" in create_slice


def test_create_run_carries_explicit_ai_data_consent_for_this_run():
    text = source("AgentAPIClient.swift")
    request_slice = text.split("private struct AgentCreateRunRequest", 1)[1].split("private struct AgentSubmitActionRequest", 1)[0]
    assert "aiDataConsent" in request_slice
    assert 'case aiDataConsent = "ai_data_consent"' in request_slice
    create_slice = text.split("func createRun(", 1)[1].split("func models()", 1)[0]
    assert "aiDataConsent:" in create_slice


def test_create_run_carries_the_selected_response_language_to_runtime():
    swift = source("AgentAPIClient.swift")
    request_slice = swift.split("private struct AgentCreateRunRequest", 1)[1].split("private struct AgentSubmitActionRequest", 1)[0]
    assert "language" in request_slice
    assert "case language" in request_slice
    create_slice = swift.split("func createRun(", 1)[1].split("func models()", 1)[0]
    assert "language:" in create_slice


def test_run_coordinator_passes_ai_data_consent_into_run_creation():
    text = source("AgentRunCoordinator.swift")
    send_slice = text.split("func send(", 1)[1].split("func resumePersistedRun", 1)[0]
    assert "aiDataConsent" in send_slice
    assert "aiDataConsent:" in send_slice


def test_run_coordinator_passes_selected_language_into_run_creation():
    swift = source("AgentRunCoordinator.swift")
    send_slice = swift.split("func send(", 1)[1].split("func resumePersistedRun", 1)[0]
    assert "language:" in send_slice


def test_chat_submits_selected_draft_chips_with_the_message_and_renders_them_before_send():
    swift = source("StelyraAgentChatView.swift")
    submit_slice = swift.split("private func submitDraft()", 1)[1].split("private func dismissKeyboard", 1)[0]
    assert "let submittedChips = chips" in submit_slice
    assert "draftContext: submittedChips" in submit_slice or "chips: submittedChips" in submit_slice
    assert "contextualUserMessage" in source("AgentRunCoordinator.swift")
    assert "chips.isEmpty" in swift
    assert "agent.draft-chip" in swift


def test_failed_run_messages_are_localized_instead_of_showing_raw_runtime_english():
    swift = source("AgentRunCoordinator.swift")
    assert "localizedFailureMessage" in swift
    assert "localizedFailureMessage(reason:" in swift


def test_recoverable_run_transport_failures_query_same_run_before_showing_credit_refund():
    swift = source("AgentRunCoordinator.swift")
    assert "recoverAfterProcessingError" in swift
    assert "try await client.getRun(run.runID)" in swift
    assert "case .created, .reasoning, .resuming, .finalizing, .requiresAction, .waitingForClient, .completed, .acknowledged" in swift
    recover_slice = swift.split("private func recoverAfterProcessingError", 1)[1].split("private func failLocally", 1)[0]
    nonterminal_slice = recover_slice.split("case .failed, .cancelled, .expired", 1)[0]
    assert "conversations.clearActiveRuntimeCheckpoint" not in nonterminal_slice
    assert "failTerminalRunLocally" in recover_slice
    assert "failLocally" in recover_slice
    terminal_slice = swift.split("private func failTerminalRunLocally", 1)[1].split("private func failLocally", 1)[0]
    assert "conversations.clearActiveRuntimeCheckpoint(for: context.conversationID)" in terminal_slice


def test_run_coordinator_has_single_flight_guards_for_resume_and_interaction_submission():
    swift = source("AgentRunCoordinator.swift")
    assert "inFlightRunIDs" in swift
    assert "beginRunFlight" in swift
    assert "endRunFlight" in swift
    resume_slice = swift.split("func resumePersistedRun", 1)[1].split("func submitInteraction", 1)[0]
    submit_slice = swift.split("func submitInteraction", 1)[1].split("func cancelPendingRun", 1)[0]
    assert "beginRunFlight(checkpoint.runID)" in resume_slice
    assert "defer { endRunFlight(checkpoint.runID) }" in resume_slice
    assert "beginRunFlight(run.runID)" in submit_slice
    assert "defer { endRunFlight(run.runID) }" in submit_slice


def test_run_coordinator_builds_memory_before_appending_current_user_message():
    text = source("AgentRunCoordinator.swift")
    build = text.index("AgentLocalMemoryBuilder")
    append = text.index("kind: .userMessage")
    assert build < append
    assert "localMemory: localMemory" in text


def test_run_coordinator_includes_current_conversation_chart_assets_in_memory():
    coordinator = source("AgentRunCoordinator.swift")
    chat = source("StelyraAgentChatView.swift")
    assert "chartAssets:" in coordinator
    assert "chartAssets: assets.assets(for: conversationID)" in chat


def test_local_memory_snapshot_uses_runtime_compatible_camel_case_fields():
    text = source("AgentLocalMemoryBuilder.swift")
    assert "let conversationHistory: [AgentConversationHistoryEntry]" in text
    assert "let recentChartContext: [AgentRecentChartContext]" in text
    assert 'case conversationHistory' not in text
    assert 'case recentChartContext' not in text
