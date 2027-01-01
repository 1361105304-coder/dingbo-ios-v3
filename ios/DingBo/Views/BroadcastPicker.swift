import SwiftUI
import ReplayKit
import UIKit

extension Bundle {
    /// 找到主包里嵌入的屏幕广播扩展（.appex）
    static var embeddedBroadcastExtensionURL: URL? {
        guard let plugins = Bundle.main.builtInPlugInsURL else { return nil }
        let direct = plugins.appendingPathComponent("DingBoBroadcast.appex")
        if FileManager.default.fileExists(atPath: direct.path) { return direct }
        let items = (try? FileManager.default.contentsOfDirectory(at: plugins, includingPropertiesForKeys: nil)) ?? []
        return items.first { $0.pathExtension == "appex" }
    }

    /// 实际安装后的扩展 Bundle ID：
    /// 有些签名工具会给主包换 Bundle ID，这里直接读嵌入扩展的 Info.plist，避免 preferredExtension 对不上。
    static var broadcastExtensionID: String {
        if let url = embeddedBroadcastExtensionURL,
           let appex = Bundle(url: url),
           let id = appex.bundleIdentifier,
           !id.isEmpty {
            return id
        }
        return AppConfig.broadcastExtensionID
    }

    static var hasEmbeddedBroadcastExtension: Bool {
        embeddedBroadcastExtensionURL != nil
    }
}

/// 系统屏幕广播选择器（备用入口：直接在界面上显示系统圆点按钮）
struct BroadcastPickerView: UIViewRepresentable {
    var size: CGSize = CGSize(width: 58, height: 58)

    func makeUIView(context: Context) -> RPSystemBroadcastPickerView {
        let picker = RPSystemBroadcastPickerView(frame: CGRect(origin: .zero, size: size))
        picker.preferredExtension = Bundle.main.broadcastExtensionID
        picker.showsMicrophoneButton = false
        picker.backgroundColor = .clear
        return picker
    }

    func updateUIView(_ uiView: RPSystemBroadcastPickerView, context: Context) {
        uiView.preferredExtension = Bundle.main.broadcastExtensionID
    }
}

/// 用代码唤起系统广播弹窗：把 RPSystemBroadcastPickerView 临时挂到窗口上，找到内部按钮发 touchUpInside
enum BroadcastStarter {
    @MainActor
    static func start() {
        let extensionID = Bundle.main.broadcastExtensionID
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
        } else {
            // 个别系统版本首次 layout 还没生成内部按钮，下一帧再试一次
            DispatchQueue.main.async {
                picker.layoutIfNeeded()
                findButton(in: picker)?.sendActions(for: .touchUpInside)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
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
