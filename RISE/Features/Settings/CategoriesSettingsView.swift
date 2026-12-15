import SwiftData
import SwiftUI

/// Gestion des catégories : ajout, modification, ordre, archivage.
struct CategoriesSettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \BudgetCategory.sortOrder) private var categories: [BudgetCategory]

    @State private var editing: BudgetCategory?
    @State private var isCreating = false
    @State private var showArchived = false

    private func list(_ kind: CategoryKind) -> [BudgetCategory] {
        categories.filter { $0.kind == kind && ($0.isArchived == showArchived) }
    }

    var body: some View {
        List {
            section("Dépenses", kind: .expense)
            section("Revenus", kind: .income)
            Section {
                Toggle("Afficher les catégories archivées", isOn: $showArchived)
            }
        }
        .navigationTitle("Catégories")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { isCreating = true } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Nouvelle catégorie")
            }
            ToolbarItem(placement: .secondaryAction) { EditButton() }
        }
        .sheet(item: $editing) { CategoryEditorView(category: $0) }
        .sheet(isPresented: $isCreating) { CategoryEditorView(category: nil) }
    }

    private func section(_ title: String, kind: CategoryKind) -> some View {
        Section(title) {
            ForEach(list(kind)) { category in
                Button { editing = category } label: {
                    HStack {
                        CategoryIcon(systemImage: category.symbolName, tint: category.color.color, size: 30)
                        Text(category.name).foregroundStyle(RiseColor.ink)
                        Spacer()
                        if category.role.isAddiction { Text("Recovery").font(.caption).foregroundStyle(RiseColor.recovery) }
                        if category.role == .savings { Text("Épargne").font(.caption).foregroundStyle(RiseColor.inkSecondary) }
                    }
                }
            }
            .onMove { from, to in move(kind: kind, from: from, to: to) }
        }
    }

    private func move(kind: CategoryKind, from: IndexSet, to: Int) {
        var items = list(kind)
        items.move(fromOffsets: from, toOffset: to)
        let base = kind == .expense ? 0 : 1_000
        for (index, category) in items.enumerated() { category.sortOrder = base + index }
        try? modelContext.save()
    }
}

/// Création ou modification d'une catégorie.
struct CategoryEditorView: View {
    let category: BudgetCategory?

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var allCategories: [BudgetCategory]

    @State private var name = ""
    @State private var symbol = "tag"
    @State private var color: CategoryColorToken = .emerald
    @State private var kind: CategoryKind = .expense
    @State private var isConfirmingArchive = false
    @State private var didLoad = false

    static let symbols = [
        "tag", "house", "cart", "fuelpump", "car", "bus", "bolt", "drop", "wifi", "phone", "cross.case", "pills",
        "gamecontroller", "film", "bag", "tshirt", "fork.knife", "cup.and.saucer", "graduationcap", "book",
        "gift", "heart", "pawprint", "wrench.and.screwdriver", "airplane", "sportscourt", "banknote", "briefcase",
        "person.2", "figure.2.and.child.holdinghands", "building.columns", "ellipsis.circle",
    ]

    private var isUsed: Bool { !(category?.entries ?? []).isEmpty }

    var body: some View {
        NavigationStack {
            Form {
                Section("Nom") {
                    TextField("Nom de la catégorie", text: $name)
                }
                if category == nil {
                    Section {
                        Picker("Type", selection: $kind) {
                            Text("Dépense").tag(CategoryKind.expense)
                            Text("Revenu").tag(CategoryKind.income)
                        }
                        .pickerStyle(.segmented)
                    }
                }
                Section("Icône") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: RiseSpacing.xs)], spacing: RiseSpacing.xs) {
                        ForEach(Self.symbols, id: \.self) { item in
                            Button { symbol = item } label: {
                                Image(systemName: item)
                                    .frame(width: 44, height: 44)
                                    .foregroundStyle(symbol == item ? color.color : RiseColor.inkSecondary)
                                    .background(symbol == item ? color.color.opacity(0.14) : RiseColor.surfaceMuted, in: Circle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                Section("Couleur") {
                    ColorTokenPicker(selection: $color)
                }
                if let category {
                    Section {
                        if category.isArchived {
                            Button("Réactiver la catégorie") {
                                category.isArchived = false
                                try? modelContext.save()
                                dismiss()
                            }
                        } else if category.role == .standard {
                            Button(isUsed ? "Archiver la catégorie" : "Supprimer la catégorie", role: .destructive) { isConfirmingArchive = true }
                        }
                    } footer: {
                        if category.role != .standard {
                            Text("Cette catégorie est utilisée par \(category.role.isAddiction ? "le parcours Recovery" : "l'épargne") : tu peux la renommer, mais pas la supprimer.")
                        } else if isUsed {
                            Text("Une catégorie déjà utilisée est archivée plutôt que supprimée, pour garder ton historique juste.")
                        }
                    }
                }
            }
            .navigationTitle(category == nil ? "Nouvelle catégorie" : "Modifier")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Enregistrer", action: save).disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear(perform: load)
            .confirmationDialog(isUsed ? "Archiver cette catégorie ?" : "Supprimer cette catégorie ?", isPresented: $isConfirmingArchive, titleVisibility: .visible) {
                Button(isUsed ? "Archiver" : "Supprimer", role: .destructive, action: archiveOrDelete)
            }
        }
    }

    private func load() {
        guard !didLoad, let category else { return }
        didLoad = true
        name = category.name
        symbol = category.symbolName
        color = category.color
        kind = category.kind
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if let category {
            category.name = trimmed
            category.symbolName = symbol
            category.color = color
        } else {
            let nextOrder = (allCategories.filter { $0.kind == kind }.map(\.sortOrder).max() ?? (kind == .expense ? 0 : 1_000)) + 1
            modelContext.insert(BudgetCategory(name: trimmed, symbolName: symbol, color: color, kind: kind, sortOrder: nextOrder))
        }
        try? modelContext.save()
        dismiss()
    }

    private func archiveOrDelete() {
        guard let category else { return }
        if isUsed { category.isArchived = true } else { modelContext.delete(category) }
        try? modelContext.save()
        dismiss()
    }
}
