import StoreKit
import SwiftUI

/// The same weekly and monthly subscription as on iPhone (one purchase covers both).
struct MacSubscriptionView: View {
    let viewModel: SubscriptionViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("مترجم الألعاب Pro").font(.largeTitle.bold())
            Text(headline).foregroundStyle(viewModel.hasFreeTimeLeft || viewModel.isSubscribed ? Color.secondary : Color.orange)
            VStack(alignment: .leading, spacing: 8) {
                Label("ترجمة مباشرة بلا حد يومي", systemImage: "infinity")
                Label("اشتراك واحد للآيفون والماك", systemImage: "laptopcomputer.and.iphone")
                Label("فوق اللعبة على الماك، والكاميرا وألعاب الجوال على الآيفون", systemImage: "text.bubble")
            }
            if viewModel.isSubscribed {
                Button("إدارة الاشتراك") {
                    openURL(URL(string: "https://apps.apple.com/account/subscriptions")!)
                }
            } else if viewModel.isUnavailable {
                Text("تعذّر تحميل الاشتراكات الآن. تأكد من الاتصال بالإنترنت وحاول لاحقًا.").foregroundStyle(.secondary)
            } else if viewModel.plans.isEmpty {
                ProgressView()
            } else {
                Picker("الخطة", selection: Binding(get: { viewModel.selectedID }, set: { viewModel.selectedID = $0 })) {
                    ForEach(viewModel.plans) { plan in
                        Text(plan.period == .week ? "أسبوعي: \(plan.price) كل أسبوع" : "شهري: \(plan.price) كل شهر")
                            .tag(Optional(plan.id))
                    }
                }
                .pickerStyle(.radioGroup)
                HStack {
                    Button("اشترك") { Task { if await viewModel.subscribe() { dismiss() } } }
                        .buttonStyle(.borderedProminent)
                        .disabled(viewModel.selectedID == nil || viewModel.isWorking)
                    Button("استعادة المشتريات") { Task { if await viewModel.restore() { dismiss() } } }
                        .disabled(viewModel.isWorking)
                }
                if let message { Text(message).foregroundStyle(.orange) }
            }
            Text("يتجدد الاشتراك تلقائيًا ويُخصم من حساب Apple حتى تلغيه من إعدادات حسابك في App Store قبل 24 ساعة على الأقل من نهاية الفترة. 30 دقيقة من الترجمة المباشرة مجانية كل يوم.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Link("شروط الاستخدام", destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!)
                Link("سياسة الخصوصية", destination: URL(string: "https://subgg.app/privacy/")!)
                Spacer()
                Button("إغلاق") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            .font(.caption)
        }
        .padding(24)
        .frame(width: 440)
        .environment(\.layoutDirection, .rightToLeft)
        .task { await viewModel.load() }
    }

    private var headline: String {
        if viewModel.isSubscribed { return "اشتراكك فعّال: ترجمة بلا حد على الآيفون والماك." }
        if viewModel.hasFreeTimeLeft { return "متبقٍ لك اليوم \(viewModel.freeMinutesLeft) دقيقة مجانية من الترجمة المباشرة." }
        return "استخدمت دقائقك المجانية الـ\(SubscriptionViewModel.freeMinutes) لليوم. اشترك لتكمل، أو عُد غدًا."
    }

    private var message: String? {
        switch viewModel.message {
        case .none: nil
        case .pending: "الشراء بانتظار الموافقة."
        case .failed: "لم يكتمل الشراء. حاول مرة أخرى."
        case .nothingToRestore: "لا يوجد اشتراك سابق لهذا الحساب."
        }
    }
}
