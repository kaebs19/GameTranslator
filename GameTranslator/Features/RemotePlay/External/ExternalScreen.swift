#if REMOTE_PLAY
import Observation
import SwiftUI
import UIKit

/// An AirPlay TV (or any external screen) connected to the phone. While the game streams, it shows the
/// whole picture with the Arabic drawn over the English subtitle; any TV that takes AirPlay works,
/// Samsung and LG included, with no app on the TV.
@MainActor @Observable
final class ExternalScreen {
    static let shared = ExternalScreen()

    private(set) var isConnected = false
    /// The stream on screen, set by `StreamScreen` while it shows.
    var stream: StreamViewModel?

    fileprivate func setConnected(_ connected: Bool) { isConnected = connected }
}

/// The AirPlay TV's own scene (declared in Info.plist under UIApplicationSceneManifest), instead of a copy of the phone.
final class ExternalSceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: scene)
        let host = UIHostingController(rootView: ExternalStreamView(screen: .shared))
        host.view.backgroundColor = .black
        window.rootViewController = host
        window.isHidden = false
        self.window = window
        ExternalScreen.shared.setConnected(true)
    }

    func sceneDidDisconnect(_ scene: UIScene) {
        window = nil
        ExternalScreen.shared.setConnected(false)
    }
}
#endif
