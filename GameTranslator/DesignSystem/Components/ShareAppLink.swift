import SwiftUI

/// Opens the share sheet with the App Store link and a short line, to send the app to friends.
struct ShareAppLink: View {
    var body: some View {
        ShareLink(
            item: SupportContact.appStore,
            subject: Text(.shareAppSubject),
            message: Text(.shareAppMessage)
        ) {
            AppLabel(.shareAppTitle, icon: "square.and.arrow.up")
        }
    }
}
