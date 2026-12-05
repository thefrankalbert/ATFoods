import XCTest

/// Captures of the screens touched by accessibility fixes, at normal and AX5 text size, written as PNG files.
/// Not part of CI. Run with:
///   TEST_RUNNER_AUDIT_SHOTS_DIR=/some/dir xcodebuild test ... -only-testing:ATFoodUITests/AccessibilityShots
final class AccessibilityShots: XCTestCase {

    private func launch(sizeCategory: String?) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["UI_TESTING", "UI_TESTING_CAMERA"]
        if let sizeCategory { app.launchArguments += ["-UIPreferredContentSizeCategoryName", sizeCategory] }
        app.launch()
        return app
    }

    private func shot(_ name: String) throws {
        let dir = try XCTUnwrap(ProcessInfo.processInfo.environment["AUDIT_SHOTS_DIR"], "AUDIT_SHOTS_DIR not set")
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    func testNormalSize() throws { try tour(app: launch(sizeCategory: nil), suffix: "normal") }
    func testAX5() throws { try tour(app: launch(sizeCategory: "UICTContentSizeCategoryAccessibilityXXXL"), suffix: "ax5") }

    private func tour(app: XCUIApplication, suffix: String) throws {
        continueAfterFailure = false
        XCTAssertTrue(app.buttons["Passer"].waitForExistence(timeout: 5))
        try shot("onboarding-\(suffix)")
        app.buttons["Passer"].tap()
        XCTAssertTrue(app.buttons["Se connecter"].waitForExistence(timeout: 5))
        try shot("login-\(suffix)")

        let email = app.textFields.firstMatch
        email.tap(); email.typeText("chef@resto.cm")
        let password = app.secureTextFields.firstMatch
        password.tap(); password.typeText("test")
        app.buttons["Se connecter"].tap()
        let flora = app.buttons["restaurant_Chez Flora"]
        XCTAssertTrue(flora.waitForExistence(timeout: 8))
        let cta = app.buttons["Continuer"]
        for _ in 0..<4 where !cta.isEnabled {
            if app.buttons["Plus tard"].exists { app.buttons["Plus tard"].tap() }
            sleep(1)
            flora.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5)).tap()
            sleep(1)
        }
        for _ in 0..<5 where !app.buttons["cameraButton"].exists {
            if app.buttons["Plus tard"].exists { app.buttons["Plus tard"].tap(); sleep(1) }
            if cta.exists { cta.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5)).tap() }
            _ = app.buttons["cameraButton"].waitForExistence(timeout: 3)
        }
        if app.buttons["Plus tard"].waitForExistence(timeout: 4) { app.buttons["Plus tard"].tap() }
        try shot("home-\(suffix)")

        // Profile: role badge and card layout at AX5
        app.buttons["profileButton"].tap()
        XCTAssertTrue(app.buttons["Se déconnecter"].waitForExistence(timeout: 5) || app.staticTexts["Restaurant actif"].waitForExistence(timeout: 5))
        try shot("profile-\(suffix)")
        app.swipeUp()
        try shot("profile-suite-\(suffix)")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["cameraButton"].waitForExistence(timeout: 5))

        // Search with a query: the clear button (44 pt target)
        let search = app.textFields["searchField"]
        search.tap(); search.typeText("koki")
        try shot("home-search-\(suffix)")
        app.buttons["Effacer la recherche"].tap()
        app.buttons["Annuler"].firstMatch.tap()

        // Filter label starts with the visible text
        app.buttons["filterMenu"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Épuisés'")).firstMatch.tap()
        try shot("home-filter-\(suffix)")
        XCTAssertTrue(app.buttons["filterMenu"].label.hasPrefix("Épuisés"), "Filter accessible name must start with the visible text")

        // Dish card: the stacked label at AX5
        app.buttons["filterMenu"].tap()
        app.buttons["Tous les plats"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Thieboudienne'")).firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Fiche plat"].waitForExistence(timeout: 4))
        try shot("dish-card-\(suffix)")

        // New dish: empty fields show the example text in atfText3
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["cameraButton"].tap()
        app.buttons["shutterButton"].tap()
        app.buttons["Utiliser"].tap()
        app.buttons["Créer un nouveau plat"].tap()
        XCTAssertTrue(app.navigationBars["Nouveau plat"].waitForExistence(timeout: 5))
        try shot("new-dish-\(suffix)")
    }
}
