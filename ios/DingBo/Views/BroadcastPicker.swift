import SwiftUI
import ReplayKit
import UIKit

/// 系统屏幕广播选择器（备用入口：直接在界面上显示系统圆点按钮）
struct BroadcastPickerView: UIViewRepresentable {
    var extensionID: String = AppConfig.broadcastExtensionID
    var size: CGSize = CGSize(width: 58, height: 58)

    func makeUIView(context: Context) -> RPSystemBroadcastPickerView {
        let picker = RPSystemBroadcastPickerView(frame: CGRect(origin: .zero, size: size))
        picker.preferredExtension = extensionID
        picker.showsMicrophoneButton = false
        picker.backgroundColor = .clear
        return picker
    }

    func updateUIView(_ uiView: RPSystemBroadcastPickerView, context: Context) {
        uiView.preferredExtension = extensionID
    }
}

/// 用代码唤起系统广播弹窗：把 RPSystemBroadcastPickerView 临时挂到窗口上，找到内部按钮发 touchUpInside
enum BroadcastStarter {
    @MainActor
    static func start(extensionID: String = AppConfig.broadcastExtensionID) {
        let picker = RPSystemBroadcastPickerView(frame: CGRect(x: 0, y: 0, width: 64, height: 64))
        picker.preferredExtension = extensionID
        picker.showsMicrophoneButton = false
        picker.backgroundColor = .clear

        guard let window = keyWindow() else { return }
        picker.alpha = 0.02
        window.addSubview(picker)
        picker.layoutIfNeeded()
        if let button = findButton(in: picker) {
            button.sendActions(for: .touchUpInside)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            picker.removeFromSuperview()
        }
    }

    private static func keyWindow() -> UIWindow? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first { $0.isKeyWindow }
    }

    private static func findButton(in view: UIView) -> UIButton? {
        if let button = view as? UIButton { return button }
        for sub in view.subviews {
            if let found = findButton(in: sub) { return found }
        }
        return nil
    }
}
