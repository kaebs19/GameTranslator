#if REMOTE_PLAY
import Testing
@testable import GameTranslator

@MainActor
struct CommonProblemTests {
    @Test func everyProblemIsInExactlyOneGroup() {
        let grouped = CommonProblem.Group.allCases.flatMap(CommonProblem.problems(in:))
        #expect(grouped.count == CommonProblem.allCases.count)
        #expect(Set(grouped) == Set(CommonProblem.allCases))
    }

    @Test func noGroupIsEmpty() {
        for group in CommonProblem.Group.allCases {
            #expect(!CommonProblem.problems(in: group).isEmpty)
        }
    }

    @Test func signInFailureOpensTheSignInFix() {
        #expect(ConsoleSetupViewModel.Failure.signIn.problem == .signIn)
        #expect(ConsoleSetupViewModel.Failure.pin.problem == .linkCode)
    }
}
#endif
