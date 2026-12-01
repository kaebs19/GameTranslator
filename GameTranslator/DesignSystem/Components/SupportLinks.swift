import SwiftUI

/// X, email and the website form, each with the address shown, for list rows.
struct SupportLinks: View {
    var body: some View {
        link(.supportX, detail: SupportContact.xHandle, icon: "at", url: SupportContact.x)
        link(.supportEmail, detail: SupportContact.emailAddress, icon: "envelope", url: SupportContact.email)
        link(.supportWebsite, detail: "subgg.app/contact", icon: "globe", url: SupportContact.website)
    }

    private func link(_ title: LocalizedStringResource, detail: String, icon: String, url: URL) -> some View {
        Link(destination: url) {
            HStack {
                AppLabel(title, icon: icon)
                Spacer(minLength: AppSpacing.small)
                Text(verbatim: detail)
                    .font(.footnote)
                    .foregroundStyle(Color.appTextSecondary)
                    .environment(\.layoutDirection, .leftToRight)
            }
        }
    }
}
