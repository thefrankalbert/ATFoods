// App/UpdateRequiredView.swift
import SwiftUI
import DesignSystem

/// This version is older than mobile_app_config.min_version: the backend may no longer understand it. Nothing else
/// is reachable until the App Store update is installed.
struct UpdateRequiredView: View {
    let storeURL: URL?
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            ATFWordmark(size: 28)
            Text("Mise à jour requise")
                .font(.atfHeadline)
                .foregroundStyle(Color.atfText1)
            Text("Cette version d'Atfood n'est plus prise en charge. Installez la dernière version depuis l'App Store pour continuer.")
                .font(.atfBody)
                .foregroundStyle(Color.atfText2)
                .multilineTextAlignment(.center)
            Spacer()
            ATFButton("Mettre à jour", kind: .primary, fullWidth: true, disabled: storeURL == nil) {
                if let storeURL { openURL(storeURL) }
            }
            .padding(.bottom, 32)
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.atfBg.ignoresSafeArea())
    }
}
