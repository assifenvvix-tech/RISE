import SwiftUI

/// Journal complet : envies surmontées, paliers, reprises, groupés par mois, avec l'accès aux moments à risque.
struct RecoveryHistoryView: View {
    let events: [RecoveryEvent]
    var bets: [BetValue] = []
    var urges: [UrgeValue] = []

    private var byMonth: [(month: Date, events: [RecoveryEvent])] {
        let calendar = Calendar.rise
        return Dictionary(grouping: events) { calendar.startOfMonth(for: $0.date) }
            .map { (month: $0.key, events: $0.value.sorted { $0.date > $1.date }) }
            .sorted { $0.month > $1.month }
    }

    var body: some View {
        List {
            Section {
                NavigationLink { VulnerabilityView(bets: bets, urges: urges) } label: {
                    Label("Mes moments à risque", systemImage: "clock.badge.exclamationmark")
                }
            } footer: {
                Text("Les jours et heures où les envies et les écarts reviennent le plus souvent.")
            }
            if events.isEmpty {
                ContentUnavailableView("Aucun événement", systemImage: "calendar", description: Text("Tes envies surmontées, tes paliers et tes reprises apparaîtront ici."))
                    .listRowBackground(Color.clear)
            }
            ForEach(byMonth, id: \.month) { group in
                Section(group.month.formatted(.dateTime.month(.wide).year().locale(Locale(identifier: "fr_FR"))).capitalized) {
                    ForEach(group.events) { event in
                        RecoveryEventRow(event: event)
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(RiseColor.background)
        .navigationTitle("Journal")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Ligne d'événement Recovery.
struct RecoveryEventRow: View {
    let event: RecoveryEvent

    var body: some View {
        let (symbol, tint): (String, Color) = switch event.kind {
        case .urgeOvercome: ("hand.raised.fill", RiseColor.recovery)
        case .milestone: ("star.fill", RiseColor.gold)
        case .bet: ("arrow.uturn.backward", RiseColor.inkSecondary)
        }
        HStack(alignment: .top, spacing: RiseSpacing.s) {
            CategoryIcon(systemImage: symbol, tint: tint, size: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(event.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(RiseColor.ink)
                Text(event.detail)
                    .font(.footnote)
                    .foregroundStyle(RiseColor.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Text(event.date.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "fr_FR"))))
                .font(.caption)
                .foregroundStyle(RiseColor.inkSecondary)
        }
        .accessibilityElement(children: .combine)
    }
}
