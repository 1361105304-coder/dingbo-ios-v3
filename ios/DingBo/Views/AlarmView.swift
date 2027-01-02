import SwiftUI
import UIKit

/// The local alert belongs to DingBo's WindowScene; it cannot draw over other apps.
struct AlarmView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let purple = Color(hex: 0x7561E4)
    private let deep = Color(hex: 0x201A35)

    private var roomLine: String {
        guard !store.isTestAlarmActive else { return "下播提醒测试" }
        guard let room = store.activeRoom else { return "盯播已确认下播" }
        return "\(room.platform.name) · \(room.title)"
    }

    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.height < 650
            let wide = geo.size.width >= 760 && geo.size.width > geo.size.height
            let large = geo.size.width >= 700 && geo.size.height >= 460
            VStack(spacing: 0) {
                HStack(spacing: 7) {
                    Image(systemName: "bell.badge.fill")
                        .font(.system(size: 13, weight: .semibold))
                    Text("盯播提醒")
                        .font(.system(size: 13, weight: .semibold))
                    Spacer()
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        Text(clockString(context.date))
                            .font(.system(size: 13, weight: .medium, design: .monospaced))
                    }
                }
                .foregroundStyle(.white.opacity(0.65))
                .padding(.top, 14)

                Spacer(minLength: 12)

                if wide {
                    HStack(alignment: .center, spacing: 40) {
                        AlarmPulseMark(compact: compact, large: large)
                            .accessibilityHidden(true)
                            .frame(maxWidth: .infinity)
                        VStack(spacing: 26) {
                            alertDetails(large: large, compact: compact)
                            closeControls(large: large, compact: compact)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .frame(maxWidth: 1020)
                    Spacer(minLength: 20)
                } else {
                    AlarmPulseMark(compact: compact, large: large)
                        .accessibilityHidden(true)
                    alertDetails(large: large, compact: compact)
                        .padding(.top, compact ? 8 : 18)
                    Spacer(minLength: compact ? 12 : 24)
                    closeControls(large: large, compact: compact)
                }
            }
            .padding(.horizontal, wide ? 44 : 28)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background {
            ZStack {
                deep
                TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: reduceMotion)) { context in
                    let t = context.date.timeIntervalSinceReferenceDate
                    let glow = reduceMotion ? 0.24 : 0.20 + 0.11 * (1 + sin(t * .pi / 1.4))
                    RadialGradient(colors: [purple.opacity(glow), deep.opacity(0)],
                                   center: .init(x: 0.50, y: 0.36), startRadius: 8, endRadius: 340)
                }
                LinearGradient(colors: [.clear, .black.opacity(0.28)], startPoint: .center, endPoint: .bottom)
            }
            .ignoresSafeArea()
        }
        .preferredColorScheme(.dark)
    }

    private func alertDetails(large: Bool, compact: Bool) -> some View {
        VStack(spacing: 10) {
            Text(store.isTestAlarmActive ? "提醒测试" : "直播已结束")
                .font(.system(size: large ? 52 : (compact ? 34 : 42), weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
            Text(roomLine)
                .font(.system(size: large ? 19 : 16, weight: .medium))
                .foregroundStyle(.white.opacity(0.72))
                .multilineTextAlignment(.center)
                .lineLimit(2)
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let elapsed = max(0, Int(context.date.timeIntervalSince(store.alarmStartedAt ?? context.date)))
                Text("已提醒 \(durationText(elapsed))")
                    .font(.system(size: 13, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.58))
            }
            .padding(.top, 4)
        }
    }

    private func closeControls(large: Bool, compact: Bool) -> some View {
        VStack(spacing: 15) {
            SlideToStop(title: "向右滑动关闭") { store.stopAlarm() }
                .frame(maxWidth: large ? 480 : 410)
            Text(store.isTestAlarmActive ? "关闭后返回原页面" : "关闭提醒并结束本轮盯播")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white.opacity(0.48))
        }
        .padding(.bottom, compact ? 8 : 22)
    }
}

/// Staggered expansion, fading wave rings and subtle icon breathing driven by the actual clock.
/// No animation state toggles are required, so returning to the App restarts the visual immediately.
private struct AlarmPulseMark: View {
    let compact: Bool
    let large: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let violet = Color(hex: 0x9B86FF)
    private let mint = Color(hex: 0xA0F3D2)

    var body: some View {
        let field: CGFloat = large ? 290 : (compact ? 162 : 230)
        let iconSize: CGFloat = large ? 140 : (compact ? 86 : 110)
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let breath = reduceMotion ? 0.0 : (1 + sin(t * .pi / 1.2)) / 2
            ZStack {
                Circle().fill(violet.opacity(0.09 + 0.09 * breath))
                    .frame(width: iconSize * 1.55, height: iconSize * 1.55)
                    .blur(radius: 10)
                ForEach(0..<3, id: \.self) { index in
                    let shift = Double(index) / 3
                    let phase = reduceMotion ? 0.20 + shift * 0.65 : (t / 2.5 + shift).truncatingRemainder(dividingBy: 1)
                    let diameter = iconSize * 1.18 + (field - iconSize * 1.18) * CGFloat(phase)
                    Circle()
                        .strokeBorder(violet.opacity((1 - phase) * 0.62), lineWidth: 1.5)
                        .frame(width: diameter, height: diameter)
                }
                Image("LaunchMark")
                    .resizable().scaledToFit()
                    .frame(width: iconSize, height: iconSize)
                    .scaleEffect(CGFloat(1 + 0.065 * breath))
                    .shadow(color: violet.opacity(0.25 + 0.30 * breath), radius: 18, y: 0)
                // Two small status bars echo the existing play mark. Purely decorative, not an audio meter.
                HStack(spacing: 3) {
                    ForEach(0..<5, id: \.self) { i in
                        let level = reduceMotion ? 0.6 : (1 + sin(t * 4.5 + Double(i) * 0.8)) / 2
                        Capsule().fill(mint.opacity(0.8)).frame(width: 3, height: 4 + 11 * CGFloat(level))
                    }
                }
                .frame(height: 15)
                .offset(y: iconSize * 0.72)
            }
            .frame(width: field, height: field)
        }
        .frame(width: field, height: field)
    }
}

/// Slide to stop: live progress, animated directional cue, threshold haptic and spring return.
struct SlideToStop: View {
    let title: String
    let onComplete: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dragX: CGFloat = 0
    @State private var completed = false
    @State private var crossedThreshold = false
    private let height: CGFloat = 70
    private let handleInset: CGFloat = 5
    private let coral = Color(hex: 0xFF6961)

    var body: some View {
        GeometryReader { geo in
            let diameter = height - 2 * handleInset
            let travel = max(1, geo.size.width - diameter - 2 * handleInset)
            let progress = min(1, dragX / travel)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.09))
                    .overlay { Capsule().strokeBorder(Color.white.opacity(0.16), lineWidth: 1) }
                Capsule()
                    .fill(LinearGradient(colors: [coral.opacity(0.22), coral.opacity(0.07)], startPoint: .leading, endPoint: .trailing))
                    .frame(width: min(geo.size.width, diameter + handleInset * 2 + dragX))

                Text(crossedThreshold ? "松手关闭" : title)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white.opacity(crossedThreshold ? 0.95 : 0.90 * (1 - Double(progress))))
                    .frame(maxWidth: .infinity)
                    .padding(.leading, 18)

                TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: reduceMotion || dragX > 0 || completed)) { context in
                    let phase = reduceMotion || dragX > 0 ? 0.5 : (1 + sin(context.date.timeIntervalSinceReferenceDate * .pi * 1.6)) / 2
                    Image(systemName: "chevron.right.2")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white.opacity((0.30 + 0.48 * phase) * (1 - Double(progress))))
                        .offset(x: reduceMotion ? 0 : 5 * CGFloat(phase))
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .padding(.trailing, 19)
                }

                ZStack {
                    Circle().fill(coral)
                        .shadow(color: coral.opacity(crossedThreshold ? 0.66 : 0.24), radius: crossedThreshold ? 12 : 5, y: 0)
                    Image(systemName: crossedThreshold ? "checkmark" : "bell.slash.fill")
                        .font(.system(size: 21, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .frame(width: diameter, height: diameter)
                .offset(x: handleInset + dragX)
            }
            .frame(height: height)
            .contentShape(Capsule())
            .gesture(
                DragGesture(minimumDistance: 4)
                    .onChanged { value in
                        guard !completed else { return }
                        dragX = min(max(0, value.translation.width), travel)
                        let reached = dragX >= travel * 0.85
                        if reached && !crossedThreshold {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        }
                        crossedThreshold = reached
                    }
                    .onEnded { _ in
                        guard !completed else { return }
                        if dragX >= travel * 0.85 {
                            completed = true
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            onComplete()
                        } else {
                            crossedThreshold = false
                            if reduceMotion { dragX = 0 }
                            else { withAnimation(.spring(response: 0.30, dampingFraction: 0.75)) { dragX = 0 } }
                        }
                    }
            )
            .accessibilityElement()
            .accessibilityLabel(title)
            .accessibilityHint("关闭下播提醒")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction {
                guard !completed else { return }
                completed = true
                onComplete()
            }
        }
        .frame(height: height)
    }
}
