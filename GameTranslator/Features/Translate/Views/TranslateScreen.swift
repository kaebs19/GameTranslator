import PhotosUI
import SwiftUI

/// Every way to translate with the phone: instant (free, unlimited: a photo of a screen, a picture,
/// the latest screenshot) and live (camera and phone games, 30 free minutes a day), under the Pro card.
struct TranslateScreen: View {
    let allowance: TranslationAllowance
    let open: (HomeSheet) -> Void
    let openCamera: () -> Void
    let useLatestScreenshot: () -> Void
    let translatePhoto: (@escaping () async throws -> Data?) -> Void
    @State private var pickedItem: PhotosPickerItem?
    @State private var showsPicker = false
    @State private var showsSnapshot = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.large) {
                ScreenHeader(title: .translateTitle, subtitle: .translateSubtitle) { EmptyView() }
                SubscriptionBanner(allowance: allowance) { open(.subscription) }
                SectionHeading(title: .translateInstant, badge: .instantTabFree)
                card(icon: "gt.snapshot", tint: .appAccent, title: .instantTabSnapshot, detail: .instantTabSnapshotDetail) {
                    AppButton(.instantTabTakePhoto, icon: "gt.snapshot", isWide: true) { showsSnapshot = true }
                        .buttonStyle(.primary)
                        .disabled(!SnapshotCamera.isAvailable)
                }
                card(icon: "gt.photo-pick", tint: .appPink, title: .moreImage, detail: .moreImageDetail) {
                    HStack(spacing: AppSpacing.small) {
                        AppButton(.instantPickPhoto, icon: "gt.photo-pick", isWide: true) { showsPicker = true }
                        AppButton(.instantUseLatest, icon: "gt.latest-screenshot", isWide: true, action: useLatestScreenshot)
                    }
                    .buttonStyle(.secondary)
                }

                LiveModesSection(open: open, openCamera: openCamera)
            }
            .frame(maxWidth: AppSpacing.maxContentWidth)
            .padding(AppSpacing.regular)
            .frame(maxWidth: .infinity)
        }
        .statusBarBackground()
        .background(Color.appBackground.ignoresSafeArea())
        .photosPicker(isPresented: $showsPicker, selection: $pickedItem, matching: .images)
        .onChange(of: pickedItem) { _, item in
            guard let item else { return }
            pickedItem = nil
            translatePhoto { try await item.loadTransferable(type: Data.self) }
        }
        .fullScreenCover(isPresented: $showsSnapshot) {
            SnapshotCamera(
                take: { data in
                    showsSnapshot = false
                    // The result sheet opens from the root, once this cover has gone.
                    Task {
                        try? await Task.sleep(for: .milliseconds(450))
                        translatePhoto { data }
                    }
                },
                cancel: { showsSnapshot = false }
            )
            .ignoresSafeArea()
        }
    }

    private func card(
        icon: String, tint: Color, title: LocalizedStringResource, detail: LocalizedStringResource,
        @ViewBuilder actions: () -> some View
    ) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.medium) {
            HStack(alignment: .top, spacing: AppSpacing.medium) {
                IconTile(icon: icon, tint: tint)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(Color.appTextPrimary)
                    Text(detail)
                        .font(.subheadline)
                        .foregroundStyle(Color.appTextSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            actions()
        }
        .padding(AppSpacing.regular)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}
