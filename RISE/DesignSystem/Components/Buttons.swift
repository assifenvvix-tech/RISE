import SwiftUI

/// Bouton principal plein (action la plus importante d'un écran).
struct RisePrimaryButtonStyle: ButtonStyle {
    var tint: Color = RiseColor.accent

    func makeBody(configuration: Configuration) -> some View {
        PrimaryBody(configuration: configuration, tint: tint)
    }

    /// Un bouton indisponible est grisé : on voit tout de suite qu'il manque quelque chose.
    private struct PrimaryBody: View {
        let configuration: Configuration
        let tint: Color
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .font(.headline)
                .foregroundStyle(isEnabled ? RiseColor.onTint : RiseColor.inkSecondary)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(isEnabled ? tint : RiseColor.surfaceMuted, in: RoundedRectangle(cornerRadius: RiseRadius.control, style: .continuous))
                .opacity(configuration.isPressed ? 0.85 : 1)
                .scaleEffect(configuration.isPressed ? 0.98 : 1)
                .animation(.snappy(duration: 0.15), value: configuration.isPressed)
        }
    }
}

/// Bouton secondaire discret, sur fond teinté.
struct RiseSecondaryButtonStyle: ButtonStyle {
    var tint: Color = RiseColor.accent

    func makeBody(configuration: Configuration) -> some View {
        SecondaryBody(configuration: configuration, tint: tint)
    }

    private struct SecondaryBody: View {
        let configuration: Configuration
        let tint: Color
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .font(.headline)
                .foregroundStyle(tint)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: RiseRadius.control, style: .continuous))
                .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.4)
                .animation(.snappy(duration: 0.15), value: configuration.isPressed)
        }
    }
}

extension ButtonStyle where Self == RisePrimaryButtonStyle {
    static var risePrimary: RisePrimaryButtonStyle { RisePrimaryButtonStyle() }
}

extension ButtonStyle where Self == RiseSecondaryButtonStyle {
    static var riseSecondary: RiseSecondaryButtonStyle { RiseSecondaryButtonStyle() }
}

#Preview {
    VStack(spacing: 12) {
        Button("Enregistrer") {}.buttonStyle(.risePrimary)
        Button("J'ai envie de parier") {}.buttonStyle(RisePrimaryButtonStyle(tint: RiseColor.recovery))
        Button("Annuler") {}.buttonStyle(.riseSecondary)
    }
    .padding()
}
