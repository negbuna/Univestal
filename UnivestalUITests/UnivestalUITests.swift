import XCTest

final class UnivestalUITests: XCTestCase {
    @MainActor
    func testSignUpAndReturningUser() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        let name = "test" + UUID().uuidString.prefix(8).lowercased()
        let password = "Practice24"
        XCTAssertTrue(app.buttons["Sign Up"].waitForExistence(timeout: 5))
        capture("Welcome", app)
        app.buttons["Sign Up"].tap()
        let create = app.buttons["Create Account"]
        XCTAssertTrue(create.waitForExistence(timeout: 3))
        XCTAssertFalse(create.isEnabled)
        enter(name, into: app.textFields["username"])
        enter(password, into: app.secureTextFields["password"])
        enter("Practice", into: app.secureTextFields["confirmation"])
        XCTAssertFalse(create.isEnabled)
        app.secureTextFields["confirmation"].typeText("24")
        XCTAssertTrue(create.isEnabled)
        capture("Valid account", app)
        app.secureTextFields["confirmation"].typeText("\n")
        let profile = app.tabBars.buttons["Me"]
        XCTAssertTrue(profile.waitForExistence(timeout: 8))
        profile.tap()
        XCTAssertTrue(app.staticTexts[name].waitForExistence(timeout: 3))
        app.buttons["Settings"].tap()
        app.buttons["Sign Out"].tap()
        app.alerts.buttons["Sign Out"].tap()
        XCTAssertTrue(app.buttons["Log In"].waitForExistence(timeout: 3))
        app.buttons["Log In"].tap()
        enter(name, into: app.textFields["username"])
        enter(password + "\n", into: app.secureTextFields["password"])
        XCTAssertTrue(profile.waitForExistence(timeout: 8))
        profile.tap()
        XCTAssertTrue(app.staticTexts[name].waitForExistence(timeout: 3))
        app.buttons["Settings"].tap()
        app.buttons["Delete Account"].tap()
        app.alerts.buttons["Delete Account"].tap()
        XCTAssertTrue(app.buttons["Sign Up"].waitForExistence(timeout: 4))
    }

    @MainActor
    private func enter(_ text: String, into field: XCUIElement) {
        XCTAssertTrue(field.waitForExistence(timeout: 3))
        field.tap()
        field.typeText(text)
    }

    @MainActor
    private func capture(_ name: String, _ app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
