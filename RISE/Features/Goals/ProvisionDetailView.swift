import SwiftData
import SwiftUI

/// Détail d'une provision : réserve, mensualité, échéance, versements et paiements.
struct ProvisionDetailView: View {
    let provision: Provision

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.riseCurrency) private var currency

    @State private var transferKind: EntryKind?
    @State private var isEditing = false
    @State private var isConfirmingArchive = false

    private let builder = SnapshotBuilder()

    private var reserve: Int64 { builder.provisionReserve(provision) }
    private var history: [LedgerEntry] { (provision.entries ?? []).sorted { $0.date > $1.date } }
    private var depositedThisMonth: Bool {
        builder.calculator.isProvisionDeposited(provisionID: provision.uuid, month: .now, entries: (provision.entries ?? []).map(\.value))
    }

    var body: some View {
        List {
            Section {
                VStack(spacing: RiseSpacing.s) {
                    CategoryIcon(systemImage: provision.symbolName, tint: RiseColor.gold, size: 56)
                    AmountText(minorUnits: reserve, font: .riseHero, color: reserve < 0 ? RiseColor.warning : RiseColor.ink)
                    Text(reserve < 0 ? "à reconstituer" : "en réserve")
                        .font(.subheadline)
                        .foregroundStyle(RiseColor.inkSecondary)
                    RiseProgressBar(value: provision.totalAmount > 0 ? Double(max(reserve, 0)) / Double(provision.totalAmount) : 0, tint: RiseColor.gold)
                        .padding(.top, RiseSpacing.xs)
                    HStack(spacing: RiseSpacing.s) {
                        Button(depositedThisMonth ? "Verser encore" : "Verser la mensualité") { transferKind = .provisionDeposit }
                            .buttonStyle(RisePrimaryButtonStyle(tint: RiseColor.gold))
                        Button("Payer") { transferKind = .provisionPayment }
                            .buttonStyle(RiseSecondaryButtonStyle(tint: RiseColor.gold))
                    }
                    .padding(.top, RiseSpacing.xs)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, RiseSpacing.s)
                .listRowBackground(Color.clear)
            }

            Section {
                LabeledContent("Montant de la dépense", value: MoneyFormatter.string(provision.totalAmount, currency: currency))
                LabeledContent("Mensualité", value: MoneyFormatter.string(provision.monthlyAmount, currency: currency))
                if let due = provision.dueDate {
                    LabeledContent("Échéance", value: due.formatted(.dateTime.day().month(.wide).year().locale(Locale(identifier: "fr_FR"))))
                }
                LabeledContent("Récurrence", value: provision.recurrence.label)
                LabeledContent("Ce mois-ci", value: depositedThisMonth ? "Mensualité versée" : "Mensualité à verser")
            } footer: {
                Text("La mensualité compte dans ton budget du mois. Le paiement de la dépense sort de la réserve et n'est pas compté une deuxième fois.")
            }

            Section("Historique") {
                if history.isEmpty {
                    Text("Aucun mouvement pour l'instant.")
                        .foregroundStyle(RiseColor.inkSecondary)
                }
                ForEach(history) { entry in
                    EntryRow(entry: builder.entryItem(entry))
                }
                .onDelete { offsets in
                    for index in offsets { modelContext.delete(history[index]) }
                    try? modelContext.save()
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(RiseColor.background)
        .navigationTitle(provision.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Menu {
                Button("Modifier", systemImage: "pencil") { isEditing = true }
                Button("Archiver la provision", systemImage: "archivebox", role: .destructive) { isConfirmingArchive = true }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
        }
        .sheet(item: Binding(get: { transferKind.map(KindBox.init) }, set: { transferKind = $0?.kind })) { box in
            TransferEditorView(
                kind: box.kind,
                provision: provision,
                suggestedAmount: box.kind == .provisionDeposit ? provision.monthlyAmount : provision.totalAmount
            )
            .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $isEditing) { ProvisionEditorView(provision: provision) }
        .confirmationDialog("Archiver cette provision ?", isPresented: $isConfirmingArchive, titleVisibility: .visible) {
            Button("Archiver", role: .destructive) {
                provision.isArchived = true
                try? modelContext.save()
                dismiss()
            }
        } message: {
            Text("Sa mensualité ne comptera plus dans ton budget. L'historique est conservé.")
        }
    }
}
