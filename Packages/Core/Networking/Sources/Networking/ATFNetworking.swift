import Foundation
import Models

public protocol ATFNetworking: Sendable {
    // Auth
    /// `captchaToken`: Turnstile token from the captcha sheet (the server refuses a password sign-in without one when
    /// `requiresCaptcha`; nil when it does not). Never logged, never stored.
    func signIn(email: String, password: String, captchaToken: String?) async throws -> AppUser
    /// Whether the backend asks for a captcha on password sign-ins. false: the mock and the local stack (no captcha).
    var requiresCaptcha: Bool { get }
    /// Google in the system sign-in sheet: the same Google account as on the Attabl dashboard.
    /// nil = the user closed the sheet.
    func signInWithGoogle() async throws -> AppUser?
    /// Identity token from Sign in with Apple. `nonce` is the raw value whose SHA-256 went into the Apple request.
    func signInWithApple(idToken: String, nonce: String) async throws -> AppUser
    /// Session saved in the keychain by a previous launch, refreshed if needed. nil = must log in.
    func restoreSession() async -> AppUser?
    func signOut() async throws
    /// True when the account has a verified second factor that this session has not passed yet (aal1, needs aal2).
    func needsSecondFactor() async throws -> Bool
    /// Checks the 6-digit code of the account's authenticator app (TOTP) and raises the session to aal2.
    /// Returns the user again: names read before the code was checked come back empty (database rules need aal2).
    func verifySecondFactor(code: String) async throws -> AppUser
    /// How the signed-in account proves who it is again before a sensitive action.
    func reauthenticationMethod() async -> ReauthenticationMethod
    /// Fresh sign-in of the same account right before a sensitive action. false = the user closed the Google sheet.
    /// Another account chosen in the sheet: signed out, throws `ReauthenticationError.otherAccount`.
    func reauthenticate(_ proof: ReauthenticationProof) async throws -> Bool
    /// Deletes the account through the web service (attabl.com), the same path as the dashboard. Owner: closes this
    /// restaurant (Stripe subscription stopped server-side), then removes the account unless the owner still runs
    /// other restaurants. Staff: removes the account everywhere. Signs out locally on success.
    func deleteAccount(_ request: AccountDeletionRequest) async throws -> AccountDeletionOutcome
    /// Oldest app version still allowed (table mobile_app_config). nil = no row.
    func appVersionRequirement() async throws -> AppVersionRequirement?
    /// Fires when the session ends outside the app's own sign-out (revoked, password changed on the web).
    func signedOutEvents() -> AsyncStream<Void>

    // Menu
    func fetchRestaurants(userID: UUID) async throws -> [Restaurant]
    func fetchMenuItems(restaurantID: UUID) async throws -> [MenuItem]
    func fetchCategories(restaurantID: UUID) async throws -> [MenuCategory]
    func fetchMenus(restaurantID: UUID) async throws -> [MenuRef]
    func createCategory(name: String, menuID: UUID?, restaurantID: UUID) async throws -> MenuCategory
    func createMenuItem(_ item: MenuItem, categoryID: UUID, restaurantID: UUID) async throws -> MenuItem
    /// Name, price, availability and category. Throws if the dish no longer exists or rights are missing.
    /// Writes only the fields that differ from `original` (the dish as loaded), so edits made on the web meanwhile survive.
    func updateMenuItem(_ item: MenuItem, from original: MenuItem, restaurantID: UUID) async throws -> MenuItem
    /// Writes only is_available (quick toggle from Home): never overwrites other fields edited on the web.
    func setAvailability(dishID: UUID, isAvailable: Bool, restaurantID: UUID) async throws

    // Photos
    func attachPhoto(imageData: Data, toDishID dishID: UUID, restaurantID: UUID) async throws -> URL

    // Drafts (batch shooting)
    func saveDraft(imageData: Data, restaurantID: UUID) async throws -> Draft
    func fetchDrafts(restaurantID: UUID) async throws -> [Draft]
    /// Sets the draft photo on the dish, then removes the draft.
    func attachDraft(_ draft: Draft, toDishID dishID: UUID, restaurantID: UUID) async throws -> URL
    func deleteDrafts(_ drafts: [Draft]) async throws
    /// Extra photos of a dish (web "Photos supplémentaires"); each returns the new list.
    func addGalleryPhoto(imageData: Data, toDishID dishID: UUID, restaurantID: UUID) async throws -> [URL]
    func removeGalleryPhoto(_ url: URL, fromDishID dishID: UUID, restaurantID: UUID) async throws -> [URL]
}

public extension ATFNetworking {
    func signedOutEvents() -> AsyncStream<Void> { AsyncStream { $0.finish() } }
}

public enum ReauthenticationMethod: Equatable, Sendable {
    case password
    case google
    case apple
}

public enum ReauthenticationProof: Sendable {
    /// Password and the captcha token of this attempt (nil while the server asks none; once captcha is on, every password sign-in needs one).
    case password(String, captchaToken: String?)
    case google
    /// Identity token from Sign in with Apple and the raw nonce hashed into its request.
    case apple(idToken: String, nonce: String)
}

public enum ReauthenticationError: UserFacingError, Equatable {
    case otherAccount

    public var errorDescription: String? {
        "Ce n'est pas le même compte. Vous avez été déconnecté : reconnectez-vous avec le compte à supprimer. Avec Apple, utilisez l'appareil où vous vous connectez avec Apple, ou attabl.com."
    }
}

public enum SecondFactorError: UserFacingError, Equatable {
    /// Verified factor of another kind (phone): the app only reads authenticator app codes.
    case unsupported

    public var errorDescription: String? {
        "Ce compte utilise une double authentification que l'app ne gère pas. Utilisez une application d'authentification, réglée sur attabl.com."
    }
}

public struct AccountDeletionRequest: Equatable, Sendable {
    public enum Kind: String, Sendable { case owner, staff }
    public let kind: Kind
    /// Restaurant to close (owner only).
    public let restaurantID: UUID?
    /// Typed by the user: the restaurant name (owner) or the word SUPPRIMER (staff). Checked again by the server.
    public let confirmation: String
    /// Fresh Sign in with Apple authorization code (one use, 5 minutes): the server revokes the Apple grant with it
    /// when the account is erased (Apple 5.1.1(v)). Sent on the call that erases the account only.
    public let appleAuthorizationCode: String?

    public init(kind: Kind, restaurantID: UUID?, confirmation: String, appleAuthorizationCode: String? = nil) {
        self.kind = kind
        self.restaurantID = restaurantID
        self.confirmation = confirmation
        self.appleAuthorizationCode = appleAuthorizationCode
    }

    /// Same comparison as the web (DeleteAccountSection): trimmed, inner spaces collapsed, case ignored.
    public static func normalize(_ value: String) -> String {
        value.split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased()
    }
}

public enum AccountDeletionOutcome: Equatable, Sendable {
    case accountDeleted
    /// Owner of other open restaurants: this one is closed, the account stays active for the others.
    case restaurantClosedAccountKept
}

/// Error codes of POST /api/mobile/account-deletion, in French for the user.
public enum AccountDeletionError: String, UserFacingError, Equatable {
    case rateLimited, invalid, mismatch, forbidden, ownerMustClose, failed

    public var errorDescription: String? {
        switch self {
        case .rateLimited: "Trop d'essais. Réessayez dans une heure."
        case .invalid: "Tapez la confirmation demandée."
        case .mismatch: "Ce que vous avez tapé ne correspond pas. Vérifiez et réessayez."
        case .forbidden: "Ce compte ne peut pas être supprimé depuis l'app. Contactez le support."
        case .ownerMustClose: "Vous êtes propriétaire d'un restaurant ouvert. Fermez-le d'abord : depuis son profil dans l'app, ou s'il n'apparaît pas ici, dans Mon compte sur attabl.com."
        case .failed: "Ça n'a pas marché. Réessayez dans un instant."
        }
    }

    /// Reads the server answer. Unknown or missing code (endpoint not deployed, proxy page): by HTTP status.
    public static func from(status: Int, body: Data) -> AccountDeletionError {
        struct Body: Decodable { let error: String? }
        if let code = (try? JSONDecoder().decode(Body.self, from: body))?.error, let known = Self(rawValue: code) {
            return known
        }
        switch status {
        case 401, 403: return .forbidden
        case 429: return .rateLimited
        default: return .failed
        }
    }
}

public struct AppVersionRequirement: Equatable, Sendable {
    public let minVersion: String
    public let storeURL: URL?

    public init(minVersion: String, storeURL: URL?) {
        self.minVersion = minVersion
        self.storeURL = storeURL
    }

    /// Where the update screen sends the user: the App Store page when configured, otherwise the Attabl support page
    /// (a real way out while `mobile_app_config.store_url` is still empty). Never an invented URL.
    public var updateURL: URL { storeURL.flatMap { $0.scheme == "https" ? $0 : nil } ?? AttablWeb.support }

    /// true when `current` (CFBundleShortVersionString) is older than `minVersion`. Numeric parts, missing ones are 0:
    /// "1.2" == "1.2.0" < "1.10". An unreadable version never blocks.
    public func blocks(current: String) -> Bool {
        func parts(_ v: String) -> [Int]? {
            let p = v.trimmingCharacters(in: .whitespaces).split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
            return p.isEmpty || p.contains(nil) ? nil : p.compactMap { $0 }
        }
        guard let min = parts(minVersion), let cur = parts(current) else { return false }
        for i in 0..<max(min.count, cur.count) {
            let a = i < cur.count ? cur[i] : 0, b = i < min.count ? min[i] : 0
            if a != b { return a < b }
        }
        return false
    }
}
