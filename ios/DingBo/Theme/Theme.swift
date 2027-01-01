import SwiftUI

// MARK: - 色彩

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        let r = Double((hex >> 16) & 0xFF) / 255
        let g = Double((hex >> 8) & 0xFF) / 255
        let b = Double(hex & 0xFF) / 255
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}

enum Palette {
    static let bg = Color(hex: 0x07080C)
    static let bgLift = Color(hex: 0x11131C)
    static let cardTop = Color.white.opacity(0.075)
    static let cardBottom = Color.white.opacity(0.038)
    static let stroke = Color.white.opacity(0.085)
    static let strokeStrong = Color.white.opacity(0.16)

    static let text = Color(hex: 0xF5F6FA)
    static let text2 = Color(hex: 0x9AA1B2)
    static let text3 = Color(hex: 0x636B7C)

    static let amber = Color(hex: 0xFFB45C)
    static let coral = Color(hex: 0xFF6B5B)
    static let red = Color(hex: 0xFF453A)
    static let violet = Color(hex: 0x9387FF)
    static let mint = Color(hex: 0x4FE0B0)

    static let sunset = LinearGradient(
        colors: [Color(hex: 0xFFC56B), Color(hex: 0xFF6B5B)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
    static let sunsetFlat = Color(hex: 0xFF8E5C)
    static let violetGradient = LinearGradient(
        colors: [Color(hex: 0x9B8FFF), Color(hex: 0x6C63FF)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

extension Platform {
    var colors: [Color] {
        switch self {
        case .douyin: return [Color(hex: 0x2C3040), Color(hex: 0x0B0C12)]
        case .kuaishou: return [Color(hex: 0xFF7A2F), Color(hex: 0xF04300)]
        case .xiaohongshu: return [Color(hex: 0xFF5A78), Color(hex: 0xE41E46)]
        case .taobao: return [Color(hex: 0xFF9838), Color(hex: 0xFF5000)]
        case .tmall: return [Color(hex: 0xFF4D5E), Color(hex: 0xC2000F)]
        case .bilibili: return [Color(hex: 0xFF9DBB), Color(hex: 0xF25E8D)]
        }
    }
}

extension WatchPhase {
    var accent: Color {
        switch self {
        case .idle: return Palette.text3
        case .armed: return Palette.amber
        case .live: return Palette.coral
        case .reviewing: return Palette.violet
        case .ended: return Palette.red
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
        case .live: return Palette.coral
        case .review: return Palette.violet
        case .ended: return Palette.red
        case .warning: return Palette.amber
        }
    }
}

// MARK: - 通用组件

/// 半透明玻璃卡片
struct GlassCardModifier: ViewModifier {
    var radius: CGFloat = 26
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
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(Palette.stroke, lineWidth: 1)
            )
    }
}

extension View {
    func glassCard(radius: CGFloat = 26, padding: CGFloat = 18) -> some View {
        modifier(GlassCardModifier(radius: radius, padding: padding))
    }
}

/// 页面背景：深空底色 + 两团环境光
struct AppBackdrop: View {
    var body: some View {
        GeometryReader { geo in
            ZStack {
                Palette.bg
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color(hex: 0xFF8A4C).opacity(0.16), Color.clear],
                            center: .center,
                            startRadius: 0,
                            endRadius: geo.size.width * 0.7
                        )
                    )
                    .frame(width: geo.size.width * 1.5, height: geo.size.width * 1.5)
                    .position(x: geo.size.width * 0.05, y: -geo.size.width * 0.1)
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color(hex: 0x6C63FF).opacity(0.14), Color.clear],
                            center: .center,
                            startRadius: 0,
                            endRadius: geo.size.width * 0.65
                        )
                    )
                    .frame(width: geo.size.width * 1.4, height: geo.size.width * 1.4)
                    .position(x: geo.size.width * 1.0, y: geo.size.height * 0.72)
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
            .shadow(color: platform.colors.last?.opacity(0.35) ?? .clear, radius: size * 0.18, y: size * 0.08)
    }
}

/// 主按钮（暖色渐变）
struct FilledButton: View {
    let title: String
    var systemImage: String? = nil
    var gradient: LinearGradient = Palette.sunset
    var foreground: Color = Color(hex: 0x1B0F06)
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
                    .font(.system(size: 16.5, weight: .heavy))
            }
            .foregroundStyle(foreground)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background(
                RoundedRectangle(cornerRadius: height * 0.34, style: .continuous)
                    .fill(gradient)
                    .opacity(disabled ? 0.35 : 1)
            )
            .shadow(color: disabled ? .clear : Color(hex: 0xFF7A55).opacity(0.28), radius: 18, y: 8)
        }
        .buttonStyle(PressScaleStyle())
        .disabled(disabled)
    }
}

/// 描边按钮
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
                RoundedRectangle(cornerRadius: height * 0.34, style: .continuous)
                    .fill(Color.white.opacity(0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: height * 0.34, style: .continuous)
                    .strokeBorder(tint.opacity(0.32), lineWidth: 1)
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
        .background(Capsule().fill(color.opacity(0.13)))
    }
}

/// 分组标题
struct SectionHeader: View {
    let title: String
    var trailing: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.system(size: 19, weight: .heavy))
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
                .tint(Color(hex: 0xFF8A55))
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
                .foregroundStyle(enabled ? Palette.text : Palette.text3.opacity(0.5))
                .frame(width: 32, height: 32)
                .background(Circle().fill(Color.white.opacity(enabled ? 0.10 : 0.04)))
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
