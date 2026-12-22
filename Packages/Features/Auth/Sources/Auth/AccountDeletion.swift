import AuthenticationServices
import CryptoKit
import SwiftUI
import DesignSystem
import Models
import Networking

/// Account deletion, the same path as the web dashboard (Apple 5.1.1(v)): typed confirmation, a fresh sign-in of the
/// same account (password, Google or Apple, then the authenticator code if the account has one), then the web service.
/// Owner: closes this restaurant and stops its subscription. Staff, or no restaurant: removes the account everywhere.
@MainActor @Observable public final class AccountDeletionStore {
    public static let staffWord = "SUPPRIMER"

    public let restaurant: Restaurant?
    public let kind: AccountDeletionRequest.Kind
    /// What the user must type: the restaurant name (owner) or SUPPRIMER.
    public let expected: String
    public var confirmation = ""
    public var password = ""
    public var code = ""
    public private(set) var method: ReauthenticationMethod?
    /// Signed in again but the authenticator code is still missing: the session has lost its second factor, so
    /// leaving now must sign out (the database grants nothing to it).
    public private(set) var needsCode = false
    public private(set) var isWorking = false
    public var error: String?
    /// Platform account: only support can remove it.
    public private(set) var errorNeedsSupport = false
    /// Signed in again during this attempt, so the server's 403 means the proof is too old (the server wants a
    /// sign-in less than 5 minutes old), not that the account is out of reach: ask to confirm again.
    private var reauthenticated = false
    /// Apple authorization code of the last Apple sheet (one use, valid 5 minutes), kept across the authenticator
    /// code step and cleared only once the deletion call has been sent.
    var appleAuthorizationCode: String?   // internal: tests read it, and drop it to check the guard
    public private(set) var outcome: AccountDeletionOutcome?
    public var deleted: Bool { outcome != nil }
    /// Another account was picked in the Google / Apple sheet: networking signed out, closing goes back to login.
    public private(set) var sessionEnded = false

    public init(restaurant: Restaurant?) {
        self.restaurant = restaurant
        kind = restaurant?.role == .owner ? .owner : .staff
        expected = kind == .owner ? restaurant?.name ?? "" : Self.staffWord
    }

    public var isConfirmed: Bool {
        !expected.isEmpty && AccountDeletionRequest.normalize(confirmation) == AccountDeletionRequest.normalize(expected)
    }

    /// The main button. With Apple (before the code step), the Apple button submits instead.
    public var canSubmit: Bool {
        guard isConfirmed, !isWorking, !sessionEnded, let method else { return false }
        if needsCode { return code.filter(\.isNumber).count == 6 }
        switch method {
        case .password: return !password.isEmpty
        case .google: return true
        case .apple: return false
        }
    }

    /// Closing the sheet without deleting must sign out when the session ended while it was open (`sessionRevoked`:
    /// a sign-out event arrived), lost its second factor, or now belongs to another account.
    public func signsOutWhenClosed(sessionRevoked: Bool) -> Bool {
        !deleted && (sessionRevoked || needsCode || sessionEnded)
    }

    public func load(networking: any ATFNetworking) async {
        method = await networking.reauthenticationMethod()
    }

    /// True when the next press of the main button signs in with the password, which needs a captcha token first.
    public var needsCaptcha: Bool { method == .password && !needsCode }

    public func submit(networking: any ATFNetworking, apple: (idToken: String, nonce: String, authorizationCode: String)? = nil,
                       captchaToken: String? = nil) async {
        guard isConfirmed, !isWorking, !sessionEnded, let method else { return }
        isWorking = true
        defer { isWorking = false }
        error = nil
        errorNeedsSupport = false
        do {
            if needsCode {
                _ = try await networking.verifySecondFactor(code: code)
                needsCode = false
            } else {
                let proof: ReauthenticationProof
                switch method {
                case .password: proof = .password(password, captchaToken: captchaToken)
                case .google: proof = .google
                case .apple:
                    guard let apple else { return }
                    appleAuthorizationCode = apple.authorizationCode
                    proof = .apple(idToken: apple.idToken, nonce: apple.nonce)
                }
                guard try await networking.reauthenticate(proof) else { return }   // Google sheet closed
                password = ""
                reauthenticated = true
                // Assume the code is needed until the check says otherwise: if it throws, closing still signs out.
                needsCode = true
                if try await networking.needsSecondFactor() { return }
                needsCode = false
            }
            // Apple account: without the code the server would refuse after closing the restaurant. Ask Apple again.
            if method == .apple && appleAuthorizationCode == nil {
                needsCode = false
                reauthenticated = false
                self.error = "Confirmez de nouveau avec Apple pour continuer."
                return
            }
            // Owner: closes the restaurant then removes the account. A failure between the two leaves the restaurant
            // closed; trying again is safe (the closure is idempotent).
            let request = AccountDeletionRequest(
                kind: kind, restaurantID: kind == .owner ? restaurant?.id : nil, confirmation: confirmation,
                appleAuthorizationCode: method == .apple ? appleAuthorizationCode : nil)
            defer { appleAuthorizationCode = nil }   // single use: sent now, whatever the answer
            outcome = try await networking.deleteAccount(request)
        } catch {
            code = ""
            self.error = UserMessage.from(error)
            let forbidden = (error as? AccountDeletionError) == .forbidden
            if forbidden && reauthenticated {
                needsCode = false
                reauthenticated = false
                self.error = "Votre confirmation a expiré. Confirmez de nouveau votre identité pour continuer."
            } else {
                errorNeedsSupport = forbidden
            }
            if (error as? ReauthenticationError) == .otherAccount { sessionEnded = true }
        }
    }
}

public struct AccountDeletionView: View {
    @Bindable var store: AccountDeletionStore
    let networking: any ATFNetworking
    let onDeleted: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var appleNonce = ""
    @State private var showCaptcha = false

    public init(store: AccountDeletionStore, networking: any ATFNetworking, onDeleted: @escaping () -> Void) {
        self.store = store
        self.networking = networking
        self.onDeleted = onDeleted
    }

    private var isOwner: Bool { store.kind == .owner }

    public var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(isOwner ? "Fermer ce restaurant et supprimer mon compte ?" : "Supprimer mon compte ?")
                        .font(.atfHeadline)
                        .foregroundStyle(Color.atfDanger)
                    ForEach(lines, id: \.self) { Text($0).font(.atfSubhead).foregroundStyle(Color.atfText2) }
                }

                Section {
                    TextField(store.expected, text: $store.confirmation)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("deletionConfirmation")
                } header: {
                    Text(isOwner ? "Pour confirmer, tapez le nom du restaurant : \(store.expected)"
                                 : "Pour confirmer, tapez : \(store.expected)")
                        .textCase(nil)
                }

                if store.needsCode {
                    Section {
                        TextField("123456", text: $store.code)
                            .keyboardType(.numberPad)
                            .textContentType(.oneTimeCode)
                            .accessibilityIdentifier("deletionCode")
                    } header: {
                        Text("Code de double authentification").textCase(nil)
                    } footer: {
                        Text("Saisissez le code à 6 chiffres affiché par votre application d'authentification.")
                    }
                } else if let method = store.method {
                    Section {
                        switch method {
                        case .password:
                            SecureField("Mot de passe", text: $store.password)
                                .textContentType(.password)
                                .accessibilityIdentifier("deletionPassword")
                        case .google:
                            Text("Une fenêtre Google s'ouvre pour vérifier que c'est bien vous.")
                                .font(.atfSubhead).foregroundStyle(Color.atfText2)
                        case .apple:
                            Text("Apple vous demande de confirmer que c'est bien vous.")
                                .font(.atfSubhead).foregroundStyle(Color.atfText2)
                        }
                    } header: {
                        Text("Confirmez votre identité").textCase(nil)
                    }
                }

                if let error = store.error {
                    Section {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .font(.atfCaption)
                            .foregroundStyle(Color.atfDanger)
                        if store.errorNeedsSupport {
                            Button("Contacter le support") {
                                openURL(AttablWeb.mail(subject: "Suppression de compte Atfood"))
                            }
                        }
                    }
                }

                Section {
                    if store.method == .apple && !store.needsCode {
                        SignInWithAppleButton(.continue, onRequest: prepareApple, onCompletion: finishApple)
                            // Apple button style enum, not a Color
                            // swiftlint:disable:next no_raw_white_black
                            .signInWithAppleButtonStyle(.black)
                            .frame(height: 48)
                            .disabled(!store.isConfirmed || store.isWorking)
                    } else {
                        Button(role: .destructive) {
                            // When captcha is required, password re-authentication needs a token first, like the sign-in.
                            if store.needsCaptcha && networking.requiresCaptcha {
                                showCaptcha = true
                            } else {
                                Task { await store.submit(networking: networking) }
                            }
                        } label: {
                            HStack {
                                Text(store.isWorking ? "Suppression…" : confirmTitle)
                                if store.isWorking { Spacer(); ProgressView() }
                            }
                        }
                        .disabled(!store.canSubmit)
                        .accessibilityIdentifier("deletionSubmit")
                    }
                }
            }
            .navigationTitle("Supprimer mon compte")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { dismiss() }.disabled(store.isWorking)
                }
            }
        }
        .interactiveDismissDisabled(store.isWorking)
        .captchaSheet(isPresented: $showCaptcha, onResult: captchaResult)
        .privacyVeil()   // a sheet draws above the root view's veil
        .task { await store.load(networking: networking) }
        .onChange(of: store.deleted) { _, deleted in if deleted { onDeleted() } }
    }

    private var confirmTitle: String {
        if store.needsCode { return "Valider le code" }
        return isOwner ? "Fermer et supprimer" : "Supprimer mon compte"
    }

    /// Same wording as the web dashboard (attabl-saas accountDeletion messages).
    private var lines: [String] {
        isOwner ? [
            "Le restaurant ferme tout de suite, pour toute l'équipe et pour les autres propriétaires s'il y en a.",
            "Votre abonnement s'arrête aujourd'hui. Plus rien ne vous sera facturé pour ce restaurant.",
            "Votre compte est ensuite supprimé. Si vous êtes propriétaire d'autres restaurants, ils restent ouverts et votre compte reste actif pour eux.",
            "Les données du restaurant sont effacées au bout de 30 jours. Après, rien ne pourra être récupéré.",
        ] : [
            "Votre compte est supprimé tout de suite, dans tous les restaurants où vous travaillez.",
            "Vous ne pourrez plus vous connecter. Votre nom, votre e-mail et votre téléphone sont effacés immédiatement.",
            "Les plats et photos des restaurants restent en ligne.",
            "Ça ne s'annule pas. Pour revenir, il faudra un nouveau compte.",
        ]
    }

    private func captchaResult(_ result: CaptchaResult) {
        switch result {
        case .token(let token): Task { await store.submit(networking: networking, captchaToken: token) }
        case .cancelled: break
        case .failed: store.error = UserMessage.captchaUnavailable
        }
    }

    private func prepareApple(_ request: ASAuthorizationAppleIDRequest) {
        appleNonce = UUID().uuidString + UUID().uuidString
        request.nonce = SHA256.hash(data: Data(appleNonce.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private func finishApple(_ result: Result<ASAuthorization, Error>) {
        switch result {
        case .success(let authorization):
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                  let token = credential.identityToken.flatMap({ String(data: $0, encoding: .utf8) }),
                  let code = credential.authorizationCode.flatMap({ String(data: $0, encoding: .utf8) }) else {
                store.error = "Vérification avec Apple impossible. Réessayez."
                return
            }
            let nonce = appleNonce
            Task { await store.submit(networking: networking, apple: (token, nonce, code)) }
        case .failure(let error):
            if (error as? ASAuthorizationError)?.code == .canceled { return }
            store.error = "Vérification avec Apple impossible. Réessayez."
        }
    }
}

#if DEBUG
#Preview("AccountDeletionView") {
    AccountDeletionView(store: AccountDeletionStore(restaurant: Restaurant.mocks[0]), networking: MockNetworking()) {}
}
#endif
