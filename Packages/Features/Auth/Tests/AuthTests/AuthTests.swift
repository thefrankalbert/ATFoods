import Testing
import Foundation
import Networking
import Models
@testable import ATFAuth

@MainActor @Test func wrongCredentialsShowFriendlyMessage() async {
    let store = AuthStore()
    store.email = "pas-un-email"
    store.password = ""
    await store.signIn(networking: MockNetworking(), captchaToken: "jeton")
    #expect(store.currentUser == nil)
    #expect(store.error == "Email ou mot de passe incorrect.")
}

@MainActor @Test func validLoginLoadsRestaurants() async {
    let store = AuthStore()
    store.email = "chef@resto.cm"
    store.password = String(repeating: "a", count: 8)   // any non-empty value passes the mock
    await store.signIn(networking: MockNetworking(), captchaToken: "jeton")
    #expect(store.currentUser != nil)
    #expect(!store.restaurants.isEmpty)
}

@MainActor @Test func googleLoginLoadsRestaurants() async {
    let store = AuthStore()
    await store.signInWithGoogle(networking: MockNetworking())
    #expect(store.currentUser != nil)
    #expect(!store.restaurants.isEmpty)
    #expect(store.pending == nil)
}

// MARK: - Second factor

@MainActor @Test func secondFactorIsAskedBeforeRestaurantsLoad() async {
    let networking = MockNetworking(requiresSecondFactor: true)
    let store = AuthStore()
    store.email = "chef@resto.cm"
    store.password = "secret"
    await store.signIn(networking: networking, captchaToken: "jeton")
    #expect(store.awaitingSecondFactor)
    #expect(store.currentUser == nil)
    #expect(store.restaurants.isEmpty)

    store.secondFactorCode = "000000"
    await store.verifySecondFactor(networking: networking)
    #expect(store.currentUser == nil)
    #expect(store.error?.hasPrefix("Code incorrect") == true)
    #expect(store.awaitingSecondFactor)

    store.secondFactorCode = MockNetworking.validSecondFactorCode
    await store.verifySecondFactor(networking: networking)
    #expect(!store.awaitingSecondFactor)
    #expect(store.currentUser != nil)
    #expect(!store.restaurants.isEmpty)
}

@MainActor @Test func cancellingSecondFactorReturnsToSignIn() async {
    let networking = MockNetworking(requiresSecondFactor: true)
    let store = AuthStore()
    await store.signInWithGoogle(networking: networking)
    #expect(store.awaitingSecondFactor)
    await store.cancelSecondFactor(networking: networking)
    #expect(!store.awaitingSecondFactor)
    #expect(store.currentUser == nil)
}

/// Sign in with Apple (switched on later): a new account with no restaurant lands on the picker's empty state,
/// which explains the situation and offers sign-out and deletion. No dead screen.
@MainActor @Test func appleAccountWithoutRestaurantIsSignedInWithEmptyList() async {
    let store = AuthStore()
    await store.signInWithApple(idToken: "token", nonce: "nonce", networking: MockNetworking(restaurants: []))
    #expect(store.currentUser != nil)
    #expect(store.restaurants.isEmpty)
    #expect(store.restaurantsError == nil)
    #expect(store.error == nil)
}

// MARK: - Account deletion

@MainActor @Test func ownerDeletionNeedsRestaurantNameAndPassword() async {
    let owner = Restaurant.mocks[0]
    let store = AccountDeletionStore(restaurant: owner)
    await store.load(networking: MockNetworking())
    #expect(store.kind == .owner)
    #expect(store.method == .password)
    #expect(!store.canSubmit)
    store.confirmation = "  " + owner.name.uppercased() + " "
    #expect(store.isConfirmed)
    #expect(!store.canSubmit)   // password missing
    store.password = "secret"
    #expect(store.canSubmit)
    await store.submit(networking: MockNetworking())
    #expect(store.deleted)
    #expect(store.error == nil)
}

@MainActor @Test func staffAndNoRestaurantTypeTheWord() async {
    let staff = AccountDeletionStore(restaurant: Restaurant.mocks[1])
    #expect(staff.kind == .staff)
    #expect(staff.expected == "SUPPRIMER")
    let noRestaurant = AccountDeletionStore(restaurant: nil)
    #expect(noRestaurant.kind == .staff)
    noRestaurant.confirmation = "supprimer"
    let google = MockNetworking(restaurants: [], reauthentication: .google)
    await noRestaurant.load(networking: google)
    #expect(noRestaurant.canSubmit)   // Google: no password field
    await noRestaurant.submit(networking: google)
    #expect(noRestaurant.outcome == .accountDeleted)
}

@MainActor @Test func ownerOfOtherRestaurantsKeepsTheAccount() async {
    let owner = Restaurant.mocks[0]
    let networking = MockNetworking(restaurants: [owner, Restaurant(name: "Autre", city: "Douala", role: .owner)])
    let store = AccountDeletionStore(restaurant: owner)
    await store.load(networking: networking)
    store.confirmation = owner.name
    store.password = "x"
    await store.submit(networking: networking)
    #expect(store.outcome == .restaurantClosedAccountKept)
    #expect(store.error == nil)
}

@MainActor @Test func deletionAsksTheSecondFactorAfterReauthentication() async {
    let networking = MockNetworking(requiresSecondFactor: true)
    let store = AccountDeletionStore(restaurant: Restaurant.mocks[0])
    await store.load(networking: networking)
    store.confirmation = Restaurant.mocks[0].name
    store.password = "secret"
    await store.submit(networking: networking)
    #expect(store.needsCode)
    #expect(!store.deleted)
    store.code = MockNetworking.validSecondFactorCode
    await store.submit(networking: networking)
    #expect(!store.needsCode)
    #expect(store.deleted)
}

@MainActor @Test func closingTheSheetSignsOutWhenTheSessionEnded() async {
    let store = AccountDeletionStore(restaurant: Restaurant.mocks[0])
    await store.load(networking: MockNetworking())
    #expect(!store.signsOutWhenClosed(sessionRevoked: false))   // plain cancel keeps the session
    #expect(store.signsOutWhenClosed(sessionRevoked: true))     // revoked elsewhere while the sheet was open

    let mfa = MockNetworking(requiresSecondFactor: true)
    let halfOpen = AccountDeletionStore(restaurant: Restaurant.mocks[0])
    await halfOpen.load(networking: mfa)
    halfOpen.confirmation = Restaurant.mocks[0].name
    halfOpen.password = "x"
    await halfOpen.submit(networking: mfa)
    #expect(halfOpen.signsOutWhenClosed(sessionRevoked: false))   // signed in again, code never given

    halfOpen.code = MockNetworking.validSecondFactorCode
    await halfOpen.submit(networking: mfa)
    #expect(halfOpen.deleted)
    #expect(!halfOpen.signsOutWhenClosed(sessionRevoked: true))   // deleted: accountDeleted handles it
}

@MainActor @Test func wrongPasswordKeepsTheAccount() async {
    let store = AccountDeletionStore(restaurant: Restaurant.mocks[0])
    await store.load(networking: MockNetworking())
    store.confirmation = Restaurant.mocks[0].name
    await store.submit(networking: MockNetworking())   // empty password: the button is disabled, the server refuses too
    #expect(!store.deleted)
    #expect(store.error == "Email ou mot de passe incorrect.")
}

@MainActor @Test func forbiddenAfterReauthenticationAsksToConfirmAgain() async {
    // The mock refuses a restaurant it does not know with `forbidden`, like a stale proof on the server.
    let owner = Restaurant.mocks[0]
    let networking = MockNetworking(restaurants: [])
    let store = AccountDeletionStore(restaurant: owner)
    await store.load(networking: networking)
    store.confirmation = owner.name
    store.password = "x"
    await store.submit(networking: networking)
    #expect(!store.deleted)
    #expect(!store.errorNeedsSupport)   // not "Contactez le support"
    #expect(store.error?.contains("expiré") == true)
    #expect(!store.signsOutWhenClosed(sessionRevoked: false))
    store.password = "x"
    #expect(store.canSubmit)   // can start the confirmation again
}

// MARK: - Apple authorization code (revocation on the server)

private let appleSheet = (idToken: "jeton", nonce: "nonce", authorizationCode: "code-apple")

@MainActor private func appleStore(_ restaurant: Restaurant?, _ networking: MockNetworking) async -> AccountDeletionStore {
    let store = AccountDeletionStore(restaurant: restaurant)
    await store.load(networking: networking)
    store.confirmation = restaurant?.name ?? AccountDeletionStore.staffWord
    return store
}

@MainActor @Test func appleCodeIsSentOnTheStaffCallAndClearedAfterwards() async {
    let networking = MockNetworking(restaurants: [], reauthentication: .apple)
    let store = await appleStore(nil, networking)
    await store.submit(networking: networking, apple: appleSheet)
    #expect(store.deleted)
    #expect(networking.deletionRequests.map(\.appleAuthorizationCode) == ["code-apple"])
    #expect(store.appleAuthorizationCode == nil)
}

@MainActor @Test func appleCodeIsClearedEvenWhenTheServerRefuses() async {
    // Unknown restaurant: the mock answers `forbidden` after receiving the request, like a stale proof.
    let owner = Restaurant.mocks[0]
    let networking = MockNetworking(restaurants: [], reauthentication: .apple)
    let store = await appleStore(owner, networking)
    await store.submit(networking: networking, apple: appleSheet)
    #expect(!store.deleted)
    #expect(networking.deletionRequests.count == 1)
    #expect(store.appleAuthorizationCode == nil)
    #expect(store.error?.contains("expiré") == true)
}

@MainActor @Test func wrongAuthenticatorCodeKeepsTheAppleCode() async {
    let networking = MockNetworking(requiresSecondFactor: true, restaurants: [], reauthentication: .apple)
    let store = await appleStore(nil, networking)
    await store.submit(networking: networking, apple: appleSheet)
    #expect(store.needsCode)
    #expect(networking.deletionRequests.isEmpty)

    store.code = "000000"
    await store.submit(networking: networking)
    #expect(store.needsCode)   // asks the authenticator code again, not Apple
    #expect(store.appleAuthorizationCode == "code-apple")
    #expect(networking.deletionRequests.isEmpty)

    store.code = MockNetworking.validSecondFactorCode
    await store.submit(networking: networking)
    #expect(store.deleted)
    #expect(networking.deletionRequests.map(\.appleAuthorizationCode) == ["code-apple"])
}

@MainActor @Test func appleMethodWithoutCodeNeverCallsTheServer() async {
    let owner = Restaurant.mocks[0]
    let networking = MockNetworking(requiresSecondFactor: true, reauthentication: .apple)
    let store = await appleStore(owner, networking)
    await store.submit(networking: networking, apple: appleSheet)
    #expect(store.needsCode)
    store.appleAuthorizationCode = nil
    store.code = MockNetworking.validSecondFactorCode
    await store.submit(networking: networking)
    #expect(networking.deletionRequests.isEmpty)   // neither the owner call nor the staff call
    #expect(!store.deleted)
    #expect(!store.needsCode)   // back to the Apple step
    #expect(store.error == "Confirmez de nouveau avec Apple pour continuer.")
}

@MainActor @Test func otherMethodsSendNoAppleCode() async {
    let networking = MockNetworking(restaurants: [], reauthentication: .google)
    let store = await appleStore(nil, networking)
    await store.submit(networking: networking)
    #expect(store.deleted)
    #expect(networking.deletionRequests.map(\.appleAuthorizationCode) == [nil])
}

// MARK: - Captcha

@Test func captchaPageIsFixedToTheDashboardDomain() {
    #expect(CaptchaPage.url.absoluteString == "https://attabl.com/auth/mobile-captcha")
    #expect(CaptchaPage.isTrusted(CaptchaPage.url))
    #expect(CaptchaPage.isTrusted(URL(string: "https://attabl.com:443/auth/mobile-captcha")))
}

@Test func captchaPageRefusesOtherOrigins() {
    for raw in ["http://attabl.com/auth/mobile-captcha", "https://evil.com/auth/mobile-captcha", "https://attabl.com.evil.com/",
                "https://www.attabl.com/", "https://restaurant.attabl.com/", "https://attabl.com@evil.com/",
                "https://attabl.com:8443/", "about:blank", "file:///tmp/x"] {
        #expect(!CaptchaPage.isTrusted(URL(string: raw)), "\(raw)")
    }
    #expect(!CaptchaPage.isTrusted(nil))
}

@Test func captchaTokenIsAcceptedOnlyFromTheTrustedMainFrame() {
    let page = CaptchaPage.url
    #expect(CaptchaPage.token(from: "0.abc", isMainFrame: true, frameURL: page) == "0.abc")
    #expect(CaptchaPage.token(from: "0.abc", isMainFrame: false, frameURL: page) == nil)   // a sub-frame (Cloudflare, ad)
    #expect(CaptchaPage.token(from: "0.abc", isMainFrame: true, frameURL: URL(string: "https://evil.com/")) == nil)
    #expect(CaptchaPage.token(from: "0.abc", isMainFrame: true, frameURL: nil) == nil)
    #expect(CaptchaPage.token(from: "", isMainFrame: true, frameURL: page) == nil)
    #expect(CaptchaPage.token(from: 42, isMainFrame: true, frameURL: page) == nil)
    #expect(CaptchaPage.token(from: ["a": 1], isMainFrame: true, frameURL: page) == nil)
    #expect(CaptchaPage.token(from: String(repeating: "a", count: 5000), isMainFrame: true, frameURL: page) == nil)
}

@MainActor @Test func deletionAsksForACaptchaOnlyForThePasswordStep() async {
    let store = AccountDeletionStore(restaurant: Restaurant.mocks[0])
    #expect(!store.needsCaptcha)   // method not loaded yet
    await store.load(networking: MockNetworking())
    #expect(store.needsCaptcha)    // password re-authentication
    let google = AccountDeletionStore(restaurant: Restaurant.mocks[0])
    await google.load(networking: MockNetworking(reauthentication: .google))
    #expect(!google.needsCaptcha)
}

@Test func theMockNeverOpensTheCaptchaSheet() {
    #expect(!MockNetworking().requiresCaptcha)   // UI tests tap "Se connecter" and expect to land signed in
}

@MainActor @Test func cancelAndTokenGiveOneResultOnly() {
    var results: [CaptchaResult] = []
    let once = CaptchaOnce()
    once.deliver(.cancelled) { results.append($0) }
    once.deliver(.token("arrive-trop-tard")) { results.append($0) }
    once.deliver(.failed) { results.append($0) }
    #expect(results == [.cancelled])

    var other: [CaptchaResult] = []
    let tokenFirst = CaptchaOnce()
    tokenFirst.deliver(.token("0.abc")) { other.append($0) }
    tokenFirst.deliver(.cancelled) { other.append($0) }
    #expect(other == [.token("0.abc")])
}

@Test func captchaUnavailableMessageIsFrench() {
    #expect(UserMessage.captchaUnavailable.hasPrefix("La vérification de sécurité"))
}

@Test func captchaNavigationPolicy() {
    let page = CaptchaPage.url
    #expect(CaptchaPage.allowsNavigation(targetIsMainFrame: true, url: page))
    #expect(!CaptchaPage.allowsNavigation(targetIsMainFrame: true, url: URL(string: "https://evil.com/")))   // main frame leaves attabl.com
    #expect(!CaptchaPage.allowsNavigation(targetIsMainFrame: nil, url: page))                                // new window
    #expect(CaptchaPage.allowsNavigation(targetIsMainFrame: false, url: URL(string: "https://challenges.cloudflare.com/")))   // widget frame
}

@Test func captchaPageErrorsAndOwnCancellation() {
    #expect(CaptchaPage.isErrorStatus(404))
    #expect(CaptchaPage.isErrorStatus(503))
    #expect(!CaptchaPage.isErrorStatus(200))
    #expect(!CaptchaPage.isErrorStatus(304))
    #expect(CaptchaPage.isOurOwnCancellation(URLError(.cancelled)))
    #expect(!CaptchaPage.isOurOwnCancellation(URLError(.notConnectedToInternet)))
    #expect(!CaptchaPage.isOurOwnCancellation(CocoaError(.fileNoSuchFile)))
}

@Test func captchaSheetGivesUpAfterItSaysSoAndNeverEarlier() {
    #expect(CaptchaPage.stallDelay > .zero)
    #expect(CaptchaPage.giveUpDelay > CaptchaPage.stallDelay)
}
