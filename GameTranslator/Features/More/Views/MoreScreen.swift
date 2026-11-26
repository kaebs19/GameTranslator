import PhotosUI
import SwiftUI

/// Other ways to translate, for when the game is not on a PlayStation with a TV.
struct MoreScreen: View {
    let openCamera: () -> Void
    let open: (HomeSheet) -> Void
    let useLatestScreenshot: () -> Void
    let translatePhoto: (@escaping () async throws -> Data?) -> Void
    @State private var pickedItem: PhotosPickerItem?
    @State private var showsPicker = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.large) {
                VStack(alignment: .leading, spacing: AppSpacing.small) {
                    Text(.moreTitle)
                        .font(.largeTitle.weight(.bold))
                        .foregroundStyle(Color.appTextPrimary)
                    Text(.moreSubtitle)
                        .font(.subheadline)
                        .foregroundStyle(Color.appTextSecondary)
                }
                .padding(.top, AppSpacing.regular)
                card(icon: "camera.viewfinder", tint: .appAccent, title: .moreCamera, detail: .moreCameraDetail) {
                    AppButton(.moreOpenCamera, icon: "camera.fill", isWide: true, action: openCamera)
                        .buttonStyle(.primary)
                }
                card(icon: "photo.on.rectangle", tint: .appPink, title: .moreImage, detail: .moreImageDetail) {
                    HStack(spacing: AppSpacing.small) {
                        AppButton(.instantPickPhoto, icon: "photo", isWide: true) { showsPicker = true }
                        AppButton(.instantUseLatest, icon: "iphone.gen3", isWide: true, action: useLatestScreenshot)
                    }
                    .buttonStyle(.secondary)
                }
                card(icon: "iphone.radiowaves.left.and.right", tint: .appSuccess, title: .morePhone, detail: .morePhoneDetail) {
                    AppButton(.moreOpenPhone, icon: "dot.radiowaves.left.and.right", isWide: true) { open(.live) }
                        .buttonStyle(.secondary)
                }
            }
            .frame(maxWidth: AppSpacing.maxContentWidth)
            .padding(AppSpacing.regular)
            .frame(maxWidth: .infinity)
        }
        .background(Color.appBackground.ignoresSafeArea())
        .photosPicker(isPresented: $showsPicker, selection: $pickedItem, matching: .images)
        .onChange(of: pickedItem) { _, item in
            guard let item else { return }
            pickedItem = nil
            translatePhoto { try await item.loadTransferable(type: Data.self) }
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
