import UIKit

/// Which ways the app may turn. Normally every way the target allows; the game stream asks for
/// landscape. iOS only rotates to a mask the app delegate reports, so a plain geometry request from
/// a full-screen cover was not enough on some phones.
@MainActor
enum OrientationLock {
    static let free: UIInterfaceOrientationMask = .allButUpsideDown
    private(set) static var mask: UIInterfaceOrientationMask = free

    /// Turns the screen now and keeps it that way until the next call.
    static func set(_ newMask: UIInterfaceOrientationMask, turnTo target: UIInterfaceOrientationMask? = nil) {
        mask = newMask
        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive }) else { return }
        for window in scene.windows {
            var controller = window.rootViewController
            while let current = controller {
                current.setNeedsUpdateOfSupportedInterfaceOrientations()
                controller = current.presentedViewController
            }
        }
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: target ?? newMask)) { _ in }
    }

    static var isLandscape: Bool {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        return scene?.effectiveGeometry.interfaceOrientation.isLandscape ?? false
    }
}

/// Only reports the orientation lock. Scene setup stays in Info.plist (a scene configuration here crashed SwiftUI).
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        // The AirPlay screen's window is not ours to turn.
        guard window?.windowScene?.session.role != .windowExternalDisplayNonInteractive else { return .all }
        return OrientationLock.mask
    }
}
