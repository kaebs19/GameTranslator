import Foundation

/// How much live translation was used today. Free users get `freeSeconds` a day; it starts again at
/// local midnight. Pure, tested.
nonisolated struct DailyUsage: Codable, Equatable, Sendable {
    /// Thirty minutes of live translation a day without a subscription.
    static let freeSeconds: TimeInterval = 30 * 60

    /// The local day this counts, as yyyy-MM-dd.
    private(set) var day: String
    private(set) var used: TimeInterval

    init(day: String, used: TimeInterval = 0) {
        self.day = day
        self.used = used
    }

    init(at date: Date, calendar: Calendar = .current) {
        self.init(day: Self.dayKey(date, calendar: calendar))
    }

    static func dayKey(_ date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// Time spent across midnight counts for the new day.
    mutating func spend(_ seconds: TimeInterval, at date: Date, calendar: Calendar = .current) {
        rollOver(to: date, calendar: calendar)
        used += max(0, seconds)
    }

    mutating func rollOver(to date: Date, calendar: Calendar = .current) {
        let today = Self.dayKey(date, calendar: calendar)
        guard today != day else { return }
        day = today
        used = 0
    }

    func remaining(at date: Date, calendar: Calendar = .current) -> TimeInterval {
        guard Self.dayKey(date, calendar: calendar) == day else { return Self.freeSeconds }
        return max(0, Self.freeSeconds - used)
    }
}

nonisolated protocol DailyUsageStoring: Sendable {
    func load() -> DailyUsage?
    func save(_ usage: DailyUsage)
}

/// In the App Group on iPhone, so the app and its extensions agree; in the app's own defaults on Mac.
nonisolated struct UserDefaultsDailyUsageStore: DailyUsageStoring, @unchecked Sendable {
    private let defaults: UserDefaults
    private let key = "dailyUsage"

    init(defaults: UserDefaults = AppGroup.defaults) {
        self.defaults = defaults
    }

    func load() -> DailyUsage? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(DailyUsage.self, from: $0) }
    }

    func save(_ usage: DailyUsage) {
        if let data = try? JSONEncoder().encode(usage) { defaults.set(data, forKey: key) }
    }
}
