import Foundation

/// Days are stored as "YYYY-MM-DD" strings in the local calendar, so a workout
/// logged at 11pm stays on that day no matter which device syncs it.
enum Day {
    static func key(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func date(_ key: String) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return Calendar.current.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    static func monthKey(_ date: Date) -> String {
        String(key(date).prefix(7))
    }

    static func startOfMonth(_ date: Date) -> Date {
        let c = Calendar.current.dateComponents([.year, .month], from: date)
        return Calendar.current.date(from: c) ?? date
    }

    static func addMonths(_ n: Int, to date: Date) -> Date {
        Calendar.current.date(byAdding: .month, value: n, to: startOfMonth(date)) ?? date
    }

    static func addDays(_ n: Int, to date: Date) -> Date {
        Calendar.current.date(byAdding: .day, value: n, to: date) ?? date
    }

    /// Cells for a Monday-first month grid: leading `nil`s, then every day of the month.
    static func monthGrid(_ month: Date) -> [Date?] {
        let first = startOfMonth(month)
        let weekday = Calendar.current.component(.weekday, from: first) // 1 = Sunday
        let offset = (weekday + 5) % 7
        let count = Calendar.current.range(of: .day, in: .month, for: first)?.count ?? 30
        let days: [Date?] = (0..<count).map { addDays($0, to: first) }
        return Array(repeating: nil, count: offset) + days
    }

    static let weekdayHeaders = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
}
