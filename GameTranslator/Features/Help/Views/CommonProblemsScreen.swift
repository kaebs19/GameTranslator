#if REMOTE_PLAY
import SwiftUI

/// Common problems and their fixes, grouped. Pushed from Settings and the setup guide,
/// or shown as a sheet (`isSheet`) from an error, with that error's fix already open.
struct CommonProblemsScreen: View {
    var isSheet = false
    @State private var open: Set<CommonProblem>
    @Environment(\.dismiss) private var dismiss

    init(isSheet: Bool = false, opening problem: CommonProblem? = nil) {
        self.isSheet = isSheet
        _open = State(initialValue: problem.map { [$0] } ?? [])
    }

    var body: some View {
        if isSheet {
            NavigationStack {
                list.toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        AppButton(.commonClose) { dismiss() }
                    }
                }
            }
        } else {
            list
        }
    }

    private var list: some View {
        List {
            Section {
                Text(.problemsIntro)
                    .font(.subheadline)
                    .foregroundStyle(Color.appTextSecondary)
                    .listRowBackground(Color.clear)
            }
            ForEach(CommonProblem.Group.allCases, id: \.self) { group in
                Section {
                    ForEach(CommonProblem.problems(in: group)) { problem in
                        DisclosureGroup(isExpanded: binding(for: problem)) {
                            Text(problem.fix)
                                .font(.subheadline)
                                .foregroundStyle(Color.appTextSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.vertical, AppSpacing.small)
                        } label: {
                            Text(problem.title)
                                .font(.body.weight(.semibold))
                                .foregroundStyle(Color.appTextPrimary)
                        }
                        .tint(Color.appAccent)
                        .listRowBackground(Color.appSurface)
                    }
                } header: {
                    Text(group.title)
                }
            }
            Section {
                Link(destination: URL(string: "https://subgg.app/contact/")!) {
                    AppLabel(.problemsContact, icon: "envelope")
                }
                .listRowBackground(Color.appSurface)
            } footer: {
                Text(.problemsContactFooter)
            }
        }
        .scrollContentBackground(.hidden)
        .appScreenBackground()
        .navigationTitle(Text(.problemsTitle))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func binding(for problem: CommonProblem) -> Binding<Bool> {
        Binding {
            open.contains(problem)
        } set: { isOpen in
            if isOpen { open.insert(problem) } else { open.remove(problem) }
        }
    }
}
#endif
