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
        let lg = SetupStep.steps(for: .lg)
        #expect(lg.contains(.openLGPage) && lg.contains(.enterLGCode) && !lg.contains(.installTVApp))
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

#if REMOTE_PLAY
import UIKit

@MainActor
struct SetupExampleTests {
    @Test func everyExamplePictureIsInTheApp() {
        for step in SetupStep.allCases {
            for name in step.examples {
                #expect(UIImage(named: "example-\(name).jpg") != nil, "missing example-\(name).jpg")
            }
        }
    }

    @Test func consoleStepsHaveRealScreens() {
        #expect(!SetupStep.remotePlay.examples.isEmpty)
        #expect(!SetupStep.linkConsole.examples.isEmpty)
    }
}
#endif
