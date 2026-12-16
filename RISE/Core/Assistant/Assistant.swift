import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Ton de l'assistant RISE, choisi par l'utilisateur.
enum AssistantTone: String, CaseIterable, Identifiable, Sendable {
    case gentle, direct

    var id: Self { self }

    var label: String {
        switch self {
        case .gentle: "Doux et bienveillant"
        case .direct: "Franc et direct"
        }
    }

    var detail: String {
        switch self {
        case .gentle: "Je t'encourage pas à pas, sans pression."
        case .direct: "Je te dis les choses en face, comme un grand frère."
        }
    }

    /// Consigne de ton donnée au modèle d'Apple.
    var instruction: String {
        switch self {
        case .gentle: "Ton doux, chaleureux et encourageant."
        case .direct: "Ton franc et direct, comme un grand frère exigeant mais bienveillant. Jamais méchant ni moqueur."
        }
    }

    static var current: AssistantTone {
        UserDefaults.standard.string(forKey: SettingsKey.assistantTone).flatMap(AssistantTone.init(rawValue:)) ?? .gentle
    }
}

/// Rêves proposés en un toucher au premier lancement.
struct DreamOption: Identifiable, Equatable, Sendable {
    let name: String
    let symbol: String
    var id: String { name }

    static let all: [DreamOption] = [
        DreamOption(name: "Ouvrir mon commerce", symbol: "storefront"),
        DreamOption(name: "Construire ma maison", symbol: "house"),
        DreamOption(name: "Acheter une voiture", symbol: "car"),
        DreamOption(name: "Aider ma famille", symbol: "figure.2.and.child.holdinghands"),
        DreamOption(name: "Reprendre mes études", symbol: "graduationcap"),
        DreamOption(name: "Voyager", symbol: "airplane"),
        DreamOption(name: "Être libre de mes dettes", symbol: "link"),
    ]

    /// Icône pour un rêve saisi librement.
    static func symbol(for name: String) -> String {
        all.first { $0.name == name }?.symbol ?? "star"
    }
}

/// Délai souhaité pour réaliser le rêve.
enum DreamHorizon: Int, CaseIterable, Identifiable, Sendable {
    case oneYear = 1, twoYears = 2, threeYears = 3, fiveYears = 5, tenYears = 10

    var id: Self { self }
    var label: String { rawValue == 1 ? "1 an" : "\(rawValue) ans" }
    var months: Int { rawValue * 12 }

    func targetDate(from now: Date = .now, calendar: Calendar = .rise) -> Date {
        calendar.date(byAdding: .month, value: months, to: calendar.startOfMonth(for: now)) ?? now
    }
}

/// Calculs du plan de vie. RISE fait toujours les calculs lui-même : le modèle d'IA ne fait que reformuler.
enum LifePlan {
    /// Somme à mettre de côté chaque mois, arrondie à l'unité supérieure.
    static func monthlyTarget(cost: Int64, saved: Int64 = 0, months: Int) -> Int64 {
        let remaining = max(cost - saved, 0)
        guard months > 0, remaining > 0 else { return 0 }
        let (quotient, rest) = remaining.quotientAndRemainder(dividingBy: Int64(months))
        return rest > 0 ? quotient + 1 : quotient
    }

    /// Part du revenu mensuel que représente l'effort d'épargne (0,25 = 25 %).
    static func shareOfIncome(monthly: Int64, income: Int64) -> Double? {
        guard income > 0, monthly > 0 else { return nil }
        return Double(monthly) / Double(income)
    }

    /// Effort jugé ambitieux au-delà de 40 % du revenu.
    static let ambitiousShare = 0.4
}

/// Activité de la personne, demandée au premier lancement.
enum Occupation: String, CaseIterable, Identifiable, Sendable {
    case salaried, selfEmployed, student, jobSeeker, other

    var id: Self { self }

    var label: String {
        switch self {
        case .salaried: "Salarié(e)"
        case .selfEmployed: "À mon compte / commerçant(e)"
        case .student: "Étudiant(e)"
        case .jobSeeker: "En recherche d'emploi"
        case .other: "Autre"
        }
    }

    var symbol: String {
        switch self {
        case .salaried: "briefcase"
        case .selfEmployed: "storefront"
        case .student: "graduationcap"
        case .jobSeeker: "magnifyingglass"
        case .other: "person"
        }
    }

    /// Seules les personnes salariées ont une date de paie fixe à donner.
    var hasPayday: Bool { self == .salaried }

    static var current: Occupation? {
        UserDefaults.standard.string(forKey: SettingsKey.occupation).flatMap(Occupation.init(rawValue:))
    }
}

/// Jour de paie : jour du mois (1 à 31), 0 si aucun jour fixe.
/// Les jours 29 à 31 tombent le dernier jour des mois plus courts.
enum Payday {
    static let choices = Array(1...31)

    static func label(_ day: Int) -> String {
        switch day {
        case 0: "Pas de jour fixe"
        case 1: "Le 1er du mois"
        case 31: "Le dernier jour du mois"
        default: "Le \(day) du mois"
        }
    }

    /// Date de paie du mois qui contient `date` (le jour est ramené au dernier jour du mois si besoin).
    static func date(day: Int, inMonthOf date: Date, calendar: Calendar = .rise) -> Date? {
        guard (1...31).contains(day) else { return nil }
        let start = calendar.startOfMonth(for: date)
        let length = calendar.range(of: .day, in: .month, for: start)?.count ?? 28
        return calendar.date(byAdding: .day, value: min(day, length) - 1, to: start)
    }

    /// Jour de paie le plus récent, si on est le jour même ou dans les deux jours qui suivent.
    /// C'est la période où RISE affiche « Tiens bon » sur l'Accueil.
    static func currentWindowStart(day: Int, now: Date = .now, calendar: Calendar = .rise) -> Date? {
        let today = calendar.startOfDay(for: now)
        let previousMonth = calendar.date(byAdding: .month, value: -1, to: today) ?? today
        let candidates = [date(day: day, inMonthOf: today, calendar: calendar), date(day: day, inMonthOf: previousMonth, calendar: calendar)]
        for candidate in candidates.compactMap({ $0 }) where candidate <= today {
            let days = calendar.dateComponents([.day], from: candidate, to: today).day ?? 99
            if days <= 2 { return candidate }
        }
        return nil
    }

    /// Clé du jour de paie (« 2026-12-25 »), pour se souvenir que la carte a été traitée.
    static func key(for date: Date, calendar: Calendar = .rise) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// Jour du mois utilisé par la notification : iOS répète une date fixe, donc 28 au plus pour tomber chaque mois.
    static func notificationDay(_ day: Int) -> Int { min(day, 28) }
}

/// Dépense prévue chaque mois, saisie au premier lancement.
struct PlannedExpense: Identifiable, Equatable, Sendable {
    var id = UUID()
    var name: String
    var symbol: String
    /// Montant mensuel, en unités mineures de la devise.
    var amount: Int64 = 0
    var isCustom = false

    /// Lignes proposées d'office : la personne remplit seulement celles qui la concernent.
    static let suggestions: [PlannedExpense] = [
        PlannedExpense(name: "Alimentation", symbol: "cart"),
        PlannedExpense(name: "Transport et carburant", symbol: "fuelpump"),
        PlannedExpense(name: "Électricité", symbol: "bolt"),
        PlannedExpense(name: "Eau", symbol: "drop"),
        PlannedExpense(name: "Internet et télécoms", symbol: "wifi"),
        PlannedExpense(name: "Santé et pharmacie", symbol: "cross.case"),
        PlannedExpense(name: PlannedExpense.familyCategory, symbol: "figure.2.and.child.holdinghands"),
        PlannedExpense(name: "Loisirs", symbol: "gamecontroller"),
        PlannedExpense(name: "Imprévus", symbol: "exclamationmark.triangle"),
    ]

    static let familyCategory = "Aide à la famille"
}

/// Plan du mois décidé à l'inscription : loyer, dépenses prévues, et ce qui reste.
struct MonthlyPlan: Equatable, Sendable {
    /// Loyer mensuel (unités mineures), 0 si pas de loyer.
    var rent: Int64 = 0
    /// Loyer payé en une fois pour l'année : RISE le met alors en réserve chaque mois.
    var rentPaidYearly = false
    var expenses: [PlannedExpense] = []

    var filledExpenses: [PlannedExpense] { expenses.filter { $0.amount > 0 } }

    /// Total prévu chaque mois, loyer compris (mis en réserve ou payé).
    var monthlyTotal: Int64 { rent + filledExpenses.reduce(0) { $0 + $1.amount } }

    /// Ce qui reste du revenu une fois les dépenses prévues payées (négatif si le plan dépasse le revenu).
    func remaining(income: Int64) -> Int64? {
        income > 0 ? income - monthlyTotal : nil
    }

    var isEmpty: Bool { rent == 0 && filledExpenses.isEmpty }

    /// Une part du diagramme : une dépense prévue, le loyer, ou ce qui reste du revenu.
    struct Slice: Identifiable, Equatable, Sendable {
        var id: String { name }
        var name: String
        var color: CategoryColorToken
        var amount: Int64
    }

    /// Parts du diagramme des dépenses prévues. « Il reste » est ajouté quand le revenu est connu et le couvre.
    func slices(income: Int64) -> [Slice] {
        var result: [Slice] = []
        if rent > 0 { result.append(Slice(name: rentPaidYearly ? "Loyer (réserve)" : "Loyer", color: .gold, amount: rent)) }
        for expense in filledExpenses {
            let name = expense.name.isEmpty ? "Autre dépense" : expense.name
            // Deux lignes du même nom sont regroupées.
            if let index = result.firstIndex(where: { $0.name == name }) {
                result[index].amount += expense.amount
            } else {
                result.append(Slice(name: name, color: Self.color(for: name), amount: expense.amount))
            }
        }
        if let left = remaining(income: income), left > 0 {
            result.append(Slice(name: "Il reste", color: .emerald, amount: left))
        }
        return result
    }

    /// Couleur de la catégorie correspondante, sinon gris.
    static func color(for name: String) -> CategoryColorToken {
        if name == PlannedExpense.familyCategory { return .coral }
        return SeedDataService.expenseCategories.first { $0.name == name }?.color ?? .slate
    }
}

/// Phrases de RISE, selon le ton choisi.
enum AssistantVoice {
    static let intro = "Salut, je suis RISE, ton partenaire financier. Je suis là pour t'aider à réaliser ce qui compte vraiment pour toi."
    static let dreamQuestion = "Dis-moi : qu'est-ce que tu veux accomplir le plus dans ta vie ?"
    static let costQuestion = "Combien coûte ce rêve, à peu près ? Et pour quand le veux-tu ? Une estimation suffit."
    static let photoQuestion = "Ajoute une photo de ton rêve : je te la montrerai chaque fois qu'une envie de dépenser arrivera."
    static let incomeQuestion = "Combien gagnes-tu par mois, à peu près ? Ça reste uniquement sur ton iPhone."
    static let jobQuestion = "Qu'est-ce que tu fais dans la vie ?"
    static let paydayQuestion = "Quel jour tombe ta paie ? Ce jour-là, je serai là pour t'aider à tenir bon et à mettre de côté d'abord."
    static let expensesQuestion = "Dernière étape importante : listons tes dépenses prévues chaque mois. Loyer, nourriture, transport… Remplis seulement ce qui te concerne, une fois pour toutes."
    static let habitQuestion = "Y a-t-il une habitude qui te coûte de l'argent ? Paris, alcool, tabac, achats… Ici, pas de jugement."
    static let nameQuestion = "Pour commencer, comment tu t'appelles ?"
    static let toneQuestion = "Dernière chose : comment veux-tu que je te parle ?"

    static func nameReaction(_ name: String, tone: AssistantTone) -> String {
        let who = name.isEmpty ? "" : ", \(name)"
        return switch tone {
        case .gentle: "Enchanté\(who). Maintenant, dis-moi : qu'est-ce que tu veux accomplir le plus dans ta vie ?"
        case .direct: "Ok\(who). Parlons de ce qui compte : qu'est-ce que tu veux accomplir le plus dans ta vie ?"
        }
    }

    /// Message « Tiens bon » du jour de paie.
    static func payday(name: String, tone: AssistantTone) -> String {
        let who = name.isEmpty ? "" : ", \(name)"
        return switch tone {
        case .gentle: "C'est jour de paie\(who). Tiens bon aujourd'hui : ton rêve passe en premier, avant toute envie."
        case .direct: "Jour de paie\(who). C'est aujourd'hui que tout se joue : pas de pari, pas d'achat sur un coup de tête. Ton rêve d'abord."
        }
    }

    /// Bilan des dépenses prévues. Tous les montants viennent de MonthlyPlan.
    static func expensesSummary(_ plan: MonthlyPlan, income: Int64, tone: AssistantTone, currency: Currency) -> String {
        guard !plan.isEmpty else {
            return "Pas de souci, tu pourras ajouter tes dépenses prévues plus tard dans Argent > Budgets."
        }
        var text = "Tu prévois \(MoneyFormatter.string(plan.monthlyTotal, currency: currency)) de dépenses par mois"
        if plan.rent > 0 && plan.rentPaidYearly {
            text += ", dont \(MoneyFormatter.string(plan.rent, currency: currency)) mis en réserve pour le loyer annuel"
        }
        text += "."
        if let remaining = plan.remaining(income: income) {
            if remaining >= 0 {
                text += " Il te reste \(MoneyFormatter.string(remaining, currency: currency)) pour ton rêve et le reste."
            } else {
                text += tone == .direct
                    ? " Attention : ça dépasse ton revenu de \(MoneyFormatter.string(-remaining, currency: currency)). Il faudra couper quelque part."
                    : " Ça dépasse ton revenu de \(MoneyFormatter.string(-remaining, currency: currency)) : on regardera ensemble où alléger."
            }
        }
        return text
    }

    static func dreamReaction(_ dream: String, tone: AssistantTone) -> String {
        switch tone {
        case .gentle: "« \(dream) » : c'est un beau projet. On va le construire ensemble, étape par étape."
        case .direct: "« \(dream) ». Très bien. Maintenant on s'organise pour que ça arrive vraiment."
        }
    }

    static func greeting(name: String, tone: AssistantTone) -> String {
        let who = name.isEmpty ? "" : ", \(name)"
        return switch tone {
        case .gentle: "Merci\(who). Je serai là chaque fois que tu en auras besoin."
        case .direct: "Ok\(who). On va bosser ensemble, et je ne te lâcherai pas."
        }
    }

    /// Plan présenté à la fin de la conversation. Tous les montants viennent de LifePlan.
    static func plan(dream: String, cost: Int64, horizon: DreamHorizon, income: Int64, tone: AssistantTone, currency: Currency, now: Date = .now) -> String {
        let monthly = LifePlan.monthlyTarget(cost: cost, months: horizon.months)
        let date = horizon.targetDate(from: now).formatted(.dateTime.month(.wide).year().locale(Locale(identifier: "fr_FR")))
        var text = "Ton plan : pour « \(dream) » (\(MoneyFormatter.string(cost, currency: currency))) d'ici \(date), mets de côté \(MoneyFormatter.string(monthly, currency: currency)) par mois."
        if let share = LifePlan.shareOfIncome(monthly: monthly, income: income) {
            let percent = Int((share * 100).rounded())
            text += " C'est \(percent) % de ton revenu."
            if share > LifePlan.ambitiousShare {
                text += tone == .direct
                    ? " C'est beaucoup : il faudra couper des dépenses, ou repousser un peu la date. À toi de choisir."
                    : " C'est ambitieux : on pourra ajuster la date ensemble si besoin."
            } else {
                text += tone == .direct ? " C'est faisable. Pas d'excuse." : " C'est tout à fait faisable."
            }
        }
        return text
    }

    /// Phrase de RISE sur l'Accueil, selon la progression vers le rêve.
    static func homeLine(progress: Double, tone: AssistantTone) -> String {
        switch (progress, tone) {
        case (..<0.01, .gentle): "Chaque somme mise de côté compte. On commence quand tu veux."
        case (..<0.01, .direct): "Ton rêve ne va pas se payer tout seul. Premier versement ce mois-ci ?"
        case (..<0.5, .gentle): "Tu avances. Continue comme ça, je suis fier de toi."
        case (..<0.5, .direct): "Bon début. Garde le rythme, ne lâche rien."
        case (..<1, .gentle): "Plus de la moitié du chemin ! Ton rêve se rapproche."
        case (..<1, .direct): "Plus de la moitié. C'est maintenant qu'il ne faut pas craquer."
        case (_, .gentle): "Tu l'as fait. Ton rêve est financé, bravo !"
        case (_, .direct): "Objectif atteint. Respect."
        }
    }
}

/// Accès au modèle d'Apple intégré à l'iPhone, pour des réponses courtes et personnalisées.
/// Renvoie `nil` si le modèle n'est pas disponible : l'app garde alors sa phrase prévue.
enum AssistantModel {
    static var isAvailable: Bool {
        if case .available = AICoachAvailability.current { return true }
        return false
    }

    static func shortReply(to prompt: String, tone: AssistantTone) async -> String? {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), isAvailable {
            let instructions = """
            Tu es RISE, un partenaire financier et un coach bienveillant dans une application iPhone de finances personnelles et de bien-être. Tu peux parler des habitudes qui coûtent (paris, alcool, achats, alimentation…). \(tone.instruction)
            Réponds en français, en tutoyant, en une ou deux phrases courtes. N'invente aucun chiffre et ne donne aucun montant.
            """
            let session = LanguageModelSession(model: SystemLanguageModel(guardrails: .permissiveContentTransformations), instructions: instructions)
            guard let response = try? await session.respond(to: prompt) else { return nil }
            let text = response.content.trimmingCharacters(in: .whitespacesAndNewlines)
            return text.isEmpty ? nil : text
        }
        #endif
        return nil
    }
}
