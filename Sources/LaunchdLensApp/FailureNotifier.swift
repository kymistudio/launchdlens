import Foundation
import LaunchdLensCore
import UserNotifications

/// Delivers new-failure notifications. UserNotifications needs a real app bundle;
/// when run as a bare `swift run` binary it does nothing. If the user denies
/// authorization the app keeps working (the menu and badge still show failures).
@MainActor
enum FailureNotifier {
    private static var available: Bool {
        Bundle.main.bundleIdentifier != nil && Bundle.main.bundleURL.pathExtension == "app"
    }

    static func requestAuthorization() {
        guard available else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    static func send(_ report: JobReport) {
        guard available else { return }
        let message = NotificationContent.make(for: report)
        let content = UNMutableNotificationContent()
        content.title = message.title
        content.body = message.body
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }
}
