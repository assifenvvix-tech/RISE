import SwiftData
import SwiftUI
import UniformTypeIdentifiers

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
            Text("Opérations, budgets, objectifs, provisions et parcours Recovery seront supprimés. Pense à exporter une sauvegarde avant.")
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
