import Foundation

/// Ce que la personne veut dépenser, compris à partir de sa phrase (écrite ou dictée).
struct SpendingIntent: Equatable, Sendable {
    var label: String
    /// Montant en unités mineures, s'il a été trouvé dans la phrase.
    var amount: Int64?
    /// Habitude repérée dans la phrase (paris, alcool…).
    var addiction: AddictionKind?
}

/// Comprend une phrase comme « je veux sortir ce soir, 25 000 » ou « parier 5k ».
/// Tout se fait sur l'iPhone, sans IA : des règles simples et vérifiables.
enum SpendingIntentParser {
    private static let amountPattern = try! NSRegularExpression(
        pattern: #"(\d{1,3}(?:[ \u00A0\u202F.]\d{3})+|\d+)(?:,(\d{1,2}))?\s*(k\b|mille\b|millions?\b)?"#,
        options: [.caseInsensitive]
    )

    private static let leadingPhrases = [
        "j'ai envie de", "j’ai envie de", "j'ai envie d'", "j’ai envie d’", "je veux", "je voudrais", "j'aimerais", "j’aimerais",
        "envie de", "envie d'", "je vais", "je compte",
    ]
    private static let currencyWords = ["fcfa", "f cfa", "francs", "franc", "cfa", "xof", "euros", "euro", "€", "dollars", "$"]

    /// Mots entiers (et leurs variantes listées) qui signalent une habitude suivie.
    static let keywords: [AddictionKind: [String]] = [
        .sportsBetting: ["pari", "paris sportifs", "parier", "parie", "miser", "mise", "mises", "coupon", "1xbet", "betway", "premier bet", "pmu", "ticket de pari"],
        .gambling: ["casino", "loto", "loterie", "machine à sous", "poker", "grattage", "jeu d'argent", "jeux d'argent"],
        .alcohol: ["bière", "bières", "biere", "bieres", "alcool", "boire", "vin", "whisky", "liqueur", "sodabi"],
        .tobacco: ["cigarette", "cigarettes", "clope", "clopes", "tabac", "chicha", "vape", "paquet de cigarettes"],
        .shopping: ["vêtement", "vêtements", "vetements", "habits", "chaussures", "baskets", "sneakers", "shopping"],
        .gaming: ["jeu vidéo", "jeux vidéo", "fifa", "playstation", "ps5", "skin", "skins", "free fire", "pubg"],
        .drugs: ["drogue", "joint", "beuh", "cannabis"],
    ]

    static func parse(_ text: String, currency: Currency) -> SpendingIntent {
        let lower = text.lowercased()
        let range = NSRange(lower.startIndex..., in: lower)
        var best: (value: Int64, range: Range<String.Index>)?
        for match in amountPattern.matches(in: lower, range: range) {
            guard let whole = Range(match.range, in: lower), let digits = Range(match.range(at: 1), in: lower) else { continue }
            let integer = Int64(lower[digits].filter(\.isNumber)) ?? 0
            var fraction: Int64 = 0
            var fractionDigits = 0
            if let decimals = Range(match.range(at: 2), in: lower) {
                fraction = Int64(lower[decimals]) ?? 0
                fractionDigits = lower[decimals].count
            }
            var multiplier: Int64 = 1
            if let unit = Range(match.range(at: 3), in: lower) {
                multiplier = lower[unit].hasPrefix("million") ? 1_000_000 : 1_000
            }
            // Montant en unités mineures : partie entière et décimales, multipliées par k / mille / million.
            let factor = currency.minorUnitsPerMajor
            let (major, overflow) = integer.multipliedReportingOverflow(by: multiplier)
            guard !overflow, major <= 999_999_999_999 else { continue }
            var minor = major * factor
            if fractionDigits > 0 {
                let scale = Int64(pow(10.0, Double(fractionDigits)))
                minor += fraction * multiplier * factor / scale
            }
            if minor > 0, minor > (best?.value ?? 0) { best = (minor, whole) }
        }

        var label = lower
        if let best { label.removeSubrange(best.range) }
        for word in currencyWords {
            label = label.replacingOccurrences(of: " \(word)", with: " ")
        }
        label = label.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        for phrase in leadingPhrases where label.hasPrefix(phrase) {
            label = String(label.dropFirst(phrase.count))
            break
        }
        label = label
            .replacingOccurrences(of: "  ", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        if label.hasSuffix(" à") || label.hasSuffix(" pour") || label.hasSuffix(" de") {
            label = String(label.split(separator: " ").dropLast().joined(separator: " "))
        }
        let display = label.isEmpty ? "Une dépense" : label.prefix(1).uppercased() + label.dropFirst()

        return SpendingIntent(label: String(display), amount: best?.value, addiction: addiction(in: lower))
    }

    static func addiction(in text: String) -> AddictionKind? {
        let lower = text.lowercased()
        let range = NSRange(lower.startIndex..., in: lower)
        for kind in AddictionKind.allCases {
            for word in keywords[kind] ?? [] {
                let pattern = "\\b" + NSRegularExpression.escapedPattern(for: word) + "\\b"
                if let regex = try? NSRegularExpression(pattern: pattern), regex.firstMatch(in: lower, range: range) != nil {
                    return kind
                }
            }
        }
        return nil
    }
}

/// Ce que changerait la dépense : budget du mois et rêve. RISE calcule, le modèle d'IA ne fait que commenter.
struct SpendingImpact: Equatable, Sendable {
    var amount: Int64
    var remainingBefore: Int64
    var daysLeftInMonth: Int
    var dreamName: String?
    /// Jours d'épargne pour le rêve que représente la somme (au rythme du plan).
    var dreamDays: Int?
    /// Part du rêve que représente la somme (0,01 = 1 %).
    var dreamShare: Double?

    var remainingAfter: Int64 { remainingBefore - amount }
    var exceedsBudget: Bool { remainingAfter < 0 }
}

enum SpendingImpactCalculator {
    static func impact(amount: Int64, remainingBudget: Int64, dream: LifeGoalItem?, now: Date = .now, calendar: Calendar = .rise) -> SpendingImpact {
        let day = calendar.component(.day, from: now)
        let daysInMonth = calendar.range(of: .day, in: .month, for: now)?.count ?? 30
        var impact = SpendingImpact(amount: amount, remainingBefore: remainingBudget, daysLeftInMonth: max(daysInMonth - day + 1, 1))
        guard let dream, dream.target > 0 else { return impact }
        impact.dreamName = dream.name
        impact.dreamShare = Double(amount) / Double(dream.target)
        if let monthly = dream.monthlyNeeded(from: now, calendar: calendar), monthly > 0 {
            // Au rythme du plan, une journée d'épargne vaut monthly / 30.
            let days = (Double(amount) * 30 / Double(monthly)).rounded()
            impact.dreamDays = max(Int(days), amount > 0 ? 1 : 0)
        }
        return impact
    }
}

/// Bilan des victoires du mois : envies de dépenser refusées et envies d'addiction surmontées.
struct VictorySummary: Equatable, Sendable {
    var refusedCount: Int
    var keptAmount: Int64

    var isEmpty: Bool { refusedCount == 0 }
}

enum VictoryBoard {
    static func summary(spending: [(date: Date, amount: Int64, outcome: SpendingUrgeOutcome)], urges: [UrgeValue], month: Date = .now, calendar: Calendar = .rise) -> VictorySummary {
        let refused = spending.filter { $0.outcome == .renounced && calendar.isDate($0.date, equalTo: month, toGranularity: .month) }
        let resisted = urges.filter { $0.outcome == .resisted && calendar.isDate($0.date, equalTo: month, toGranularity: .month) }
        let kept = refused.reduce(Int64(0)) { $0 + $1.amount } + resisted.reduce(Int64(0)) { $0 + $1.avoidedAmount }
        return VictorySummary(refusedCount: refused.count + resisted.count, keptAmount: kept)
    }
}

/// Phrases de RISE pour « J'ai envie de dépenser ».
enum SpendingVoice {
    static let ask = "Dis-moi ce que tu as envie de faire, et combien ça coûte."
    static let askAmount = "Combien ça coûte, à peu près ?"
    static let needOrWant = "C'est un besoin, ou une envie du moment ?"

    static func reflect(isNeed: Bool, tone: AssistantTone) -> String {
        switch (isNeed, tone) {
        case (true, .gentle): "Les besoins, c'est normal. Vérifions juste que ça rentre dans ton budget."
        case (true, .direct): "Ok, c'est un besoin. On vérifie quand même que ton budget suit."
        case (false, .gentle): "Merci d'être honnête. Prends quelques secondes : est-ce que ça te rendra encore heureux demain ?"
        case (false, .direct): "Sois franc avec toi-même : c'est toi qui décides, ou c'est l'envie qui parle ?"
        }
    }

    /// Les chiffres de la dépense, en phrases simples.
    static func impactLines(_ impact: SpendingImpact, currency: Currency) -> [String] {
        func money(_ value: Int64) -> String { MoneyFormatter.string(value, currency: currency) }
        var lines: [String] = []
        if impact.remainingBefore > 0 || impact.exceedsBudget {
            if impact.exceedsBudget {
                lines.append("Ça te ferait dépasser ton budget du mois de \(money(-impact.remainingAfter)).")
            } else {
                let days = impact.daysLeftInMonth
                lines.append("Il te resterait \(money(impact.remainingAfter)) pour \(days) jour\(days > 1 ? "s" : "").")
            }
        }
        if let name = impact.dreamName {
            if let days = impact.dreamDays {
                lines.append("\(money(impact.amount)), c'est \(days) jour\(days > 1 ? "s" : "") d'épargne pour « \(name) ».")
            } else if let share = impact.dreamShare {
                let percent = share * 100
                let text = percent < 1 ? "moins de 1 %" : "\(Int(percent.rounded())) %"
                lines.append("\(money(impact.amount)), c'est \(text) de ton rêve « \(name) ».")
            }
        }
        return lines
    }

    /// Effets négatifs d'une dépense liée à une habitude.
    static func harm(_ addiction: AddictionKind) -> String {
        switch addiction {
        case .sportsBetting, .gambling: "Les jeux d'argent sont conçus pour que la maison gagne : sur la durée, on perd presque toujours plus qu'on ne gagne."
        case .alcohol: "L'alcool coûte deux fois : ton argent ce soir, puis ta santé et ton énergie demain."
        case .tobacco: "Chaque paquet abîme tes poumons et prend de l'argent à ton rêve."
        case .shopping: "Un achat d'impulsion fait plaisir quelques heures ; ton rêve, lui, compte pour toute une vie."
        case .gaming: "Les achats dans les jeux sont pensés pour se répéter sans fin."
        case .drugs: "Ta santé et ta sécurité passent avant tout. Si c'est difficile, parles-en à un médecin ou à une personne de confiance."
        case .procrastination, .eating: addiction.consequences(at: .afternoon).first ?? ""
        case .other: "Cette habitude te coûte déjà cher. Chaque envie surmontée te rend plus fort."
        }
    }

    static func renounced(amount: Int64, tone: AssistantTone, currency: Currency) -> String {
        let money = MoneyFormatter.string(amount, currency: currency)
        return tone == .direct
            ? "Bien joué. \(money) de gardés. C'est comme ça qu'on construit un rêve."
            : "Bravo ! \(money) restent à toi, et ton rêve se rapproche."
    }

    static let waiting = "D'accord. Je te relance demain à la même heure. La plupart des envies disparaissent d'elles-mêmes."
    static let spent = "C'est noté. Profite bien, sans regret."
}
