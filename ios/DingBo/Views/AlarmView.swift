import SwiftUI
import UIKit

/// 全屏下播提醒：红橙警报色 + 呼吸光环 + 滑动停止
struct AlarmView: View {
    @EnvironmentObject private var store: AppStore
    @State private var pulse = false
    @State private var elapsed = 0

    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    private let alarmCoral = Color(hex: 0xFF6B5B)
    private let alarmRed = Color(hex: 0xFF453A)

    private var subtitle: String {
        if store.isTestAlarmActive {
            return "测试提醒 · 实际下播时会这样叫你"
        }
        if let room = store.activeRoom {
            return "「\(room.title)」已下播"
        }
        return "检测到「直播已结束」，已确认下播"
    }

    private var matchedLine: String? {
        guard !store.lastMatched.isEmpty else { return nil }
        let zone = store.lastZone == "top" ? "顶部横幅" : "整屏识别"
        return "命中「\(store.lastMatched)」· \(zone)"
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(hex: 0x2B0B08), Color(hex: 0x0B0406)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            Circle()
                .fill(
                    RadialGradient(
                        colors: [alarmRed.opacity(pulse ? 0.55 : 0.28), Color.clear],
                        center: .center,
                        startRadius: 10,
                        endRadius: 250
                    )
                )
                .frame(width: 520, height: 520)
                .blur(radius: 30)
                .offset(y: -130)
                .allowsHitTesting(false)

            VStack(spacing: 0) {
                HStack {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(alarmCoral)
                            .frame(width: 6, height: 6)
                        Text(store.isTestAlarmActive ? "测试提醒" : "盯播提醒")
                            .font(.system(size: 12, weight: .bold))
                    }
                    .foregroundStyle(Color(hex: 0xFF9A8C))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(alarmCoral.opacity(0.18)))

                    Spacer()
                    Text(clockString(Date()))
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.55))
                }
                .padding(.horizontal, 24)
                .padding(.top, 10)

                Spacer(minLength: 10)

                ZStack {
                    ForEach(0..<3, id: \.self) { index in
                        Circle()
                            .stroke(alarmCoral.opacity(0.42 - Double(index) * 0.1), lineWidth: 2)
                            .frame(
                                width: 176 + CGFloat(index) * 56,
                                height: 176 + CGFloat(index) * 56
                            )
                            .scaleEffect(pulse ? 1.05 : 0.94)
                            .opacity(pulse ? 0.9 : 0.4)
                            .animation(
                                .easeInOut(duration: 1.15)
                                    .repeatForever(autoreverses: true)
                                    .delay(Double(index) * 0.16),
                                value: pulse
                            )
                    }

                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [alarmCoral, alarmRed],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 136, height: 136)
                        .shadow(color: alarmRed.opacity(0.65), radius: 32, y: 8)

                    Image(systemName: "bell.badge.fill")
                        .font(.system(size: 54, weight: .bold))
                        .foregroundStyle(.white)
                }
                .frame(height: 320)

                Text("直播已结束")
                    .font(.system(size: 40, weight: .heavy))
                    .foregroundStyle(.white)
                    .padding(.top, 4)

                Text(subtitle)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.78))
                    .multilineTextAlignment(.center)
                    .padding(.top, 12)
                    .padding(.horizontal, 28)

                if let matchedLine {
                    HStack(spacing: 5) {
                        Image(systemName: "quote.opening")
                            .font(.system(size: 11, weight: .bold))
                        Text(matchedLine)
                            .font(.system(size: 12.5, weight: .medium))
                    }
                    .foregroundStyle(.white.opacity(0.5))
                    .padding(.top, 10)
                }

                Spacer(minLength: 10)

                Text("已响铃 \(durationText(elapsed)) · 请调高媒体音量")
                    .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.55))

                SlideToStop(title: "滑动来停止响铃") {
                    store.stopAlarm()
                }
                .padding(.horizontal, 26)
                .padding(.top, 14)

                Text(store.isTestAlarmActive ? "测试结束后会回到原来的状态" : "停止后会自动结束本轮盯播")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.45))
                    .padding(.top, 12)
                    .padding(.bottom, 22)
            }
            .padding(.top, 8)
        }
        .onAppear {
            pulse = true
            let generator = UINotificationFeedbackGenerator()
            generator.notificationOccurred(.success)
        }
        .onReceive(timer) { _ in
            elapsed += 1
        }
    }
}

/// 滑动停止滑块：拖到最右端松手触发，未到终点自动回弹
struct SlideToStop: View {
    let title: String
    let onComplete: () -> Void

    @State private var dragX: CGFloat = 0
    @State private var completed = false
    private let height: CGFloat = 64

    var body: some View {
        GeometryReader { geo in
            let travel = max(1, geo.size.width - height)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.18))
                Capsule()
                    .strokeBorder(Color.white.opacity(0.34), lineWidth: 1)

                Text(title)
                    .font(.system(size: 16.5, weight: .bold))
                    .foregroundStyle(.white.opacity(completed ? 0.3 : 0.92))
                    .frame(maxWidth: .infinity)
                    .offset(x: dragX * 0.22)

                // 右侧提示箭头
                HStack(spacing: 2) {
                    ForEach(0..<2, id: \.self) { index in
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .heavy))
                            .foregroundStyle(.white.opacity(0.32 - Double(index) * 0.12))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.trailing, 22)
                .opacity(completed ? 0 : 1)

                // 滑块
                ZStack {
                    Circle()
                        .fill(Color.white)
                        .frame(width: height - 8, height: height - 8)
                        .shadow(color: .black.opacity(0.28), radius: 10, y: 4)
                    Image(systemName: "chevron.right.2")
                        .font(.system(size: 16, weight: .heavy))
                        .foregroundStyle(Color(hex: 0x3B0A08))
                }
                .frame(width: height, height: height)
                .offset(x: 2 + dragX)
            }
            .frame(height: height)
            .contentShape(Capsule())
            .gesture(
                DragGesture(minimumDistance: 3)
                    .onChanged { value in
                        guard !completed else { return }
                        dragX = min(max(0, value.translation.width), travel)
                    }
                    .onEnded { _ in
                        guard !completed else { return }
                        if dragX >= travel * 0.8 {
                            completed = true
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            withAnimation(.easeOut(duration: 0.16)) {
                                dragX = travel
                            }
                            Task { @MainActor in
                                try? await Task.sleep(nanoseconds: 180_000_000)
                                onComplete()
                            }
                        } else {
                            withAnimation(.spring(response: 0.32, dampingFraction: 0.72)) {
                                dragX = 0
                            }
                        }
                    }
            )
            .accessibilityElement()
            .accessibilityLabel(title)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction {
                onComplete()
            }
        }
        .frame(height: height)
    }
}
