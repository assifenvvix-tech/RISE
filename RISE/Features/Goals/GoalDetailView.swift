import SwiftData
import SwiftUI

/// Détail d'un objectif : progression, effort mensuel, versements, historique.
struct GoalDetailView: View {
    let goal: SavingsGoal

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.riseCurrency) private var currency

    @State private var transferKind: EntryKind?
    @State private var isEditing = false
    @State private var isConfirmingArchive = false

    private let builder = SnapshotBuilder()

    private var item: GoalItem { builder.goalItem(goal) }
    private var history: [LedgerEntry] { (goal.entries ?? []).sorted { $0.date > $1.date } }

    var body: some View {
        List {
            Section {
                VStack(spacing: RiseSpacing.m) {
                    ProgressRing(progress: item.progress, tint: goal.color.color, lineWidth: 12) {
                        VStack(spacing: 0) {
                            Text("\(Int((item.progress * 100).rounded())) %")
                                .font(.riseAmount)
                                .foregroundStyle(RiseColor.ink)
                            Image(systemName: goal.symbolName)
                                .foregroundStyle(goal.color.color)
                        }
                    }
                    .frame(width: 140, height: 140)

                    AmountText(minorUnits: item.saved, font: .riseHero)
                    Text("sur \(MoneyFormatter.string(item.target, currency: currency))")
                        .font(.subheadline)
                        .foregroundStyle(RiseColor.inkSecondary)

                    if let date = goal.targetDate {
                        let when = date.formatted(.dateTime.day().month(.wide).year().locale(Locale(identifier: "fr_FR")))
                        if let monthly = builder.calculator.monthlyNeeded(saved: item.saved, target: item.target, targetDate: date) {
                            Text("\(MoneyFormatter.string(monthly, currency: currency)) par mois pour y arriver le \(when)")
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(goal.color.color)
                                .multilineTextAlignment(.center)
                        } else if item.saved >= item.target {
                            Label("Objectif atteint", systemImage: "checkmark.seal.fill")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(RiseColor.positive)
                        }
                    }

                    HStack(spacing: RiseSpacing.s) {
                        Button("Verser") { transferKind = .savingDeposit }
                            .buttonStyle(RisePrimaryButtonStyle(tint: goal.color.color))
                        Button("Retirer") { transferKind = .savingWithdrawal }
                            .buttonStyle(RiseSecondaryButtonStyle(tint: goal.color.color))
                            .disabled(item.saved <= 0)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, RiseSpacing.s)
                .listRowBackground(Color.clear)
            }

            Section("Historique des versements") {
                if goal.initialAmount > 0 {
                    LabeledContent("Montant de départ", value: MoneyFormatter.string(goal.initialAmount, currency: currency))
                }
                if history.isEmpty {
                    Text("Aucun versement pour l'instant.")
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
        .navigationTitle(goal.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Menu {
                Button("Modifier", systemImage: "pencil") { isEditing = true }
                Button("Archiver l'objectif", systemImage: "archivebox", role: .destructive) { isConfirmingArchive = true }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
        }
        .sheet(item: Binding(get: { transferKind.map(KindBox.init) }, set: { transferKind = $0?.kind })) { box in
            TransferEditorView(kind: box.kind, goal: goal)
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $isEditing) { GoalEditorView(goal: goal) }
        .confirmationDialog("Archiver cet objectif ?", isPresented: $isConfirmingArchive, titleVisibility: .visible) {
            Button("Archiver", role: .destructive) {
                goal.isArchived = true
                try? modelContext.save()
                dismiss()
            }
        } message: {
            Text("Il disparaît de la liste. Les versements restent comptés dans ton épargne.")
        }
    }
}

/// Enveloppe identifiable autour d'un type d'opération (présentation en feuille).
struct KindBox: Identifiable {
    let kind: EntryKind
    var id: String { kind.rawValue }
}
