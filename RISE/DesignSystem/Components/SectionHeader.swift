import SwiftUI

/// En-tête de section avec action facultative (« Tout voir »).
struct SectionHeader: View {
    let title: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.title3.weight(.semibold))
                .foregroundStyle(RiseColor.ink)
            Spacer()
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .font(.subheadline.weight(.medium))
                    .tint(RiseColor.accent)
            }
        }
        .padding(.horizontal, RiseSpacing.xxs)
    }
}
