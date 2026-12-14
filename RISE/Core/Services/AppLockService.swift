import Foundation
import LocalAuthentication
import Observation

/// Verrouillage de l'app par Face ID / Touch ID, avec repli sur le code de l'iPhone.
@MainActor
@Observable
final class AppLockService {
    private(set) var isLocked: Bool
    private(set) var isAuthenticating = false
    var lastError: String?

    init(lockOnLaunch: Bool = UserDefaults.standard.bool(forKey: SettingsKey.biometricLockEnabled)) {
        isLocked = lockOnLaunch
    }

    var isEnabled: Bool { UserDefaults.standard.bool(forKey: SettingsKey.biometricLockEnabled) }

    /// Nom de la méthode disponible (« Face ID », « Touch ID » ou « Code »).
    static var biometryName: String {
        let context = LAContext()
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        switch context.biometryType {
        case .faceID: return "Face ID"
        case .touchID: return "Touch ID"
        case .opticID: return "Optic ID"
        default: return "Code de l'iPhone"
        }
    }

    /// Vrai si l'iPhone peut authentifier son propriétaire (biométrie ou code).
    static var canAuthenticate: Bool {
        LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
    }

    func lockIfEnabled() {
        if isEnabled { isLocked = true }
    }

    func unlock() async {
        guard isLocked, !isAuthenticating else { return }
        isAuthenticating = true
        defer { isAuthenticating = false }
        let context = LAContext()
        context.localizedCancelTitle = "Annuler"
        do {
            let success = try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Déverrouille RISE pour accéder à tes données.")
            if success {
                isLocked = false
                lastError = nil
            }
        } catch {
            lastError = (error as? LAError)?.code == .userCancel ? nil : "Authentification impossible. Réessaie."
        }
    }

    /// Vérifie l'identité avant d'activer le verrouillage dans les réglages.
    static func confirmOwner() async -> Bool {
        let context = LAContext()
        return (try? await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Confirme que tu veux protéger RISE.")) ?? false
    }
}
