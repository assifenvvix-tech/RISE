import Foundation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Sauvegarde complète de RISE (format JSON lisible), utilisée pour l'export et la restauration.
struct RiseBackup: Codable, Equatable {
    static let currentVersion = 1

    struct Category: Codable, Equatable {
        var uuid: UUID, name: String, symbolName: String, colorRaw: String, roleRaw: String, kindRaw: String
        var sortOrder: Int, isArchived: Bool, createdAt: Date
    }

    struct Entry: Codable, Equatable {
        var uuid: UUID, amount: Int64, kindRaw: String, date: Date, title: String, note: String
        var createdAt: Date, updatedAt: Date
        var categoryID: UUID?, goalID: UUID?, provisionID: UUID?
    }

    struct Line: Codable, Equatable {
        var uuid: UUID, amount: Int64, startMonth: String, categoryID: UUID?
    }

    struct ProvisionData: Codable, Equatable {
        var uuid: UUID, name: String, symbolName: String, totalAmount: Int64, monthlyAmount: Int64
        var dueDate: Date?, recurrenceRaw: String, startMonth: String, autoDeposit: Bool, isArchived: Bool, createdAt: Date
    }

    struct Goal: Codable, Equatable {
        var uuid: UUID, name: String, symbolName: String, colorRaw: String, targetAmount: Int64, initialAmount: Int64
        var targetDate: Date?, isArchived: Bool, createdAt: Date
        /// Ajoutés en 1.3 : absents des sauvegardes plus anciennes.
        var isLifeGoal: Bool? = nil
        var photoData: Data? = nil
    }

    struct Rule: Codable, Equatable {
        var uuid: UUID, amount: Int64, isEnabled: Bool, appliesToAllCategories: Bool, reflectionSeconds: Int
        var message: String, createdAt: Date, categoryIDs: [UUID]
    }

    struct Decision: Codable, Equatable {
        var uuid: UUID, date: Date, amount: Int64, categoryName: String, thresholdAmount: Int64, decisionRaw: String
    }

    struct Plan: Codable, Equatable {
        var uuid: UUID, startDate: Date, modeRaw: String, weeklyLimit: Int64, usualBetAmount: Int64, personalGoals: String
        // Ajouts du suivi multi-addictions (absents des sauvegardes plus anciennes).
        var addictionRaw: String?, customName: String?, frequencyRaw: String?, spendingAmount: Int64?
        var spendingPeriodRaw: String?, durationRaw: String?, estimatedPastSpending: Int64?, categoryID: UUID?
        // Ajouts 1.4.
        var goalTitle: String? = nil, goalPhotoData: Data? = nil, riskMomentRaw: String? = nil
        var replacementActivities: String? = nil, ifThenPlan: String? = nil
        var levelRaw: String? = nil, previousLevelRaw: String? = nil, levelAssessedAt: Date? = nil
    }

    struct Urge: Codable, Equatable {
        var uuid: UUID, date: Date, intensity: Int, moodRaw: String, trigger: String, pauseCompleted: Bool
        var alternative: String, outcomeRaw: String, avoidedAmount: Int64, note: String
        var planID: UUID?
        var exerciseRaw: String? = nil, exerciseHelped: Int? = nil
    }

    struct Spending: Codable, Equatable {
        var uuid: UUID, date: Date, label: String, amount: Int64, isNeed: Bool, outcomeRaw: String
        var decidedAt: Date?, remindAt: Date?, addictionRaw: String?
    }

    /// Ajouté en 1.4 (coffre « Mettre à l'abri »).
    struct Vault: Codable, Equatable {
        var uuid: UUID, date: Date, amount: Int64, unlockDate: Date, lockRaw: String, sourceRaw: String, note: String
        var withdrawnAt: Date?, entryID: UUID?
    }

    var version: Int
    var exportedAt: Date
    var app: String = "RISE"
    var settings: [String: String]
    var categories: [Category]
    var entries: [Entry]
    var budgetLines: [Line]
    var provisions: [ProvisionData]
    var goals: [Goal]
    var alertRules: [Rule]
    var alertDecisions: [Decision]
    var recoveryPlans: [Plan]
    var urges: [Urge]
    /// Ajouté en 1.3 (« J'ai envie de dépenser ») : absent des sauvegardes plus anciennes.
    var spendingUrges: [Spending]? = nil
    /// Ajouté en 1.4 : absent des sauvegardes plus anciennes.
    var vaultDeposits: [Vault]? = nil
}

extension RiseBackup {
    /// Plus grand montant accepté (en plus petite unité) : au-delà, le fichier est considéré comme altéré.
    static let maxAmount: Int64 = 100_000_000_000_000

    /// Vérifie qu'un fichier (éventuellement modifié à la main) ne contient que des valeurs cohérentes :
    /// montants positifs et raisonnables, types d'opération connus, identifiants uniques.
    var hasValidContent: Bool {
        var amounts: [Int64] = entries.map(\.amount)
        amounts += budgetLines.map(\.amount)
        amounts += provisions.flatMap { [$0.totalAmount, $0.monthlyAmount] }
        amounts += goals.flatMap { [$0.targetAmount, $0.initialAmount] }
        amounts += alertRules.map(\.amount)
        amounts += alertDecisions.flatMap { [$0.amount, $0.thresholdAmount] }
        amounts += recoveryPlans.flatMap { [$0.weeklyLimit, $0.usualBetAmount, $0.spendingAmount ?? 0, $0.estimatedPastSpending ?? 0] }
        amounts += urges.map(\.avoidedAmount)
        amounts += (spendingUrges ?? []).map(\.amount)
        amounts += (vaultDeposits ?? []).map(\.amount)
        guard amounts.allSatisfy({ (0...Self.maxAmount).contains($0) }) else { return false }
        guard entries.allSatisfy({ EntryKind(rawValue: $0.kindRaw) != nil }) else { return false }
        var ids: [UUID] = categories.map(\.uuid)
        ids += entries.map(\.uuid)
        ids += goals.map(\.uuid)
        ids += provisions.map(\.uuid)
        return Set(ids).count == ids.count
    }
}

enum BackupError: LocalizedError {
    case unreadable
    case unsupportedVersion(Int)

    var errorDescription: String? {
        switch self {
        case .unreadable: "Ce fichier n'est pas une sauvegarde RISE valide."
        case .unsupportedVersion(let version): "Cette sauvegarde (version \(version)) a été créée par une version plus récente de RISE."
        }
    }
}

/// Export et restauration des données.
@MainActor
enum BackupService {
    // MARK: Réglages

    private static let boolKeys: Set<String> = [
        SettingsKey.biometricLockEnabled, SettingsKey.hideInAppSwitcher, SettingsKey.dailyReminderEnabled,
        SettingsKey.weeklyReviewEnabled, SettingsKey.budgetAlertsEnabled,
        SettingsKey.goalRemindersEnabled, SettingsKey.recoveryEncouragementEnabled,
    ]
    private static let intKeys: Set<String> = [SettingsKey.plannedMonthlyIncome, SettingsKey.dailyReminderTime]

    static func exportSettings(_ defaults: UserDefaults = .standard) -> [String: String] {
        var result: [String: String] = [:]
        for key in SettingsKey.exported {
            guard let value = defaults.object(forKey: key) else { continue }
            if boolKeys.contains(key) { result[key] = defaults.bool(forKey: key) ? "true" : "false" }
            else if intKeys.contains(key) { result[key] = String(defaults.integer(forKey: key)) }
            else { result[key] = "\(value)" }
        }
        return result
    }

    static func importSettings(_ settings: [String: String], into defaults: UserDefaults = .standard) {
        for (key, value) in settings where SettingsKey.exported.contains(key) {
            if boolKeys.contains(key) { defaults.set(value == "true", forKey: key) }
            else if intKeys.contains(key) { defaults.set(Int(value) ?? 0, forKey: key) }
            else { defaults.set(value, forKey: key) }
        }
    }

    // MARK: Export

    static func makeBackup(from context: ModelContext, defaults: UserDefaults = .standard, now: Date = .now) throws -> RiseBackup {
        RiseBackup(
            version: RiseBackup.currentVersion,
            exportedAt: now,
            settings: exportSettings(defaults),
            categories: try context.fetch(FetchDescriptor<BudgetCategory>(sortBy: [SortDescriptor(\.sortOrder)])).map {
                .init(uuid: $0.uuid, name: $0.name, symbolName: $0.symbolName, colorRaw: $0.colorRaw, roleRaw: $0.roleRaw, kindRaw: $0.kindRaw, sortOrder: $0.sortOrder, isArchived: $0.isArchived, createdAt: $0.createdAt)
            },
            entries: try context.fetch(FetchDescriptor<LedgerEntry>(sortBy: [SortDescriptor(\.date)])).map {
                .init(uuid: $0.uuid, amount: $0.amount, kindRaw: $0.kindRaw, date: $0.date, title: $0.title, note: $0.note, createdAt: $0.createdAt, updatedAt: $0.updatedAt, categoryID: $0.category?.uuid, goalID: $0.goal?.uuid, provisionID: $0.provision?.uuid)
            },
            budgetLines: try context.fetch(FetchDescriptor<BudgetLine>()).map {
                .init(uuid: $0.uuid, amount: $0.amount, startMonth: $0.startMonth, categoryID: $0.category?.uuid)
            },
            provisions: try context.fetch(FetchDescriptor<Provision>()).map {
                .init(uuid: $0.uuid, name: $0.name, symbolName: $0.symbolName, totalAmount: $0.totalAmount, monthlyAmount: $0.monthlyAmount, dueDate: $0.dueDate, recurrenceRaw: $0.recurrenceRaw, startMonth: $0.startMonth, autoDeposit: $0.autoDeposit, isArchived: $0.isArchived, createdAt: $0.createdAt)
            },
            goals: try context.fetch(FetchDescriptor<SavingsGoal>()).map {
                .init(uuid: $0.uuid, name: $0.name, symbolName: $0.symbolName, colorRaw: $0.colorRaw, targetAmount: $0.targetAmount, initialAmount: $0.initialAmount, targetDate: $0.targetDate, isArchived: $0.isArchived, createdAt: $0.createdAt, isLifeGoal: $0.isLifeGoal, photoData: $0.photoData)
            },
            alertRules: try context.fetch(FetchDescriptor<AlertRule>()).map {
                .init(uuid: $0.uuid, amount: $0.amount, isEnabled: $0.isEnabled, appliesToAllCategories: $0.appliesToAllCategories, reflectionSeconds: $0.reflectionSeconds, message: $0.message, createdAt: $0.createdAt, categoryIDs: ($0.categories ?? []).map(\.uuid))
            },
            alertDecisions: try context.fetch(FetchDescriptor<AlertDecision>()).map {
                .init(uuid: $0.uuid, date: $0.date, amount: $0.amount, categoryName: $0.categoryName, thresholdAmount: $0.thresholdAmount, decisionRaw: $0.decisionRaw)
            },
            recoveryPlans: try context.fetch(FetchDescriptor<RecoveryPlan>()).map {
                .init(uuid: $0.uuid, startDate: $0.startDate, modeRaw: $0.modeRaw, weeklyLimit: $0.weeklyLimit, usualBetAmount: $0.usualBetAmount, personalGoals: $0.personalGoals,
                      addictionRaw: $0.addictionRaw, customName: $0.customName, frequencyRaw: $0.frequencyRaw, spendingAmount: $0.spendingAmount,
                      spendingPeriodRaw: $0.spendingPeriodRaw, durationRaw: $0.durationRaw, estimatedPastSpending: $0.estimatedPastSpending, categoryID: $0.category?.uuid,
                      goalTitle: $0.goalTitle, goalPhotoData: $0.goalPhotoData, riskMomentRaw: $0.riskMomentRaw,
                      replacementActivities: $0.replacementActivities, ifThenPlan: $0.ifThenPlan,
                      levelRaw: $0.levelRaw, previousLevelRaw: $0.previousLevelRaw, levelAssessedAt: $0.levelAssessedAt)
            },
            urges: try context.fetch(FetchDescriptor<UrgeLog>()).map {
                .init(uuid: $0.uuid, date: $0.date, intensity: $0.intensity, moodRaw: $0.moodRaw, trigger: $0.trigger, pauseCompleted: $0.pauseCompleted, alternative: $0.alternative, outcomeRaw: $0.outcomeRaw, avoidedAmount: $0.avoidedAmount, note: $0.note, planID: $0.plan?.uuid,
                      exerciseRaw: $0.exerciseRaw, exerciseHelped: $0.exerciseHelped)
            },
            spendingUrges: try context.fetch(FetchDescriptor<SpendingUrge>()).map {
                .init(uuid: $0.uuid, date: $0.date, label: $0.label, amount: $0.amount, isNeed: $0.isNeed, outcomeRaw: $0.outcomeRaw,
                      decidedAt: $0.decidedAt, remindAt: $0.remindAt, addictionRaw: $0.addictionRaw)
            },
            vaultDeposits: try context.fetch(FetchDescriptor<VaultDeposit>()).map {
                .init(uuid: $0.uuid, date: $0.date, amount: $0.amount, unlockDate: $0.unlockDate, lockRaw: $0.lockRaw,
                      sourceRaw: $0.sourceRaw, note: $0.note, withdrawnAt: $0.withdrawnAt, entryID: $0.entryID)
            }
        )
    }

    static func encode(_ backup: RiseBackup) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(backup)
    }

    static func decode(_ data: Data) throws -> RiseBackup {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let backup = try? decoder.decode(RiseBackup.self, from: data) else { throw BackupError.unreadable }
        guard backup.version <= RiseBackup.currentVersion else { throw BackupError.unsupportedVersion(backup.version) }
        guard backup.hasValidContent else { throw BackupError.unreadable }
        return backup
    }

    /// Export CSV des opérations (séparateur « ; », lisible dans Excel en français).
    static func makeCSV(from context: ModelContext, currency: Currency) throws -> Data {
        let entries = try context.fetch(FetchDescriptor<LedgerEntry>(sortBy: [SortDescriptor(\.date)]))
        let dateFormatter = ISO8601DateFormatter()
        dateFormatter.formatOptions = [.withFullDate]
        func field(_ text: String) -> String {
            "\"" + text.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        var lines = ["Date;Type;Libellé;Catégorie;Objectif ou réserve;Montant;Devise;Note"]
        for entry in entries {
            let amount = MoneyFormatter.decimalValue(entry.amount * entry.kind.sign, currency: currency)
            lines.append([
                dateFormatter.string(from: entry.date),
                field(entry.kind.label),
                field(entry.title),
                field(entry.category?.name ?? ""),
                field(entry.goal?.name ?? entry.provision?.name ?? ""),
                "\(amount)".replacingOccurrences(of: ".", with: ","),
                currency.code,
                field(entry.note),
            ].joined(separator: ";"))
        }
        return Data(("\u{FEFF}" + lines.joined(separator: "\r\n")).utf8)
    }

    // MARK: Restauration

    /// Remplace toutes les données par celles de la sauvegarde.
    static func restore(_ backup: RiseBackup, into context: ModelContext, defaults: UserDefaults = .standard) throws {
        try deleteAll(in: context)

        var categories: [UUID: BudgetCategory] = [:]
        for item in backup.categories {
            let category = BudgetCategory(name: item.name, symbolName: item.symbolName, color: CategoryColorToken(rawValue: item.colorRaw) ?? .slate, kind: CategoryKind(rawValue: item.kindRaw) ?? .expense, role: CategoryRole(rawValue: item.roleRaw) ?? .standard, sortOrder: item.sortOrder)
            category.uuid = item.uuid
            category.isArchived = item.isArchived
            category.createdAt = item.createdAt
            context.insert(category)
            categories[item.uuid] = category
        }
        var goals: [UUID: SavingsGoal] = [:]
        for item in backup.goals {
            let goal = SavingsGoal(name: item.name, symbolName: item.symbolName, color: CategoryColorToken(rawValue: item.colorRaw) ?? .emerald, targetAmount: item.targetAmount, initialAmount: item.initialAmount, targetDate: item.targetDate)
            goal.uuid = item.uuid
            goal.isArchived = item.isArchived
            goal.createdAt = item.createdAt
            goal.isLifeGoal = item.isLifeGoal ?? false
            goal.photoData = item.photoData
            context.insert(goal)
            goals[item.uuid] = goal
        }
        var provisions: [UUID: Provision] = [:]
        for item in backup.provisions {
            let provision = Provision(name: item.name, symbolName: item.symbolName, totalAmount: item.totalAmount, monthlyAmount: item.monthlyAmount, dueDate: item.dueDate, recurrence: ProvisionRecurrence(rawValue: item.recurrenceRaw) ?? .yearly, startMonth: item.startMonth)
            provision.uuid = item.uuid
            provision.autoDeposit = item.autoDeposit
            provision.isArchived = item.isArchived
            provision.createdAt = item.createdAt
            context.insert(provision)
            provisions[item.uuid] = provision
        }
        for item in backup.entries {
            let entry = LedgerEntry(
                amount: item.amount, kind: EntryKind(rawValue: item.kindRaw) ?? .expense, date: item.date, title: item.title, note: item.note,
                category: item.categoryID.flatMap { categories[$0] }, goal: item.goalID.flatMap { goals[$0] }, provision: item.provisionID.flatMap { provisions[$0] }
            )
            entry.uuid = item.uuid
            entry.createdAt = item.createdAt
            entry.updatedAt = item.updatedAt
            context.insert(entry)
        }
        for item in backup.budgetLines {
            let line = BudgetLine(amount: item.amount, startMonth: item.startMonth, category: item.categoryID.flatMap { categories[$0] })
            line.uuid = item.uuid
            context.insert(line)
        }
        for item in backup.alertRules {
            let rule = AlertRule(amount: item.amount, appliesToAllCategories: item.appliesToAllCategories, categories: item.categoryIDs.compactMap { categories[$0] }, reflectionSeconds: item.reflectionSeconds, message: item.message)
            rule.uuid = item.uuid
            rule.isEnabled = item.isEnabled
            rule.createdAt = item.createdAt
            context.insert(rule)
        }
        for item in backup.alertDecisions {
            let decision = AlertDecision(date: item.date, amount: item.amount, categoryName: item.categoryName, thresholdAmount: item.thresholdAmount, decision: AlertDecisionKind(rawValue: item.decisionRaw) ?? .continued)
            decision.uuid = item.uuid
            context.insert(decision)
        }
        var plans: [UUID: RecoveryPlan] = [:]
        for item in backup.recoveryPlans {
            let plan = RecoveryPlan(startDate: item.startDate, mode: RecoveryMode(rawValue: item.modeRaw) ?? .stop, weeklyLimit: item.weeklyLimit, usualBetAmount: item.usualBetAmount, personalGoals: item.personalGoals)
            plan.uuid = item.uuid
            if let raw = item.addictionRaw { plan.addictionRaw = raw }
            plan.customName = item.customName ?? ""
            plan.frequencyRaw = item.frequencyRaw ?? ""
            plan.spendingAmount = item.spendingAmount ?? 0
            plan.spendingPeriodRaw = item.spendingPeriodRaw ?? ""
            plan.durationRaw = item.durationRaw ?? ""
            plan.estimatedPastSpending = item.estimatedPastSpending ?? 0
            plan.category = item.categoryID.flatMap { categories[$0] }
            plan.goalTitle = item.goalTitle ?? ""
            plan.goalPhotoData = item.goalPhotoData
            plan.riskMomentRaw = item.riskMomentRaw ?? ""
            plan.replacementActivities = item.replacementActivities ?? ""
            plan.ifThenPlan = item.ifThenPlan ?? ""
            plan.levelRaw = item.levelRaw ?? ""
            plan.previousLevelRaw = item.previousLevelRaw ?? ""
            plan.levelAssessedAt = item.levelAssessedAt
            context.insert(plan)
            plans[item.uuid] = plan
        }
        for item in backup.urges {
            let urge = UrgeLog(date: item.date, intensity: item.intensity, mood: Mood(rawValue: item.moodRaw) ?? .calm, trigger: item.trigger, pauseCompleted: item.pauseCompleted, alternative: item.alternative, outcome: UrgeOutcome(rawValue: item.outcomeRaw) ?? .resisted, avoidedAmount: item.avoidedAmount, note: item.note)
            urge.uuid = item.uuid
            urge.exerciseRaw = item.exerciseRaw ?? ""
            urge.exerciseHelped = item.exerciseHelped ?? 0
            context.insert(urge)
            urge.plan = item.planID.flatMap { plans[$0] }
        }
        for item in backup.spendingUrges ?? [] {
            let spending = SpendingUrge(label: item.label, amount: item.amount, isNeed: item.isNeed, date: item.date)
            spending.uuid = item.uuid
            spending.outcomeRaw = item.outcomeRaw
            spending.decidedAt = item.decidedAt
            spending.remindAt = item.remindAt
            spending.addictionRaw = item.addictionRaw
            context.insert(spending)
        }
        for item in backup.vaultDeposits ?? [] {
            let deposit = VaultDeposit(amount: item.amount, lock: VaultLock(rawValue: item.lockRaw) ?? .hours48, unlockDate: item.unlockDate,
                                       source: VaultSource(rawValue: item.sourceRaw) ?? .manual, note: item.note, date: item.date)
            deposit.uuid = item.uuid
            deposit.withdrawnAt = item.withdrawnAt
            deposit.entryID = item.entryID
            context.insert(deposit)
        }
        try context.save()
        importSettings(backup.settings, into: defaults)
    }

    /// Efface toutes les données SwiftData (objet par objet, pour respecter les relations).
    static func deleteAll(in context: ModelContext) throws {
        func purge<T: PersistentModel>(_ type: T.Type) throws {
            for object in try context.fetch(FetchDescriptor<T>()) { context.delete(object) }
        }
        try purge(LedgerEntry.self)
        try purge(BudgetLine.self)
        try purge(AlertDecision.self)
        try purge(AlertRule.self)
        try purge(UrgeLog.self)
        try purge(SpendingUrge.self)
        try purge(VaultDeposit.self)
        try purge(RecoveryPlan.self)
        try purge(SavingsGoal.self)
        try purge(Provision.self)
        try purge(BudgetCategory.self)
        try context.save()
    }
}

/// Document exportable (JSON ou CSV) pour fileExporter.
struct ExportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json, .commaSeparatedText] }

    var data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
