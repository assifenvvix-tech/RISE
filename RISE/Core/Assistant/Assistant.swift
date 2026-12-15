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

/// Phrases de RISE, selon le ton choisi.
enum AssistantVoice {
    static let intro = "Salut, je suis RISE, ton partenaire financier. Je suis là pour t'aider à réaliser ce qui compte vraiment pour toi."
    static let dreamQuestion = "Dis-moi : qu'est-ce que tu veux accomplir le plus dans ta vie ?"
    static let costQuestion = "Combien coûte ce rêve, à peu près ? Et pour quand le veux-tu ? Une estimation suffit."
    static let photoQuestion = "Ajoute une photo de ton rêve : je te la montrerai chaque fois qu'une envie de dépenser arrivera."
    static let incomeQuestion = "Combien gagnes-tu par mois, à peu près ? Ça reste uniquement sur ton iPhone."
    static let budgetQuestion = "Je te prépare un budget de départ ? Tu pourras tout ajuster ensuite."
    static let habitQuestion = "Y a-t-il une habitude qui te coûte de l'argent ? Paris, alcool, tabac, achats… Ici, pas de jugement."
    static let nameQuestion = "Et toi, comment tu t'appelles ?"
    static let toneQuestion = "Dernière chose : comment veux-tu que je te parle ?"

    static func dreamReaction(_ dream: String, tone: AssistantTone) -> String {
        switch tone {
        case .gentle: "« \(dream) » : c'est un beau projet. On va le construire ensemble, étape par étape."
        case .direct: "« \(dream) ». Très bien. Maintenant on s'organise pour que ça arrive vraiment."
        }
    }

    static func greeting(name: String, tone: AssistantTone) -> String {
        let who = name.isEmpty ? "" : ", \(name)"
        return switch tone {
        case .gentle: "Enchanté\(who). Je serai là chaque fois que tu en auras besoin."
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
            Tu es RISE, un partenaire financier dans une application iPhone. \(tone.instruction)
            Réponds en français, en tutoyant, en une ou deux phrases courtes. N'invente aucun chiffre et ne donne aucun montant.
            """
            let session = LanguageModelSession(instructions: instructions)
            guard let response = try? await session.respond(to: prompt) else { return nil }
            let text = response.content.trimmingCharacters(in: .whitespacesAndNewlines)
            return text.isEmpty ? nil : text
        }
        #endif
        return nil
    }
}
