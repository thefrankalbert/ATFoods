import XCTest

/// Password sign-in with the captcha enforced. Skipped unless the env vars below are set:
///   TEST_RUNNER_ATF_E2E_EMAIL=... TEST_RUNNER_ATF_E2E_PASSWORD=... TEST_RUNNER_ATF_E2E_MODE=sheet|wrongcreds|nosheet
///   xcodebuild test ... -only-testing:ATFoodUITests/CaptchaE2ETest
/// `sheet` and `nosheet` run against a local GoTrue that enforces the captcha (Cloudflare test secret) and the web captcha
/// page served locally; they need a build made with ATF_CAPTCHA_E2E (see docs/captcha-e2e.md).
/// `sheet`: build with ATF_REQUIRES_CAPTCHA=YES, the sheet must open, get a token and close.
/// `wrongcreds`: against PRODUCTION, Release build (no ATF_CAPTCHA_E2E, ATF_REQUIRES_CAPTCHA=YES), made-up account: the sheet
/// must open, get a token from https://attabl.com and close, then the server answers "wrong credentials" (never the captcha refusal).
/// `nosheet` (witness): build with ATF_REQUIRES_CAPTCHA=NO, the server must refuse the sign-in without a token
/// (against production too, in a Release build).
final class CaptchaE2ETest: XCTestCase {
    func testPasswordSignIn() throws {
        let env = ProcessInfo.processInfo.environment
        guard let email = env["ATF_E2E_EMAIL"], let password = env["ATF_E2E_PASSWORD"], let mode = env["ATF_E2E_MODE"] else {
            throw XCTSkip("ATF_E2E_EMAIL / ATF_E2E_PASSWORD / ATF_E2E_MODE not set")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        for label in ["Continuer", "Commencer"] where !app.buttons["Se connecter"].exists && app.buttons[label].waitForExistence(timeout: 2) {
            app.buttons[label].tap()
        }
        XCTAssertTrue(app.buttons["Se connecter"].waitForExistence(timeout: 10), "Login not reached")
        let emailField = app.textFields.firstMatch
        emailField.tap(); emailField.typeText(email)
        let secure = app.secureTextFields.firstMatch
        secure.tap(); secure.typeText(password)
        app.buttons["Se connecter"].tap()

        let sheet = app.navigationBars["Vérification de sécurité"]
        let refused = app.staticTexts["La vérification de sécurité a échoué. Réessayez."]
        switch mode {
        case "sheet":
            XCTAssertTrue(sheet.waitForExistence(timeout: 10), "The captcha sheet did not open")
            attach(app, "sheet-open")
            // Turnstile test key: the token comes by itself, the sheet closes, the sign-in goes out with it.
            let gone = NSPredicate(format: "exists == false")
            wait(for: [expectation(for: gone, evaluatedWith: sheet)], timeout: 40)
            // The sign-in request and its answer: the login screen leaves, or the refusal shows up.
            let answered = Date().addingTimeInterval(15)
            while app.buttons["Se connecter"].exists, !refused.exists, Date() < answered {
                _ = refused.waitForExistence(timeout: 0.5)
            }
            attach(app, "after-sheet")
            XCTAssertFalse(refused.exists, "The server refused the sign-in: the token did not get through")
            XCTAssertFalse(app.staticTexts["Email ou mot de passe incorrect."].exists)
        case "wrongcreds":
            XCTAssertTrue(sheet.waitForExistence(timeout: 10), "The captcha sheet did not open")
            attach(app, "sheet-open")
            let gone = NSPredicate(format: "exists == false")
            wait(for: [expectation(for: gone, evaluatedWith: sheet)], timeout: 60)
            let wrong = app.staticTexts["Email ou mot de passe incorrect."]
            XCTAssertTrue(wrong.waitForExistence(timeout: 20), "The server did not answer with the wrong-credentials message")
            XCTAssertFalse(refused.exists, "The server refused the captcha: the token did not get through")
            attach(app, "wrong-credentials")
        case "nosheet":
            XCTAssertFalse(sheet.waitForExistence(timeout: 3), "The sheet must not open in this build")
            XCTAssertTrue(refused.waitForExistence(timeout: 15), "The server should refuse a sign-in without a captcha token")
            attach(app, "refused")
        default:
            XCTFail("ATF_E2E_MODE must be sheet, wrongcreds or nosheet")
        }
    }

    private func attach(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
