import Foundation
import StoreKit
import Testing
@testable import GameTranslator

@MainActor
struct ReviewPromptTests {
    private func freshDefaults() -> UserDefaults {
        let name = "ReviewPromptTests.\(UUID().uuidString)"
        return UserDefaults(suiteName: name)!
    }

    private final class Clock {
        var date = Date(timeIntervalSince1970: 1_800_000_000)
        func advance(days: Double) { date += days * 24 * 60 * 60 }
    }

    private func prompt(_ defaults: UserDefaults, _ clock: Clock) -> ReviewPrompt {
        ReviewPrompt(defaults: defaults, now: { clock.date })
    }

    @Test func neverAsksOnTheFirstDay() {
        let clock = Clock()
        let review = prompt(freshDefaults(), clock)
        let answers = (0..<10).map { _ in review.recordSuccess() }
        #expect(!answers.contains(true))
    }

    @Test func asksAfterADayAtTheNextSuccess() {
        let clock = Clock()
        let review = prompt(freshDefaults(), clock)
        #expect(!review.recordSuccess())
        clock.advance(days: 1.1)
        #expect(review.recordSuccess())
        #expect(!review.recordSuccess())
    }

    @Test func needsTwoSuccessesEvenAfterADay() {
        let clock = Clock()
        let review = prompt(freshDefaults(), clock)
        clock.advance(days: 3)
        #expect(!review.recordSuccess())
        #expect(review.recordSuccess())
    }

    @Test func asksAgainEveryThirtyDays() {
        let clock = Clock()
        let defaults = freshDefaults()
        let review = prompt(defaults, clock)
        clock.advance(days: 2)
        _ = review.recordSuccess()
        #expect(review.recordSuccess())
        clock.advance(days: 29)
        #expect(!review.recordSuccess())
        clock.advance(days: 1.5)
        #expect(prompt(defaults, clock).recordSuccess())
    }

    /// The App Store calls a week "7 days"; shown as monthly, the price was wrong.
    @Test func sevenDaysIsAWeek() {
        #expect(SubscriptionViewModel.period(.day, count: 7) == .week)
        #expect(SubscriptionViewModel.period(.week, count: 1) == .week)
        #expect(SubscriptionViewModel.period(.month, count: 1) == .month)
        #expect(SubscriptionViewModel.period(.year, count: 1) == .year)
        #expect(SubscriptionViewModel.period(.day, count: 3) == .other)
    }

    @Test func savingsAgainstWeekly() {
        #expect(SubscriptionViewModel.savings(perWeek: 5, weekly: 10) == 50)
        #expect(SubscriptionViewModel.savings(perWeek: 9.8, weekly: 10) == nil)
        #expect(SubscriptionViewModel.savings(perWeek: 5, weekly: nil) == nil)
    }
}
