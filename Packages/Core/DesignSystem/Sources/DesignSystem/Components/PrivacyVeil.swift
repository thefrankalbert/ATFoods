// Packages/Core/DesignSystem/Sources/DesignSystem/Components/PrivacyVeil.swift
import SwiftUI

/// Covers the screen with the wordmark whenever the app is not active, so the app switcher snapshot shows no
/// account or menu data. Presented sheets draw above their parent: each one applies it too.
struct PrivacyVeil: ViewModifier {
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content.overlay {
            if scenePhase != .active {
                ATFWordmark(size: 28)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.atfBg.ignoresSafeArea())
                    .accessibilityHidden(true)
            }
        }
    }
}

public extension View {
    func privacyVeil() -> some View { modifier(PrivacyVeil()) }
}
