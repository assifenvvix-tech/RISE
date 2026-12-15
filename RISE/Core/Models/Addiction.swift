import Foundation

/// Addictions suivies par Recovery. Chaque type a son vocabulaire, pour que l'app parle juste.
enum AddictionKind: String, CaseIterable, Codable, Sendable, Identifiable {
    case sportsBetting, gambling, alcohol, tobacco, shopping, gaming, drugs, other

    var id: Self { self }

    var label: String {
        switch self {
        case .sportsBetting: "Paris sportifs"
        case .gambling: "Jeux d'argent"
        case .alcohol: "Alcool"
        case .tobacco: "Tabac et vape"
        case .shopping: "Achats compulsifs"
        case .gaming: "Jeux vidéo et achats intégrés"
        case .drugs: "Cannabis et autres drogues"
        case .other: "Autre"
        }
    }

    /// Précision affichée sous le nom dans le questionnaire.
    var detail: String {
        switch self {
        case .sportsBetting: "Football, basket, paris en ligne ou en kiosque"
        case .gambling: "Casino en ligne, loterie, PMU, cartes"
        case .alcohol: "Bière, vin, spiritueux"
        case .tobacco: "Cigarettes, chicha, cigarette électronique"
        case .shopping: "Achats impulsifs, en ligne ou en boutique"
        case .gaming: "Temps de jeu, achats dans les jeux"
        case .drugs: "Cannabis, autres substances"
        case .other: "Une autre habitude qui te coûte"
        }
    }

    var symbol: String {
        switch self {
        case .sportsBetting: "sportscourt"
        case .gambling: "dice"
        case .alcohol: "wineglass"
        case .tobacco: "smoke"
        case .shopping: "bag"
        case .gaming: "gamecontroller"
        case .drugs: "leaf"
        case .other: "circle.dashed"
        }
    }

    var color: CategoryColorToken {
        switch self {
        case .sportsBetting: .indigo
        case .gambling: .plum
        case .alcohol: .amber
        case .tobacco: .slate
        case .shopping: .pink
        case .gaming: .sky
        case .drugs: .teal
        case .other: .coral
        }
    }

    /// Nom de la catégorie de dépenses associée.
    var categoryName: String {
        switch self {
        case .sportsBetting: "Paris sportifs"
        case .gambling: "Jeux d'argent"
        case .alcohol: "Alcool"
        case .tobacco: "Tabac"
        case .shopping: "Achats impulsifs"
        case .gaming: "Jeux vidéo"
        case .drugs: "Substances"
        case .other: "Habitude à réduire"
        }
    }

    /// « Envie de parier », « Envie de boire »…
    var urgeTitle: String {
        switch self {
        case .sportsBetting: "Envie de parier"
        case .gambling, .gaming: "Envie de jouer"
        case .alcohol: "Envie de boire"
        case .tobacco: "Envie de fumer"
        case .shopping: "Envie d'acheter"
        case .drugs: "Envie de consommer"
        case .other: "Envie de craquer"
        }
    }

    /// Bouton principal de Recovery : « J'ai envie de parier ».
    var urgeButton: String { "J'ai " + urgeTitle.prefix(1).lowercased() + urgeTitle.dropFirst() }

    /// Issue quand l'envie l'a emporté : « J'ai parié ».
    var gaveInLabel: String {
        switch self {
        case .sportsBetting: "J'ai parié"
        case .gambling, .gaming: "J'ai joué"
        case .alcohol: "J'ai bu"
        case .tobacco: "J'ai fumé"
        case .shopping: "J'ai acheté"
        case .drugs: "J'ai consommé"
        case .other: "J'ai craqué"
        }
    }

    /// Compteur : « Sans pari », « Sans alcool »…
    var withoutLabel: String {
        switch self {
        case .sportsBetting: "Sans pari"
        case .gambling: "Sans jeu d'argent"
        case .alcohol: "Sans alcool"
        case .tobacco: "Sans tabac"
        case .shopping: "Sans achat impulsif"
        case .gaming: "Sans excès de jeu"
        case .drugs: "Sans consommer"
        case .other: "Sans craquer"
        }
    }

    /// Nom d'une dépense : « mise », « dépense »…
    var spendingNoun: String {
        switch self {
        case .sportsBetting, .gambling: "Mises"
        default: "Dépenses"
        }
    }

    /// Aide pour la question « combien dépenses-tu ? ».
    var spendingHint: String {
        switch self {
        case .sportsBetting: "Toutes tes mises additionnées"
        case .gambling: "Tickets, parties et recharges additionnés"
        case .alcohol: "Verres, bouteilles, sorties"
        case .tobacco: "Paquets, recharges, chicha"
        case .shopping: "Achats que tu regrettes ou n'avais pas prévus"
        case .gaming: "Achats dans les jeux, abonnements"
        case .drugs: "Tout ce que tu y consacres"
        case .other: "Tout ce que tu y consacres"
        }
    }

    /// Arrêter brutalement peut être dangereux après une forte consommation (sevrage) : avis médical conseillé.
    var needsMedicalAdvice: Bool { self == .alcohol || self == .drugs }

    /// Le guide « Temps d'écran » aide surtout pour ce qui passe par des apps ou des sites.
    var hasScreenTimeGuide: Bool { [.sportsBetting, .gambling, .shopping, .gaming].contains(self) }
}

/// Fréquence de l'habitude (question 1).
enum UsageFrequency: String, CaseIterable, Codable, Sendable, Identifiable {
    case daily, severalPerWeek, weekly, lessOften
    var id: Self { self }

    var label: String {
        switch self {
        case .daily: "Tous les jours"
        case .severalPerWeek: "Plusieurs fois par semaine"
        case .weekly: "Une fois par semaine"
        case .lessOften: "Moins souvent"
        }
    }

    /// Nombre moyen d'occasions par an retenu pour les estimations.
    var timesPerYear: Int64 {
        switch self {
        case .daily: 365
        case .severalPerWeek: 182   // environ 3,5 fois par semaine
        case .weekly: 52
        case .lessOften: 24         // environ 2 fois par mois
        }
    }
}

/// Période du montant dépensé (question 3 : « combien par jour ou par semaine ? »).
enum SpendingPeriod: String, CaseIterable, Codable, Sendable, Identifiable {
    case day, week
    var id: Self { self }

    var label: String {
        switch self {
        case .day: "par jour"
        case .week: "par semaine"
        }
    }

    /// Nombre de périodes par an.
    var perYear: Int64 {
        switch self {
        case .day: 365
        case .week: 52
        }
    }
}

/// Ancienneté de l'habitude (question 2).
enum UsageDuration: String, CaseIterable, Codable, Sendable, Identifiable {
    case underSixMonths, sixToTwelveMonths, oneToThreeYears, threeToFiveYears, overFiveYears
    var id: Self { self }

    var label: String {
        switch self {
        case .underSixMonths: "Moins de 6 mois"
        case .sixToTwelveMonths: "6 mois à 1 an"
        case .oneToThreeYears: "1 à 3 ans"
        case .threeToFiveYears: "3 à 5 ans"
        case .overFiveYears: "Plus de 5 ans"
        }
    }

    /// Durée retenue (milieu de la tranche ; 6 ans pour « plus de 5 ans »), en mois.
    var months: Int64 {
        switch self {
        case .underSixMonths: 3
        case .sixToTwelveMonths: 9
        case .oneToThreeYears: 24
        case .threeToFiveYears: 48
        case .overFiveYears: 72
        }
    }
}

/// Estimations du questionnaire rapide, à partir du montant dépensé par jour ou par semaine.
enum AddictionEstimator {
    /// Nombre de jours (ou de semaines) de dépense par an.
    /// « Par jour » compte les jours où l'on dépense : 25 000 par jour, plusieurs fois par semaine,
    /// c'est 182 jours par an et non 365. « Par semaine » ne compte pas plus de semaines qu'il n'y a d'occasions.
    static func periodsPerYear(_ period: SpendingPeriod, frequency: UsageFrequency?) -> Int64 {
        guard let frequency else { return period.perYear }
        return min(period.perYear, frequency.timesPerYear)
    }

    private static func yearly(_ amount: Int64, _ period: SpendingPeriod, _ frequency: UsageFrequency?) -> Int64? {
        guard amount > 0 else { return 0 }
        let (result, overflow) = amount.multipliedReportingOverflow(by: periodsPerYear(period, frequency: frequency))
        return overflow ? nil : result
    }

    /// Coût par an.
    static func yearlyCost(amount: Int64, period: SpendingPeriod, frequency: UsageFrequency? = nil) -> Int64 {
        yearly(amount, period, frequency) ?? .max
    }

    /// Coût moyen par mois (arrondi au supérieur).
    static func monthlyCost(amount: Int64, period: SpendingPeriod, frequency: UsageFrequency? = nil) -> Int64 {
        guard let year = yearly(amount, period, frequency) else { return .max }
        return (year + 11) / 12
    }

    /// Coût moyen par semaine (arrondi au supérieur).
    static func weeklyCost(amount: Int64, period: SpendingPeriod, frequency: UsageFrequency? = nil) -> Int64 {
        guard let year = yearly(amount, period, frequency) else { return .max }
        switch period {
        case .week: return (year + 51) / 52
        case .day:
            let (days, overflow) = year.multipliedReportingOverflow(by: 7)
            return overflow ? .max : (days + 364) / 365
        }
    }

    /// Montant moyen par occasion : coût par an ÷ nombre d'occasions par an.
    /// C'est le montant « gardé » proposé quand une envie est surmontée.
    static func amountPerOccasion(amount: Int64, period: SpendingPeriod, frequency: UsageFrequency) -> Int64 {
        guard let year = yearly(amount, period, frequency) else { return .max }
        return (year + frequency.timesPerYear - 1) / frequency.timesPerYear
    }

    /// Total déjà dépensé depuis le début : coût par an × durée en mois ÷ 12, calculé sans arrondi intermédiaire.
    static func pastSpending(amount: Int64, period: SpendingPeriod, duration: UsageDuration, frequency: UsageFrequency? = nil) -> Int64 {
        guard let year = yearly(amount, period, frequency) else { return .max }
        let (total, overflow) = year.multipliedReportingOverflow(by: duration.months)
        return overflow ? .max : (total + 11) / 12
    }

    /// Limite par semaine proposée pour « réduire » : la moitié du coût actuel.
    static func suggestedWeeklyLimit(amount: Int64, period: SpendingPeriod, frequency: UsageFrequency? = nil) -> Int64 {
        weeklyCost(amount: amount, period: period, frequency: frequency) / 2
    }
}
