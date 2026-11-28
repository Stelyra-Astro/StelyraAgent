import XCTest

@MainActor
final class StelyraAgentSmokeUITests: XCTestCase {
    private func composer(in app: XCUIApplication) -> XCUIElement {
        let textField = app.textFields["agent.composer"]
        if textField.exists { return textField }
        return app.textViews["agent.composer"]
    }

    private func seededConversationRow(in app: XCUIApplication, timeout: TimeInterval = 5) -> XCUIElement? {
        let rows = app.buttons.matching(identifier: "agent.history.conversation")
        let deadline = Date().addingTimeInterval(timeout)
        repeat {
            if let row = rows.allElementsBoundByIndex.first(where: { $0.label.contains("UI Test seeded conversation") }) {
                return row
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        } while Date() < deadline
        return nil
    }

    private func requireLiveE2E() throws {
        #if STELYRA_RUN_LIVE_E2E
            return
        #else
            throw XCTSkip("Live Provider E2E is opt-in because it uses the signed-in device account and real Credits.")
        #endif
    }

    private func liveApp() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        XCTAssertTrue(app.buttons["agent.history"].waitForExistence(timeout: 10))
        return app
    }

    private func startFreshConversation(in app: XCUIApplication) {
        app.buttons["agent.history"].tap()
        let newConversation = app.buttons["agent.history.new"]
        XCTAssertTrue(newConversation.waitForExistence(timeout: 5))
        newConversation.tap()
        XCTAssertTrue(app.descendants(matching: .any)["agent.empty-state"].waitForExistence(timeout: 5))
    }

    private func chooseChart(_ capability: String, in app: XCUIApplication) {
        app.buttons["agent.add"].tap()
        let charts = app.buttons["agent.add.charts"]
        XCTAssertTrue(charts.waitForExistence(timeout: 5))
        charts.tap()
        let chart = app.buttons["agent.chart.\(capability)"]
        XCTAssertTrue(chart.waitForExistence(timeout: 5))
        chart.tap()
        XCTAssertTrue(app.descendants(matching: .any)["agent.draft-chip.chart.\(capability)"].waitForExistence(timeout: 5))
    }

    private func chooseTheme(_ theme: String, in app: XCUIApplication) {
        app.buttons["agent.add"].tap()
        let themes = app.buttons["agent.add.themes"]
        XCTAssertTrue(themes.waitForExistence(timeout: 5))
        themes.tap()
        let themeButton = app.buttons["agent.theme.\(theme)"]
        XCTAssertTrue(themeButton.waitForExistence(timeout: 5))
        themeButton.tap()
        XCTAssertTrue(app.descendants(matching: .any)["agent.draft-chip.theme.\(theme)"].waitForExistence(timeout: 5))
    }

    private func send(_ text: String, in app: XCUIApplication) {
        let messageField = composer(in: app)
        XCTAssertTrue(messageField.waitForExistence(timeout: 5))
        messageField.tap()
        messageField.typeText(text)
        let sendButton = app.buttons["agent.send"]
        XCTAssertTrue(sendButton.waitForExistence(timeout: 5))
        XCTAssertTrue(sendButton.isEnabled, "Send should be enabled after entering user text")
        sendButton.tap()
    }

    private func currentCreditBalance(in app: XCUIApplication) -> Int? {
        let creditPill = app.descendants(matching: .any)["agent.credits"]
        guard creditPill.waitForExistence(timeout: 5) else { return nil }
        return Int(creditPill.label.filter(\.isNumber))
    }

    private func waitForCount(_ query: XCUIElementQuery, atLeast count: Int, timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        repeat {
            if query.count >= count { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        } while Date() < deadline
        return query.count >= count
    }

    @discardableResult
    private func driveLiveRunToFinal(
        in app: XCUIApplication,
        expectedFinalCount: Int,
        timeout: TimeInterval = 180
    ) -> XCUIElement? {
        let finals = app.descendants(matching: .any).matching(identifier: "agent.final-answer-content")
        let requiredInput = app.descendants(matching: .any)["agent.required-input"].firstMatch
        let interaction = app.descendants(matching: .any)["agent.interaction"].firstMatch
        let deadline = Date().addingTimeInterval(timeout)

        while Date() < deadline {
            if finals.count >= expectedFinalCount {
                let answer = finals.allElementsBoundByIndex.last
                XCTAssertFalse(answer?.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true, "Final answer must not be empty")
                return answer
            }

            if requiredInput.exists {
                let continueButton = app.buttons["agent.required-input.continue"]
                guard continueButton.waitForExistence(timeout: 2), continueButton.isEnabled else {
                    XCTFail("The live run is waiting for required input that the physical test cannot complete")
                    return nil
                }
                continueButton.tap()
                RunLoop.current.run(until: Date().addingTimeInterval(0.8))
                continue
            }

            if interaction.exists {
                let firstOption = app.buttons["agent.interaction.option.0"]
                if firstOption.exists {
                    firstOption.tap()
                    RunLoop.current.run(until: Date().addingTimeInterval(0.3))
                }
                let continueButton = app.buttons["agent.interaction.continue"]
                guard continueButton.waitForExistence(timeout: 2), continueButton.isEnabled else {
                    XCTFail("The live interaction did not become submittable after selecting its first option")
                    return nil
                }
                continueButton.tap()
                RunLoop.current.run(until: Date().addingTimeInterval(0.8))
                continue
            }

            let systemMessage = app.descendants(matching: .any)["agent.system-message"]
            if systemMessage.firstMatch.exists {
                XCTFail("The live run failed before producing a final answer: \(systemMessage.label)")
                return nil
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        }

        XCTFail("Timed out waiting for \(expectedFinalCount) final answer(s); observed \(finals.count)")
        return nil
    }

    func testLaunchShowsSingleAgentSurface() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.buttons["agent.history"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.tabBars.firstMatch.exists)
        let composer = composer(in: app)
        XCTAssertTrue(composer.waitForExistence(timeout: 5))
        XCTAssertEqual(composer.label, "Message Stelyra Agent")
        XCTAssertLessThan(composer.frame.height, 80, "Composer should remain a compact single-line control")
        let addButton = app.buttons["agent.add"]
        XCTAssertTrue(addButton.waitForExistence(timeout: 2))
        XCTAssertLessThanOrEqual(abs(composer.frame.height - addButton.frame.height), 4, "Placeholder state should stay close to the add/send button height")
    }

    func testHistoryIsReachable() {
        let app = XCUIApplication()
        app.launch()

        XCTAssertTrue(app.buttons["agent.history"].waitForExistence(timeout: 5))
        app.buttons["agent.history"].tap()
        XCTAssertTrue(app.staticTexts["History"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["agent.history.new"].waitForExistence(timeout: 5))
        let creditHistory = app.descendants(matching: .any)["agent.history.credits"].firstMatch
        XCTAssertTrue(creditHistory.waitForExistence(timeout: 5))
        XCTAssertTrue(creditHistory.label.contains("Credit"), "History rows must show a Credits usage label")
    }

    func testHistorySelectClearKeepsSidebarOpen() {
        let app = XCUIApplication()
        app.launchArguments += ["-stelyra-ui-test-seeded-conversation"]
        app.launch()
        app.buttons["agent.history"].tap()
        let seeded = seededConversationRow(in: app)
        XCTAssertNotNil(seeded)
        app.buttons["agent.history.select"].tap()
        XCTAssertTrue(app.buttons["agent.history.clear"].exists)
        seeded?.tap()
        app.buttons["agent.history.clear"].tap()
        let confirmation = app.alerts["Clear selected conversations?"]
        XCTAssertTrue(confirmation.waitForExistence(timeout: 5))
        confirmation.buttons["Clear"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["agent.sidebar"].waitForExistence(timeout: 5))
        XCTAssertNil(seededConversationRow(in: app, timeout: 1))
    }

    func testMoreDestinationsAreReachable() {
        let app = XCUIApplication()
        app.launch()

        XCTAssertTrue(app.buttons["agent.more"].waitForExistence(timeout: 5))
        app.buttons["agent.more"].tap()
        for destination in ["profile", "profiles", "account", "credits", "settings", "privacy", "legal", "support"] {
            XCTAssertTrue(app.buttons["agent.more.\(destination)"].waitForExistence(timeout: 2), "Missing More destination: \(destination)")
        }
    }

    func testMoreSheetFitsItsContentAndSupportShowsRealEmail() {
        let app = XCUIApplication()
        app.launch()

        XCTAssertTrue(app.buttons["agent.more"].waitForExistence(timeout: 5))
        app.buttons["agent.more"].tap()

        let menu = app.descendants(matching: .any)["agent.more.menu"]
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        XCTAssertLessThan(menu.frame.height, app.frame.height * 0.8, "More menu should fit its content instead of using a large detent")

        app.buttons["agent.more.support"].tap()
        let supportEmail = app.descendants(matching: .any)["agent.support.email"]
        XCTAssertTrue(supportEmail.waitForExistence(timeout: 5))
        XCTAssertEqual(supportEmail.label, "Stelyra-Astro@proton.me")
    }

    func testProfileLocationPickerIsReachableOnDevice() {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()

        XCTAssertTrue(app.buttons["agent.more"].waitForExistence(timeout: 5))
        app.buttons["agent.more"].tap()
        XCTAssertTrue(app.buttons["agent.more.profile"].waitForExistence(timeout: 5))
        app.buttons["agent.more.profile"].tap()

        let chooseLocation = app.buttons["agent.profile.choose-location"]
        XCTAssertTrue(chooseLocation.waitForExistence(timeout: 5))
        chooseLocation.tap()

        XCTAssertTrue(app.navigationBars["Choose location"].waitForExistence(timeout: 5))
        let allowWhileUsing = app.alerts.buttons["Allow While Using App"]
        if allowWhileUsing.waitForExistence(timeout: 1) { allowWhileUsing.tap() }
        let allowOnce = app.alerts.buttons["Allow Once"]
        if allowOnce.waitForExistence(timeout: 1) { allowOnce.tap() }
        XCTAssertTrue(app.textFields["agent.location.search"].waitForExistence(timeout: 5))
        app.navigationBars["Choose location"].buttons["Cancel"].tap()
        XCTAssertTrue(chooseLocation.waitForExistence(timeout: 5))
        app.navigationBars["Profile"].buttons["Cancel"].tap()
    }

    func testAddMenuIsReachable() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.buttons["agent.add"].waitForExistence(timeout: 5))
        app.buttons["agent.add"].tap()
        XCTAssertTrue(app.staticTexts["Add to this conversation"].waitForExistence(timeout: 5))
        for destination in ["charts", "themes", "assets", "profiles"] {
            XCTAssertTrue(app.buttons["agent.add.\(destination)"].waitForExistence(timeout: 2), "Missing Add destination: \(destination)")
        }
    }

    func testMultipleDraftSelectionsStayVisibleUntilTheUserSends() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.buttons["agent.history"].waitForExistence(timeout: 5))
        startFreshConversation(in: app)

        chooseChart("you.transit", in: app)
        chooseTheme("career", in: app)

        XCTAssertTrue(app.descendants(matching: .any)["agent.draft-chip.chart.you.transit"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["agent.draft-chip.theme.career"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["agent.empty-state"].exists, "Draft selections must not auto-send a user message")
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "agent.user-message").count, 0)
    }

    func testLiveCreditsPaywallLoadsCurrentOffering() throws {
        try requireLiveE2E()
        let app = liveApp()
        let creditPill = app.descendants(matching: .any)["agent.credits"]
        XCTAssertTrue(creditPill.waitForExistence(timeout: 10))
        creditPill.tap()
        XCTAssertTrue(app.staticTexts["Credits"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Sign in to buy Credits"].exists, "The live paywall check requires the device to be signed in")

        let loaded = app.descendants(matching: .any)["agent.paywall.loaded"].firstMatch
        let unavailable = app.descendants(matching: .any)["agent.paywall.unavailable"].firstMatch
        let deadline = Date().addingTimeInterval(45)
        while !loaded.exists && !unavailable.exists && Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        }
        if unavailable.exists {
            XCTFail("RevenueCat current offering did not load: \(unavailable.label)")
        }
        XCTAssertTrue(loaded.exists, "RevenueCat paywall did not reach a loaded or explicit unavailable state")
        XCTAssertFalse(app.buttons["agent.paywall.check-pending"].exists, "The paywall must not expose a meaningless always-on pending check")
        XCTAssertTrue(app.buttons["agent.paywall.package"].firstMatch.waitForExistence(timeout: 10), "The loaded Offering must expose at least one dynamic package")
    }

    func testKeyboardReturnKeyRemainsNewline() {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        let messageField = composer(in: app)
        XCTAssertTrue(messageField.waitForExistence(timeout: 5))
        XCTAssertTrue(messageField.isHittable)
        messageField.tap()
        messageField.typeText("keyboard smoke")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        let keyboardButtons = app.keyboards.buttons.allElementsBoundByIndex
        let returnKey = keyboardButtons.first { ["return", "Return", "↵", "换行", "回车"].contains($0.label) }
        XCTAssertNotNil(returnKey, "Bottom-right keyboard labels were \(keyboardButtons.map(\.label))")
        returnKey?.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 2))
    }

    func testKeyboardCanBeDismissedByTappingChatBlankSpace() {
        let app = XCUIApplication()
        app.launch()

        let messageField = composer(in: app)
        XCTAssertTrue(messageField.waitForExistence(timeout: 5))
        messageField.tap()
        messageField.typeText("blank space smoke")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.55)).tap()
        XCTAssertFalse(app.keyboards.firstMatch.waitForExistence(timeout: 2))
    }

    func testComposerGrowsWithWrappedText() {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()

        let messageField = composer(in: app)
        XCTAssertTrue(messageField.waitForExistence(timeout: 5))
        XCTAssertLessThanOrEqual(messageField.frame.maxX, app.frame.width)
        let initialHeight = messageField.frame.height
        messageField.tap()
        messageField.typeText(String(repeating: "dynamic height text ", count: 14))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))

        let deadline = Date().addingTimeInterval(3)
        while messageField.frame.height <= initialHeight + 1 && Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        XCTAssertGreaterThan(messageField.frame.height, initialHeight + 1, "Composer should grow for wrapped text")
        XCTAssertGreaterThanOrEqual(messageField.frame.height, 80, "Expanded composer should expose multiple lines")
        XCTAssertLessThanOrEqual(messageField.frame.height, 92)
    }

    func testKeyboardCanBeDismissedByDownwardSwipe() {
        let app = XCUIApplication()
        app.launch()

        let messageField = composer(in: app)
        XCTAssertTrue(messageField.waitForExistence(timeout: 5))
        messageField.tap()
        messageField.typeText("swipe smoke")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55))
        start.press(forDuration: 0.1, thenDragTo: end)
        XCTAssertFalse(app.keyboards.firstMatch.waitForExistence(timeout: 2))
    }

    func testColdLaunchStartsFreshConversationAfterExistingConversation() {
        let app = XCUIApplication()
        app.launchArguments = ["-stelyra-ui-test-seeded-conversation"]
        app.launchEnvironment["STELYRA_UI_TEST_SEEDED_CONVERSATION"] = "1"
        app.launch()

        XCTAssertTrue(app.buttons["agent.history"].waitForExistence(timeout: 5))
        app.buttons["agent.history"].tap()
        let seededConversation = seededConversationRow(in: app)
        XCTAssertNotNil(seededConversation, "The existing multi-round conversation must be available before cold relaunch")
        seededConversation?.tap()

        app.terminate()
        app.launchArguments = []
        app.launchEnvironment = [:]
        app.launch()

        XCTAssertTrue(app.descendants(matching: .any)["agent.empty-state"].waitForExistence(timeout: 5), "Cold launch should show a new empty conversation")
        let seededTitle = app.staticTexts.matching(NSPredicate(format: "label == %@", "UI Test seeded conversation")).firstMatch
        XCTAssertFalse(seededTitle.exists, "Cold launch must not restore the historical conversation")
    }

    func testHistorySelectionShowsLatestMessage() {
        let app = XCUIApplication()
        app.launchArguments = ["-stelyra-ui-test-seeded-conversation"]
        app.launchEnvironment["STELYRA_UI_TEST_SEEDED_CONVERSATION"] = "1"
        app.launch()

        XCTAssertTrue(app.buttons["agent.history"].waitForExistence(timeout: 5))
        app.buttons["agent.history"].tap()
        let seededConversation = seededConversationRow(in: app)
        XCTAssertNotNil(seededConversation, "The seeded multi-round conversation should be present in local History")
        seededConversation?.tap()

        let latest = app.descendants(matching: .any)["agent.latest-message"]
        XCTAssertTrue(latest.waitForExistence(timeout: 5))
        XCTAssertTrue(latest.isHittable, "Selecting History should position the conversation at its latest message")
    }

    func testKeyboardFocusKeepsLatestMessageVisible() {
        let app = XCUIApplication()
        app.launchArguments = ["-stelyra-ui-test-seeded-conversation"]
        app.launchEnvironment["STELYRA_UI_TEST_SEEDED_CONVERSATION"] = "1"
        app.launch()

        XCTAssertTrue(app.buttons["agent.history"].waitForExistence(timeout: 5))
        app.buttons["agent.history"].tap()
        let seededConversation = seededConversationRow(in: app)
        XCTAssertNotNil(seededConversation)
        seededConversation?.tap()

        let latest = app.descendants(matching: .any)["agent.latest-message"]
        XCTAssertTrue(latest.waitForExistence(timeout: 5))
        let messageField = composer(in: app)
        XCTAssertTrue(messageField.waitForExistence(timeout: 5))
        messageField.tap()
        messageField.typeText("keyboard scroll smoke")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))

        XCTAssertTrue(latest.isHittable, "The latest message should remain visible above the keyboard")
        XCTAssertLessThan(latest.frame.maxY, messageField.frame.minY)
    }

    func testMultipleLocalRoundsSurviveRestartAndHistoryReopen() {
        let app = XCUIApplication()
        app.launchArguments = ["-stelyra-ui-test-seeded-conversation"]
        app.launchEnvironment["STELYRA_UI_TEST_SEEDED_CONVERSATION"] = "1"
        app.launch()

        XCTAssertTrue(app.buttons["agent.history"].waitForExistence(timeout: 5))
        app.buttons["agent.history"].tap()
        let seededConversation = seededConversationRow(in: app)
        XCTAssertNotNil(seededConversation)
        seededConversation?.tap()
        XCTAssertTrue(app.staticTexts["UI Test round three answer"].waitForExistence(timeout: 5))

        app.terminate()
        app.launchArguments = []
        app.launchEnvironment = [:]
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["agent.empty-state"].waitForExistence(timeout: 5))

        app.buttons["agent.history"].tap()
        let persistedConversation = seededConversationRow(in: app)
        XCTAssertNotNil(persistedConversation, "The multi-round conversation must remain local after restart")
        persistedConversation?.tap()
        let latest = app.descendants(matching: .any)["agent.latest-message"]
        XCTAssertTrue(latest.waitForExistence(timeout: 5))
        XCTAssertTrue(latest.isHittable)
    }

    func testLiveUnselectedGreetingGetsBoundedReplyWithoutChart() throws {
        try requireLiveE2E()
        let app = liveApp()
        startFreshConversation(in: app)
        let before = currentCreditBalance(in: app)

        send("hi", in: app)
        driveLiveRunToFinal(in: app, expectedFinalCount: 1, timeout: 120)

        send("hello again", in: app)
        let answer = driveLiveRunToFinal(in: app, expectedFinalCount: 2, timeout: 120)

        XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "agent.chart-reference.you.natal").firstMatch.exists)
        XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "agent.chart-reference.you.transit").firstMatch.exists)
        XCTAssertFalse(answer?.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
        if let before {
            let deadline = Date().addingTimeInterval(15)
            var after = currentCreditBalance(in: app)
            while after != before && Date() < deadline {
                RunLoop.current.run(until: Date().addingTimeInterval(0.5))
                after = currentCreditBalance(in: app)
            }
            XCTAssertEqual(after, before, "An unselected non-astrology greeting must release its temporary reservation")
        }
    }

    func testLiveUnselectedUnrelatedTextGetsPromptWithoutChart() throws {
        try requireLiveE2E()
        let app = liveApp()
        startFreshConversation(in: app)

        send("Tell me a joke about coffee.", in: app)
        driveLiveRunToFinal(in: app, expectedFinalCount: 1, timeout: 120)

        send("I just want a friendly hello, not an astrology reading.", in: app)
        let answer = driveLiveRunToFinal(in: app, expectedFinalCount: 2, timeout: 120)

        XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "agent.chart-reference.you.natal").firstMatch.exists)
        XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "agent.chart-reference.you.transit").firstMatch.exists)
        XCTAssertFalse(answer?.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
    }

    func testLiveSelectedTransitUsesVisibleContextAndContinuesSameScope() throws {
        try requireLiveE2E()
        let app = liveApp()
        startFreshConversation(in: app)
        chooseChart("you.transit", in: app)

        send("hi", in: app)
        let userMessages = app.descendants(matching: .any).matching(identifier: "agent.user-message")
        XCTAssertTrue(waitForCount(userMessages, atLeast: 1, timeout: 10))
        XCTAssertTrue(userMessages.allElementsBoundByIndex.first?.label.contains("Transit") ?? false, "The sent message must display the selected chart context")

        driveLiveRunToFinal(in: app, expectedFinalCount: 1)
        let chartReferences = app.descendants(matching: .any).matching(identifier: "agent.chart-reference.you.transit")
        XCTAssertTrue(waitForCount(chartReferences, atLeast: 1, timeout: 20), "The selected transit must produce a local chart reference")

        send("continue", in: app)
        driveLiveRunToFinal(in: app, expectedFinalCount: 2)
        XCTAssertTrue(waitForCount(chartReferences, atLeast: 2, timeout: 30), "The follow-up must calculate/attach the same transit scope")
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "agent.chart-reference.you.natal").count, 0, "A bare continuation must not switch to natal")

        send("tell me more", in: app)
        driveLiveRunToFinal(in: app, expectedFinalCount: 3)
        XCTAssertTrue(waitForCount(chartReferences, atLeast: 3, timeout: 30), "A third conversational follow-up must retain the same transit scope")
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "agent.chart-reference.you.natal").count, 0, "Repeated bare follow-ups must not switch to natal")

        app.buttons["agent.history"].tap()
        let rows = app.buttons.matching(identifier: "agent.history.conversation")
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 5))
        rows.firstMatch.tap()
        XCTAssertTrue(waitForCount(app.descendants(matching: .any).matching(identifier: "agent.final-answer-content"), atLeast: 3, timeout: 10))
    }

    func testLiveSelectedThemeAcceptsSupplementaryQuestion() throws {
        try requireLiveE2E()
        let app = liveApp()
        startFreshConversation(in: app)
        chooseTheme("career", in: app)

        send("Hello, please focus on the next quarter.", in: app)
        let answer = driveLiveRunToFinal(in: app, expectedFinalCount: 1)
        let userMessages = app.descendants(matching: .any).matching(identifier: "agent.user-message")
        XCTAssertTrue(waitForCount(userMessages, atLeast: 1, timeout: 10))
        XCTAssertTrue(userMessages.allElementsBoundByIndex.first?.label.contains("Career & Purpose") ?? false, "The sent message must display the selected theme")
        XCTAssertFalse(answer?.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)

        send("continue", in: app)
        driveLiveRunToFinal(in: app, expectedFinalCount: 2)
        send("tell me more", in: app)
        driveLiveRunToFinal(in: app, expectedFinalCount: 3)
        XCTAssertTrue(waitForCount(userMessages, atLeast: 3, timeout: 10), "The selected theme conversation must retain all user rounds")
    }

}
