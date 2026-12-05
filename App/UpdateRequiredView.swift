// App/UpdateRequiredView.swift
import SwiftUI
import DesignSystem
import Networking

/// This version is older than mobile_app_config.min_version: the backend may no longer understand it. Nothing else
/// is reachable until the App Store update is installed.
struct UpdateRequiredView: View {
    let requirement: AppVersionRequirement
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            ATFWordmark(size: 28)
            Text("Mise à jour requise")
                .font(.atfHeadline)
                .foregroundStyle(Color.atfText1)
            Text(requirement.updateURL == AttablWeb.support
                 ? "Cette version d'Atfood n'est plus prise en charge. Contactez le support Attabl pour obtenir la dernière version."
                 : "Cette version d'Atfood n'est plus prise en charge. Installez la dernière version depuis l'App Store pour continuer.")
                .font(.atfBody)
                .foregroundStyle(Color.atfText2)
                .multilineTextAlignment(.center)
            Spacer()
            ATFButton(requirement.updateURL == AttablWeb.support ? "Contacter le support" : "Mettre à jour", kind: .primary, fullWidth: true) {
                openURL(requirement.updateURL)
            }
            .padding(.bottom, 32)
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.atfBg.ignoresSafeArea())
    }
}
