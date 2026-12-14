import Foundation

/// Granularité d'une période d'affichage ou d'analyse.
enum PeriodGranularity: String, CaseIterable, Identifiable, Codable, Sendable {
    case day, week, month, year

    var id: Self { self }

    var label: String {
        switch self {
        case .day: "Jour"
        case .week: "Semaine"
        case .month: "Mois"
        case .year: "Année"
        }
    }

    var calendarComponent: Calendar.Component {
        switch self {
        case .day: .day
        case .week: .weekOfYear
        case .month: .month
        case .year: .year
        }
    }
}

/// Une période précise : « décembre 2026 », « semaine du 14 déc. », etc.
struct AnalysisPeriod: Hashable, Sendable {
    var granularity: PeriodGranularity
    var anchor: Date

    init(_ granularity: PeriodGranularity, containing anchor: Date = .now) {
        self.granularity = granularity
        self.anchor = anchor
    }

    func interval(in calendar: Calendar = .rise) -> DateInterval {
        calendar.dateInterval(of: granularity.calendarComponent, for: anchor)
            ?? DateInterval(start: calendar.startOfDay(for: anchor), duration: 86_400)
    }

    func shifted(by value: Int, in calendar: Calendar = .rise) -> AnalysisPeriod {
        let newAnchor = calendar.date(byAdding: granularity.calendarComponent, value: value, to: anchor) ?? anchor
        return AnalysisPeriod(granularity, containing: newAnchor)
    }

    func contains(_ date: Date, in calendar: Calendar = .rise) -> Bool {
        let range = interval(in: calendar)
        return date >= range.start && date < range.end
    }

    /// Vrai si la période contient aujourd'hui (on ne peut pas avancer au-delà).
    func isCurrent(in calendar: Calendar = .rise) -> Bool {
        contains(.now, in: calendar)
    }

    var title: String {
        let locale = Locale(identifier: "fr_FR")
        let range = interval()
        switch granularity {
        case .day:
            if Calendar.rise.isDateInToday(anchor) { return "Aujourd'hui" }
            if Calendar.rise.isDateInYesterday(anchor) { return "Hier" }
            return anchor.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(locale))
        case .week:
            let end = range.end.addingTimeInterval(-1)
            let start = range.start.formatted(.dateTime.day().month(.abbreviated).locale(locale))
            let finish = end.formatted(.dateTime.day().month(.abbreviated).locale(locale))
            return "\(start) – \(finish)"
        case .month:
            return anchor.formatted(.dateTime.month(.wide).year().locale(locale)).capitalized(with: locale)
        case .year:
            return anchor.formatted(.dateTime.year().locale(locale))
        }
    }
}
