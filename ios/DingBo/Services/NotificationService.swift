import Foundation
import UserNotifications

/// 本地通知：后台提醒，使用已选铃声
final class NotificationService: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationService()

    private override init() {
        super.init()
    }

    func requestAuthorization(completion: ((Bool) -> Void)? = nil) {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in completion?(granted) }
    }

    /// ring 为 false 时发送静默通知
    func post(id: String, title: String, body: String, ring: Bool, timeSensitive: Bool = true, soundName: String = RingtoneChoice.reflection.fileName, completion: ((Error?) -> Void)? = nil) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        if ring {
            content.sound = UNNotificationSound(named: UNNotificationSoundName(rawValue: soundName))
        }
        if timeSensitive {
            content.interruptionLevel = .timeSensitive
        }
        let request = UNNotificationRequest(identifier: id, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request, withCompletionHandler: completion)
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
        // App 前台已由自己的全屏提醒或顶部状态条提示，不再让重复横幅遮挡它。
        if notification.request.identifier == "dingbo.end" {
            completionHandler([.sound])
        } else {
            completionHandler([.banner, .list, .sound])
        }
    }
}

