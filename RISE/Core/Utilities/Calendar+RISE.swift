import Foundation

extension Calendar {
    /// Calendrier de RISE : grégorien, semaine commençant le lundi, libellés en français.
    static var rise: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "fr_FR")
        calendar.timeZone = .current
        calendar.firstWeekday = 2
        calendar.minimumDaysInFirstWeek = 4
        return calendar
    }

    /// Clé de mois « 2026-12 », utilisée pour les budgets mensuels.
    func monthKey(for date: Date) -> String {
        let components = dateComponents([.year, .month], from: date)
        return String(format: "%04d-%02d", components.year ?? 0, components.month ?? 0)
    }

    /// Premier instant du mois de `date`.
    func startOfMonth(for date: Date) -> Date {
        dateInterval(of: .month, for: date)?.start ?? startOfDay(for: date)
    }
}
