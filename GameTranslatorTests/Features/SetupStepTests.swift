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

    @Test func splashShowsTheWholeLogoOnce() throws {
        let logo = try #require(LottieAnimation.named(SplashView.animation))
        #expect(logo.frameOnce(at: 0) == logo.inPoint)
        #expect(logo.frameOnce(at: 60) == logo.outPoint - 1)
        // The last part of the logo stops moving at frame 89.
        #expect(logo.frameOnce(at: SplashView.duration / .seconds(1)) > 89)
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
