import Foundation
import UserNotifications

/// 本地通知：后台提醒，并使用「系统来电铃声 / 内置铃声 / 自定义铃声」发声
final class NotificationService: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationService()

    private override init() {
        super.init()
    }

    func requestAuthorization() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    /// ringtone 传 nil 表示静默通知
    func post(id: String, title: String, body: String, ringtone: Ringtone?, timeSensitive: Bool = true) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        if let ringtone {
            content.sound = sound(for: ringtone)
        }
        if timeSensitive {
            content.interruptionLevel = .timeSensitive
        }
        let request = UNNotificationRequest(identifier: id, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }

    /// 通知声音：系统来电铃声（defaultRingtone）优先；内置 / 自定义铃声用对应音频
    private func sound(for ringtone: Ringtone) -> UNNotificationSound {
        switch ringtone {
        case .ringtone:
            return .defaultRingtone
        case .classic:
            return UNNotificationSound(named: UNNotificationSoundName("alarm_classic.wav"))
        case .siren:
            return UNNotificationSound(named: UNNotificationSoundName("alarm_siren.wav"))
        case .custom:
            if let name = RingtoneStore.notificationSoundName {
                return .ringtoneSoundNamed(UNNotificationSoundName(name))
            }
            return .defaultRingtone
        }
    }

    func cancel(id: String) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [id])
        center.removeDeliveredNotifications(withIdentifiers: [id])
    }

    // App 在前台时也显示通知横幅
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }
}
