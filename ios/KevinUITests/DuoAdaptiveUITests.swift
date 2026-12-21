import XCTest

final class DuoAdaptiveUITests: XCTestCase {

    private var currentApp: XCUIApplication?

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    override func tearDownWithError() throws {
        if let testRun = testRun, testRun.failureCount > 0, let app = currentApp {
            let screenshotAttachment = XCTAttachment(screenshot: app.screenshot())
            screenshotAttachment.name = "duo-failure-screenshot"
            screenshotAttachment.lifetime = .keepAlways
            add(screenshotAttachment)
        }
        currentApp = nil
    }

    private func launchApp(scenario: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["APP_STORE_SCREENSHOT_SCENARIO"] = scenario
        app.launchEnvironment["KEVIN_NATIVE_UI_REVIEW"] = "1"
        app.launchEnvironment["KEVIN_UNIT_TESTS"] = "0"
        app.launchArguments = ["-AppleLanguages", "(en-US)", "-AppleLocale", "en_US"]
        app.launch()
        self.currentApp = app
        return app
    }

    func testCallsHistoryAndSettingsAccessibleInLandscape() throws {
        let app = launchApp(scenario: "business-recents")
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }

        let searchField = app.textFields["calls.search"]
        XCTAssertTrue(searchField.waitForExistence(timeout: 5), "Calls search field must remain accessible in landscape")

        let settingsButton = app.buttons["nav.settings"]
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 5), "Native Settings toolbar button must remain accessible in landscape")
    }

    func testLiveCallDetailDisplaysControlsInLandscape() throws {
        let app = launchApp(scenario: "business-live")
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }

        let viewLive = app.buttons["call.viewLive"]
        if viewLive.waitForExistence(timeout: 5) {
            viewLive.tap()
        }

        let pickup = app.buttons["call.livePickup"]
        let message = app.buttons["call.liveMessage"]
        XCTAssertTrue(pickup.waitForExistence(timeout: 5), "Live Pick up button must remain accessible")
        XCTAssertTrue(message.waitForExistence(timeout: 5), "Live Take a message button must remain accessible")
    }

    func testConnectedCallDisplaysTranscriptAndControlsInLandscape() throws {
        let app = launchApp(scenario: "connected-with-transcript")
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }

        XCTAssertTrue(app.staticTexts["incall.section.beforeJoined"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["incall.mute"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["incall.speaker"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["incall.end"].waitForExistence(timeout: 5))
    }
}
