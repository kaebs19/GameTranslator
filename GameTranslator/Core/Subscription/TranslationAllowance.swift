import Foundation
import Observation

/// What is being translated live. Each one counts against the free daily time while it runs.
enum TranslationActivity: String, Sendable {
    case camera, live, remotePlay, mac
}

/// Lets a live mode run only while there is time left today, or a subscription.
protocol TranslationTimeGating: AnyObject {
    var hasTime: Bool { get }
    var isSubscribed: Bool { get }
    /// Today's free minutes left, rounded up; meaningless for subscribers.
    var freeMinutesLeft: Int { get }
    /// Starts counting. Returns false, and asks for the subscription offer, when today's free time is
    /// used up. `onRunOut` is called once if the time runs out while the activity runs.
    func begin(_ activity: TranslationActivity, onRunOut: @escaping () -> Void) -> Bool
    func end(_ activity: TranslationActivity)
}

/// Free users get 30 minutes of live translation a day; subscribers have no limit.
/// Counts wall-clock time while any live mode runs, so time spent in the background is included
/// when the app comes back.
@Observable
final class TranslationAllowance: TranslationTimeGating {
    private(set) var remaining: TimeInterval
    var isSubscribed = false {
        didSet { if isSubscribed != oldValue { tick() } }
    }
    /// Goes up each time the free time is needed but used up; the app shows the offer then.
    private(set) var ranOut = 0

    var hasTime: Bool { isSubscribed || remaining > 0 }
    var freeMinutesLeft: Int { Int((remaining / 60).rounded(.up)) }

    @ObservationIgnored private var usage: DailyUsage
    @ObservationIgnored private var running: [TranslationActivity: () -> Void] = [:]
    @ObservationIgnored private var lastTick: Date?
    @ObservationIgnored private var timer: Timer?
    private let store: any DailyUsageStoring
    private let now: () -> Date
    private let calendar: Calendar
    /// How often the time is counted and saved while something runs.
    static let interval: TimeInterval = 5

    init(store: any DailyUsageStoring, now: @escaping () -> Date = Date.init, calendar: Calendar = .current) {
        self.store = store
        self.now = now
        self.calendar = calendar
        let date = now()
        var usage = store.load() ?? DailyUsage(at: date, calendar: calendar)
        usage.rollOver(to: date, calendar: calendar)
        self.usage = usage
        remaining = usage.remaining(at: date, calendar: calendar)
    }

    func begin(_ activity: TranslationActivity, onRunOut: @escaping () -> Void) -> Bool {
        tick()
        guard hasTime else {
            ranOut += 1
            return false
        }
        running[activity] = onRunOut
        if lastTick == nil { lastTick = now() }
        startTimer()
        return true
    }

    func end(_ activity: TranslationActivity) {
        guard running.removeValue(forKey: activity) != nil else { return }
        // Counts its last seconds; stopping by choice is not "running out", even at zero.
        tick()
        if running.isEmpty { stopCounting() }
    }

    /// Counts the time since the last tick, starts a new day at midnight, and stops what runs once
    /// the free time is gone.
    func tick() {
        let date = now()
        if let lastTick, !isSubscribed {
            usage.spend(date.timeIntervalSince(lastTick), at: date, calendar: calendar)
        } else {
            usage.rollOver(to: date, calendar: calendar)
        }
        if !running.isEmpty { lastTick = date }
        store.save(usage)
        let left = usage.remaining(at: date, calendar: calendar)
        if left != remaining { remaining = left }
        guard !hasTime, !running.isEmpty else { return }
        let handlers = Array(running.values)
        running = [:]
        stopCounting()
        ranOut += 1
        handlers.forEach { $0() }
    }

    private func startTimer() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: Self.interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    private func stopCounting() {
        timer?.invalidate()
        timer = nil
        lastTick = nil
    }
}
