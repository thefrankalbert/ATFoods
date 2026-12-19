import Foundation
import Models
import os

#if DEBUG

public final class MockNetworking: ATFNetworking {
    /// The account has an authenticator app: sign-in asks for a code (valid: 123456).
    let requiresSecondFactor: Bool
    let restaurants: [Restaurant]
    let reauthentication: ReauthenticationMethod

    public init(requiresSecondFactor: Bool = false, restaurants: [Restaurant] = Restaurant.mocks,
                reauthentication: ReauthenticationMethod = .password) {
        self.requiresSecondFactor = requiresSecondFactor
        self.restaurants = restaurants
        self.reauthentication = reauthentication
    }

    public static let validSecondFactorCode = "123456"

    private let received = OSAllocatedUnfairLock<[AccountDeletionRequest]>(initialState: [])
    /// Deletion requests received, in order (tests check what the store sends, Apple code included).
    public var deletionRequests: [AccountDeletionRequest] { received.withLock { $0 } }

    public var requiresCaptcha: Bool { false }   // UI tests and previews never open the web captcha

    public func signIn(email: String, password: String, captchaToken: String?) async throws -> AppUser {
        try await Task.sleep(for: .milliseconds(700))
        guard email.contains("@"), !password.isEmpty else { throw ATFError.invalidCredentials }
        return AppUser.mock
    }

    public func signInWithGoogle() async throws -> AppUser? {
        try await Task.sleep(for: .milliseconds(700))
        return AppUser.mock
    }

    public func signInWithApple(idToken: String, nonce: String) async throws -> AppUser {
        try await Task.sleep(for: .milliseconds(700))
        return AppUser.mock
    }

    public func restoreSession() async -> AppUser? { nil }   // UI tests always start logged out

    public func needsSecondFactor() async throws -> Bool { requiresSecondFactor }

    public func verifySecondFactor(code: String) async throws -> AppUser {
        try await Task.sleep(for: .milliseconds(300))
        guard code == Self.validSecondFactorCode else { throw ATFError.invalidCode }
        return AppUser.mock
    }

    public func reauthenticationMethod() async -> ReauthenticationMethod { reauthentication }

    public func reauthenticate(_ proof: ReauthenticationProof) async throws -> Bool {
        try await Task.sleep(for: .milliseconds(300))
        if case .password(let password, _) = proof, password.isEmpty { throw ATFError.invalidCredentials }
        return true
    }

    /// Same checks as the web service: restaurant name (owner) or SUPPRIMER / DELETE (staff).
    /// Owner of another restaurant in `restaurants`: that account stays.
    public func deleteAccount(_ request: AccountDeletionRequest) async throws -> AccountDeletionOutcome {
        try await Task.sleep(for: .milliseconds(300))
        received.withLock { $0.append(request) }
        let typed = AccountDeletionRequest.normalize(request.confirmation)
        switch request.kind {
        case .owner:
            guard let restaurant = restaurants.first(where: { $0.id == request.restaurantID }) else {
                throw AccountDeletionError.forbidden
            }
            guard typed == AccountDeletionRequest.normalize(restaurant.name) else { throw AccountDeletionError.mismatch }
            let ownsOthers = restaurants.contains { $0.role == .owner && $0.id != restaurant.id }
            return ownsOthers ? .restaurantClosedAccountKept : .accountDeleted
        case .staff:
            guard ["supprimer", "delete"].contains(typed) else { throw AccountDeletionError.mismatch }
            guard !restaurants.contains(where: { $0.role == .owner }) else { throw AccountDeletionError.ownerMustClose }
            return .accountDeleted
        }
    }

    /// UI test hook: launch argument UI_TESTING_UPDATE_REQUIRED shows the update screen (no store URL, like production).
    public func appVersionRequirement() async throws -> AppVersionRequirement? {
        ProcessInfo.processInfo.arguments.contains("UI_TESTING_UPDATE_REQUIRED")
            ? AppVersionRequirement(minVersion: "99.0", storeURL: nil) : nil
    }

    public func signOut() async throws {
        try await Task.sleep(for: .milliseconds(200))
    }

    public func fetchRestaurants(userID: UUID) async throws -> [Restaurant] {
        try await Task.sleep(for: .milliseconds(400))
        return restaurants
    }

    public func fetchMenuItems(restaurantID: UUID) async throws -> [MenuItem] {
        try await Task.sleep(for: .milliseconds(500))
        return MenuItem.mocks
    }

    public func fetchCategories(restaurantID: UUID) async throws -> [MenuCategory] {
        try await Task.sleep(for: .milliseconds(200))
        return MenuCategory.mocks
    }

    public func fetchMenus(restaurantID: UUID) async throws -> [MenuRef] {
        [MenuRef(name: "Carte"), MenuRef(name: "Boissons")]
    }

    public func createCategory(name: String, menuID: UUID?, restaurantID: UUID) async throws -> MenuCategory {
        try await Task.sleep(for: .milliseconds(300))
        return MenuCategory(name: name, menuID: menuID)
    }

    public func createMenuItem(_ item: MenuItem, categoryID: UUID, restaurantID: UUID) async throws -> MenuItem {
        try await Task.sleep(for: .milliseconds(600))
        var created = item
        created.categoryID = categoryID
        return created
    }

    public func updateMenuItem(_ item: MenuItem, from original: MenuItem, restaurantID: UUID) async throws -> MenuItem {
        try await Task.sleep(for: .milliseconds(300))
        return item
    }

    public func setAvailability(dishID: UUID, isAvailable: Bool, restaurantID: UUID) async throws {
        try await Task.sleep(for: .milliseconds(200))
    }

    public func attachPhoto(imageData: Data, toDishID dishID: UUID, restaurantID: UUID) async throws -> URL {
        try await Task.sleep(for: .milliseconds(400))
        return Self.mockPhotoURL
    }

    public func saveDraft(imageData: Data, restaurantID: UUID) async throws -> Draft {
        try await Task.sleep(for: .milliseconds(300))
        return Draft(photoURL: Self.mockPhotoURL, storagePath: "mock/draft.jpg")
    }

    public func fetchDrafts(restaurantID: UUID) async throws -> [Draft] {
        try await Task.sleep(for: .milliseconds(400))
        return Draft.mocks
    }

    public func attachDraft(_ draft: Draft, toDishID dishID: UUID, restaurantID: UUID) async throws -> URL {
        try await Task.sleep(for: .milliseconds(300))
        return draft.photoURL
    }

    public func deleteDrafts(_ drafts: [Draft]) async throws {
        try await Task.sleep(for: .milliseconds(200))
    }

    public func addGalleryPhoto(imageData: Data, toDishID dishID: UUID, restaurantID: UUID) async throws -> [URL] {
        try await Task.sleep(for: .milliseconds(300))
        return [Self.mockPhotoURL]
    }

    public func removeGalleryPhoto(_ url: URL, fromDishID dishID: UUID, restaurantID: UUID) async throws -> [URL] {
        return []
    }

    private static let mockPhotoURL = URL(string: "https://images.unsplash.com/photo-1604908176997-125f25cc6f3d?w=400")!
}

public enum ATFError: UserFacingError, Sendable {
    case invalidCredentials
    case invalidCode

    public var errorDescription: String? {
        switch self {
        case .invalidCredentials: return "Email ou mot de passe incorrect."
        case .invalidCode: return "Code incorrect. Vérifiez le code affiché par votre application d'authentification."
        }
    }
}
#endif
