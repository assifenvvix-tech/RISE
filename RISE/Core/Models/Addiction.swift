import Foundation

/// Addictions suivies par Recovery. Chaque type a son vocabulaire, pour que l'app parle juste.
enum AddictionKind: String, CaseIterable, Codable, Sendable, Identifiable {
    case sportsBetting, gambling, alcohol, tobacco, shopping, gaming, drugs, procrastination, eating, other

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
        case .procrastination: "Procrastination"
        case .eating: "Grignotage et régime"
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
        case .procrastination: "Remettre à plus tard ce qui compte"
        case .eating: "Manger la nuit, grignoter, craquer sur le régime"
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
        case .procrastination: "hourglass"
        case .eating: "fork.knife"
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
        case .procrastination: .sky
        case .eating: .emerald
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
        case .procrastination: "Procrastination"
        case .eating: "Grignotage"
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
        case .procrastination: "Envie de remettre à plus tard"
        case .eating: "Envie de manger"
        case .other: "Envie de craquer"
        }
    }

    /// Choix du bouton « L'envie me prend… » : « …de parier », « …de manger ».
    var urgeChoice: String {
        "L'envie me prend " + urgeTitle.dropFirst("Envie ".count)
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
        case .procrastination: "J'ai remis à plus tard"
        case .eating: "J'ai mangé"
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
        case .procrastination: "Sans remettre à plus tard"
        case .eating: "Sans craquer sur le régime"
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
        case .procrastination, .eating: ""
        case .other: "Tout ce que tu y consacres"
        }
    }

    /// Habitudes qui coûtent de l'argent. La procrastination et l'alimentation se suivent en envies tenues,
    /// pas en dépenses : pas de montant au questionnaire, pas de catégorie de dépenses.
    var isFinancial: Bool { self != .procrastination && self != .eating }

    /// Objectifs proposés pour les habitudes sans argent (l'objectif d'argent, c'est le rêve).
    var goalSuggestions: [String] {
        switch self {
        case .eating: ["Retrouver mon énergie", "Mieux dormir", "Perdre du poids", "Prendre soin de ma santé", "Me sentir bien dans mon corps"]
        case .procrastination: ["Finir mon projet", "Réussir mes examens", "Lancer mon activité", "Rendre mes travaux à temps", "Avancer chaque jour"]
        default: []
        }
    }

    /// Question 3 des habitudes sans argent.
    var momentQuestion: String {
        switch self {
        case .eating: "3. À quel moment l'envie de manger te prend-elle le plus ?"
        case .procrastination: "3. À quel moment remets-tu le plus à plus tard ?"
        default: "3. À quel moment l'envie arrive-t-elle le plus ?"
        }
    }

    /// Conséquences concrètes de l'acte, rappelées au moment de l'envie. Factuelles, sans culpabiliser.
    func consequences(at moment: DayPart) -> [String] {
        switch self {
        case .eating:
            var lines: [String] = []
            if moment == .night || moment == .evening {
                lines.append("Manger tard fait travailler la digestion quand le corps devrait se reposer : le sommeil est moins profond.")
                lines.append("Un repas lourd le soir donne souvent des brûlures d'estomac et un réveil fatigué.")
            }
            lines.append("Mal dormir et manger sur un coup d'émotion augmentent les fringales du lendemain, surtout de sucre.")
            lines.append("La faim émotionnelle ne se calme pas en mangeant : l'émotion reste, souvent avec un regret en plus.")
            return lines
        case .procrastination:
            return [
                "Remettre à plus tard soulage quelques minutes, puis le stress revient, plus fort.",
                "La tâche ne disparaît pas : elle s'ajoute à celles de demain, avec moins de temps pour la faire.",
                "Chaque report éloigne ton projet. Cinq minutes maintenant valent mieux qu'une heure parfaite plus tard.",
            ]
        case .sportsBetting, .gambling:
            return ["Les jeux d'argent sont conçus pour que la maison gagne : sur la durée, on perd presque toujours plus qu'on ne gagne.",
                    "Une mise pour « se refaire » est le piège le plus courant : elle creuse la perte."]
        case .alcohol:
            return ["L'alcool coûte deux fois : ton argent ce soir, puis ton sommeil et ton énergie demain."]
        case .tobacco:
            return ["L'envie de fumer passe en quelques minutes. La cigarette, elle, entretient le manque qui la ramènera."]
        case .shopping:
            return ["Un achat d'impulsion fait plaisir quelques heures ; l'argent, lui, manque à ton rêve pour de bon."]
        case .gaming:
            return ["Les jeux sont pensés pour te retenir et te faire racheter. Le temps et l'argent partis ne reviennent pas."]
        case .drugs:
            return ["Ta santé et ta sécurité passent avant tout. Si c'est difficile, parles-en à un médecin ou à une personne de confiance."]
        case .other:
            return ["Cette habitude t'éloigne de ce que tu veux vraiment. Chaque envie surmontée te rend plus fort."]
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
