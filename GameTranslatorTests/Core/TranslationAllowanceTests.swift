import Foundation
import Testing
@testable import GameTranslator

struct DailyUsageTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Riyadh")!
        return calendar
    }()

    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour, minute: minute))!
    }

    @Test func thirtyFreeMinutesADay() {
        var usage = DailyUsage(at: date(29, 10), calendar: calendar)
        #expect(usage.remaining(at: date(29, 10), calendar: calendar) == 1800)
        usage.spend(600, at: date(29, 10, 10), calendar: calendar)
        #expect(usage.remaining(at: date(29, 11), calendar: calendar) == 1200)
        usage.spend(5000, at: date(29, 12), calendar: calendar)
        #expect(usage.remaining(at: date(29, 12), calendar: calendar) == 0)
    }

    @Test func startsAgainAtLocalMidnight() {
        var usage = DailyUsage(at: date(29, 23), calendar: calendar)
        usage.spend(1800, at: date(29, 23, 50), calendar: calendar)
        #expect(usage.remaining(at: date(29, 23, 59), calendar: calendar) == 0)
        #expect(usage.remaining(at: date(30, 0, 1), calendar: calendar) == 1800)
        usage.spend(60, at: date(30, 0, 2), calendar: calendar)
        #expect(usage.remaining(at: date(30, 0, 2), calendar: calendar) == 1740)
    }

    @Test func negativeTimeIsIgnored() {
        var usage = DailyUsage(at: date(29, 10), calendar: calendar)
        usage.spend(-300, at: date(29, 10), calendar: calendar)
        #expect(usage.remaining(at: date(29, 10), calendar: calendar) == 1800)
    }
}

final class MemoryUsageStore: DailyUsageStoring, @unchecked Sendable {
    var saved: DailyUsage?
    func load() -> DailyUsage? { saved }
    func save(_ usage: DailyUsage) { saved = usage }
}

@MainActor
struct TranslationAllowanceTests {
    private var clock = Date(timeIntervalSince1970: 1_800_000_000)
    private let store = MemoryUsageStore()

    private func make(_ now: @escaping () -> Date) -> TranslationAllowance {
        TranslationAllowance(store: store, now: now)
    }

    @Test func countsOnlyWhileSomethingRuns() {
        var now = clock
        let allowance = make { now }
        #expect(allowance.begin(.camera) {})
        now += 300
        allowance.end(.camera)
        now += 3000
        allowance.tick()
        #expect(allowance.remaining == 1500)
        #expect(store.saved?.used == 300)
    }

    @Test func runningOutStopsEverythingOnceAndAsksForTheOffer() {
        var now = clock
        let allowance = make { now }
        var stopped: [String] = []
        #expect(allowance.begin(.camera) { stopped.append("camera") })
        #expect(allowance.begin(.live) { stopped.append("live") })
        now += 1801
        allowance.tick()
        allowance.tick()
        #expect(Set(stopped) == ["camera", "live"])
        #expect(stopped.count == 2)
        #expect(allowance.ranOut == 1)
        #expect(!allowance.hasTime)
    }

    @Test func cannotStartWithoutTimeLeft() {
        var now = clock
        let allowance = make { now }
        _ = allowance.begin(.camera) {}
        now += 1800
        allowance.end(.camera)
        #expect(!allowance.begin(.live) {})
        #expect(allowance.ranOut == 1)
    }

    @Test func subscribersAreNeverCounted() {
        var now = clock
        let allowance = make { now }
        allowance.isSubscribed = true
        var stopped = false
        #expect(allowance.begin(.mac) { stopped = true })
        now += 7200
        allowance.tick()
        #expect(!stopped)
        #expect(allowance.remaining == 1800)
    }

    @Test func usedTimeSurvivesARestart() {
        var now = clock
        let first = make { now }
        _ = first.begin(.camera) {}
        now += 600
        first.end(.camera)
        let second = make { now }
        #expect(second.remaining == 1200)
    }
}
