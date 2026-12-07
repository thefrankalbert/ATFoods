import Testing
import Foundation
import Supabase
@testable import Networking
import Models

private let base = "https://x.supabase.co/storage/v1/object/public/menu-items/"
private let newPath = "tenant/dish-2.jpg"

@Test func oldPhotoInOurBucketIsResolvedToItsPath() {
    let path = SupabaseNetworking.storagePath(fromPublicURL: base + "tenant/dish-1.jpg", newURL: base + newPath, newPath: newPath)
    #expect(path == "tenant/dish-1.jpg")
}

@Test func externalOrForeignPhotosAreNeverDeleted() {
    #expect(SupabaseNetworking.storagePath(fromPublicURL: "https://images.unsplash.com/p.jpg", newURL: base + newPath, newPath: newPath) == nil)
    let otherBucket = "https://x.supabase.co/storage/v1/object/public/logos/tenant/logo.png"
    #expect(SupabaseNetworking.storagePath(fromPublicURL: otherBucket, newURL: base + newPath, newPath: newPath) == nil)
    #expect(SupabaseNetworking.storagePath(fromPublicURL: base, newURL: base + newPath, newPath: newPath) == nil)
}

@Test func percentEncodedPathsAreDecoded() {
    let path = SupabaseNetworking.storagePath(fromPublicURL: base + "tenant/mon%20plat.jpg", newURL: base + newPath, newPath: newPath)
    #expect(path == "tenant/mon plat.jpg")
}

@Test func galleryKeepsStorefrontInSync() {
    // Previous primary replaced in place: the storefront detail sheet shows the new photo, extras kept.
    #expect(SupabaseNetworking.gallery(["a", "b"], replacing: "a", with: "n") == ["n", "b"])
    // Previous photo not in the gallery: the new one goes first.
    #expect(SupabaseNetworking.gallery(["b"], replacing: "a", with: "n") == ["n", "b"])
    // Web rule: the main photo is always first in images, even with no extra photo.
    #expect(SupabaseNetworking.gallery([], replacing: "a", with: "n") == ["n"])
    #expect(SupabaseNetworking.gallery(["a", "b", "b"], replacing: "a", with: "n") == ["n", "b"])
}

@Test func thumbnailsUseTheResizeEndpointOnlyForOurStorage() {
    let ours = URL(string: base + "tenant/mon%20plat.jpg")!
    let thumb = Thumbnail.url(ours, points: 56)!.absoluteString
    #expect(thumb.hasPrefix("https://x.supabase.co/storage/v1/render/image/public/menu-items/tenant/mon%20plat.jpg?"))
    #expect(thumb.contains("width=168") && thumb.contains("height=168") && thumb.contains("resize=cover"))
    let external = URL(string: "https://images.unsplash.com/p.jpg?w=400")!
    #expect(Thumbnail.url(external, points: 56) == external)
    #expect(Thumbnail.url(nil, points: 56) == nil)
}

@Test func errorsAreShownInFrench() {
    #expect(UserMessage.from(URLError(.notConnectedToInternet)).hasPrefix("Pas de connexion internet"))
    #expect(UserMessage.from(SupabaseNetworkingError.notAllowed).hasPrefix("Modification refusée"))
    struct Raw: Error {}
    #expect(UserMessage.from(Raw()) == "Une erreur est survenue. Réessayez.")
}

@Test func dishFieldsMatchTheWebSheet() throws {
    var item = MenuItem(name: "Ndolé", price: 4500, description: "  ", createdAt: Date())
    item.allergens = ["fish", "peanuts"]
    item.isFeatured = true
    let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(DishFields(item, categoryID: UUID()))) as! [String: Any]
    // Cleared on the phone = cleared on the web (null, like attabl-saas useItemForm.ts), never left as before.
    #expect(json["description"] is NSNull)
    #expect(json["name_en"] is NSNull)
    #expect(json["calories"] is NSNull)
    #expect(json["allergens"] as? [String] == ["fish", "peanuts"])
    #expect(json["is_featured"] as? Bool == true)
    #expect(json["id"] == nil && json["tenant_id"] == nil)   // update never rewrites ownership
}

@Test func updateSendsOnlyWhatChanged() throws {
    var original = MenuItem(name: "Ndolé", price: 4500, categoryID: UUID(), description: "Feuilles, arachides")
    original.allergens = ["peanuts"]
    var edited = original
    edited.description = "Feuilles, arachides, crevettes"
    var fields = DishFields(edited, categoryID: original.categoryID!)
    fields.original = original
    let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(fields)) as! [String: Any]
    // Price, availability, allergens... untouched on the phone are not sent: a web edit made meanwhile survives.
    #expect(Array(json.keys) == ["description"])
    #expect(!fields.isEmpty)

    var same = DishFields(original, categoryID: original.categoryID!)
    same.original = original
    #expect(same.isEmpty)
}

@Test func minimumVersionComparesNumerically() {
    let req = AppVersionRequirement(minVersion: "1.2", storeURL: nil)
    #expect(req.blocks(current: "1.1.9"))
    #expect(req.blocks(current: "1.0"))
    #expect(!req.blocks(current: "1.2"))
    #expect(!req.blocks(current: "1.2.0"))
    #expect(!req.blocks(current: "1.10"))
    #expect(!req.blocks(current: "2"))
    // An unreadable value never locks the app.
    #expect(!AppVersionRequirement(minVersion: "", storeURL: nil).blocks(current: "1.0.0"))
    #expect(!AppVersionRequirement(minVersion: "v2", storeURL: nil).blocks(current: "1.0.0"))
    #expect(!req.blocks(current: "1..0"))
}

@Test func updateScreenAlwaysHasARealDestination() {
    let store = URL(string: "https://apps.apple.com/app/id1")!
    #expect(AppVersionRequirement(minVersion: "2", storeURL: store).updateURL == store)
    #expect(AppVersionRequirement(minVersion: "2", storeURL: nil).updateURL == AttablWeb.support)
    // A badly typed value (no scheme) never leaves the screen without a way out.
    #expect(AppVersionRequirement(minVersion: "2", storeURL: URL(string: "TBD")).updateURL == AttablWeb.support)
}

@Test func everyWebPageOpenedFromTheAppCarriesSourceApp() {
    // The web hides its pricing / signup links for ?source=app (audit E1b).
    for url in [AttablWeb.forgotPassword, AttablWeb.dashboard, AttablWeb.support, AttablWeb.legal, AttablWeb.privacy] {
        #expect(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems == [URLQueryItem(name: "source", value: "app")])
    }
}

@Test func accountDeletionErrorsAreReadFromTheServer() {
    for code in ["rateLimited", "invalid", "mismatch", "forbidden", "ownerMustClose", "failed"] {
        let error = AccountDeletionError.from(status: 400, body: Data(#"{"error":"\#(code)"}"#.utf8))
        #expect(error.rawValue == code)
        #expect(UserMessage.from(error) != "Une erreur est survenue. Réessayez.")   // each code has its own French text
    }
    // Endpoint missing or an HTML error page: decided by the HTTP status, never a raw message.
    #expect(AccountDeletionError.from(status: 404, body: Data("<html>".utf8)) == .failed)
    #expect(AccountDeletionError.from(status: 401, body: Data()) == .forbidden)
    #expect(AccountDeletionError.from(status: 429, body: Data()) == .rateLimited)
    #expect(AccountDeletionError.from(status: 400, body: Data(#"{"error":"unknown"}"#.utf8)) == .failed)
}

@Test func deletionConfirmationMatchesLikeTheWeb() {
    #expect(AccountDeletionRequest.normalize("  Chez   Flora ") == AccountDeletionRequest.normalize("chez flora"))
    #expect(AccountDeletionRequest.normalize("SUPPRIMER") == "supprimer")
}

@Test func mockDeletionChecksTheConfirmation() async throws {
    let mock = MockNetworking()
    let owner = Restaurant.mocks[0]
    await #expect(throws: AccountDeletionError.mismatch) {
        _ = try await mock.deleteAccount(AccountDeletionRequest(kind: .owner, restaurantID: owner.id, confirmation: "autre"))
    }
    // Owner of a single restaurant: closed, then the account goes too.
    #expect(try await mock.deleteAccount(
        AccountDeletionRequest(kind: .owner, restaurantID: owner.id, confirmation: owner.name)) == .accountDeleted)
    // Owner of another restaurant: this one closes, the account stays for the other.
    let twoOwned = MockNetworking(restaurants: [owner, Restaurant(name: "Autre", city: "Douala", role: .owner)])
    #expect(try await twoOwned.deleteAccount(
        AccountDeletionRequest(kind: .owner, restaurantID: owner.id, confirmation: owner.name)) == .restaurantClosedAccountKept)
    // Staff path: refused while an open restaurant is owned (like the server), accepted otherwise.
    await #expect(throws: AccountDeletionError.ownerMustClose) {
        _ = try await mock.deleteAccount(AccountDeletionRequest(kind: .staff, restaurantID: nil, confirmation: "supprimer"))
    }
    let staff = MockNetworking(restaurants: [Restaurant.mocks[1]])
    #expect(try await staff.deleteAccount(
        AccountDeletionRequest(kind: .staff, restaurantID: nil, confirmation: "DELETE")) == .accountDeleted)
}

@Test func malformedImagesNeverBreakTheMenu() throws {
    struct Row: Decodable { let images: StringList? }
    let rows = try JSONDecoder().decode([Row].self, from: Data(#"[{"images":{}},{"images":["a"]},{"images":null}]"#.utf8))
    #expect(rows.map { $0.images?.values ?? [] } == [[], ["a"], []])
}

@Test func captchaFailedFromTheServerGetsItsOwnFrenchMessage() {
    let url = URL(string: "https://example.test/token")!
    let response = HTTPURLResponse(url: url, statusCode: 400, httpVersion: nil, headerFields: nil)!
    let error = AuthError.api(message: "captcha protection: request disallowed", errorCode: .captchaFailed,
                              underlyingData: Data(), underlyingResponse: response)
    #expect(UserMessage.from(error) == "La vérification de sécurité a échoué. Réessayez.")
}
