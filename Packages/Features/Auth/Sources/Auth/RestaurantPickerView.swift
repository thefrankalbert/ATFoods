import SwiftUI
import DesignSystem
import Models
import Networking

public struct RestaurantPickerView: View {
    @Bindable var store: AuthStore
    let onContinue: () -> Void
    let onRetry: () async -> Void
    let onSignOut: () -> Void
    /// Set when opened from the profile ("Changer de restaurant"): lets the user go back unchanged.
    /// Opened from the profile: the system back button returns there. From login there is nothing to go back to.
    let canGoBack: Bool
    let onDeleteAccount: (() -> Void)?
    @State private var isRetrying = false
    @State private var confirmSignOut = false

    public init(store: AuthStore, onContinue: @escaping () -> Void,
                onRetry: @escaping () async -> Void, onSignOut: @escaping () -> Void,
                canGoBack: Bool = false, onDeleteAccount: (() -> Void)? = nil) {
        self.store = store
        self.onContinue = onContinue
        self.onRetry = onRetry
        self.onSignOut = onSignOut
        self.canGoBack = canGoBack
        self.onDeleteAccount = onDeleteAccount
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Header
            VStack(alignment: .leading, spacing: 4) {
                if let user = store.currentUser {
                    Text(user.name.isEmpty ? "Bonjour" : "Bonjour, \(user.name)")
                        .font(.atfSubhead)
                        .foregroundStyle(Color.atfText2)
                }
                Text("Quel établissement ?")
                    .font(.system(.largeTitle, design: .serif, weight: .medium))
                    .foregroundStyle(Color.atfText1)
                Button { confirmSignOut = true } label: {
                    Text("Changer de compte")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Color.atfText1)
                        .underline()
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.top, 16)
            .padding(.bottom, 24)

            // Restaurant list
            ScrollView {
                VStack(spacing: 12) {
                    if let error = store.restaurantsError {
                        VStack(spacing: 12) {
                            Text(error)
                                .font(.atfBody)
                                .foregroundStyle(Color.atfDanger)
                                .multilineTextAlignment(.center)
                            ATFButton("Réessayer", kind: .secondary, loading: isRetrying) {
                                Task {
                                    isRetrying = true
                                    await onRetry()
                                    isRetrying = false
                                }
                            }
                        }
                        .padding(.top, 40)
                    } else if store.restaurants.isEmpty {
                        // Sign in with Apple can hide the e-mail: show the one signed in, to invite that address.
                        if let email = store.currentUser?.email, !email.isEmpty {
                            Text("Connecté avec \(email)")
                                .font(.atfSubhead)
                                .foregroundStyle(Color.atfText1)
                                .multilineTextAlignment(.center)
                                .padding(.top, 40)
                        }
                        Text("Aucun établissement accessible avec ce compte. Il faut être propriétaire, admin ou manager d'un restaurant Attabl actif.")
                            .font(.atfBody)
                            .foregroundStyle(Color.atfText2)
                            .multilineTextAlignment(.center)
                            .padding(.top, 16)
                        // An account created in the app (Google, Apple) with no restaurant can still be removed
                        // here (Apple 5.1.1(v)): there is no profile screen without a restaurant.
                        if let onDeleteAccount {
                            Button(action: onDeleteAccount) {
                                Text("Supprimer mon compte")
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(Color.atfDanger)
                                    .underline()
                                    .frame(minHeight: 44)
                                    .contentShape(Rectangle())
                            }
                            .accessibilityIdentifier("deleteAccountRow")
                        }
                    }
                    ForEach(store.restaurants) { restaurant in
                        RestaurantRow(
                            restaurant: restaurant,
                            isSelected: store.selectedRestaurant?.id == restaurant.id
                        )
                        .tapOnly { store.selectedRestaurant = restaurant }
                        .accessibilityAddTraits(store.selectedRestaurant?.id == restaurant.id ? .isSelected : [])
                        .accessibilityIdentifier("restaurant_\(restaurant.name)")
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 16)
            }

            // Bottom button
            VStack(spacing: 0) {
                Divider()
                    .background(Color.atfBorder)
                // `disabled:` (not the .disabled modifier) so the button also looks inactive.
                ATFButton("Continuer", kind: .primary, fullWidth: true,
                          disabled: store.selectedRestaurant == nil) {
                    onContinue()
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 20)
            }
            .background(Color.atfBg)
        }
        .background(Color.atfBg.ignoresSafeArea())
        .atfScreen("")
        .navigationBarBackButtonHidden(!canGoBack)
        .confirmationDialog("Se déconnecter de ce compte ?", isPresented: $confirmSignOut, titleVisibility: .visible) {
            Button("Se déconnecter", role: .destructive, action: onSignOut)
            Button("Annuler", role: .cancel) {}
        }
    }
}

// MARK: - Restaurant Row

private struct RestaurantRow: View {
    let restaurant: Restaurant
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 14) {
            // Thumbnail
            ATFAsyncImage(
                url: Thumbnail.url(restaurant.photoURL, points: 48),
                fallbackURL: restaurant.photoURL,
                fallback: Color.atfSurface2,
                radius: 10,
                height: 48,
                width: 48,
                overlay: false,
                contentMode: .fill
            )

            // Info: badge on the second line so name and city keep the full width.
            VStack(alignment: .leading, spacing: 4) {
                Text(restaurant.name)
                    .font(.atfBodyStr)
                    .foregroundStyle(Color.atfText1)
                    .lineLimit(2)

                Text([restaurant.city, restaurant.dishCount <= 1 ? "\(restaurant.dishCount) plat" : "\(restaurant.dishCount) plats"]
                        .filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.atfCaption)
                    .foregroundStyle(Color.atfText2)
                    .lineLimit(1)

                ATFBadge(restaurant.role.displayName, kind: .soft)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Selected checkmark
            if isSelected {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(Color.atfAccent)
                    .transition(.scale.combined(with: .opacity))
            } else {
                Image(systemName: "circle")
                    .font(.title2)
                    .foregroundStyle(Color.atfText3)
            }
        }
        .padding(14)
        .background(Color.atfField, in: RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(isSelected ? Color.atfAccent : Color.clear, lineWidth: 1.5)
        )
        .sensoryFeedback(.selection, trigger: isSelected)
        .animation(.easeInOut(duration: 0.18), value: isSelected)
    }
}

// Previews use DEBUG-only demo data (MockNetworking, .mocks): never compiled into Release.
#if DEBUG
// MARK: - Preview

#Preview("RestaurantPickerView") {
    let store = AuthStore()
    store.restaurants = Restaurant.mocks
    store.currentUser = AppUser.mock
    return RestaurantPickerView(store: store, onContinue: {}, onRetry: {}, onSignOut: {})
}
#endif
