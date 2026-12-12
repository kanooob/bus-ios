import Foundation
import UserNotifications

@MainActor
final class NotificationManager {
    static let shared = NotificationManager()

    func requestAuthorization() async -> Bool {
        do {
            return try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }

    func notifyTrafficAlert(_ alert: TrafficAlert) {
        let content = UNMutableNotificationContent()
        content.title = "Info Trafic Idelis : \(alert.title)"
        content.body = alert.messageText.isEmpty ? "Perturbation signalée sur le réseau." : alert.messageText
        content.sound = UNNotificationSound(named: UNNotificationSoundName("gong_pi_ton_bus.mp3"))

        let request = UNNotificationRequest(
            identifier: "traffic_\(alert.id)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }
}
