import Foundation

/// Conseil personnalisé affiché dans Recovery.
struct CoachTip: Identifiable, Equatable, Sendable {
    enum Kind: String, Sendable { case money, progress, risk, mood, limit, safety, habit }
    var kind: Kind
    var title: String
    var message: String
    var id: String { kind.rawValue + title }

    var symbol: String {
        switch kind {
        case .money: "banknote"
        case .progress: "flag.checkered"
        case .risk: "clock.badge.exclamationmark"
        case .mood: "heart.text.square"
        case .limit: "gauge.with.dots.needle.50percent"
        case .safety: "cross.case"
        case .habit: "lightbulb"
        }
    }
}

/// Ce que le coach sait de la situation (tout est calculé sur l'iPhone).
struct CoachContext: Equatable, Sendable {
    var addiction: AddictionKind
    var name: String
    var mode: RecoveryMode
    var frequency: UsageFrequency?
    var monthlyCost: Int64
    var pastSpending: Int64
    var daysWithout: Int
    var longestStreak: Int
    var nextMilestone: Int
    var urgesTotal: Int
    var urgesOvercome: Int
    var avoidedAmount: Int64
    var weeklyLimit: Int64?
    var spentThisWeek: Int64
    var riskiestSlot: VulnerabilitySlot?
    var frequentMood: Mood?
    var goalName: String?
    var goalRemaining: Int64?
}

/// Coach personnalisé, sans connexion : des règles claires appliquées aux réponses du questionnaire
/// et à l'historique. Disponible sur tous les iPhones.
struct CoachService {
    var calendar: Calendar = .rise

    func tips(for context: CoachContext, currency: Currency) -> [CoachTip] {
        func money(_ amount: Int64) -> String { MoneyFormatter.string(amount, currency: currency) }
        var tips: [CoachTip] = []

        // Sécurité d'abord : sevrage d'alcool ou de drogues.
        if context.addiction.needsMedicalAdvice && context.mode == .stop
            && (context.frequency == .daily || context.frequency == .severalPerWeek) {
            tips.append(CoachTip(
                kind: .safety, title: "Arrêter en sécurité",
                message: "Après une consommation fréquente, arrêter d'un coup peut provoquer un sevrage dangereux (tremblements, sueurs, malaises). Parle-en à un médecin ou un pharmacien avant d'arrêter : réduire progressivement avec un accompagnement est souvent plus sûr."
            ))
        }

        // Argent : ce que l'habitude coûte et ce que l'objectif permet de garder.
        if context.monthlyCost > 0 {
            let kept = context.mode == .reduce ? context.monthlyCost / 2 : context.monthlyCost
            var message = "Cette habitude te coûte environ \(money(context.monthlyCost)) par mois. "
            message += context.mode == .reduce ? "En la réduisant de moitié, tu gardes \(money(kept)) par mois" : "En arrêtant, tu gardes \(money(kept)) par mois"
            if let goal = context.goalName, let remaining = context.goalRemaining, remaining > 0, kept > 0 {
                let months = (remaining + kept - 1) / kept
                message += ", de quoi financer « \(goal) » en \(months) mois."
            } else {
                let (year, overflow) = kept.multipliedReportingOverflow(by: 12)
                message += overflow ? "." : ", soit \(money(year)) sur un an."
            }
            tips.append(CoachTip(kind: .money, title: "Ce que tu peux garder", message: message))
        } else if context.avoidedAmount > 0 {
            tips.append(CoachTip(kind: .money, title: "Ton argent reste à toi", message: "Tu as déjà gardé \(money(context.avoidedAmount)) en surmontant tes envies."))
        }

        // Limite hebdomadaire en mode « réduire ».
        if let limit = context.weeklyLimit, limit > 0 {
            let remaining = limit - context.spentThisWeek
            tips.append(CoachTip(
                kind: .limit, title: "Ta limite de la semaine",
                message: remaining >= 0
                    ? "Il te reste \(money(remaining)) sur \(money(limit)) cette semaine. Décide à l'avance quand tu l'utiliseras, pas sur un coup de tête."
                    : "Tu as dépassé ta limite de \(money(-remaining)). Pas de panique : la semaine prochaine repart à zéro. Note ce qui s'est passé pour mieux l'anticiper."
            ))
        }

        // Progrès.
        let toNext = max(context.nextMilestone - context.daysWithout, 0)
        if context.daysWithout > 0 {
            var message = "\(context.daysWithout) jour\(context.daysWithout > 1 ? "s" : "") \(context.addiction.withoutLabel.lowercased()). Prochain palier dans \(toNext) jour\(toNext > 1 ? "s" : "")."
            if context.longestStreak > context.daysWithout {
                message += " Ton record est de \(context.longestStreak) jours : tu sais que c'est possible."
            }
            tips.append(CoachTip(kind: .progress, title: "Tu avances", message: message))
        } else if context.urgesTotal > 0 || context.longestStreak > 0 {
            tips.append(CoachTip(kind: .progress, title: "Nouveau départ", message: "Le compteur repart aujourd'hui, mais ta meilleure série (\(context.longestStreak) jours) et tes envies surmontées restent acquises. Le premier palier est demain."))
        }

        // Moment à risque.
        if let slot = context.riskiestSlot, slot.count >= 2 {
            let day = RecoveryStatsService(calendar: calendar).weekdayName(slot.weekday)
            tips.append(CoachTip(
                kind: .risk, title: "Ton moment à risque",
                message: "Tes envies arrivent surtout le \(day) \(slot.dayPart.label.lowercased()). Prévois quelque chose à ce moment-là : une sortie, un appel, du sport. Une envie qu'on a anticipée est bien plus facile à laisser passer."
            ))
        }

        // Émotion la plus fréquente.
        if let mood = context.frequentMood {
            tips.append(CoachTip(kind: .mood, title: "Quand tu ressens : \(mood.label.lowercased())", message: Self.moodAdvice(mood, addiction: context.addiction)))
        }

        // Conseil propre à l'addiction.
        tips.append(CoachTip(kind: .habit, title: "Une astuce pour toi", message: Self.habitAdvice(context.addiction, days: context.daysWithout)))
        return tips
    }

    static func moodAdvice(_ mood: Mood, addiction: AddictionKind) -> String {
        switch mood {
        case .stressed: "Le stress pousse à chercher un soulagement rapide. Essaie la respiration guidée de RISE (1 minute) avant toute décision."
        case .bored: "L'ennui est un déclencheur fréquent. Garde une liste de 3 activités rapides prêtes à l'emploi : marcher, appeler quelqu'un, ranger."
        case .lonely: "Quand la solitude pèse, un message à un proche aide plus qu'on ne le croit. Ta personne de confiance est là pour ça."
        case .sad: "La tristesse mérite de l'attention, pas d'être masquée. Parle à quelqu'un, et si elle dure, à un professionnel."
        case .angry: "La colère pousse à agir vite. Laisse passer 10 minutes avant toute décision : bouge, marche, respire."
        case .excited: "L'excitation fait oublier les limites. Fixe-toi une règle claire avant les moments festifs, et dis-la à quelqu'un."
        case .tired: "La fatigue affaiblit la volonté. Repose-toi d'abord : une envie à minuit n'a pas la même force après une nuit de sommeil."
        case .calm: "Tes envies arrivent aussi quand tout va bien : c'est l'habitude qui parle. Change un détail de ta routine à ce moment-là."
        }
    }

    static func habitAdvice(_ addiction: AddictionKind, days: Int) -> String {
        switch addiction {
        case .sportsBetting: "Désinstalle les applis de paris et désactive leurs notifications. Le guide « Bloquer les sites » de RISE t'aide à le faire avec Temps d'écran."
        case .gambling: "Évite de garder de l'argent liquide sur toi les jours à risque, et bloque les sites de jeux avec Temps d'écran."
        case .alcohol: "Remplace le premier verre par une boisson que tu aimes (jus, soda, thé glacé). Prévois ta réponse si on t'en propose un."
        case .tobacco: "L'envie de fumer dure en général moins de 5 minutes. Occupe tes mains et ta bouche : eau, chewing-gum, quelques pas."
        case .shopping: "Attends 48 heures avant tout achat non prévu, et supprime tes cartes enregistrées dans les sites marchands."
        case .gaming: "Fixe une heure de fin avant de commencer à jouer, et retire ton moyen de paiement du compte de jeu."
        case .drugs: "Éloigne-toi des lieux et des personnes associés à la consommation, et parle à un professionnel de santé : l'accompagnement fait la différence."
        case .other: days < 7 ? "Les premiers jours sont les plus durs. Note chaque envie dans RISE : comprendre ce qui la déclenche, c'est déjà reprendre la main." : "Continue à noter tes envies : RISE repère tes moments à risque et adapte ses conseils."
        }
    }
}
