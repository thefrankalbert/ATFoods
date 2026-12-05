import SwiftUI
import DesignSystem
import Models
import Networking

public struct ProfileView: View {
    @Bindable var store: ProfileStore
    let networking: any ATFNetworking
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var mailFallback = false
    /// nil when the user has a single restaurant (row hidden).
    let onSwitchRestaurant: (() -> Void)?
    /// Opens the deletion sheet (confirmation, fresh sign-in, web service), shared with the empty restaurant picker.
    let onDeleteAccount: () -> Void
    let onSignOut: () -> Void

    public init(
        store: ProfileStore,
        networking: any ATFNetworking,
        onSwitchRestaurant: (() -> Void)? = nil,
        onDeleteAccount: @escaping () -> Void,
        onSignOut: @escaping () -> Void
    ) {
        self.onSwitchRestaurant = onSwitchRestaurant
        self.store = store; self.networking = networking
        self.onDeleteAccount = onDeleteAccount
        self.onSignOut = onSignOut
    }

    public var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                avatarSection
                restaurantCard
                settingsList
                deletionCard
                signOutButton
                    .padding(.top, 24)
                    .padding(.bottom, 48)
            }
        }
        .background(Color.atfBg.ignoresSafeArea())
        .atfScreen("Profil")
        .alert("Écrivez-nous", isPresented: $mailFallback) {
            Button("Copier l'adresse") { UIPasteboard.general.string = AttablWeb.supportEmail }
            Button("OK", role: .cancel) {}
        } message: {
            Text("Aucune app de messagerie n'est configurée. Écrivez à \(AttablWeb.supportEmail).")
        }
    }

    // MARK: - Avatar

    private var avatarSection: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(Color.atfSurface2)
                    .frame(width: 80, height: 80)

                Text((store.user.name.isEmpty ? store.user.email : store.user.name).prefix(1).uppercased())
                    .font(.system(.largeTitle, design: .serif, weight: .medium))
                    .foregroundStyle(Color.atfText1)
            }
            .accessibilityHidden(true)

            if !store.user.name.isEmpty {
            Text(store.user.name)
                .font(.atfHeadline)
                .foregroundStyle(Color.atfText1)

            }
            // One line, shrunk if needed: a wrapped e-mail gets a hyphen inserted by the text engine ("chezflo- / ra.cm").
            Text(verbatim: store.user.email)
                .font(.atfCaption)
                .foregroundStyle(Color.atfText2)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .padding(.horizontal, 16)
        }
        .padding(.vertical, 28)
    }

    // MARK: - Restaurant Card

    private var restaurantCard: some View {
        // Accessibility sizes: icon, texts and role stacked, so the name and the role badge each get the full width.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(spacing: 14))
        return layout {
            Image(systemName: "fork.knife")
                .font(.title3)
                .foregroundStyle(Color.atfText2)
            VStack(alignment: .leading, spacing: 3) {
                Text("Restaurant actif")
                    .font(.atfCaption)
                    .foregroundStyle(Color.atfText2)
                Text(store.restaurant.name)
                    .font(.atfBodyStr)
                    .foregroundStyle(Color.atfText1)
            }
            if !dynamicTypeSize.isAccessibilitySize { Spacer() }
            ATFBadge(store.restaurant.role.displayName, kind: .soft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color.atfField, in: RoundedRectangle(cornerRadius: 12))
        .padding(.horizontal, 16)
        .padding(.bottom, 24)
    }

    // MARK: - Settings List

    private var settingsList: some View {
        VStack(spacing: 0) {
            // Compte
            if let onSwitchRestaurant {
                settingsRow(icon: "arrow.left.arrow.right", label: "Changer de restaurant", action: onSwitchRestaurant)
                ATFRowDivider().padding(.leading, 36)
            }
            settingsRow(icon: "safari", label: "Tableau de bord web", action: { openURL(AttablWeb.dashboard) })
            ATFRowDivider().padding(.leading, 36)
            settingsRow(icon: "ant", label: "Signaler un bug", action: reportBug)
            ATFRowDivider().padding(.leading, 36)
            settingsRow(icon: "info.circle", label: "Aide & support", action: { openURL(AttablWeb.support) })
            ATFRowDivider().padding(.leading, 36)
            settingsRow(icon: "doc.text", label: "Conditions d'utilisation", action: { openURL(AttablWeb.legal) })
            ATFRowDivider().padding(.leading, 36)
            settingsRow(icon: "hand.raised", label: "Politique de confidentialité", action: { openURL(AttablWeb.privacy) })
            ATFRowDivider().padding(.leading, 36)
            settingsRowInfo(icon: "number", label: "Version", value: appVersion)
        }
        .modifier(SettingsCard())
    }

    /// Destructive action, apart and in red (sign-out is the ordinary action).
    private var deletionCard: some View {
        settingsRow(icon: "person.crop.circle.badge.xmark",
                    label: "Supprimer mon compte",
                    tint: Color.atfDanger,
                    action: onDeleteAccount)
            .accessibilityIdentifier("deleteAccountRow")   // the sheet's button can have the same label
            .modifier(SettingsCard())
            .padding(.top, 16)
    }

    private func settingsRowInfo(icon: String, label: String, value: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.body)
                .foregroundStyle(Color.atfText2)
                .frame(width: 22)
            Text(label)
                .font(.atfSubhead)
                .foregroundStyle(Color.atfText1)
            Spacer()
            Text(value)
                .font(.atfCaption)
                .foregroundStyle(Color.atfText3)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }

    private var appVersion: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "v\(v) (\(b))"
    }

    private func reportBug() {
        sendMail(subject: "Bug Atfood", body: "\n\n\nAtfood \(appVersion) · \(store.restaurant.name)")
    }

    /// Opens Mail; without a mail app, shows the address (openURL would otherwise fail silently).
    private func sendMail(subject: String, body: String) {
        openURL(AttablWeb.mail(subject: subject, body: body)) { accepted in
            if !accepted { mailFallback = true }
        }
    }

    private func settingsRow(icon: String, label: String, tint: Color? = nil,
                             action: @escaping () -> Void) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Image(systemName: icon)
                .font(.body)
                .foregroundStyle(tint ?? Color.atfText2)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)   // capped: at AX5 the symbol overflowed its 22 pt slot onto the label
                .frame(width: 30)
            Text(label)
                .font(.body)
                .foregroundStyle(tint ?? Color.atfText1)
                .lineLimit(2)
                .minimumScaleFactor(0.6)   // shrinks instead of letting the text engine hyphenate a long word at AX5
            Spacer()
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.atfText3)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .tapOnly(label, action: action)   // the whole row answers a tap, never the end of a swipe
    }

    // MARK: - Sign Out

    private var signOutButton: some View {
        ATFButton(
            "Se déconnecter",
            kind: .secondary,
            fullWidth: true,
            loading: store.isSigningOut
        ) {
            Task {
                await store.signOut(networking: networking)
                onSignOut()
            }
        }
        .padding(.horizontal, 16)
    }
}

private struct SettingsCard: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(Color.atfField, in: RoundedRectangle(cornerRadius: 12))
            .padding(.horizontal, 16)
    }
}

// Previews use DEBUG-only demo data (MockNetworking, .mocks): never compiled into Release.
#if DEBUG
// MARK: - Preview

#Preview("ProfileView") {
    let store = ProfileStore(user: AppUser.mock, restaurant: Restaurant.mocks[0])
    return ProfileView(store: store, networking: MockNetworking(),
                       onDeleteAccount: {}, onSignOut: {})
}
#endif
