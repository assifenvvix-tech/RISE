import SwiftUI

/// Choix d'une icône parmi une sélection adaptée aux objectifs et provisions.
struct SymbolPicker: View {
    @Binding var selection: String
    var tint: Color = RiseColor.accent

    static let goalSymbols = [
        "target", "shield", "house", "car", "airplane", "graduationcap", "heart", "gift",
        "briefcase", "laptopcomputer", "iphone", "bag", "cross.case", "figure.2.and.child.holdinghands", "leaf", "banknote",
    ]

    private let columns = [GridItem(.adaptive(minimum: 44), spacing: RiseSpacing.xs)]

    var body: some View {
        LazyVGrid(columns: columns, spacing: RiseSpacing.xs) {
            ForEach(Self.goalSymbols, id: \.self) { symbol in
                Button {
                    selection = symbol
                } label: {
                    Image(systemName: symbol)
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(selection == symbol ? tint : RiseColor.inkSecondary)
                        .frame(width: 44, height: 44)
                        .background(selection == symbol ? tint.opacity(0.14) : RiseColor.surfaceMuted, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(symbol)
                .accessibilityAddTraits(selection == symbol ? .isSelected : [])
            }
        }
    }
}

/// Choix d'une couleur de catégorie ou d'objectif.
struct ColorTokenPicker: View {
    @Binding var selection: CategoryColorToken

    var body: some View {
        HStack(spacing: RiseSpacing.xs) {
            ForEach(CategoryColorToken.allCases) { token in
                Button {
                    selection = token
                } label: {
                    Circle()
                        .fill(token.color)
                        .frame(width: 26, height: 26)
                        .overlay(Circle().strokeBorder(RiseColor.ink.opacity(selection == token ? 0.8 : 0), lineWidth: 2).padding(-3))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(token.rawValue)
                .accessibilityAddTraits(selection == token ? .isSelected : [])
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
    }
}
