import SwiftUI
import UIKit

// MARK: - 动态色彩（跟随浅色 / 深色）

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        let r = Double((hex >> 16) & 0xFF) / 255
        let g = Double((hex >> 8) & 0xFF) / 255
        let b = Double(hex & 0xFF) / 255
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }

    /// 随系统浅色 / 深色自动切换的颜色
    static func adaptive(light: UInt32, lightAlpha: Double = 1,
                         dark: UInt32, darkAlpha: Double = 1) -> Color {
        Color(uiColor: UIColor { traits in
            if traits.userInterfaceStyle == .dark {
                return UIColor(rgb: dark, alpha: darkAlpha)
            }
            return UIColor(rgb: light, alpha: lightAlpha)
        })
    }
}

extension UIColor {
    convenience init(rgb: UInt32, alpha: Double = 1) {
        self.init(
            red: CGFloat((rgb >> 16) & 0xFF) / 255,
            green: CGFloat((rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255,
            alpha: CGFloat(alpha)
        )
    }
}

/// 设计系统：简约科技风，主色参考支付宝蓝（#1677FF）
/// 浅色：雾白底 + 纯白卡片 + 蓝色主按钮；深色：深空蓝黑 + 抬升卡片 + 亮蓝强调。
enum Palette {
    // 背景 / 卡片 / 输入框
    static let bg = Color.adaptive(light: 0xF2F5FA, dark: 0x080C14)
    static let bgLift = Color.adaptive(light: 0xFFFFFF, dark: 0x121A28)
    static let heroTop = Color.adaptive(light: 0xFFFFFF, dark: 0x152034)
    static let heroBottom = Color.adaptive(light: 0xF6F9FF, dark: 0x0C1320)
    static let cardTop = Color.adaptive(light: 0xFFFFFF, dark: 0x172130)
    static let cardBottom = Color.adaptive(light: 0xFFFFFF, dark: 0x101724)
    static let elevated = Color.adaptive(light: 0xFFFFFF, dark: 0x1A2436)
    static let field = Color.adaptive(light: 0xF2F6FC, dark: 0x0A111C)

    // 细线与填充
    static let stroke = Color.adaptive(light: 0x12335F, lightAlpha: 0.085, dark: 0xFFFFFF, darkAlpha: 0.08)
    static let strokeStrong = Color.adaptive(light: 0x12335F, lightAlpha: 0.16, dark: 0xFFFFFF, darkAlpha: 0.16)
    static let track = Color.adaptive(light: 0x12335F, lightAlpha: 0.08, dark: 0xFFFFFF, darkAlpha: 0.08)
    static let fill = Color.adaptive(light: 0xEDF3FB, dark: 0xFFFFFF, darkAlpha: 0.06)
    static let fillStrong = Color.adaptive(light: 0xE2ECF9, dark: 0xFFFFFF, darkAlpha: 0.11)
    static let cardShadow = Color.adaptive(light: 0x194B8F, lightAlpha: 0.085, dark: 0x000000, darkAlpha: 0.4)
    static let shadow = Color.adaptive(light: 0x194B8F, lightAlpha: 0.10, dark: 0x000000, darkAlpha: 0.45)

    // 文字
    static let text = Color.adaptive(light: 0x0D1A2B, dark: 0xF2F5FA)
    static let text2 = Color.adaptive(light: 0x5A6B80, dark: 0x9BA8BC)
    static let text3 = Color.adaptive(light: 0x91A0B4, dark: 0x64718A)

    // 语义色（支付宝蓝 + 功能色）
    static let accent = Color.adaptive(light: 0x1677FF, dark: 0x4A96FF)
    static let accentHi = Color.adaptive(light: 0x3D98FF, dark: 0x74B4FF)
    static let cyan = Color.adaptive(light: 0x00A6FF, dark: 0x3CC2FF)
    static let warning = Color.adaptive(light: 0xFF8A00, dark: 0xFFB04D)
    static let success = Color.adaptive(light: 0x00B578, dark: 0x2BD3A0)
    static let danger = Color.adaptive(light: 0xFA2C19, dark: 0xFF6257)

    static let accentGradient = LinearGradient(
        colors: [Color.adaptive(light: 0x3D98FF, dark: 0x4A96FF), Color.adaptive(light: 0x146EF5, dark: 0x146EF5)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

extension ThemeMode {
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

extension Platform {
    var colors: [Color] {
        switch self {
        case .douyin: return [Color(hex: 0x2E3444), Color(hex: 0x0B0D13)]
        case .kuaishou: return [Color(hex: 0xFF8A3D), Color(hex: 0xF24B00)]
        case .xiaohongshu: return [Color(hex: 0xFF5A78), Color(hex: 0xE41E46)]
        case .taobao: return [Color(hex: 0xFF9838), Color(hex: 0xFF5000)]
        case .channels: return [Color(hex: 0x2BD67B), Color(hex: 0x07A85A)]
        case .bilibili: return [Color(hex: 0xFF9DBB), Color(hex: 0xF25E8D)]
        }
    }
}

extension WatchPhase {
    var accent: Color {
        switch self {
        case .idle: return Palette.text3
        case .armed: return Palette.accent
        case .live: return Palette.cyan
        case .reviewing: return Palette.warning
        case .ended: return Palette.danger
        }
    }

    var headline: String {
        switch self {
        case .idle: return "未布防"
        case .armed: return "盯播中"
        case .live: return "直播中"
        case .reviewing: return "复核中"
        case .ended: return "已下播"
        }
    }

    var symbol: String {
        switch self {
        case .idle: return "moon.stars.fill"
        case .armed: return "eye.fill"
        case .live: return "dot.radiowaves.left.and.right"
        case .reviewing: return "waveform.badge.magnifyingglass"
        case .ended: return "bell.badge.fill"
        }
    }
}

extension LogEntry.Kind {
    var color: Color {
        switch self {
        case .info: return Palette.text2
        case .live: return Palette.cyan
        case .review: return Palette.warning
        case .ended: return Palette.danger
        case .warning: return Palette.warning
        }
    }
}

// MARK: - 通用组件

/// 简约卡片：自适应底色 + 细描边 + 轻投影
struct GlassCardModifier: ViewModifier {
    var radius: CGFloat = 24
    var padding: CGFloat = 18

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Palette.cardTop, Palette.cardBottom],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .shadow(color: Palette.cardShadow, radius: 22, x: 0, y: 10)
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(Palette.stroke, lineWidth: 1)
            )
    }
}

extension View {
    func glassCard(radius: CGFloat = 24, padding: CGFloat = 18) -> some View {
        modifier(GlassCardModifier(radius: radius, padding: padding))
    }
}

/// 页面背景：底色 + 两团很淡的蓝 / 青环境光（浅色更淡，深色稍亮）
struct AppBackdrop: View {
    var body: some View {
        GeometryReader { geo in
            ZStack {
                Palette.bg
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                Color.adaptive(light: 0x1677FF, lightAlpha: 0.09, dark: 0x2F8BFF, darkAlpha: 0.22),
                                Color.clear,
                            ],
                            center: .center,
                            startRadius: 0,
                            endRadius: geo.size.width * 0.72
                        )
                    )
                    .frame(width: geo.size.width * 1.5, height: geo.size.width * 1.5)
                    .position(x: geo.size.width * 0.05, y: -geo.size.width * 0.12)
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                Color.adaptive(light: 0x00A6FF, lightAlpha: 0.07, dark: 0x00A6FF, darkAlpha: 0.13),
                                Color.clear,
                            ],
                            center: .center,
                            startRadius: 0,
                            endRadius: geo.size.width * 0.62
                        )
                    )
                    .frame(width: geo.size.width * 1.35, height: geo.size.width * 1.35)
                    .position(x: geo.size.width * 1.02, y: geo.size.height * 0.7)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

/// 平台头像方块
struct PlatformAvatar: View {
    let platform: Platform
    var size: CGFloat = 44

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
            .fill(
                LinearGradient(
                    colors: platform.colors,
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .frame(width: size, height: size)
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.16), lineWidth: 1)
            )
            .overlay(
                Text(platform.glyph)
                    .font(.system(size: size * 0.44, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
            )
            .shadow(color: Color.black.opacity(0.16), radius: size * 0.14, y: size * 0.06)
    }
}

/// 主按钮（支付宝蓝渐变 + 白字）
struct FilledButton: View {
    let title: String
    var systemImage: String? = nil
    var gradient: LinearGradient = Palette.accentGradient
    var foreground: Color = .white
    var height: CGFloat = 56
    var disabled: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 15, weight: .heavy))
                }
                Text(title)
                    .font(.system(size: 16.5, weight: .bold))
            }
            .foregroundStyle(foreground)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background(
                RoundedRectangle(cornerRadius: height * 0.32, style: .continuous)
                    .fill(gradient)
                    .opacity(disabled ? 0.35 : 1)
            )
            .shadow(
                color: disabled ? .clear : Color.adaptive(light: 0x1677FF, lightAlpha: 0.26, dark: 0x1677FF, darkAlpha: 0.4),
                radius: 18,
                y: 8
            )
        }
        .buttonStyle(PressScaleStyle())
        .disabled(disabled)
    }
}

/// 描边次按钮
struct OutlineButton: View {
    let title: String
    var systemImage: String? = nil
    var tint: Color = Palette.text
    var height: CGFloat = 56
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 14, weight: .bold))
                }
                Text(title)
                    .font(.system(size: 16, weight: .bold))
            }
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background(
                RoundedRectangle(cornerRadius: height * 0.32, style: .continuous)
                    .fill(Palette.fill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: height * 0.32, style: .continuous)
                    .strokeBorder(tint.opacity(0.22), lineWidth: 1)
            )
        }
        .buttonStyle(PressScaleStyle())
    }
}

struct PressScaleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.88 : 1)
            .animation(.easeOut(duration: 0.16), value: configuration.isPressed)
    }
}

/// 小胶囊标签
struct TagPill: View {
    let text: String
    var color: Color = Palette.text2
    var dot: Bool = false

    var body: some View {
        HStack(spacing: 5) {
            if dot {
                Circle().fill(color).frame(width: 6, height: 6)
            }
            Text(text)
                .font(.system(size: 12, weight: .bold))
                .lineLimit(1)
        }
        .foregroundStyle(color)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Capsule().fill(color.opacity(0.12)))
    }
}

/// 分组标题
struct SectionHeader: View {
    let title: String
    var trailing: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.system(size: 18, weight: .heavy))
                .foregroundStyle(Palette.text)
            Spacer()
            if let trailing {
                Text(trailing)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Palette.text3)
            }
        }
        .padding(.horizontal, 4)
    }
}

/// 设置里的开关行
struct ToggleRow: View {
    let title: String
    var subtitle: String? = nil
    let isOn: Binding<Bool>

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 15.5, weight: .semibold))
                    .foregroundStyle(Palette.text)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.text3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            Toggle("", isOn: isOn)
                .labelsHidden()
                .tint(Palette.accent)
        }
        .padding(.vertical, 11)
    }
}

/// 数值步进行
struct StepperRow: View {
    let title: String
    let subtitle: String
    let valueText: String
    let canDecrease: Bool
    let canIncrease: Bool
    let onDecrease: () -> Void
    let onIncrease: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 15.5, weight: .semibold))
                    .foregroundStyle(Palette.text)
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.text3)
            }
            Spacer(minLength: 6)
            HStack(spacing: 10) {
                stepButton(symbol: "minus", enabled: canDecrease, action: onDecrease)
                Text(valueText)
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                    .foregroundStyle(Palette.text)
                    .frame(minWidth: 54)
                    .multilineTextAlignment(.center)
                stepButton(symbol: "plus", enabled: canIncrease, action: onIncrease)
            }
        }
        .padding(.vertical, 10)
    }

    private func stepButton(symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .heavy))
                .foregroundStyle(enabled ? Palette.accent : Palette.text3.opacity(0.5))
                .frame(width: 32, height: 32)
                .background(Circle().fill(enabled ? Palette.accent.opacity(0.12) : Palette.fill))
        }
        .buttonStyle(PressScaleStyle())
        .disabled(!enabled)
    }
}

// MARK: - 工具函数

func clockString(_ date: Date) -> String {
    let f = DateFormatter()
    f.dateFormat = "HH:mm:ss"
    return f.string(from: date)
}

func relativeText(_ date: Date?) -> String {
    guard let date else { return "尚未扫描" }
    let s = max(0, Int(Date().timeIntervalSince(date)))
    if s < 2 { return "刚刚" }
    if s < 60 { return "\(s) 秒前" }
    let m = s / 60
    if m < 60 { return "\(m) 分钟前" }
    return "\(m / 60) 小时前"
}

func durationText(_ seconds: Int) -> String {
    let s = max(0, seconds)
    let h = s / 3600
    let m = (s % 3600) / 60
    let r = s % 60
    if h > 0 { return String(format: "%d:%02d:%02d", h, m, r) }
    return String(format: "%02d:%02d", m, r)
}
