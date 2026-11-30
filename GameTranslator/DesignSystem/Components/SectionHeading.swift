import SwiftUI

/// A group heading with an optional green badge ("Free") or a note under it.
struct SectionHeading: View {
    let title: LocalizedStringResource
    var badge: LocalizedStringResource?
    var note: LocalizedStringResource?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: AppSpacing.small) {
                Text(title)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(Color.appTextPrimary)
                if let badge {
                    Text(badge)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.appSuccess)
                        .padding(.horizontal, AppSpacing.small)
                        .padding(.vertical, 3)
                        .background(Color.appSuccess.opacity(0.14), in: .capsule)
                }
            }
            if let note {
                Text(note).font(.footnote).foregroundStyle(Color.appTextSecondary)
            }
        }
        .padding(.top, AppSpacing.small)
        .accessibilityAddTraits(.isHeader)
    }
}
