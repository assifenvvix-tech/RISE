import Foundation
import SwiftData

/// Version 1 du schéma de données. Toute évolution future ajoutera une version
/// et une étape de migration, sans perte des données existantes.
enum RISESchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)

    static var models: [any PersistentModel.Type] {
        [
            BudgetCategory.self, LedgerEntry.self, BudgetLine.self, Provision.self,
            SavingsGoal.self, AlertRule.self, AlertDecision.self, RecoveryPlan.self, UrgeLog.self,
        ]
    }
}

enum RISEMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [RISESchemaV1.self] }
    static var stages: [MigrationStage] { [] }
}

/// Création du conteneur SwiftData.
enum ModelContainerFactory {
    /// Conteneur de l'app, stocké sur l'iPhone uniquement, fichiers protégés par le chiffrement iOS.
    static func makePersistent() throws -> ModelContainer {
        // Le dossier Application Support n'existe pas toujours au premier lancement.
        if let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            try? FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
        }
        let schema = Schema(versionedSchema: RISESchemaV1.self)
        let configuration = ModelConfiguration("RISE", schema: schema, isStoredInMemoryOnly: false, allowsSave: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: schema, migrationPlan: RISEMigrationPlan.self, configurations: [configuration])
        applyFileProtection(to: configuration.url)
        return container
    }

    /// Conteneur en mémoire pour les aperçus et les tests.
    static func makeInMemory() throws -> ModelContainer {
        let schema = Schema(versionedSchema: RISESchemaV1.self)
        let configuration = ModelConfiguration("RISE-memory", schema: schema, isStoredInMemoryOnly: true, allowsSave: true, cloudKitDatabase: .none)
        return try ModelContainer(for: schema, configurations: [configuration])
    }

    /// Les fichiers de la base restent chiffrés quand l'iPhone est verrouillé, sauf s'ils sont déjà ouverts.
    private static func applyFileProtection(to storeURL: URL) {
        let manager = FileManager.default
        let directory = storeURL.deletingLastPathComponent()
        let baseName = storeURL.lastPathComponent
        guard let files = try? manager.contentsOfDirectory(atPath: directory.path) else { return }
        for file in files where file.hasPrefix(baseName) {
            try? manager.setAttributes([.protectionKey: FileProtectionType.completeUnlessOpen], ofItemAtPath: directory.appendingPathComponent(file).path)
        }
    }
}
