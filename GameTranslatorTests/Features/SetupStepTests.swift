import Testing
@testable import GameTranslator

@MainActor
struct SetupStepTests {
    @Test func eachTVSeesOnlyItsSteps() {
        #expect(SetupStep.steps(for: nil) == [.chooseTV])
        let android = SetupStep.steps(for: .android)
        #expect(android.contains(.scanCode) && !android.contains(.airplay))
        let airplay = SetupStep.steps(for: .airplay)
        #expect(airplay.contains(.airplay) && !airplay.contains(.installTVApp))
        let phone = SetupStep.steps(for: SetupTV.none)
        #expect(!phone.contains(.airplay) && !phone.contains(.scanCode))
        for tv in SetupTV.allCases {
            let steps = SetupStep.steps(for: tv)
            #expect(steps.first == .chooseTV && steps.last == .play)
        }
    }

    @Test func everyStepHasItsAnimation() {
        for step in SetupStep.allCases {
            #expect(LottieAnimation.named(step.animation) != nil, "\(step.animation)")
        }
    }
}
