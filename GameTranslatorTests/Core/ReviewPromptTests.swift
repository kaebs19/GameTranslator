import Foundation
import Testing
@testable import GameTranslator

@MainActor
struct ReviewPromptTests {
    private func freshDefaults() -> UserDefaults {
        let name = "ReviewPromptTests.\(UUID().uuidString)"
        return UserDefaults(suiteName: name)!
    }

    private func successes(_ prompt: ReviewPrompt, _ count: Int) -> [Bool] {
        (0..<count).map { _ in prompt.recordSuccess() }
    }

    @Test func asksAfterTheThirdSuccessOnly() {
        let prompt = ReviewPrompt(defaults: freshDefaults(), version: "1.0")
        #expect(successes(prompt, 3) == [false, false, true])
        #expect(!successes(prompt, 50).contains(true))
    }

    @Test func asksAgainInANewVersionAfterThirtyMore() {
        let defaults = freshDefaults()
        #expect(successes(ReviewPrompt(defaults: defaults, version: "1.0"), 3).last == true)
        let next = ReviewPrompt(defaults: defaults, version: "1.1")
        let answers = successes(next, 30)
        #expect(answers.firstIndex(of: true) == 29)
    }

    @Test func savingsAgainstWeekly() {
        #expect(SubscriptionViewModel.savings(perWeek: 5, weekly: 10) == 50)
        #expect(SubscriptionViewModel.savings(perWeek: 9.8, weekly: 10) == nil)
        #expect(SubscriptionViewModel.savings(perWeek: 5, weekly: nil) == nil)
    }
}
