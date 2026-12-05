import XCTest

/// A version below mobile_app_config.min_version with no store URL (the production state) must leave a real way out.
final class UpdateRequiredTest: XCTestCase {
    func testUpdateScreenOffersSupportWhenNoStoreURL() throws {
        let app = XCUIApplication()
        app.launchArguments = ["UI_TESTING", "UI_TESTING_UPDATE_REQUIRED"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Mise à jour requise"].waitForExistence(timeout: 8))
        let button = app.buttons["Contacter le support"]
        XCTAssertTrue(button.exists)
        XCTAssertTrue(button.isEnabled)
        if let dir = ProcessInfo.processInfo.environment["AUDIT_SHOTS_DIR"] {
            try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            try XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("g4-mise-a-jour.png"))
        }
    }
}
