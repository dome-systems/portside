import UserNotifications

@MainActor
final class ExposureAlerts: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    @Published var isEnabled = UserDefaults.standard.object(forKey: "alerts") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(isEnabled, forKey: "alerts")
            if isEnabled { requestPermission() } else { problem = nil }
        }
    }
    @Published var problem: String?
    var onClick: (() -> Void)?

    func start() {
        UNUserNotificationCenter.current().delegate = self
        if isEnabled { requestPermission() }
    }

    func requestPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, _ in
            Task { @MainActor in
                self.problem = granted || !self.isEnabled ? nil
                    : "Alerts are blocked. Allow Portside in System Settings > Notifications."
            }
        }
    }

    func post(_ listeners: [Listener]) {
        guard isEnabled, let first = listeners.first else { return }
        let content = UNMutableNotificationContent()
        content.title = listeners.count == 1 ? "Port \(first.port) is open to your network"
            : "\(listeners.count) ports are open to your network"
        content.body = listeners.prefix(4).map { listener in
            let folder = listener.container == nil ? listener.directory.map { " in " + ($0 as NSString).lastPathComponent } : nil
            return "\(listener.port): \(listener.name)\(folder ?? "")"
        }.joined(separator: "\n")
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            didReceive response: UNNotificationResponse) async {
        await MainActor.run { onClick?() }
    }
}
