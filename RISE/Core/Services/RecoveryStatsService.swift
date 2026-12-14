import Foundation

/// Vue « valeur » d'une envie de parier.
struct UrgeValue: Equatable, Sendable {
    var date: Date
    var intensity: Int
    var mood: Mood
    var outcome: UrgeOutcome
    var avoidedAmount: Int64
    var alternative: String
}

extension UrgeLog {
    var value: UrgeValue {
        UrgeValue(date: date, intensity: intensity, mood: mood, outcome: outcome, avoidedAmount: avoidedAmount, alternative: alternative)
    }
}

/// Mise de pari (dépense de la catégorie « Paris sportifs »).
struct BetValue: Equatable, Sendable {
    var date: Date
    var amount: Int64
}

/// Créneau de vulnérabilité : jour de la semaine × moment de la journée.
struct VulnerabilitySlot: Identifiable, Equatable, Sendable {
    /// 1 = dimanche … 7 = samedi (convention de Calendar).
    var weekday: Int
    var dayPart: DayPart
    var count: Int
    var id: String { "\(weekday)-\(dayPart.rawValue)" }
}

/// Moment de la journée.
enum DayPart: String, CaseIterable, Sendable, Identifiable {
    case morning, afternoon, evening, night

    var id: Self { self }

    var label: String {
        switch self {
        case .morning: "Matin"
        case .afternoon: "Après-midi"
        case .evening: "Soir"
        case .night: "Nuit"
        }
    }

    init(hour: Int) {
        switch hour {
        case 6..<12: self = .morning
        case 12..<18: self = .afternoon
        case 18..<23: self = .evening
        default: self = .night
        }
    }
}

/// Statistiques du parcours Recovery. Ton bienveillant : une rechute remet le compteur à zéro,
/// mais ne supprime jamais les progrès (envies surmontées, argent gardé, plus longue série).
struct RecoveryStatsService: Sendable {
    var calendar: Calendar = .rise

    /// Nombre de jours entiers sans pari depuis le dernier pari, ou depuis `start` s'il n'y en a aucun.
    func daysWithoutBet(bets: [BetValue], start: Date, now: Date = .now) -> Int {
        let reference = bets.map(\.date).filter { $0 <= now }.max() ?? start
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: reference), to: calendar.startOfDay(for: now)).day ?? 0
        return max(days, 0)
    }

    /// Plus longue série de jours sans pari (série en cours comprise).
    func longestStreak(bets: [BetValue], start: Date, now: Date = .now) -> Int {
        func dayCount(_ from: Date, _ to: Date) -> Int {
            calendar.dateComponents([.day], from: calendar.startOfDay(for: from), to: calendar.startOfDay(for: to)).day ?? 0
        }
        let betDays = Set(bets.map(\.date).filter { $0 <= now }.map { calendar.startOfDay(for: $0) }).sorted()
        guard let first = betDays.first, let last = betDays.last else {
            return max(dayCount(start, now), 0)
        }
        var best = max(dayCount(start, first), 0)
        for (previous, next) in zip(betDays, betDays.dropFirst()) {
            best = max(best, dayCount(previous, next) - 1)
        }
        return max(best, dayCount(last, now))
    }

    func summary(bets: [BetValue], urges: [UrgeValue], start: Date, now: Date = .now) -> RecoverySummary {
        let thisMonth = calendar.dateInterval(of: .month, for: now)
        let lastMonthDate = calendar.date(byAdding: .month, value: -1, to: now) ?? now
        let lastMonth = calendar.dateInterval(of: .month, for: lastMonthDate)
        func total(in interval: DateInterval?) -> Int64 {
            guard let interval else { return 0 }
            return bets.filter { $0.date >= interval.start && $0.date < interval.end }.reduce(0) { $0 + $1.amount }
        }
        let resisted = urges.filter { $0.outcome == .resisted }
        return RecoverySummary(
            daysWithoutBet: daysWithoutBet(bets: bets, start: start, now: now),
            urgesOvercome: resisted.count,
            avoidedAmount: resisted.reduce(0) { $0 + $1.avoidedAmount },
            betSpendingThisMonth: total(in: thisMonth),
            betSpendingLastMonth: total(in: lastMonth)
        )
    }

    /// Total des mises de la semaine en cours.
    func betsThisWeek(_ bets: [BetValue], now: Date = .now) -> Int64 {
        guard let week = calendar.dateInterval(of: .weekOfYear, for: now) else { return 0 }
        return bets.filter { $0.date >= week.start && $0.date < week.end }.reduce(0) { $0 + $1.amount }
    }

    /// Paliers atteints dans la série en cours, avec leur date.
    func reachedMilestones(bets: [BetValue], start: Date, now: Date = .now) -> [(days: Int, date: Date)] {
        let reference = calendar.startOfDay(for: bets.map(\.date).filter { $0 <= now }.max() ?? start)
        let current = daysWithoutBet(bets: bets, start: start, now: now)
        return RecoverySummary.milestones
            .filter { $0 <= current }
            .compactMap { days in calendar.date(byAdding: .day, value: days, to: reference).map { (days, $0) } }
    }

    /// Créneaux où envies et paris sont les plus fréquents, du plus fréquent au moins fréquent.
    func vulnerability(bets: [BetValue], urges: [UrgeValue]) -> [VulnerabilitySlot] {
        var counts: [String: VulnerabilitySlot] = [:]
        for date in bets.map(\.date) + urges.map(\.date) {
            let weekday = calendar.component(.weekday, from: date)
            let part = DayPart(hour: calendar.component(.hour, from: date))
            let key = "\(weekday)-\(part.rawValue)"
            counts[key, default: VulnerabilitySlot(weekday: weekday, dayPart: part, count: 0)].count += 1
        }
        return counts.values.sorted { $0.count == $1.count ? $0.id < $1.id : $0.count > $1.count }
    }

    /// Nom du jour (« lundi ») pour un indice de Calendar.
    func weekdayName(_ weekday: Int) -> String {
        let symbols = calendar.weekdaySymbols
        guard (1...symbols.count).contains(weekday) else { return "" }
        return symbols[weekday - 1]
    }
}

/// Effet d'un nouveau pari sur le parcours Recovery, affiché avant de l'enregistrer.
struct BetImpact: Equatable, Sendable {
    /// Jours sans pari avant ce pari.
    var streakBefore: Int
    /// Jours sans pari après ce pari (0 si le pari est daté d'aujourd'hui).
    var streakAfter: Int
    /// Limite hebdomadaire du plan « réduire », si définie.
    var weeklyLimit: Int64?
    /// Mises de la semaine du pari, sans lui.
    var weekSpentBefore: Int64
    /// Mises de la semaine du pari, avec lui.
    var weekSpentAfter: Int64

    var resetsStreak: Bool { streakAfter < streakBefore }
    var exceedsLimit: Bool { weeklyLimit.map { weekSpentAfter > $0 } ?? false }
}

extension RecoveryStatsService {
    /// Calcule l'effet d'un pari de `amount` daté de `date` (`start` : début du parcours Recovery, nil s'il n'a pas commencé).
    func betImpact(amount: Int64, date: Date, bets: [BetValue], start: Date?, weeklyLimit: Int64?, now: Date = .now) -> BetImpact {
        let newBet = BetValue(date: date, amount: amount)
        let week = calendar.dateInterval(of: .weekOfYear, for: date)
        func weekTotal(_ list: [BetValue]) -> Int64 {
            guard let week else { return 0 }
            return list.filter { $0.date >= week.start && $0.date < week.end }.reduce(0) { $0 + $1.amount }
        }
        return BetImpact(
            streakBefore: start.map { daysWithoutBet(bets: bets, start: $0, now: now) } ?? 0,
            streakAfter: daysWithoutBet(bets: bets + [newBet], start: min(start ?? date, date), now: now),
            weeklyLimit: (weeklyLimit ?? 0) > 0 ? weeklyLimit : nil,
            weekSpentBefore: weekTotal(bets),
            weekSpentAfter: weekTotal(bets + [newBet])
        )
    }
}
