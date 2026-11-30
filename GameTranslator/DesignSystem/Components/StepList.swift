import SwiftUI

/// Numbered instructions, or a bulleted list when the order does not matter.
struct StepList: View {
    let steps: [LocalizedStringResource]
    var isNumbered = true

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.medium) {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.medium) {
                    Group {
                        if isNumbered {
                            Text(index + 1, format: .number)
                        } else {
                            Text(verbatim: "•")
                        }
                    }
                    .font(.headline)
                    .foregroundStyle(.tint)
                    Text(step)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
