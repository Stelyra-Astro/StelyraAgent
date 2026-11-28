from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
APP = ROOT / "ios" / "App"


def read(rel: str) -> str:
    return (ROOT / rel).read_text(encoding="utf-8")


def app(rel: str) -> str:
    return (APP / rel).read_text(encoding="utf-8")


def test_bundle_identity_is_independent_from_interstellar():
    project = read("ios/project.yml")
    pbx = read("ios/StelyraAgent.xcodeproj/project.pbxproj")
    assert "PRODUCT_BUNDLE_IDENTIFIER: com.xiaoguiwk.stelyraagent" in project
    assert "PRODUCT_BUNDLE_IDENTIFIER = com.xiaoguiwk.stelyraagent;" in pbx
    assert "com.xiaoguiwk.interstellar" not in project


def test_entitlements_are_stelyra_agent_only_and_include_sign_in_with_apple():
    entitlements = app("StelyraAgent.entitlements")
    assert "com.apple.developer.applesignin" in entitlements
    assert "<string>Default</string>" in entitlements
    assert "iCloud.com.xiaoguiwk.interstellar" not in entitlements
    assert "com.apple.developer.icloud" not in entitlements


def test_app_lifecycle_does_not_start_legacy_commerce_or_report_polling():
    source = app("StelyraAgentApp.swift")
    assert "CommerceStore" not in source
    assert "PendingReportManager" not in source
    assert "AppModel" not in source
    assert "StelyraAgentLocalModel" in source


def test_root_is_single_agent_surface_not_interstellar_tab_shell():
    source = app("RootView.swift")
    assert "StelyraAgentChatView" in source
    assert "TabView" not in source
    for legacy in ["TodayView", "ChartsView", "AskView", "ProfileView", "RootTab"]:
        assert legacy not in source


def test_agent_uses_clean_local_model_not_legacy_app_model():
    chat = app("Agent/StelyraAgentChatView.swift")
    executor = app("Agent/AgentAstrologyToolExecutor.swift")
    assert "StelyraAgentLocalModel" in chat
    assert "AppModel" not in chat
    assert "StelyraAgentLocalModel" in executor
    assert "AppModel" not in executor


def test_unconfigured_primary_profile_is_rejected_before_astrology_calculation():
    source = app("Agent/AgentAstrologyToolExecutor.swift")
    resolver = source.split("private func resolveProfile", 1)[1].split("private func resolveLocation", 1)[0]
    primary_branch = resolver.split('if id == "primary"', 1)[1].split("guard let profile", 1)[0]
    assert "context.primaryIsConfigured" in primary_branch
    assert 'throw ToolError.missingSubject("primary")' in primary_branch
    assert "return context.primary" in primary_branch
    assert "nil" not in primary_branch


def test_chart_renderer_has_standalone_formatting_helpers():
    formatting = app("StelyraAgentChartFormatting.swift")
    for declaration in [
        "func localizedTemplate(",
        "func aspectTitle(",
        "func formatOrb(",
        "func tone(",
        "func phaseLabel(",
    ]:
        assert declaration in formatting


def test_chat_has_explicit_keyboard_dismiss_paths():
    chat = app("Agent/StelyraAgentChatView.swift")
    assert "@State private var isMessageFieldFocused = false" in chat
    assert ".scrollDismissesKeyboard(.interactively)" in chat
    assert "dismissKeyboard" in chat
    assert "isMessageFieldFocused" in chat
    assert "returnKeyType = .default" in chat
    assert ".toolbar" not in chat


def test_composer_uses_dynamic_height_with_button_aligned_bounds():
    chat = app("Agent/StelyraAgentChatView.swift")
    composer = chat.split("private var composer", 1)[1].split("@ViewBuilder", 1)[0]
    assert "HStack(alignment: .bottom" in composer
    assert "AgentGrowingTextView(text: $input, isFocused: $isMessageFieldFocused)" in composer
    assert "sizeThatFits" in chat
    assert "if text.isEmpty" in chat
    assert "maximumNumberOfLines = 50" in chat
    assert "minHeight: 40" in composer
    assert "private let maxHeight: CGFloat = 160" in chat
    assert ".padding(.vertical, 8)" not in composer


def test_composer_starts_at_one_line_and_caps_only_wrapped_text():
    chat = app("Agent/StelyraAgentChatView.swift")
    composer = chat.split("private var composer", 1)[1].split("@ViewBuilder", 1)[0]
    assert "if input.isEmpty" in composer
    assert "minHeight: 40" in composer
    assert "private let maxHeight: CGFloat = 160" in chat
    assert "maximumNumberOfLines = 50" in chat


def test_dark_chat_distinguishes_user_and_agent_messages_with_labels_and_borders():
    chat = app("Agent/StelyraAgentChatView.swift")
    assert 'Text("You")' in chat
    assert 'Text("Stelyra Agent")' in chat
    assert "userBubble" in chat
    assert "strokeBorder" in chat


def test_chat_text_and_composer_are_width_constrained():
    chat = app("Agent/StelyraAgentChatView.swift")
    composer = chat.split("private var composer", 1)[1].split("@ViewBuilder", 1)[0]
    assert ".frame(maxWidth: .infinity, alignment: .trailing)" in chat
    assert ".frame(minWidth: 0, maxWidth: .infinity" in composer


def test_top_bar_matches_prototype_navigation_and_has_history_and_more():
    chat = app("Agent/StelyraAgentChatView.swift")
    assert "AgentTopBar" in chat
    assert "showConversationHistory" in chat
    assert 'systemName: "line.3.horizontal"' in chat
    assert 'systemName: "ellipsis"' in chat
    assert "showMoreMenu" in chat
    assert "creditPill" in chat


def test_home_uses_one_suggestion_with_separate_send_and_shuffle_actions():
    chat = app("Agent/StelyraAgentChatView.swift")
    empty = chat.split("private var emptyState", 1)[1].split("private var messageList", 1)[0]
    assert "ForEach(suggestions" not in empty
    assert "submitSuggestedQuestion" in empty
    assert "shuffleSuggestedQuestion" in empty
    assert 'accessibilityIdentifier("agent.suggestion.send")' in empty
    assert 'accessibilityIdentifier("agent.suggestion.shuffle")' in empty
    suggestion_logic = chat.split("private var suggestionCandidates", 1)[1].split("private func addChip", 1)[0]
    assert "AgentSuggestionPicker.defaultQuestions" in suggestion_logic
    assert "conversations.conversations" not in suggestion_logic


def test_history_is_a_push_sidebar_with_swipe_navigation():
    chat = app("Agent/StelyraAgentChatView.swift")
    assert "AgentConversationHistoryView(" in chat
    assert "sidebarWidth = geometry.size.width * 0.75" in chat
    assert "DragGesture(minimumDistance:" in chat
    assert "openHistorySidebar" in chat
    assert "closeHistorySidebar" in chat


def test_history_sidebar_has_bulk_clear_and_select_confirmation():
    chat = app("Agent/StelyraAgentChatView.swift")
    history = chat.split("private struct AgentConversationHistoryView", 1)[1].split("private struct", 1)[0]
    assert 'accessibilityIdentifier("agent.history.select")' in history
    assert 'accessibilityIdentifier("agent.history.clear")' in history
    assert 'Clear selected conversations?' in history
    assert 'Clear all conversations?' in history


def test_empty_conversations_are_not_listed_in_history():
    chat = app("Agent/StelyraAgentChatView.swift")
    history = chat.split("private struct AgentConversationHistoryView", 1)[1].split("private struct", 1)[0]
    assert "store.conversations.filter { $0.messages.contains(where: { $0.kind == .userMessage }) }" in history


def test_history_rows_do_not_offer_swipe_delete():
    chat = app("Agent/StelyraAgentChatView.swift")
    history = chat.split("private struct AgentConversationHistoryView", 1)[1].split("private struct", 1)[0]
    assert ".swipeActions" not in history


def test_plus_button_uses_custom_prototype_sheet_not_native_menu():
    chat = app("Agent/StelyraAgentChatView.swift")
    assert "AgentAddMenuView" in chat
    assert "Add to this conversation" in chat
    for title in ["Charts", "Themes", "Assets", "Profiles"]:
        assert f'"{title}"' in chat
    composer = chat.split("private var composer", 1)[1].split("@ViewBuilder", 1)[0]
    assert "Menu {" not in composer


def test_more_menu_destinations_are_real_reachable_views():
    chat = app("Agent/StelyraAgentChatView.swift")
    for destination in [
        "profile", "profiles", "account", "credits", "settings", "support"
    ]:
        assert f"case {destination}" in chat
    assert 'row("Privacy"' not in chat
    assert 'row("Legal"' not in chat
    assert "AgentMoreMenuView" in chat
    assert "selectedDestination" in chat


def test_legal_destinations_use_the_published_policy_links_in_one_shared_view():
    chat = app("Agent/StelyraAgentChatView.swift")
    support = app("Agent/StelyraAgentSupportViews.swift")
    assert "StelyraAgentSettingsView" in chat
    assert 'Link("Privacy Policy", destination: StelyraAgentLegalLinks.privacy)' in support
    assert 'Link("Terms of Use", destination: StelyraAgentLegalLinks.eula)' in support
    assert 'https://stelyra-astro.github.io/StelyraAgent/privacy/' in support
    assert 'https://www.apple.com/legal/internet-services/itunes/dev/stdeula/' in support
    assert 'agent.legal.privacy' in support
    assert 'agent.legal.terms' in support
    assert 'agent.settings.privacy-policy' in support
    assert 'agent.settings.terms-of-use' in support


def test_conversation_history_can_switch_create_and_delete_conversations():
    chat = app("Agent/StelyraAgentChatView.swift")
    store = app("Agent/AgentConversationStore.swift")
    assert "AgentConversationHistoryView" in chat
    assert "selectConversation" in chat
    assert "createNewConversation" in chat
    assert "func deleteConversation" in store


def test_legacy_relay_and_commerce_are_not_part_of_app_startup_contract():
    source = app("StelyraAgentApp.swift") + app("RootView.swift") + app("Agent/StelyraAgentChatView.swift")
    for legacy in ["INTERSTELLAR_RELAY_BASE_URL", "RelayEnvironment", "CommerceStore", "PendingReportManager", "AIGenerationClient"]:
        assert legacy not in source


def test_production_target_uses_explicit_clean_source_whitelist():
    project = read("ios/project.yml")
    # A wildcard App source silently re-adds every copied Interstellar screen/service.
    assert "      - path: App\n" not in project
    required = [
        "App/StelyraAgentApp.swift",
        "App/RootView.swift",
        "App/Agent",
        "App/StelyraAgentModels.swift",
        "App/StelyraAgentCrypto.swift",
        "App/ChartDefinition.swift",
        "App/Theme.swift",
        "App/AstroTerms.swift",
        "App/ChartRenderer.swift",
        "App/AppRelationshipChartCalculationService.swift",
        "App/StelyraAgentChartFormatting.swift",
    ]
    for source in required:
        assert f"- path: {source}" in project


def test_xcode_project_contains_no_orphaned_legacy_interstellar_file_references():
    pbx = read("ios/StelyraAgent.xcodeproj/project.pbxproj")
    for legacy in [
        "AIGeneration.swift", "AppAIReportService.swift", "AppChartCalculationService.swift",
        "AppAdvancedChartCalculationService.swift", "AppEnrichmentService.swift", "AppModel.swift",
        "AskHistory.swift", "ChartsView.swift", "Commerce.swift", "ICloudBackup.swift",
        "OnboardingView.swift", "ProfileView.swift", "Reports.swift", "ReportsView.swift",
        "SynastryView.swift", "TodayDashboard.swift", "TodayEngine.swift", "TodayView.swift",
        "WeeklyForecast.swift", "PrivateContent-ask-", "PrivateContent-today-", "CopyCatalog-",
    ]:
        assert legacy not in pbx


def test_production_pbx_does_not_compile_interstellar_legacy_surfaces_or_services():
    pbx = read("ios/StelyraAgent.xcodeproj/project.pbxproj")
    legacy_sources = [
        "AIGeneration.swift in Sources",
        "AppAIReportService.swift in Sources",
        "AppChartCalculationService.swift in Sources",
        "AppAdvancedChartCalculationService.swift in Sources",
        "AppEnrichmentService.swift in Sources",
        "AppModel.swift in Sources",
        "AskHistory.swift in Sources",
        "ChartsView.swift in Sources",
        "Commerce.swift in Sources",
        "ICloudBackup.swift in Sources",
        "OnboardingView.swift in Sources",
        "ProfileView.swift in Sources",
        "Reports.swift in Sources",
        "ReportsView.swift in Sources",
        "SynastryView.swift in Sources",
        "TodayDashboard.swift in Sources",
        "TodayEngine.swift in Sources",
        "TodayView.swift in Sources",
        "WeeklyForecast.swift in Sources",
    ]
    # File references may remain as historical source files, but none may be in the
    # application PBXSourcesBuildPhase.
    sources_phase = pbx.split("C5A225FCD257EB59255FDA63 /* Sources */ = {", 1)[1].split("runOnlyForDeploymentPostprocessing", 1)[0]
    for legacy in legacy_sources:
        assert legacy not in sources_phase


def test_agent_timing_planner_does_not_depend_on_legacy_chart_event_builder():
    executor = app("Agent/AgentAstrologyToolExecutor.swift")
    planner = app("Agent/AgentTechniquePlanner.swift")
    assert "ChartEventBuilder" not in executor
    assert "ChartEventBuilder" not in planner


def test_clean_target_does_not_depend_on_interstellar_contentkit_package():
    project = read("ios/project.yml")
    assert "ContentKit:" not in project
    assert "- package: ContentKit" not in project


def test_agent_profile_location_picker_uses_local_city_catalog_without_restoring_legacy_shell():
    project = read("ios/project.yml")
    support = app("Agent/StelyraAgentSupportViews.swift")
    picker = app("Agent/AgentLocationPickerView.swift")
    store = app("Agent/AgentOfflineLocationStore.swift")

    assert "- sdk: libsqlite3.tbd" in project
    assert "App/Resources/OfflineLocations.sqlite3" in project
    assert "App/Resources/OfflineLocationData-LICENSES.txt" in project
    assert "AgentLocationPickerView" in support
    assert support.count("AgentLocationPickerView") >= 2
    assert "AgentLocationSearchService" in picker
    assert "AgentOfflineLocationStore" in store
    assert "LocationSearchView" not in support


def test_location_catalog_is_local_and_does_not_reintroduce_old_location_symbols():
    project = read("ios/project.yml")
    pbx = read("ios/StelyraAgent.xcodeproj/project.pbxproj")
    assert (ROOT / "ios" / "App" / "Resources" / "OfflineLocations.sqlite3").exists()
    assert (ROOT / "ios" / "App" / "Resources" / "OfflineLocationData-LICENSES.txt").exists()
    for legacy in [
        "/* LocationPicker.swift in Sources */",
        "/* OfflineLocationStore.swift in Sources */",
        "LocationSearchView",
    ]:
        assert legacy not in pbx
        assert legacy not in project


def test_saved_person_creation_does_not_seed_interstellar_sample_profile():
    source = app("Agent/StelyraAgentSupportViews.swift")
    assert "UserProfile.sample" not in source


def test_home_screen_display_name_is_stelyra():
    project = read("ios/project.yml")
    pbx = read("ios/StelyraAgent.xcodeproj/project.pbxproj")
    assert 'INFOPLIST_KEY_CFBundleDisplayName: "Stelyra"' in project
    assert 'INFOPLIST_KEY_CFBundleDisplayName = Stelyra;' in pbx


def test_revenuecat_public_key_is_concentrated_in_ignored_local_xcconfig():
    project = read("ios/project.yml")
    config = (ROOT / "ios" / "Config" / "RevenueCat.xcconfig").read_text(encoding="utf-8")
    info_plist = (ROOT / "ios" / "App" / "Info.plist").read_text(encoding="utf-8")
    example = (ROOT / "ios" / "Config" / "RevenueCat.local.xcconfig.example").read_text(encoding="utf-8")
    gitignore = (ROOT.parent / ".gitignore").read_text(encoding="utf-8")
    assert "purchases-ios-spm.git" in project
    assert "RevenueCat" in project and "RevenueCatUI" in project
    assert "configFiles:" in project
    assert "REVENUECAT_PUBLIC_SDK_KEY" in project
    assert "#include? \"RevenueCat.local.xcconfig\"" in config
    assert "REVENUECAT_PUBLIC_SDK_KEY =" in config
    assert "<key>REVENUECAT_PUBLIC_SDK_KEY</key>" in info_plist
    assert "$(REVENUECAT_PUBLIC_SDK_KEY)" in info_plist
    assert "REVENUECAT_PUBLIC_SDK_KEY = appl_REPLACE_WITH_STELYRA_AGENT_PUBLIC_KEY" in example
    assert "RevenueCat.local.xcconfig" in gitignore


def test_revenuecat_product_and_offering_are_not_replaced_by_legacy_subscription_ids():
    project = read("ios/project.yml")
    storekit = app("StelyraAgent.storekit")
    assert "com.xiaoguiwk.stelyraagent.credits10" in project
    assert "com.xiaoguiwk.stelyraagent.credits10" in storekit
    assert "premium_monthly" not in project + storekit
    assert "premium_annual" not in project + storekit


def test_clean_target_excludes_interstellar_models_and_private_report_resources():
    project = read("ios/project.yml")
    assert "App/Models.swift" not in project
    for legacy_resource in [
        "CopyCatalog-",
        "PrivateContent",
        "abc-life-areas-help",
        "Localization/UI/reports-ai.json",
        "Localization/UI/commerce-onboarding.json",
    ]:
        assert legacy_resource not in project


def test_xcode_tests_are_agent_specific_not_interstellar_legacy_tests():
    project = read("ios/project.yml")
    assert "Tests/StelyraAgentCoreTests.swift" in project
    assert "UITests/StelyraAgentSmokeUITests.swift" in project
    for legacy_test in [
        "CommerceTests.swift",
        "ClassicalTransitPlanningTests.swift",
        "TransitContentPlannerTests.swift",
        "VisualRegressionTests.swift",
    ]:
        assert legacy_test not in project


def test_xcode_app_group_does_not_list_deleted_interstellar_sources():
    pbx = read("ios/StelyraAgent.xcodeproj/project.pbxproj")
    app_group = pbx.split("E0462EA6D8FED58A3560DD75 /* App */ = {", 1)[1].split("\n\t\t};", 1)[0]
    for legacy in [
        "AppModel.swift", "Commerce.swift", "TodayView.swift", "ChartsView.swift",
        "ProfileView.swift", "ReportsView.swift", "AIGeneration.swift", "ICloudBackup.swift",
        "Insights", "InfoPlist.strings",
    ]:
        assert legacy not in app_group
    for clean in [
        "StelyraAgentApp.swift", "RootView.swift", "StelyraAgentModels.swift",
        "StelyraAgentCrypto.swift", "StelyraAgentChartFormatting.swift", "Agent", "Resources",
    ]:
        assert clean in app_group


def test_live_sandbox_scheme_does_not_reference_legacy_relay_environment():
    scheme = read("ios/StelyraAgent.xcodeproj/xcshareddata/xcschemes/StelyraAgent Live Sandbox.xcscheme")
    assert "STELYRAAGENT_RELAY_BASE_URL" not in scheme
    assert "INTERSTELLAR_RELAY_BASE_URL" not in scheme


def test_localization_catalog_contains_only_clean_agent_required_keys():
    import json
    catalog = json.loads(read("ios/App/Localizable.xcstrings"))
    keys = set(catalog.get("strings", {}))
    assert "chart.astrology-wheel" in keys
    assert "relationship.synastry" in keys
    assert "settings.system" in keys
    legacy_fragments = ["ask.", "today.", "reports.", "commerce.", "onboarding.", "premium."]
    assert not any(any(fragment in key.lower() for fragment in legacy_fragments) for key in keys)
    # This target intentionally keeps a very small localization surface; a sudden
    # jump usually means the old Interstellar string catalog was copied back in.
    assert len(keys) <= 80


def test_storekit_config_uses_stelyra_agent_products_not_interstellar_subscriptions():
    import json
    config = json.loads(read("ios/App/StelyraAgent.storekit"))
    product_ids = {item.get("productID") for item in config.get("products", [])}
    assert "com.xiaoguiwk.stelyraagent.credits10" in product_ids
    assert "premium_monthly" not in read("ios/App/StelyraAgent.storekit")
    assert "premium_annual" not in read("ios/App/StelyraAgent.storekit")
    assert not config.get("subscriptionGroups")


def test_runtime_storekit_defaults_match_independent_bundle_and_credit_product():
    env = read("../stelyraagent-runtime/.env.example")
    assert "APP_STORE_BUNDLE_ID=com.xiaoguiwk.stelyraagent" in env
    assert 'IAP_PRODUCT_CREDITS_JSON={"com.xiaoguiwk.stelyraagent.credits10":10' in env
    project = read("ios/project.yml")
    assert "STELYRAAGENT_CREDITS_PRODUCT_ID: com.xiaoguiwk.stelyraagent.credits10" in project


def test_xcode_project_has_no_dangling_object_references():
    import re
    pbx = read("ios/StelyraAgent.xcodeproj/project.pbxproj")
    defined = set(re.findall(r"^\t\t([0-9A-F]{24})(?: /\*.*?\*/)? = ", pbx, re.MULTILINE))
    referenced = set(re.findall(r"\b[0-9A-F]{24}\b", pbx))
    assert referenced - defined == set()
