import SwiftUI
import UIKit

/// 只提升盯播自己的窗口层级，优先显示在 Tab、sheet、自检等页面上。
/// UIWindow 不能跨 App；直播平台上方的系统来电画面由 CallKit 请求。
@MainActor
final class AlarmOverlayPresenter: ObservableObject {
    private var alarmWindow: UIWindow?
    private weak var previousKeyWindow: UIWindow?

    func update(store: AppStore, sceneActive: Bool) {
        guard sceneActive, store.isAlarming, store.settings.fullScreenAlarm,
              let scene = UIApplication.shared.connectedScenes
                  .compactMap({ $0 as? UIWindowScene })
                  .first(where: { $0.activationState == .foregroundActive }) else {
            hide()
            return
        }
        if let alarmWindow, alarmWindow.windowScene === scene {
            if alarmWindow.isHidden { alarmWindow.makeKeyAndVisible() }
            return
        }

        hide()
        previousKeyWindow = scene.windows.first(where: { $0.isKeyWindow })
        let window = UIWindow(windowScene: scene)
        // 高于当前 App 的正常内容窗口，但不争抢系统授权/系统来电层。
        window.windowLevel = UIWindow.Level(rawValue: UIWindow.Level.normal.rawValue + 1)
        let controller = UIHostingController(rootView: AlarmView().environmentObject(store))
        controller.overrideUserInterfaceStyle = .dark
        window.rootViewController = controller
        window.overrideUserInterfaceStyle = .dark
        alarmWindow = window
        window.makeKeyAndVisible()
    }

    private func hide() {
        guard let window = alarmWindow else { return }
        let wasKey = window.isKeyWindow
        window.isHidden = true
        window.rootViewController = nil
        alarmWindow = nil
        if wasKey, let previousKeyWindow, !previousKeyWindow.isHidden {
            previousKeyWindow.makeKey()
        }
        previousKeyWindow = nil
    }
}
