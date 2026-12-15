import PhotosUI
import SwiftData
import SwiftUI

/// Création ou modification d'un objectif d'épargne.
struct GoalEditorView: View {
    let goal: SavingsGoal?

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.riseCurrency) private var currency

    @State private var name = ""
    @State private var symbol = "target"
    @State private var color: CategoryColorToken = .emerald
    @State private var targetText = ""
    @State private var initialText = ""
    @State private var hasTargetDate = true
    @State private var targetDate = Calendar.rise.date(byAdding: .year, value: 1, to: .now) ?? .now
    @State private var didLoad = false
    @State private var photoData: Data?
    @State private var photoItem: PhotosPickerItem?

    private var target: Int64? { MoneyFormatter.parse(targetText, currency: currency) }
    private var canSave: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty && (target ?? 0) > 0 }

    static let suggestions = ["Épargne de sécurité", "Loyer annuel", "Voiture", "Voyage", "Logement", "Capital"]

    var body: some View {
        NavigationStack {
            Form {
                Section("Nom") {
                    TextField("Ex. épargne de sécurité", text: $name)
                    if goal == nil && name.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack {
                                ForEach(Self.suggestions, id: \.self) { suggestion in
                                    Button(suggestion) { name = suggestion }
                                        .buttonStyle(.bordered)
                                        .controlSize(.small)
                                }
                            }
                        }
                    }
                }
                Section("Montant cible") {
                    AmountField(text: $targetText, font: .system(size: 32, weight: .semibold, design: .rounded))
                }
                Section {
                    LabeledContent("Déjà épargné") {
                        TextField("0", text: $initialText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .onChange(of: initialText) { _, value in
                                let formatted = MoneyFormatter.formatInput(value, currency: currency)
                                if formatted != value { initialText = formatted }
                            }
                    }
                    Toggle("Date souhaitée", isOn: $hasTargetDate)
                    if hasTargetDate {
                        DatePicker("Atteindre avant le", selection: $targetDate, in: Date.now..., displayedComponents: .date)
                    }
                }
                if goal?.isLifeGoal == true {
                    Section {
                        if let photoData, let image = UIImage(data: photoData) {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFill()
                                .frame(height: 140)
                                .frame(maxWidth: .infinity)
                                .clipShape(RoundedRectangle(cornerRadius: RiseRadius.control, style: .continuous))
                        }
                        PhotosPicker(selection: $photoItem, matching: .images) {
                            Label(photoData == nil ? "Ajouter une photo" : "Changer la photo", systemImage: "photo")
                        }
                        if photoData != nil {
                            Button("Retirer la photo", role: .destructive) { photoData = nil }
                        }
                    } header: {
                        Text("Photo de mon rêve")
                    }
                    .onChange(of: photoItem) { _, item in
                        Task {
                            guard let item, let data = try? await item.loadTransferable(type: Data.self) else { return }
                            photoData = PhotoResizer.jpeg(from: data) ?? data
                        }
                    }
                }
                Section("Apparence") {
                    SymbolPicker(selection: $symbol, tint: color.color)
                    ColorTokenPicker(selection: $color)
                }
            }
            .navigationTitle(goal == nil ? "Nouvel objectif" : "Modifier l'objectif")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Enregistrer", action: save).disabled(!canSave) }
            }
            .onAppear(perform: load)
        }
    }

    private func load() {
        guard !didLoad, let goal else { return }
        didLoad = true
        name = goal.name
        symbol = goal.symbolName
        color = goal.color
        targetText = MoneyFormatter.inputString(goal.targetAmount, currency: currency)
        initialText = MoneyFormatter.inputString(goal.initialAmount, currency: currency)
        hasTargetDate = goal.targetDate != nil
        if let date = goal.targetDate { targetDate = date }
        photoData = goal.photoData
    }

    private func save() {
        guard let target, target > 0 else { return }
        let initial = MoneyFormatter.parse(initialText, currency: currency) ?? 0
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if let goal {
            goal.name = trimmed
            goal.symbolName = symbol
            goal.color = color
            goal.targetAmount = target
            goal.initialAmount = initial
            goal.targetDate = hasTargetDate ? targetDate : nil
            if goal.isLifeGoal { goal.photoData = photoData }
        } else {
            modelContext.insert(SavingsGoal(name: trimmed, symbolName: symbol, color: color, targetAmount: target, initialAmount: initial, targetDate: hasTargetDate ? targetDate : nil))
        }
        try? modelContext.save()
        Haptics.success()
        dismiss()
    }
}
