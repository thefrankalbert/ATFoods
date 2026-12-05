import XCTest

/// Generous waits (x4): the shared CI runner can be starved for minutes. The core of the product on the mock backend: photo, then new dish, then save.
/// UI_TESTING_CAMERA: the shutter hands over a generated photo (the simulator has no camera).
final class CoreFlowTest: XCTestCase {

    var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["UI_TESTING", "UI_TESTING_CAMERA"]
        app.launch()
    }

    func testPhotoThenNewDishThenSave() throws {
        signInToChezFlora()

        // 1. Photo
        app.buttons["cameraButton"].tap()
        let shutter = app.buttons["shutterButton"]
        XCTAssertTrue(shutter.waitForExistence(timeout: 20), "Camera controls missing")
        shutter.tap()
        let use = app.buttons["Utiliser"]
        XCTAssertTrue(use.waitForExistence(timeout: 32), "Photo preview not shown after the shutter")
        use.tap()

        // 2. New dish
        let newDish = app.buttons["Créer un nouveau plat"]
        XCTAssertTrue(newDish.waitForExistence(timeout: 20), "Attach screen not shown")
        newDish.tap()
        XCTAssertTrue(app.navigationBars["Nouveau plat"].waitForExistence(timeout: 20))
        let save = app.buttons["Enregistrer"]
        XCTAssertTrue(save.waitForExistence(timeout: 12))
        XCTAssertFalse(save.isEnabled, "Save enabled with an empty form")
        let name = app.textFields.element(boundBy: 0)
        name.tap(); name.typeText("Poulet DG")
        let price = app.textFields.element(boundBy: 1)
        price.tap(); price.typeText("4500")
        if app.buttons["Terminé"].waitForExistence(timeout: 8) { app.buttons["Terminé"].tap() }

        // 3. Save
        XCTAssertTrue(save.isEnabled, "Save stays disabled with a name, a price and a category")
        save.tap()
        XCTAssertTrue(app.staticTexts["Plat enregistré"].waitForExistence(timeout: 32), "No confirmation after saving")
        XCTAssertTrue(app.buttons["cameraButton"].waitForExistence(timeout: 20), "Save did not return to Home")
    }

    private func signInToChezFlora() {
        app.buttons["Passer"].tap()
        let email = app.textFields.firstMatch
        XCTAssertTrue(email.waitForExistence(timeout: 20))
        email.tap(); email.typeText("chef@resto.cm")
        let password = app.secureTextFields.firstMatch
        password.tap(); password.typeText("test")
        app.buttons["Se connecter"].tap()
        let chezFlora = app.buttons["restaurant_Chez Flora"]
        XCTAssertTrue(chezFlora.waitForExistence(timeout: 32))
        let cta = app.buttons["Continuer"]
        for _ in 0..<4 where !cta.isEnabled {   // iOS "Save password?" can swallow taps
            if app.buttons["Plus tard"].exists { app.buttons["Plus tard"].tap() }
            sleep(1)
            chezFlora.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5)).tap()
            sleep(1)
        }
        for _ in 0..<5 where !app.buttons["cameraButton"].exists {
            if app.buttons["Plus tard"].exists { app.buttons["Plus tard"].tap(); sleep(1) }
            if cta.exists { cta.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5)).tap() }
            _ = app.buttons["cameraButton"].waitForExistence(timeout: 12)
        }
        XCTAssertTrue(app.buttons["cameraButton"].exists, "Home not reached")
        if app.buttons["Plus tard"].waitForExistence(timeout: 16) { app.buttons["Plus tard"].tap() }
    }
}
