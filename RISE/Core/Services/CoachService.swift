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
    // Ajouts 1.4 (étape 3) : le profil complet, pour un accompagnement vraiment personnel.
    var userName: String = ""
    var tone: AssistantTone = .gentle
    var level: DependencyLevel = .moderate
    var dreamName: String? = nil
    var dreamRemaining: Int64? = nil
    var payday: Int = 0
    var riskMoment: DayPart? = nil
    var ifThenPlan: String = ""
    var replacements: [String] = []
    var helpfulExercises: [UrgeExercise] = []
    var recentTriggers: [String] = []
    var urgesThisWeek: Int = 0
    var relapsesThisWeek: Int = 0
    var partnerName: String = ""
    var habitGoal: String = ""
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
        case .procrastination: "Prépare ce soir la première petite action de demain, et commence par elle avant d'ouvrir ton téléphone."
        case .eating: "Mange à heures régulières : sauter un repas prépare souvent le grignotage du soir. Garde à portée de main ce qui t'aide (eau, thé, fruit)."
        case .other: days < 7 ? "Les premiers jours sont les plus durs. Note chaque envie dans RISE : comprendre ce qui la déclenche, c'est déjà reprendre la main." : "Continue à noter tes envies : RISE repère tes moments à risque et adapte ses conseils."
        }
    }
}

/// Exercices de la boîte à outils « L'envie me prend ». Tous reposent sur des méthodes reconnues :
/// pleine conscience (surfer sur l'envie, ancrage), thérapies cognitives et comportementales
/// (balance, plan « si… alors… », journal des déclencheurs), activation comportementale (activités, défi physique).
enum UrgeExercise: String, CaseIterable, Identifiable, Sendable {
    case urgeSurfing, breathing, grounding, physicalChallenge, futureLetter, prosCons, replacement, ifThen
    case triggerJournal, callPartner, wait24h, fiveMinutes, splitTask, pomodoro, glassOfWater, wait10, hungerCheck

    var id: Self { self }

    var title: String {
        switch self {
        case .urgeSurfing: "Surfer sur l'envie"
        case .breathing: "Respirer 2 minutes"
        case .grounding: "Ancrage 5-4-3-2-1"
        case .physicalChallenge: "Défi physique"
        case .futureLetter: "Lettre à mon moi futur"
        case .prosCons: "La balance pour et contre"
        case .replacement: "Faire autre chose"
        case .ifThen: "Mon plan « si… alors… »"
        case .triggerJournal: "Noter le déclencheur"
        case .callPartner: "Appeler mon partenaire"
        case .wait24h: "Attendre 24 h"
        case .fiveMinutes: "Juste 5 minutes"
        case .splitTask: "Découper la tâche"
        case .pomodoro: "Pomodoro 25 minutes"
        case .glassOfWater: "Un grand verre d'eau"
        case .wait10: "Attendre 10 minutes"
        case .hungerCheck: "Vraie faim ou faim émotionnelle ?"
        }
    }

    var detail: String {
        switch self {
        case .urgeSurfing: "Une envie monte, atteint un sommet, puis redescend en 15 à 20 minutes. Observe-la sans lui obéir."
        case .breathing: "Inspire 4 secondes, souffle 6 secondes. Le cœur ralentit, l'envie aussi."
        case .grounding: "Reviens dans l'instant avec tes 5 sens : ce que tu vois, touches, entends, sens et goûtes."
        case .physicalChallenge: "Bouge 2 minutes : l'effort fait baisser la tension et l'envie."
        case .futureLetter: "Écris à toi dans un an : ce que tu veux qu'il ait réussi grâce à ce soir."
        case .prosCons: "Pose sur la balance ce que l'envie t'apporte maintenant, et ce qu'elle te coûte ensuite."
        case .replacement: "Choisis une activité de ta liste et fais-la tout de suite."
        case .ifThen: "Relis ce que tu as prévu de faire dans ce cas précis, et applique-le."
        case .triggerJournal: "Note ce qui a déclenché l'envie : comprendre, c'est déjà reprendre la main."
        case .callPartner: "Une voix amie fait souvent tomber l'envie en quelques minutes."
        case .wait24h: "Parle de la dépense avec RISE et décide demain, à tête reposée."
        case .fiveMinutes: "Commence la tâche pendant 5 minutes seulement. Le plus dur, c'est de démarrer."
        case .splitTask: "Coupe ta tâche en 3 petits morceaux, et fais le premier."
        case .pomodoro: "25 minutes de travail sans téléphone, puis 5 minutes de pause."
        case .glassOfWater: "La soif se fait souvent passer pour de la faim. Bois, puis attends 2 minutes."
        case .wait10: "Attends 10 minutes en faisant autre chose : si c'est une envie, elle baisse."
        case .hungerCheck: "4 questions pour savoir si ton corps a faim, ou si c'est une émotion."
        }
    }

    var symbol: String {
        switch self {
        case .urgeSurfing: "water.waves"
        case .breathing: "wind"
        case .grounding: "hand.raised.fingers.spread"
        case .physicalChallenge: "figure.run"
        case .futureLetter: "envelope.open"
        case .prosCons: "scalemass"
        case .replacement: "sparkles"
        case .ifThen: "arrow.triangle.branch"
        case .triggerJournal: "book.closed"
        case .callPartner: "phone.fill"
        case .wait24h: "clock.arrow.circlepath"
        case .fiveMinutes: "5.circle"
        case .splitTask: "square.split.2x2"
        case .pomodoro: "timer"
        case .glassOfWater: "drop.fill"
        case .wait10: "hourglass"
        case .hungerCheck: "questionmark.circle"
        }
    }

    /// Durée du minuteur, en secondes (nil pour les exercices sans minuteur).
    var timerSeconds: Int? {
        switch self {
        case .urgeSurfing: 15 * 60
        case .breathing, .physicalChallenge, .glassOfWater: 2 * 60
        case .fiveMinutes: 5 * 60
        case .pomodoro: 25 * 60
        case .wait10: 10 * 60
        default: nil
        }
    }

    /// Exercices proposés pour une habitude.
    static func toolbox(for addiction: AddictionKind) -> [UrgeExercise] {
        let common: [UrgeExercise] = [.urgeSurfing, .breathing, .grounding, .physicalChallenge, .replacement, .futureLetter, .prosCons, .ifThen, .triggerJournal, .callPartner]
        switch addiction {
        case .procrastination:
            return [.fiveMinutes, .splitTask, .pomodoro, .ifThen, .futureLetter, .prosCons, .breathing, .physicalChallenge, .triggerJournal, .callPartner]
        case .eating:
            return [.glassOfWater, .hungerCheck, .wait10, .urgeSurfing, .replacement, .breathing, .grounding, .ifThen, .triggerJournal, .futureLetter, .callPartner]
        case .shopping, .sportsBetting, .gambling, .gaming:
            return common + [.wait24h]
        default:
            return common
        }
    }

    /// Activités de remplacement proposées tant que la personne n'a pas fait sa propre liste.
    static func defaultReplacements(for addiction: AddictionKind) -> [String] {
        switch addiction {
        case .eating: ["Boire un thé ou une tisane", "Me brosser les dents", "Sortir marcher 10 minutes", "Appeler quelqu'un", "Prendre une douche", "Aller me coucher"]
        case .procrastination: ["Ranger mon bureau 2 minutes", "Mettre mon téléphone dans une autre pièce", "Écrire la première phrase", "Ouvrir le bon fichier"]
        default: ["Marcher 10 minutes", "Appeler un proche", "Faire quelques pompes", "Écouter de la musique", "Prendre une douche", "Regarder la photo de mon rêve"]
        }
    }
}

/// Choix de l'exercice à proposer en premier. RISE calcule, sans IA : d'abord ce qui a déjà aidé la personne,
/// puis ce qui convient le mieux à l'habitude et au moment (pas de défi physique en pleine nuit, par exemple).
enum ExerciseRecommender {
    struct Past: Equatable, Sendable {
        var exercise: UrgeExercise
        var helped: Int
    }

    static func ordered(for addiction: AddictionKind, at moment: DayPart, history: [Past], level: DependencyLevel? = nil) -> [UrgeExercise] {
        var base = UrgeExercise.toolbox(for: addiction)
        if moment == .night {
            // La nuit : des exercices calmes en premier, le défi physique et le pomodoro en fin de liste.
            let calm: [UrgeExercise] = [.breathing, .grounding, .urgeSurfing]
            base = base.filter { calm.contains($0) } + base.filter { !calm.contains($0) && $0 != .physicalChallenge && $0 != .pomodoro }
                + base.filter { $0 == .physicalChallenge || $0 == .pomodoro }
        }
        if level == .severe, base.contains(.callPartner) {
            // Dépendance forte : la voix d'un proche passe avant tout le reste.
            base = [.callPartner] + base.filter { $0 != .callPartner }
        }
        // Score : +1 quand l'exercice a aidé, -1 quand il n'a pas aidé. Les exercices qui ont aidé passent devant.
        var score: [UrgeExercise: Int] = [:]
        for item in history { score[item.exercise, default: 0] += item.helped }
        let helpful = base.filter { (score[$0] ?? 0) > 0 }.sorted { (score[$0] ?? 0) > (score[$1] ?? 0) }
        let neutral = base.filter { (score[$0] ?? 0) == 0 }
        let unhelpful = base.filter { (score[$0] ?? 0) < 0 }
        return helpful + neutral + unhelpful
    }
}

// MARK: - Niveau de dépendance (1.4, étape 3)

/// Niveau de dépendance d'une habitude, calculé par RISE (sans IA) à partir du questionnaire
/// et de la dernière semaine, puis réévalué chaque semaine. Il décide des outils mis en avant.
enum DependencyLevel: String, CaseIterable, Identifiable, Sendable {
    case light, moderate, severe

    var id: Self { self }

    var label: String {
        switch self {
        case .light: "Légère"
        case .moderate: "Modérée"
        case .severe: "Forte"
        }
    }

    var rank: Int {
        switch self {
        case .light: 0
        case .moderate: 1
        case .severe: 2
        }
    }

    var symbol: String {
        switch self {
        case .light: "gauge.with.dots.needle.0percent"
        case .moderate: "gauge.with.dots.needle.50percent"
        case .severe: "gauge.with.dots.needle.100percent"
        }
    }

    var detail: String {
        switch self {
        case .light: "L'habitude est encore souple. Les exercices et le coach suffisent souvent à reprendre la main."
        case .moderate: "L'habitude revient souvent. RISE ajoute le bilan du soir, le blocage des applis et sites, et ton partenaire de confiance."
        case .severe: "L'habitude pèse lourd. RISE met en avant ton partenaire, le blocage automatique et l'aide d'un professionnel. Tu n'as pas à y arriver seul."
        }
    }

    /// Outils mis en avant à ce niveau (tous restent accessibles).
    var tools: [String] {
        switch self {
        case .light:
            ["Boîte à outils « L'envie me prend »", "Coach RISE", "Journal des envies"]
        case .moderate:
            ["Boîte à outils « L'envie me prend »", "Bilan du soir chaque jour", "Blocage des applis et sites pendant l'envie", "Appel à ton partenaire de confiance"]
        case .severe:
            ["Appel à ton partenaire de confiance en premier", "Blocage automatique des applis et sites", "Bilan du soir chaque jour", "Aide d'un professionnel (médecin, centre d'addictologie)", "Investissement en pause tant que la situation n'est pas stable"]
        }
    }

    /// Consigne pour le coach (modèle d'Apple) selon le niveau.
    var coachInstruction: String {
        switch self {
        case .light: "Dépendance légère : renforce l'autonomie, propose des actions simples."
        case .moderate: "Dépendance modérée : sois plus présent, propose un exercice précis et rappelle le partenaire de confiance."
        case .severe: "Dépendance forte : priorité à la sécurité. Propose d'appeler le partenaire de confiance et encourage avec douceur à consulter un professionnel."
        }
    }
}

/// Données utilisées pour évaluer le niveau (toutes calculées sur l'iPhone).
struct DependencyInput: Equatable, Sendable {
    var addiction: AddictionKind
    var frequency: UsageFrequency?
    var duration: UsageDuration?
    var relapsesLast7Days: Int
    var urgesLast7Days: Int
    var daysWithout: Int
}

/// Évaluation du niveau de dépendance : un score simple et explicable, sans IA.
enum DependencyAssessor {
    /// Fréquence (0 à 3) + ancienneté (0 à 2) + rechutes de la semaine (0 à 2) + envies très fréquentes (0 ou 1)
    /// + sevrage à risque (0 ou 1) − série en cours (0 à 2).
    static func score(_ input: DependencyInput) -> Int {
        var score = 0
        if let frequency = input.frequency {
            switch frequency {
            case .daily: score += 3
            case .severalPerWeek: score += 2
            case .weekly: score += 1
            case .lessOften: break
            }
        } else {
            score += 1
        }
        if let duration = input.duration {
            switch duration {
            case .threeToFiveYears, .overFiveYears: score += 2
            case .oneToThreeYears: score += 1
            case .underSixMonths, .sixToTwelveMonths: break
            }
        }
        switch input.relapsesLast7Days {
        case 0: break
        case 1...2: score += 1
        default: score += 2
        }
        if input.urgesLast7Days >= 7 { score += 1 }
        if input.addiction.needsMedicalAdvice && input.frequency == .daily { score += 1 }
        if input.daysWithout >= 30 { score -= 2 } else if input.daysWithout >= 14 { score -= 1 }
        return max(score, 0)
    }

    static func level(_ input: DependencyInput) -> DependencyLevel {
        switch score(input) {
        case ...2: .light
        case 3...4: .moderate
        default: .severe
        }
    }

    /// Une nouvelle évaluation est due au bout de 7 jours (ou s'il n'y en a jamais eu).
    static func isDue(lastAssessed: Date?, now: Date = .now) -> Bool {
        guard let lastAssessed else { return true }
        return now.timeIntervalSince(lastAssessed) >= 7 * 24 * 3600
    }

    static func input(addiction: AddictionKind, frequency: UsageFrequency?, duration: UsageDuration?,
                      urges: [UrgeValue], bets: [BetValue], daysWithout: Int, now: Date = .now) -> DependencyInput {
        let weekAgo = now.addingTimeInterval(-7 * 24 * 3600)
        let recentUrges = urges.filter { $0.date > weekAgo && $0.date <= now }
        // Une rechute sans argent est une envie « cédée » ; une rechute qui coûte est une dépense de l'habitude.
        let relapses = addiction.isFinancial
            ? bets.filter { $0.date > weekAgo && $0.date <= now }.count
            : recentUrges.filter { $0.outcome == .bet }.count
        return DependencyInput(addiction: addiction, frequency: frequency, duration: duration,
                               relapsesLast7Days: relapses, urgesLast7Days: recentUrges.count, daysWithout: daysWithout)
    }
}

/// Bilan hebdomadaire d'une habitude et ajustement du plan proposé par RISE (calculé, sans IA).
struct WeeklyReview: Equatable, Sendable {
    var level: DependencyLevel
    var previousLevel: DependencyLevel?
    var urges: Int
    var held: Int
    var relapses: Int
    var bestExercise: UrgeExercise?
    /// Nouvelle limite hebdomadaire proposée (mode « réduire »), si la semaine le permet.
    var suggestedWeeklyLimit: Int64?
    var advice: [String]

    var trend: String {
        guard let previousLevel, previousLevel != level else { return "Niveau stable cette semaine." }
        return level.rank < previousLevel.rank
            ? "Ton niveau passe de « \(previousLevel.label.lowercased()) » à « \(level.label.lowercased()) ». Tu reprends la main."
            : "Ton niveau passe de « \(previousLevel.label.lowercased()) » à « \(level.label.lowercased()) ». Ce n'est pas un échec : RISE renforce ton accompagnement."
    }

    static func make(level: DependencyLevel, previous: DependencyLevel?, urges: [UrgeValue], relapses: Int,
                     exercises: [ExerciseRecommender.Past], mode: RecoveryMode, weeklyLimit: Int64, spentThisWeek: Int64,
                     hasPartner: Bool, ifThenPlan: String, now: Date = .now) -> WeeklyReview {
        let weekAgo = now.addingTimeInterval(-7 * 24 * 3600)
        let recent = urges.filter { $0.date > weekAgo && $0.date <= now }
        var score: [UrgeExercise: Int] = [:]
        for item in exercises { score[item.exercise, default: 0] += item.helped }
        let best = score.filter { $0.value > 0 }.max { $0.value == $1.value ? $0.key.rawValue > $1.key.rawValue : $0.value < $1.value }?.key

        var suggested: Int64?
        if mode == .reduce, weeklyLimit > 0, relapses == 0, spentThisWeek < weeklyLimit {
            // Semaine tenue sous la limite : RISE propose de la baisser de 20 %.
            let lower = weeklyLimit * 8 / 10
            if lower > 0 && lower < weeklyLimit { suggested = lower }
        }

        var advice: [String] = []
        if let best { advice.append("« \(best.title) » t'aide le plus : RISE te le propose en premier.") }
        if relapses > 0 && ifThenPlan.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            advice.append("Prépare ton plan « si… alors… » : savoir à l'avance quoi faire réduit les rechutes.")
        }
        if level != .light && !hasPartner {
            advice.append("Ajoute ton partenaire de confiance (Paramètres) : un appel fait souvent tomber l'envie.")
        }
        if level == .severe {
            advice.append("Active le blocage des applis et sites pendant l'envie, et parle à un professionnel de santé.")
        }
        if relapses == 0 && !recent.isEmpty {
            advice.append("Aucune rechute cette semaine malgré \(recent.count) envie\(recent.count > 1 ? "s" : "") : bravo.")
        }
        if advice.isEmpty { advice.append("Continue : note chaque envie, RISE affine ses conseils.") }

        return WeeklyReview(level: level, previousLevel: previous, urges: recent.count,
                            held: recent.filter { $0.outcome == .resisted }.count, relapses: relapses,
                            bestExercise: best, suggestedWeeklyLimit: suggested, advice: advice)
    }
}

// MARK: - Bilan du soir

/// Bilan de la journée, calculé par RISE. Le modèle d'Apple ne fait que le formuler.
struct NightlySummary: Equatable, Sendable {
    var spentToday: Int64
    var urgesHeld: Int
    var relapses: Int
    var keptToday: Int64
    var spendingRenounced: Int
    var streakDays: Int

    var isQuietDay: Bool { urgesHeld == 0 && relapses == 0 && spendingRenounced == 0 }

    /// Faits transmis au modèle (et affichés tels quels).
    func facts(currency: Currency) -> [String] {
        var lines: [String] = []
        lines.append("Dépensé aujourd'hui : \(MoneyFormatter.string(spentToday, currency: currency))")
        if urgesHeld > 0 { lines.append("Envies surmontées : \(urgesHeld)") }
        if relapses > 0 { lines.append("Rechutes : \(relapses)") }
        if spendingRenounced > 0 { lines.append("Dépenses évitées : \(spendingRenounced)") }
        if keptToday > 0 { lines.append("Argent gardé : \(MoneyFormatter.string(keptToday, currency: currency))") }
        if streakDays > 0 { lines.append("Série en cours : \(streakDays) jour\(streakDays > 1 ? "s" : "")") }
        return lines
    }

    /// Phrase de secours quand le modèle n'est pas disponible.
    func fallbackLine(name: String, tone: AssistantTone) -> String {
        let who = name.isEmpty ? "" : ", \(name)"
        if relapses > 0 {
            return tone == .direct
                ? "Journée difficile\(who). On ne lâche pas : demain, ton plan « si… alors… » d'abord."
                : "Journée difficile\(who), et c'est humain. Tes progrès restent, demain est un nouveau jour."
        }
        if urgesHeld > 0 || spendingRenounced > 0 {
            return tone == .direct ? "Tu as tenu bon aujourd'hui\(who). Respect. Même chose demain." : "Tu as tenu bon aujourd'hui\(who). Je suis fier de toi."
        }
        return tone == .direct ? "Journée calme\(who). Prépare demain : un objectif, une action." : "Journée calme\(who). Repose-toi bien, tu avances."
    }

    static func make(entries: [EntryValue], urges: [UrgeValue], spending: [(date: Date, renounced: Bool, amount: Int64)],
                     streakDays: Int, calendar: Calendar = .rise, now: Date = .now) -> NightlySummary {
        let start = calendar.startOfDay(for: now)
        let today: (Date) -> Bool = { $0 >= start && $0 <= now }
        let spent = entries.filter { $0.kind == .expense && today($0.date) }.reduce(Int64(0)) { $0 + $1.amount }
        let todayUrges = urges.filter { today($0.date) }
        let renounced = spending.filter { today($0.date) && $0.renounced }
        let kept = todayUrges.filter { $0.outcome == .resisted }.reduce(Int64(0)) { $0 + $1.avoidedAmount }
            + renounced.reduce(Int64(0)) { $0 + $1.amount }
        return NightlySummary(spentToday: spent, urgesHeld: todayUrges.filter { $0.outcome == .resisted }.count,
                              relapses: todayUrges.filter { $0.outcome == .bet }.count, keptToday: kept,
                              spendingRenounced: renounced.count, streakDays: streakDays)
    }
}
