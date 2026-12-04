import Testing
import Foundation
import Models
import Networking
@testable import Profile

@MainActor @Test func storeStartsIdle() {
    let store = ProfileStore(user: AppUser.mock, restaurant: Restaurant.mocks[0])
    #expect(store.user.id == AppUser.mock.id)
    #expect(store.restaurant.id == Restaurant.mocks[0].id)
    #expect(!store.isSigningOut)
    #expect(!store.isDeleting)
    #expect(store.deletionError == nil)
}

@MainActor @Test func signOutEndsIdle() async {
    let store = ProfileStore(user: AppUser.mock, restaurant: Restaurant.mocks[0])
    await store.signOut(networking: MockNetworking())
    #expect(!store.isSigningOut)
}
