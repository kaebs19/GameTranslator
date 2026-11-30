import AppIntents
import SwiftUI
import WidgetKit

/// Control Center, Lock Screen and Action Button: translate the latest screenshot.
struct TranslateScreenshotControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.gametranslator.control.screenshot") {
            ControlWidgetButton(action: OpenURLIntent(LiveActivityLink.screenshot)) {
                Label {
                    Text(LocalizedStringResource("control.screenshot", table: "LiveActivity"))
                } icon: {
                    Image(systemName: "text.viewfinder")
                }
            }
        }
        .displayName(LocalizedStringResource("control.screenshot", table: "LiveActivity"))
        .description(LocalizedStringResource("control.screenshot.description", table: "LiveActivity"))
    }
}

/// Opens the broadcast screen, where the user starts translating a phone game.
struct TranslateLiveControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.gametranslator.control.live") {
            ControlWidgetButton(action: OpenURLIntent(LiveActivityLink.url)) {
                Label {
                    Text(LocalizedStringResource("control.live", table: "LiveActivity"))
                } icon: {
                    Image(systemName: "gamecontroller")
                }
            }
        }
        .displayName(LocalizedStringResource("control.live", table: "LiveActivity"))
        .description(LocalizedStringResource("control.live.description", table: "LiveActivity"))
    }
}
