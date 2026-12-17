import Foundation
import SwiftData

// Les montants sont des entiers (Int64) dans la plus petite unité de la devise.
// Les énumérations sont stockées sous forme de texte (`…Raw`) pour rester lisibles,
// filtrables et faciles à faire évoluer.

/// Catégorie de dépenses ou de revenus, personnalisable.
@Model
final class BudgetCategory {
    var uuid: UUID = UUID()
    var name: String = ""
    var symbolName: String = "tag"
    var colorRaw: String = CategoryColorToken.emerald.rawValue
    var roleRaw: String = CategoryRole.standard.rawValue
    var kindRaw: String = CategoryKind.expense.rawValue
    var sortOrder: Int = 0
    var isArchived: Bool = false
    var createdAt: Date = Date.now

    @Relationship(deleteRule: .nullify, inverse: \LedgerEntry.category)
    var entries: [LedgerEntry]? = []

    @Relationship(deleteRule: .cascade, inverse: \BudgetLine.category)
    var budgetLines: [BudgetLine]? = []

    @Relationship(deleteRule: .nullify, inverse: \AlertRule.categories)
    var alertRules: [AlertRule]? = []

    @Relationship(deleteRule: .nullify, inverse: \RecoveryPlan.category)
    var recoveryPlans: [RecoveryPlan]? = []

    init(name: String, symbolName: String, color: CategoryColorToken, kind: CategoryKind = .expense, role: CategoryRole = .standard, sortOrder: Int = 0) {
        self.uuid = UUID()
        self.name = name
        self.symbolName = symbolName
        self.colorRaw = color.rawValue
        self.kindRaw = kind.rawValue
        self.roleRaw = role.rawValue
        self.sortOrder = sortOrder
        self.createdAt = .now
    }

    var color: CategoryColorToken {
        get { CategoryColorToken(rawValue: colorRaw) ?? .slate }
        set { colorRaw = newValue.rawValue }
    }

    var role: CategoryRole {
        get { CategoryRole(rawValue: roleRaw) ?? .standard }
        set { roleRaw = newValue.rawValue }
    }

    var kind: CategoryKind {
        get { CategoryKind(rawValue: kindRaw) ?? .expense }
        set { kindRaw = newValue.rawValue }
    }
}

/// Toute opération d'argent : dépense, revenu, épargne, provision.
@Model
final class LedgerEntry {
    var uuid: UUID = UUID()
    /// Montant toujours positif ; le sens est donné par `kind`.
    var amount: Int64 = 0
    var kindRaw: String = EntryKind.expense.rawValue
    var date: Date = Date.now
    var title: String = ""
    var note: String = ""
    var createdAt: Date = Date.now
    var updatedAt: Date = Date.now

    var category: BudgetCategory?
    var goal: SavingsGoal?
    var provision: Provision?

    init(amount: Int64, kind: EntryKind, date: Date = .now, title: String = "", note: String = "", category: BudgetCategory? = nil, goal: SavingsGoal? = nil, provision: Provision? = nil) {
        self.uuid = UUID()
        self.amount = amount
        self.kindRaw = kind.rawValue
        self.date = date
        self.title = title
        self.note = note
        self.category = category
        self.goal = goal
        self.provision = provision
        self.createdAt = .now
        self.updatedAt = .now
    }

    var kind: EntryKind {
        get { EntryKind(rawValue: kindRaw) ?? .expense }
        set { kindRaw = newValue.rawValue }
    }
}

/// Budget mensuel d'une catégorie, valable à partir d'un mois donné.
/// Un changement de budget crée une nouvelle ligne : l'historique « prévu vs réel » reste juste.
@Model
final class BudgetLine {
    var uuid: UUID = UUID()
    var amount: Int64 = 0
    /// Mois de début, au format « 2026-12 ».
    var startMonth: String = ""
    var category: BudgetCategory?

    init(amount: Int64, startMonth: String, category: BudgetCategory?) {
        self.uuid = UUID()
        self.amount = amount
        self.startMonth = startMonth
        self.category = category
    }
}

/// Récurrence d'une provision.
enum ProvisionRecurrence: String, CaseIterable, Codable, Sendable {
    case yearly
    case once

    var label: String {
        switch self {
        case .yearly: "Chaque année"
        case .once: "Une seule fois"
        }
    }
}

/// Provision : dépense future lissée sur plusieurs mois (ex. loyer annuel).
@Model
final class Provision {
    var uuid: UUID = UUID()
    var name: String = ""
    var symbolName: String = "calendar.badge.clock"
    var totalAmount: Int64 = 0
    var monthlyAmount: Int64 = 0
    var dueDate: Date?
    var recurrenceRaw: String = ProvisionRecurrence.yearly.rawValue
    /// Mois à partir duquel la mensualité compte dans le budget (« 2026-12 »).
    var startMonth: String = ""
    var autoDeposit: Bool = false
    var isArchived: Bool = false
    var createdAt: Date = Date.now

    @Relationship(deleteRule: .nullify, inverse: \LedgerEntry.provision)
    var entries: [LedgerEntry]? = []

    init(name: String, symbolName: String = "calendar.badge.clock", totalAmount: Int64, monthlyAmount: Int64, dueDate: Date?, recurrence: ProvisionRecurrence, startMonth: String) {
        self.uuid = UUID()
        self.name = name
        self.symbolName = symbolName
        self.totalAmount = totalAmount
        self.monthlyAmount = monthlyAmount
        self.dueDate = dueDate
        self.recurrenceRaw = recurrence.rawValue
        self.startMonth = startMonth
        self.createdAt = .now
    }

    var recurrence: ProvisionRecurrence {
        get { ProvisionRecurrence(rawValue: recurrenceRaw) ?? .yearly }
        set { recurrenceRaw = newValue.rawValue }
    }
}

/// Objectif d'épargne.
@Model
final class SavingsGoal {
    var uuid: UUID = UUID()
    var name: String = ""
    var symbolName: String = "target"
    var colorRaw: String = CategoryColorToken.emerald.rawValue
    var targetAmount: Int64 = 0
    /// Montant déjà épargné au moment de la création de l'objectif.
    var initialAmount: Int64 = 0
    var targetDate: Date?
    var isArchived: Bool = false
    var createdAt: Date = Date.now
    /// Vrai pour l'objectif de vie (le rêve) choisi avec RISE au premier lancement. Un seul à la fois.
    var isLifeGoal: Bool = false
    /// Photo du rêve, affichée sur l'Accueil et lors des envies de dépenser.
    @Attribute(.externalStorage) var photoData: Data?

    @Relationship(deleteRule: .nullify, inverse: \LedgerEntry.goal)
    var entries: [LedgerEntry]? = []

    init(name: String, symbolName: String, color: CategoryColorToken, targetAmount: Int64, initialAmount: Int64 = 0, targetDate: Date? = nil) {
        self.uuid = UUID()
        self.name = name
        self.symbolName = symbolName
        self.colorRaw = color.rawValue
        self.targetAmount = targetAmount
        self.initialAmount = initialAmount
        self.targetDate = targetDate
        self.createdAt = .now
    }

    var color: CategoryColorToken {
        get { CategoryColorToken(rawValue: colorRaw) ?? .emerald }
        set { colorRaw = newValue.rawValue }
    }
}

/// Seuil d'alerte personnalisé : toute dépense d'un montant supérieur ou égal déclenche un moment de réflexion.
@Model
final class AlertRule {
    var uuid: UUID = UUID()
    var amount: Int64 = 0
    var isEnabled: Bool = true
    var appliesToAllCategories: Bool = true
    /// Durée pendant laquelle « Continuer » reste inactif (0 à 60 secondes).
    var reflectionSeconds: Int = 10
    var message: String = AlertRule.defaultMessage
    var createdAt: Date = Date.now

    var categories: [BudgetCategory]? = []

    static let defaultMessage = "Cette dépense représente une somme importante. Est-elle nécessaire ? Souhaites-tu toujours continuer ?"

    init(amount: Int64, appliesToAllCategories: Bool = true, categories: [BudgetCategory] = [], reflectionSeconds: Int = 10, message: String = AlertRule.defaultMessage) {
        self.uuid = UUID()
        self.amount = amount
        self.appliesToAllCategories = appliesToAllCategories
        self.categories = categories
        self.reflectionSeconds = reflectionSeconds
        self.message = message
        self.createdAt = .now
    }
}

/// Décision prise face à une alerte de seuil.
enum AlertDecisionKind: String, Codable, Sendable {
    case continued
    case cancelled
}

/// Journal des alertes : garde la trace des moments de réflexion.
@Model
final class AlertDecision {
    var uuid: UUID = UUID()
    var date: Date = Date.now
    var amount: Int64 = 0
    var categoryName: String = ""
    var thresholdAmount: Int64 = 0
    var decisionRaw: String = AlertDecisionKind.continued.rawValue

    init(date: Date = .now, amount: Int64, categoryName: String, thresholdAmount: Int64, decision: AlertDecisionKind) {
        self.uuid = UUID()
        self.date = date
        self.amount = amount
        self.categoryName = categoryName
        self.thresholdAmount = thresholdAmount
        self.decisionRaw = decision.rawValue
    }

    var decision: AlertDecisionKind {
        AlertDecisionKind(rawValue: decisionRaw) ?? .continued
    }
}

/// Objectif du parcours Recovery.
enum RecoveryMode: String, CaseIterable, Codable, Sendable {
    case reduce
    case stop

    var label: String {
        switch self {
        case .reduce: "Réduire progressivement"
        case .stop: "Arrêter complètement"
        }
    }
}

/// Parcours Recovery pour une addiction (une fiche par addiction suivie).
@Model
final class RecoveryPlan {
    var uuid: UUID = UUID()
    var startDate: Date = Date.now
    var modeRaw: String = RecoveryMode.stop.rawValue
    /// Limite de dépense par semaine en mode « réduire » (0 = aucune).
    var weeklyLimit: Int64 = 0
    /// Montant habituel par fois : sert aux estimations et au montant « gardé » lors d'une envie surmontée.
    var usualBetAmount: Int64 = 0
    var personalGoals: String = ""

    /// Addiction suivie (les fiches créées avant cette version concernent les paris sportifs).
    var addictionRaw: String = AddictionKind.sportsBetting.rawValue
    /// Nom choisi pour « Autre ».
    var customName: String = ""
    /// Réponses du questionnaire rapide : fréquence, ancienneté, montant dépensé par jour ou par semaine.
    var frequencyRaw: String = ""
    var spendingAmount: Int64 = 0
    var spendingPeriodRaw: String = ""
    var durationRaw: String = ""
    /// Total estimé déjà dépensé avant de commencer, corrigeable par l'utilisateur.
    var estimatedPastSpending: Int64 = 0

    /// Catégorie de dépenses qui porte les consommations de cette addiction (aucune pour les habitudes sans argent).
    var category: BudgetCategory?

    /// Ajouts 1.4 : l'objectif propre à l'habitude (ex. « Retrouver mon énergie ») et sa photo.
    var goalTitle: String = ""
    @Attribute(.externalStorage) var goalPhotoData: Data?
    /// Moment où l'envie arrive le plus (habitudes sans argent, question 3).
    var riskMomentRaw: String = ""
    /// Activités de remplacement choisies par la personne, une par ligne.
    var replacementActivities: String = ""
    /// Plan « si… alors… » préparé à l'avance.
    var ifThenPlan: String = ""
    /// Ajouts 1.4 (étape 3) : niveau de dépendance réévalué chaque semaine (voir DependencyAssessor).
    var levelRaw: String = ""
    var previousLevelRaw: String = ""
    var levelAssessedAt: Date?

    @Relationship(deleteRule: .cascade, inverse: \UrgeLog.plan)
    var urges: [UrgeLog]? = []

    init(startDate: Date = .now, mode: RecoveryMode = .stop, weeklyLimit: Int64 = 0, usualBetAmount: Int64 = 0, personalGoals: String = "", addiction: AddictionKind = .sportsBetting) {
        self.uuid = UUID()
        self.startDate = startDate
        self.modeRaw = mode.rawValue
        self.weeklyLimit = weeklyLimit
        self.usualBetAmount = usualBetAmount
        self.personalGoals = personalGoals
        self.addictionRaw = addiction.rawValue
    }

    var mode: RecoveryMode {
        get { RecoveryMode(rawValue: modeRaw) ?? .stop }
        set { modeRaw = newValue.rawValue }
    }

    var addiction: AddictionKind {
        get { AddictionKind(rawValue: addictionRaw) ?? .other }
        set { addictionRaw = newValue.rawValue }
    }

    var frequency: UsageFrequency? {
        get { UsageFrequency(rawValue: frequencyRaw) }
        set { frequencyRaw = newValue?.rawValue ?? "" }
    }

    var spendingPeriod: SpendingPeriod? {
        get { SpendingPeriod(rawValue: spendingPeriodRaw) }
        set { spendingPeriodRaw = newValue?.rawValue ?? "" }
    }

    /// Coût mensuel estimé de l'habitude (0 si le questionnaire n'a pas été rempli).
    var monthlyCost: Int64 {
        guard let spendingPeriod else { return 0 }
        return AddictionEstimator.monthlyCost(amount: spendingAmount, period: spendingPeriod, frequency: frequency)
    }

    var duration: UsageDuration? {
        get { UsageDuration(rawValue: durationRaw) }
        set { durationRaw = newValue?.rawValue ?? "" }
    }

    var riskMoment: DayPart? {
        get { DayPart(rawValue: riskMomentRaw) }
        set { riskMomentRaw = newValue?.rawValue ?? "" }
    }

    var level: DependencyLevel? {
        get { DependencyLevel(rawValue: levelRaw) }
        set { levelRaw = newValue?.rawValue ?? "" }
    }

    var previousLevel: DependencyLevel? { DependencyLevel(rawValue: previousLevelRaw) }

    /// Activités de remplacement, ou celles proposées par défaut pour l'habitude.
    var replacementList: [String] {
        let own = replacementActivities.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return own.isEmpty ? UrgeExercise.defaultReplacements(for: addiction) : own
    }

    /// Nom affiché : le nom libre pour « Autre », sinon le nom de l'addiction.
    var displayName: String {
        addiction == .other && !customName.isEmpty ? customName : addiction.label
    }
}

/// Issue d'une envie de parier.
enum UrgeOutcome: String, CaseIterable, Codable, Sendable {
    case resisted
    case bet
}

/// État d'esprit noté au moment d'une envie.
enum Mood: String, CaseIterable, Codable, Sendable, Identifiable {
    case calm, bored, stressed, sad, angry, excited, tired, lonely

    var id: Self { self }

    var label: String {
        switch self {
        case .calm: "Calme"
        case .bored: "Ennui"
        case .stressed: "Stress"
        case .sad: "Tristesse"
        case .angry: "Colère"
        case .excited: "Excitation"
        case .tired: "Fatigue"
        case .lonely: "Solitude"
        }
    }

    var symbol: String {
        switch self {
        case .calm: "leaf"
        case .bored: "hourglass"
        case .stressed: "bolt.heart"
        case .sad: "cloud.rain"
        case .angry: "flame"
        case .excited: "sparkles"
        case .tired: "moon.zzz"
        case .lonely: "person"
        }
    }
}

/// Envie de parier enregistrée, surmontée ou non.
@Model
final class UrgeLog {
    var uuid: UUID = UUID()
    var date: Date = Date.now
    /// Intensité de 1 (légère) à 5 (très forte).
    var intensity: Int = 3
    var moodRaw: String = Mood.calm.rawValue
    var trigger: String = ""
    var pauseCompleted: Bool = false
    var alternative: String = ""
    var outcomeRaw: String = UrgeOutcome.resisted.rawValue
    /// Montant que l'utilisateur estime avoir gardé en ne pariant pas.
    var avoidedAmount: Int64 = 0
    var note: String = ""
    /// Addiction concernée (nil pour les envies notées avant le suivi multi-addictions).
    var plan: RecoveryPlan?
    /// Exercice fait pendant l'envie (voir UrgeExercise), vide avant la 1.4.
    var exerciseRaw: String = ""
    /// L'exercice a-t-il aidé ? 1 oui, -1 non, 0 pas répondu.
    var exerciseHelped: Int = 0

    init(date: Date = .now, intensity: Int, mood: Mood, trigger: String = "", pauseCompleted: Bool, alternative: String = "", outcome: UrgeOutcome, avoidedAmount: Int64, note: String = "") {
        self.uuid = UUID()
        self.date = date
        self.intensity = intensity
        self.moodRaw = mood.rawValue
        self.trigger = trigger
        self.pauseCompleted = pauseCompleted
        self.alternative = alternative
        self.outcomeRaw = outcome.rawValue
        self.avoidedAmount = avoidedAmount
        self.note = note
    }

    var mood: Mood {
        get { Mood(rawValue: moodRaw) ?? .calm }
        set { moodRaw = newValue.rawValue }
    }

    var outcome: UrgeOutcome {
        get { UrgeOutcome(rawValue: outcomeRaw) ?? .resisted }
        set { outcomeRaw = newValue.rawValue }
    }
}

/// Issue d'une envie de dépenser confiée à RISE.
enum SpendingUrgeOutcome: String, Codable, CaseIterable, Sendable {
    /// En cours de discussion.
    case pending
    /// La personne a renoncé : l'argent reste à elle.
    case renounced
    /// La personne a dépensé.
    case spent
    /// Règle des 24 heures : RISE relance le lendemain.
    case waiting
}

/// Envie de dépenser discutée avec RISE (« J'ai envie de dépenser »).
@Model
final class SpendingUrge {
    var uuid: UUID = UUID()
    var date: Date = Date.now
    var label: String = ""
    var amount: Int64 = 0
    /// Vrai si la personne a dit que c'était un besoin, faux pour une envie.
    var isNeed: Bool = false
    var outcomeRaw: String = SpendingUrgeOutcome.pending.rawValue
    var decidedAt: Date?
    /// Date de la relance (règle des 24 heures).
    var remindAt: Date?
    /// Habitude suivie concernée, si l'envie en relève (voir AddictionKind).
    var addictionRaw: String?

    init(label: String, amount: Int64, isNeed: Bool = false, date: Date = .now) {
        self.uuid = UUID()
        self.label = label
        self.amount = amount
        self.isNeed = isNeed
        self.date = date
    }

    var outcome: SpendingUrgeOutcome {
        get { SpendingUrgeOutcome(rawValue: outcomeRaw) ?? .pending }
        set { outcomeRaw = newValue.rawValue }
    }

    var addiction: AddictionKind? {
        get { addictionRaw.flatMap(AddictionKind.init(rawValue:)) }
        set { addictionRaw = newValue?.rawValue }
    }
}

// MARK: - Coffre « Mettre à l'abri » (1.4, étape 4)

/// Durée de verrouillage choisie pour une somme mise à l'abri : un seul réglage.
enum VaultLock: String, CaseIterable, Codable, Identifiable, Sendable {
    case hours48, oneMonth, sixMonths, dreamDate

    var id: Self { self }

    var label: String {
        switch self {
        case .hours48: "48 heures"
        case .oneMonth: "1 mois"
        case .sixMonths: "6 mois"
        case .dreamDate: "La date de mon rêve"
        }
    }

    /// Date de déblocage. Sans date de rêve, « la date de mon rêve » vaut 6 mois.
    func unlockDate(from start: Date, dreamDate: Date?, calendar: Calendar = .rise) -> Date {
        switch self {
        case .hours48: return start.addingTimeInterval(48 * 3600)
        case .oneMonth: return calendar.date(byAdding: .month, value: 1, to: start) ?? start
        case .sixMonths: return calendar.date(byAdding: .month, value: 6, to: start) ?? start
        case .dreamDate:
            if let dreamDate, dreamDate > start { return dreamDate }
            return calendar.date(byAdding: .month, value: 6, to: start) ?? start
        }
    }
}

/// D'où vient une somme mise à l'abri.
enum VaultSource: String, CaseIterable, Codable, Sendable {
    case manual, urge, payday, spending

    var label: String {
        switch self {
        case .manual: "Mise à l'abri"
        case .urge: "Envie surmontée"
        case .payday: "Jour de paie"
        case .spending: "Dépense évitée"
        }
    }
}

/// Somme mise à l'abri dans le coffre RISE. RISE ne détient pas l'argent : la personne le range réellement
/// (compte épargne, épargne Mobile Money, tirelire) et RISE le compte comme verrouillé jusqu'à la date choisie.
@Model
final class VaultDeposit {
    var uuid: UUID = UUID()
    var date: Date = Date.now
    var amount: Int64 = 0
    var unlockDate: Date = Date.now
    var lockRaw: String = VaultLock.hours48.rawValue
    var sourceRaw: String = VaultSource.manual.rawValue
    var note: String = ""
    var withdrawnAt: Date?
    /// Opération d'épargne créée avec la mise à l'abri.
    var entryID: UUID?

    init(amount: Int64, lock: VaultLock, unlockDate: Date, source: VaultSource, note: String = "", date: Date = .now) {
        self.uuid = UUID()
        self.date = date
        self.amount = amount
        self.unlockDate = unlockDate
        self.lockRaw = lock.rawValue
        self.sourceRaw = source.rawValue
        self.note = note
    }

    var lock: VaultLock { VaultLock(rawValue: lockRaw) ?? .hours48 }
    var source: VaultSource { VaultSource(rawValue: sourceRaw) ?? .manual }

    func isLocked(now: Date = .now) -> Bool { withdrawnAt == nil && unlockDate > now }
}
