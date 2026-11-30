import SwiftUI

/// Large title and a line under it, with room for icon buttons on the other side.
struct ScreenHeader<Trailing: View>: View {
    let title: LocalizedStringResource
    var subtitle: LocalizedStringResource?
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .top, spacing: AppSpacing.medium) {
            VStack(alignment: .leading, spacing: AppSpacing.small) {
                Text(title)
                    .font(.largeTitle.weight(.bold))
                    .foregroundStyle(Color.appTextPrimary)
                if let subtitle {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(Color.appTextSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            trailing
        }
        .padding(.top, AppSpacing.regular)
    }
}
