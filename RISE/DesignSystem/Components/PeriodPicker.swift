import SwiftUI

/// Sélecteur de période : granularité (jour, semaine, mois, année) + navigation précédent / suivant.
struct PeriodPicker: View {
    @Binding var period: AnalysisPeriod
    var granularities: [PeriodGranularity] = PeriodGranularity.allCases

    var body: some View {
        VStack(spacing: RiseSpacing.s) {
            Picker("Période", selection: $period.granularity) {
                ForEach(granularities) { granularity in
                    Text(granularity.label).tag(granularity)
                }
            }
            .pickerStyle(.segmented)

            HStack {
                Button {
                    withAnimation(.snappy) { period = period.shifted(by: -1) }
                } label: {
                    Image(systemName: "chevron.left")
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Période précédente")

                Spacer()
                Text(period.title)
                    .font(.headline)
                    .foregroundStyle(RiseColor.ink)
                    .contentTransition(.opacity)
                Spacer()

                Button {
                    withAnimation(.snappy) { period = period.shifted(by: 1) }
                } label: {
                    Image(systemName: "chevron.right")
                        .frame(width: 44, height: 44)
                }
                .disabled(period.isCurrent())
                .accessibilityLabel("Période suivante")
            }
            .tint(RiseColor.accent)
        }
    }
}

#Preview {
    @Previewable @State var period = AnalysisPeriod(.month)
    PeriodPicker(period: $period).padding()
}
