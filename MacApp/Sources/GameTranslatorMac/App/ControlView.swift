import SwiftUI
import Translation

/// The small control window: pick the game window, set the subtitle area, start.
struct ControlView: View {
    @Bindable var model: MacTranslatorModel
    @State private var languages: TranslationSession.Configuration?
    @State private var languagesReady: Bool?
    @State private var asksConsent = false

    var body: some View {
        Form {
            Section("نافذة اللعبة") {
                Picker("النافذة", selection: $model.selectedID) {
                    ForEach(model.windows) { window in
                        Text(verbatim: window.label).tag(Optional(window.id))
                    }
                }
                .disabled(model.isRunning)
                .onChange(of: model.selectedID) { model.selectionChanged() }
                HStack {
                    Button("تحديث القائمة") { Task { await model.refreshWindows() } }
                        .disabled(model.isRunning)
                    Spacer()
                    if model.isRunning {
                        Button("إيقاف") { Task { await model.stop() } }
                    } else {
                        Button("ابدأ الترجمة") { Task { await model.start() } }
                            .buttonStyle(.borderedProminent)
                            .disabled(model.selected == nil)
                    }
                }
                statusText
            }

            Section("الاشتراك") {
                HStack {
                    if model.allowance.isSubscribed {
                        Label("Pro فعّال: ترجمة بلا حد", systemImage: "star.fill")
                    } else if model.allowance.hasTime {
                        Label("متبقٍ اليوم \(model.allowance.freeMinutesLeft) دقيقة مجانية", systemImage: "clock")
                    } else {
                        Label("انتهت الدقائق المجانية لليوم", systemImage: "clock").foregroundStyle(.orange)
                    }
                    Spacer()
                    Button(model.allowance.isSubscribed ? "إدارة" : "اشترك") { model.showsSubscription = true }
                }
            }

            Section("منطقة الترجمة في النافذة") {
                Toggle("أظهر المنطقة فوق اللعبة", isOn: $model.showsRegion)
                slider("البداية من اليسار", \.origin.x)
                slider("البداية من الأعلى", \.origin.y)
                slider("العرض", \.size.width)
                slider("الارتفاع", \.size.height)
                Text("فعّل «أظهر المنطقة» وحرّكها حتى يحيط الإطار البرتقالي بمكان الترجمة الإنجليزية في اللعبة.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button("الوضع الافتراضي") { model.resetRegion() }
            }

            Section("العرض") {
                Slider(value: $model.fontSize, in: 16...56) { Text("حجم الخط") }
                Toggle("غطِّ النص الإنجليزي بخلفية داكنة", isOn: $model.coversEnglish)
            }

            Section("الترجمة على الجهاز") {
                switch languagesReady {
                case .some(true): Label("الإنجليزية والعربية جاهزتان", systemImage: "checkmark.circle")
                case .some(false): Label("لم تُنزَّل اللغتان بعد", systemImage: "exclamationmark.triangle")
                case .none: EmptyView()
                }
                Button("نزّل لغتي الترجمة") {
                    languages?.invalidate()
                    languages = .init(source: .init(identifier: "en"), target: .init(identifier: "ar"))
                }
                Text(model.refines
                     ? "الصورة لا تغادر هذا الماك. النص الإنجليزي المقروء فقط يُرسل إلى خادم SubGG للترجمة المحسّنة."
                     : "الترجمة تتم على هذا الماك. لا تُرسل الصورة ولا النص إلى أي مكان.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("الترجمة المحسّنة") {
                Toggle("ترجمة أدق للعامية والسياق", isOn: Binding(
                    get: { model.refines },
                    set: { wanted in if wanted { asksConsent = true } else { model.refines = false } }
                ))
                Text("تظهر ترجمة الجهاز فورًا، ثم تُستبدل بعد نحو ثانية بترجمة نموذج لغة على خادم SubGG يفهم لغة الشارع والحوار. تحتاج إنترنت.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if model.refines {
                    Picker("أسلوب العربية", selection: $model.style) {
                        Text("فصحى").tag(ServerSettings.Style.standard)
                        Text("خليجية").tag(ServerSettings.Style.gulf)
                    }
                    serverStatus
                }
            }
        }
        .formStyle(.grouped)
        .environment(\.layoutDirection, .rightToLeft)
        .frame(minWidth: 420, minHeight: 560)
        // Back from Remote Play: its window is in the list without pressing anything.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            guard !model.isRunning else { return }
            Task { await model.refreshWindows() }
        }
        .task {
            await model.refreshWindows()
            await checkLanguages()
        }
        .sheet(isPresented: $model.showsSubscription) {
            MacSubscriptionView(viewModel: SubscriptionViewModel(store: model.subscriptions, allowance: model.allowance))
        }
        .alert("إرسال النص إلى الخادم؟", isPresented: $asksConsent) {
            Button("موافق، فعّلها") { model.refines = true }
            Button("إلغاء", role: .cancel) {}
        } message: {
            Text("سيُرسل النص الإنجليزي الذي يقرؤه التطبيق من اللعبة إلى خادم SubGG ليترجمه. لا تُرسل الصورة أبدًا، ولا يُربط النص باسمك أو حسابك. يمكنك إيقافها في أي وقت.")
        }
        .translationTask(languages) { session in
            // The session is handed to this task only.
            nonisolated(unsafe) let session = session
            try? await session.prepareLanguages()
            await checkLanguages()
        }
    }

    @ViewBuilder private var statusText: some View {
        switch model.status {
        case .idle:
            Text("افتح Remote Play أو chiaki-ng وشغّل اللعبة، ثم اختر نافذتها.").foregroundStyle(.secondary)
        case .running:
            if let texts = model.untranslated {
                Text("قرأت: \(texts.joined(separator: " ")) — لكن لغتي الترجمة غير منزّلتين.").foregroundStyle(.orange)
            } else if let subtitle = model.subtitle {
                Text(verbatim: subtitle.original.joined(separator: " ")).foregroundStyle(.secondary).lineLimit(2)
            } else {
                Text("أقرأ الترجمة من النافذة…").foregroundStyle(.secondary)
            }
            statsText
        case .needsPermission:
            VStack(alignment: .leading, spacing: 6) {
                Text("يحتاج التطبيق إذن «تسجيل الشاشة» ليقرأ نافذة اللعبة.")
                Button("افتح إعدادات الخصوصية") {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
                }
            }
            .foregroundStyle(.orange)
        case .failed(let reason):
            Text("توقفت القراءة. \(reason)").foregroundStyle(.red)
        }
    }

    /// Left to right whatever the interface direction: the values are positions in the game picture.
    @ViewBuilder private var serverStatus: some View {
        switch model.stats.serverError {
        case .some(.dailyLimit):
            Text("انتهى الحد اليومي للترجمة المحسّنة. تستمر ترجمة الجهاز.").foregroundStyle(.orange)
        case .some(.unreachable), .some(.unknownDevice):
            Text("تعذّر الوصول إلى الخادم. تستمر ترجمة الجهاز.").foregroundStyle(.orange)
        case .none:
            if model.stats.refined > 0 {
                Text(verbatim: "✓ \(model.stats.refined)").foregroundStyle(.secondary)
            }
        }
    }

    /// Where a missing translation stops: no frames, nothing read, or not translated.
    private var statsText: some View {
        let stats = model.stats
        return VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: "picture \(stats.frameSize) · brightness \(stats.brightness) · contrast \(stats.contrast)")
            Text(verbatim: "frames \(stats.frames) · same \(stats.unchanged) · read \(stats.readings) · translated \(stats.translated) · failed \(stats.failed)")
            if !stats.lastRead.isEmpty { Text(verbatim: "last: " + stats.lastRead.joined(separator: " ")).lineLimit(2) }
            if let since = stats.readingSince, Date().timeIntervalSince(since) > 3 {
                Text(verbatim: "reader stuck for \(Int(Date().timeIntervalSince(since))) s").foregroundStyle(.red)
            }
            if let error = stats.lastError { Text(verbatim: error).foregroundStyle(.red).lineLimit(2) }
        }
        .font(.caption.monospaced())
        .foregroundStyle(.secondary)
        .environment(\.layoutDirection, .leftToRight)
        .textSelection(.enabled)
    }

    private func slider(_ title: LocalizedStringKey, _ path: WritableKeyPath<CGRect, CGFloat>) -> some View {
        LabeledContent {
            HStack {
                Slider(
                    value: Binding(get: { Double(model.region[keyPath: path]) }, set: { model.region[keyPath: path] = CGFloat($0) }),
                    in: 0...1
                )
                Text(verbatim: "\(Int((model.region[keyPath: path] * 100).rounded()))%")
                    .monospacedDigit()
                    .frame(width: 44, alignment: .trailing)
            }
            .environment(\.layoutDirection, .leftToRight)
        } label: {
            Text(title)
        }
    }

    private func checkLanguages() async {
        let status = await LanguageAvailability().status(from: .init(identifier: "en"), to: .init(identifier: "ar"))
        languagesReady = status == .installed
    }
}
