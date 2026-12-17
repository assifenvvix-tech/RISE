import SwiftData
import SwiftUI
import UniformTypeIdentifiers
import UserNotifications

/// Sauvegarde, export, restauration et réinitialisation.
struct DataManagementView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.riseCurrency) private var currency
    @AppStorage(SettingsKey.lastExportDate) private var lastExport: Double = 0

    @State private var exportDocument: ExportDocument?
    @State private var exportType: UTType = .json
    @State private var exportName = ""
    @State private var isExporting = false
    @State private var isImporting = false
    @State private var pendingBackup: RiseBackup?
    @State private var isConfirmingReset = false
    @State private var message: String?

    private var dateStamp: String {
        Date.now.formatted(.iso8601.year().month().day())
    }

    var body: some View {
        Form {
            Section {
                Button { export(json: true) } label: {
                    Label("Exporter une sauvegarde complète (JSON)", systemImage: "square.and.arrow.up")
                }
                Button { export(json: false) } label: {
                    Label("Exporter les opérations (CSV, Excel)", systemImage: "tablecells")
                }
            } header: {
                Text("Exporter")
            } footer: {
                if lastExport > 0 {
                    Text("Dernière sauvegarde : \(Date(timeIntervalSince1970: lastExport).formatted(date: .long, time: .shortened)). Range le fichier dans Fichiers ou iCloud Drive.")
                } else {
                    Text("Range le fichier dans Fichiers, iCloud Drive ou envoie-le-toi. La sauvegarde complète permet de tout restaurer.")
                }
            }

            Section {
                Button { isImporting = true } label: {
                    Label("Restaurer une sauvegarde", systemImage: "square.and.arrow.down")
                }
            } footer: {
                Text("La restauration remplace toutes les données actuelles par celles du fichier.")
            }

            Section {
                Button("Effacer toutes les données", role: .destructive) { isConfirmingReset = true }
            }
        }
        .navigationTitle("Sauvegarde et export")
        .navigationBarTitleDisplayMode(.inline)
        .fileExporter(isPresented: $isExporting, document: exportDocument, contentType: exportType, defaultFilename: exportName) { result in
            switch result {
            case .success:
                if exportType == .json { lastExport = Date.now.timeIntervalSince1970 }
                message = "Export terminé."
            case .failure(let error):
                message = error.localizedDescription
            }
        }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.json]) { result in
            do {
                let url = try result.get()
                let accessing = url.startAccessingSecurityScopedResource()
                defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                pendingBackup = try BackupService.decode(Data(contentsOf: url))
            } catch {
                message = error.localizedDescription
            }
        }
        .confirmationDialog(
            "Restaurer cette sauvegarde ?",
            isPresented: Binding(get: { pendingBackup != nil }, set: { if !$0 { pendingBackup = nil } }),
            titleVisibility: .visible
        ) {
            Button("Remplacer mes données", role: .destructive) {
                guard let backup = pendingBackup else { return }
                do {
                    try BackupService.restore(backup, into: modelContext)
                    message = "Sauvegarde restaurée : \(backup.entries.count) opérations."
                    Task { await NotificationService.reschedule() }
                } catch {
                    message = error.localizedDescription
                }
                pendingBackup = nil
            }
        } message: {
            if let backup = pendingBackup {
                Text("Sauvegarde du \(backup.exportedAt.formatted(date: .long, time: .shortened)) : \(backup.entries.count) opérations, \(backup.goals.count) objectifs.")
            }
        }
        .confirmationDialog("Effacer toutes les données ?", isPresented: $isConfirmingReset, titleVisibility: .visible) {
            Button("Tout effacer", role: .destructive) {
                do {
                    try BackupService.deleteAll(in: modelContext)
                    try SeedDataService.seedCategoriesIfNeeded(in: modelContext)
                    message = "Toutes les données ont été effacées."
                } catch {
                    message = error.localizedDescription
                }
            }
        } message: {
            Text("Opérations, budgets, objectifs, réserves et parcours Recovery seront supprimés. Pense à exporter une sauvegarde avant.")
        }
        .alert("RISE", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(message ?? "")
        }
    }

    private func export(json: Bool) {
        do {
            if json {
                exportDocument = ExportDocument(data: try BackupService.encode(BackupService.makeBackup(from: modelContext)))
                exportType = .json
                exportName = "RISE-sauvegarde-\(dateStamp)"
            } else {
                exportDocument = ExportDocument(data: try BackupService.makeCSV(from: modelContext, currency: currency))
                exportType = .commaSeparatedText
                exportName = "RISE-operations-\(dateStamp)"
            }
            isExporting = true
        } catch {
            message = error.localizedDescription
        }
    }
}

// MARK: - Profils (1.4) : se déconnecter, créer un autre profil, reprendre un profil enregistré

/// Profils enregistrés sur l'iPhone (sauvegardes complètes, dans le dossier privé de RISE).
@MainActor
enum ProfileStore {
    struct SavedProfile: Identifiable, Equatable {
        var url: URL
        var name: String
        var savedAt: Date
        var entries: Int
        var id: URL { url }
    }

    nonisolated static var directory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("Profils", isDirectory: true)
    }

    /// Nom de fichier sûr : lettres et chiffres du prénom, puis la date.
    static func fileName(for name: String, at date: Date) -> String {
        let cleaned = name.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr_FR"))
            .filter { $0.isLetter || $0.isNumber }
        let stamp = Int(date.timeIntervalSince1970)
        return "\(cleaned.isEmpty ? "profil" : String(cleaned.prefix(30)))-\(stamp).json"
    }

    @discardableResult
    static func save(_ backup: RiseBackup, in directory: URL = ProfileStore.directory) throws -> URL {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let data = try BackupService.encode(backup)
        let url = directory.appendingPathComponent(fileName(for: backup.settings[SettingsKey.userName] ?? "", at: backup.exportedAt))
        try data.write(to: url, options: [.atomic, .completeFileProtectionUnlessOpen])
        return url
    }

    static func list(in directory: URL = ProfileStore.directory) -> [SavedProfile] {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }.compactMap { url in
            guard let data = try? Data(contentsOf: url), let backup = try? BackupService.decode(data) else { return nil }
            let name = backup.settings[SettingsKey.userName] ?? ""
            return SavedProfile(url: url, name: name.isEmpty ? "Profil sans prénom" : name, savedAt: backup.exportedAt, entries: backup.entries.count)
        }
        .sorted { $0.savedAt > $1.savedAt }
    }

    static func load(_ profile: SavedProfile) throws -> RiseBackup {
        try BackupService.decode(Data(contentsOf: profile.url))
    }

    static func delete(_ profile: SavedProfile) {
        try? FileManager.default.removeItem(at: profile.url)
    }
}

/// Changement de profil : tout reste sur l'iPhone.
@MainActor
enum ProfileSwitcher {
    /// Réglages remis à zéro pour un nouveau profil.
    static var resetKeys: [String] {
        SettingsKey.exported + [SettingsKey.onboardingCompleted, SettingsKey.setupPromptDone, SettingsKey.paydayCardHandled, SettingsKey.lastExportDate]
            + BlockingKey.all
    }

    /// Se déconnecter : enregistre (si demandé) le profil actuel, efface les données et revient au premier lancement.
    static func signOut(keepCopy: Bool, context: ModelContext, defaults: UserDefaults = .standard) throws {
        if keepCopy {
            try ProfileStore.save(BackupService.makeBackup(from: context, defaults: defaults))
        }
        ScreenTimeBlocker.shared.unblock()
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        try BackupService.deleteAll(in: context)
        for key in resetKeys { defaults.removeObject(forKey: key) }
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix("notified.") { defaults.removeObject(forKey: key) }
        // En dernier : l'app revient à l'écran de bienvenue.
        defaults.set(false, forKey: SettingsKey.onboardingCompleted)
    }

    /// Ouvre un profil enregistré. Le profil actuel est enregistré d'abord si demandé.
    static func open(_ profile: ProfileStore.SavedProfile, saveCurrent: Bool, context: ModelContext, defaults: UserDefaults = .standard) throws {
        let backup = try ProfileStore.load(profile)
        if saveCurrent {
            try ProfileStore.save(BackupService.makeBackup(from: context, defaults: defaults))
        }
        ScreenTimeBlocker.shared.unblock()
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        for key in resetKeys { defaults.removeObject(forKey: key) }
        try BackupService.restore(backup, into: context, defaults: defaults)
        // Le profil ouvert redevient le profil actif : son fichier est retiré pour éviter les doublons.
        ProfileStore.delete(profile)
        defaults.set(true, forKey: SettingsKey.onboardingCompleted)
    }
}

/// Paramètres > Profil : se déconnecter pour créer un autre profil, ou reprendre un profil enregistré.
struct ProfilesView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.userName) private var userName = ""
    @AppStorage(SettingsKey.onboardingCompleted) private var onboardingCompleted = false

    @State private var profiles: [ProfileStore.SavedProfile] = []
    @State private var isConfirmingSignOut = false
    @State private var profileToOpen: ProfileStore.SavedProfile?
    @State private var profileToDelete: ProfileStore.SavedProfile?
    @State private var message: String?

    var body: some View {
        Form {
            if onboardingCompleted {
                Section {
                    Button(role: .destructive) {
                        isConfirmingSignOut = true
                    } label: {
                        Label("Se déconnecter et créer un autre profil", systemImage: "rectangle.portrait.and.arrow.right")
                    }
                } header: {
                    Text(userName.isEmpty ? "Profil actuel" : "Profil actuel : \(userName)")
                } footer: {
                    Text("RISE n'a pas de compte en ligne : un profil, ce sont tes données sur cet iPhone. En te déconnectant, tu peux garder une copie de ce profil ici pour le reprendre plus tard.")
                }
            }

            Section {
                if profiles.isEmpty {
                    Text("Aucun profil enregistré.").foregroundStyle(RiseColor.inkSecondary)
                }
                ForEach(profiles) { profile in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(profile.name).font(.body.weight(.semibold))
                            Text("Enregistré le \(profile.savedAt.formatted(date: .abbreviated, time: .shortened)) · \(profile.entries) opération\(profile.entries > 1 ? "s" : "")")
                                .font(.caption).foregroundStyle(RiseColor.inkSecondary)
                        }
                        Spacer()
                        Button("Ouvrir") { profileToOpen = profile }
                            .buttonStyle(.bordered)
                    }
                    .swipeActions {
                        Button("Supprimer", role: .destructive) { profileToDelete = profile }
                    }
                }
            } header: {
                Text("Profils enregistrés sur cet iPhone")
            }
        }
        .navigationTitle("Profil")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { profiles = ProfileStore.list() }
        .confirmationDialog("Se déconnecter ?", isPresented: $isConfirmingSignOut, titleVisibility: .visible) {
            Button("Garder une copie et me déconnecter") { signOut(keepCopy: true) }
            Button("Tout effacer et me déconnecter", role: .destructive) { signOut(keepCopy: false) }
        } message: {
            Text("RISE repartira de zéro avec un nouveau profil. Sans copie, les données de ce profil seront effacées définitivement.")
        }
        .confirmationDialog("Ouvrir ce profil ?", isPresented: Binding(get: { profileToOpen != nil }, set: { if !$0 { profileToOpen = nil } }), titleVisibility: .visible) {
            if onboardingCompleted {
                Button("Garder une copie du profil actuel et ouvrir") { open(saveCurrent: true) }
                Button("Remplacer le profil actuel", role: .destructive) { open(saveCurrent: false) }
            } else {
                Button("Ouvrir ce profil") { open(saveCurrent: false) }
            }
        } message: {
            Text("Les données de \(profileToOpen?.name ?? "ce profil") remplaceront celles affichées maintenant.")
        }
        .confirmationDialog("Supprimer ce profil enregistré ?", isPresented: Binding(get: { profileToDelete != nil }, set: { if !$0 { profileToDelete = nil } }), titleVisibility: .visible) {
            Button("Supprimer définitivement", role: .destructive) {
                if let profileToDelete { ProfileStore.delete(profileToDelete) }
                profileToDelete = nil
                profiles = ProfileStore.list()
            }
        }
        .alert("RISE", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(message ?? "")
        }
    }

    private func signOut(keepCopy: Bool) {
        do {
            try ProfileSwitcher.signOut(keepCopy: keepCopy, context: modelContext)
            dismiss()
        } catch {
            message = error.localizedDescription
        }
    }

    private func open(saveCurrent: Bool) {
        guard let profile = profileToOpen else { return }
        profileToOpen = nil
        do {
            try ProfileSwitcher.open(profile, saveCurrent: saveCurrent && onboardingCompleted, context: modelContext)
            Task { await NotificationService.reschedule() }
            profiles = ProfileStore.list()
            dismiss()
        } catch {
            message = error.localizedDescription
        }
    }
}
