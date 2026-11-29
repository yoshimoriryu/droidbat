import DroidBatCore
import Foundation
import UserNotifications

/// macOS banners. UNUserNotificationCenter crashes outside an .app bundle, so it is a no-op there.
@MainActor
final class Notifier {
    private let enabled = Bundle.main.bundleIdentifier != nil
    /// Called with false when banners can't be shown (denied or failing), true when allowed.
    var onAllowedChange: ((Bool) -> Void)?

    func requestPermission() {
        guard enabled else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { self.onAllowedChange?(granted) } }
        }
    }

    func post(_ alert: Alert) {
        post(title: alert.title, body: alert.body)
    }

    func post(title: String, body: String) {
        guard enabled else {
            print("[alert] \(title) — \(body)")
            return
        }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let req = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req) { error in
            guard error != nil else { return }
            DispatchQueue.main.async { MainActor.assumeIsolated { self.onAllowedChange?(false) } }
        }
    }
}
