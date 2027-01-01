import SwiftUI
import UIKit

/// 盯播自有的来电式提醒。它属于盯播所在的 WindowScene，不能覆盖其他 App。
struct AlarmView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    private let blue = Color(hex: 0x3769EF)
    private let deep = Color(hex: 0x0E182A)

    private var roomLine: String {
        guard !store.isTestAlarmActive else { return "下播提醒测试" }
        guard let room = store.activeRoom else { return "盯播已确认下播" }
        return "\(room.platform.name) · \(room.title)"
    }

    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.height < 650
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

                Spacer(minLength: 16)

                // 用盯播自身的眼睛标识和蓝色聚焦环，不模拟 iOS 电话界面的专有布局。
                ZStack {
                    Circle()
                        .strokeBorder(blue.opacity(0.14), lineWidth: 1)
                        .frame(width: compact ? 160 : 210)
                        .scaleEffect(pulse && !reduceMotion ? 1.10 : 1.0)
                    Circle()
                        .fill(blue.opacity(0.16))
                        .frame(width: compact ? 124 : 154)
                    Circle()
                        .fill(LinearGradient(colors: [Color(hex: 0x5985FF), blue],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: compact ? 94 : 118)
                    Image(systemName: "eye")
                        .font(.system(size: compact ? 40 : 48, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .accessibilityHidden(true)

                VStack(spacing: 11) {
                    Text(store.isTestAlarmActive ? "提醒测试" : "直播已结束")
                        .font(.system(size: compact ? 34 : 42, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)

                    Text(roomLine)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(.white.opacity(0.72))
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .padding(.horizontal, 8)

                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        let elapsed = max(0, Int(context.date.timeIntervalSince(store.alarmStartedAt ?? context.date)))
                        Text("已提醒 \(durationText(elapsed))")
                            .font(.system(size: 13, weight: .medium, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.46))
                    }
                    .padding(.top, 5)
                }
                .padding(.top, compact ? 14 : 26)

                Spacer(minLength: 24)

                SlideToStop(title: "向右滑动关闭") {
                    store.stopAlarm()
                }
                .frame(maxWidth: 410)
                .padding(.bottom, 15)

                Text(store.isTestAlarmActive ? "关闭后返回原页面" : "关闭提醒并结束本轮盯播")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.48))
                    .padding(.bottom, compact ? 8 : 22)
            }
            .padding(.horizontal, 28)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background {
            ZStack {
                deep
                RadialGradient(colors: [blue.opacity(0.27), deep.opacity(0)],
                               center: .init(x: 0.50, y: 0.36), startRadius: 8, endRadius: 330)
                LinearGradient(colors: [.clear, .black.opacity(0.28)], startPoint: .center, endPoint: .bottom)
            }
            .ignoresSafeArea()
        }
        .preferredColorScheme(.dark)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) {
                pulse = true
            }
        }
    }
}

/// 只接受滑动关闭；未滑过 85% 自动回弹。为辅助功能提供等效操作。
struct SlideToStop: View {
    let title: String
    let onComplete: () -> Void

    @State private var dragX: CGFloat = 0
    @State private var completed = false
    private let height: CGFloat = 70
    private let handleInset: CGFloat = 5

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
                    .fill(Color(hex: 0xFF6961).opacity(0.16))
                    .frame(width: min(geo.size.width, diameter + handleInset * 2 + dragX))

                Text(title)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.90 * (1 - Double(progress))))
                    .frame(maxWidth: .infinity)
                    .padding(.leading, 18)

                Image(systemName: "chevron.right.2")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.39 * (1 - Double(progress))))
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.trailing, 19)

                ZStack {
                    Circle().fill(Color(hex: 0xFF6961))
                        .shadow(color: .black.opacity(0.22), radius: 8, y: 3)
                    Image(systemName: "bell.slash.fill")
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
                    }
                    .onEnded { _ in
                        guard !completed else { return }
                        if dragX >= travel * 0.85 {
                            completed = true
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            withAnimation(.easeOut(duration: 0.12)) { dragX = travel }
                            onComplete()
                        } else {
                            withAnimation(.spring(response: 0.30, dampingFraction: 0.75)) { dragX = 0 }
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
