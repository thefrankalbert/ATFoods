import Foundation
import Models
import Networking

@MainActor
@Observable
public final class AuthStore {
    public var email = ""
    public var password = ""
    public enum SignInMethod: Sendable { case password, google, apple, secondFactor }
    /// Signed in with the first factor; the authenticator app code is asked before anything is loaded.
    public var awaitingSecondFactor = false
    public var secondFactorCode = ""
    /// Sign-in in progress, and which button started it (that one shows the spinner, the others wait).
    public var pending: SignInMethod?
    public var isLoading: Bool { pending != nil }
    public var error: String?
    public var currentUser: AppUser?
    public var selectedRestaurant: Restaurant?
    public var restaurants: [Restaurant] = []
    /// Set when the restaurant list could not be fetched (vs. genuinely empty).
    public var restaurantsError: String?

    public init() {}

    private var trimmedEmail: String { email.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Login is pointless (and the error misleading) until both fields are filled.
    public var canSubmit: Bool { trimmedEmail.contains("@") && !password.isEmpty }

    /// `captchaToken`: from the captcha sheet (empty when the backend asks for none, see `ATFNetworking.requiresCaptcha`).
    /// Used for this one attempt only, never kept.
    public func signIn(networking: any ATFNetworking, captchaToken: String) async {
        // Autofill / QuickType often adds a trailing space: never let it fail a valid login.
        let email = trimmedEmail, password = password
        await signIn(.password, networking: networking) {
            try await networking.signIn(email: email, password: password, captchaToken: captchaToken)
        }
    }

    public func signInWithGoogle(networking: any ATFNetworking) async {
        await signIn(.google, networking: networking) { try await networking.signInWithGoogle() }
    }

    public func signInWithApple(idToken: String, nonce: String, networking: any ATFNetworking) async {
        await signIn(.apple, networking: networking) { try await networking.signInWithApple(idToken: idToken, nonce: nonce) }
    }

    /// Shared by every sign-in method. `authenticate` returns nil when the user gave up (closed the Google sheet).
    private func signIn(_ method: SignInMethod, networking: any ATFNetworking,
                        authenticate: () async throws -> AppUser?) async {
        guard pending == nil else { return }
        pending = method
        defer { pending = nil }
        error = nil
        let user: AppUser
        do {
            guard let signedIn = try await authenticate() else { return }
            user = signedIn
        } catch {
            self.error = UserMessage.from(error)
            return
        }
        // Second factor on the account (set up on the web): the database grants nothing before it is checked.
        do {
            if try await networking.needsSecondFactor() {
                secondFactorCode = ""
                awaitingSecondFactor = true
                return
            }
        } catch {
            try? await networking.signOut()
            self.error = UserMessage.from(error)
            return
        }
        await finishSignIn(user, networking: networking)
    }

    public var canSubmitSecondFactor: Bool { secondFactorCode.filter(\.isNumber).count == 6 && pending == nil }

    public func verifySecondFactor(networking: any ATFNetworking) async {
        guard awaitingSecondFactor, canSubmitSecondFactor else { return }
        pending = .secondFactor
        defer { pending = nil }
        error = nil
        do {
            let user = try await networking.verifySecondFactor(code: secondFactorCode)
            awaitingSecondFactor = false
            secondFactorCode = ""
            await finishSignIn(user, networking: networking)
        } catch {
            secondFactorCode = ""
            self.error = UserMessage.from(error)
        }
    }

    /// Back to the sign-in form: the half-open session (first factor only) is dropped.
    public func cancelSecondFactor(networking: any ATFNetworking) async {
        awaitingSecondFactor = false
        secondFactorCode = ""
        error = nil
        try? await networking.signOut()
    }

    private func finishSignIn(_ user: AppUser, networking: any ATFNetworking) async {
        // currentUser only set once restaurants loaded: a failure stays visible on the login screen.
        do {
            restaurants = try await networking.fetchRestaurants(userID: user.id)
            restaurantsError = nil
            currentUser = user
        } catch {
            try? await networking.signOut()
            self.error = UserMessage.from(error)
        }
    }

    /// Used after a restored session or from the picker's retry button.
    public func loadRestaurants(networking: any ATFNetworking) async {
        guard let user = currentUser else { return }
        do {
            restaurants = try await networking.fetchRestaurants(userID: user.id)
            restaurantsError = nil
        } catch {
            restaurantsError = UserMessage.from(error)
        }
    }
}
