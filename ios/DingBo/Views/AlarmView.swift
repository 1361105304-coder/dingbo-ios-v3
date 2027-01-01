import SwiftUI
import UIKit

/// 全屏下播提醒：红橙警报色 + 呼吸光环 + 超大停止按钮
struct AlarmView: View {
    @EnvironmentObject private var store: AppStore
    @State private var pulse = false
    @State private var elapsed = 0

    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var subtitle: String {
        if store.isTestAlarmActive {
            return "测试提醒 · 实际下播时会这样叫你"
        }
        if let room = store.activeRoom {
            return "「\(room.title)」已下播"
        }
        return "检测到下播提示，已确认直播结束"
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
                        colors: [Palette.red.opacity(pulse ? 0.55 : 0.28), Color.clear],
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
                    TagPill(
                        text: store.isTestAlarmActive ? "测试提醒" : "盯播提醒",
                        color: Palette.coral.opacity(0.95),
                        dot: true
                    )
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
                            .stroke(Palette.coral.opacity(0.42 - Double(index) * 0.1), lineWidth: 2)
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
                                colors: [Palette.coral, Palette.red],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 136, height: 136)
                        .shadow(color: Palette.red.opacity(0.65), radius: 32, y: 8)

                    Image(systemName: "bell.badge.fill")
                        .font(.system(size: 54, weight: .bold))
                        .foregroundStyle(.white)
                }
                .frame(height: 330)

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

                Button {
                    store.stopAlarm()
                } label: {
                    Text("我知道了，停止响铃")
                        .font(.system(size: 18, weight: .heavy))
                        .foregroundStyle(Color(hex: 0x3B0A08))
                        .frame(maxWidth: .infinity)
                        .frame(height: 60)
                        .background(
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .fill(Color.white)
                        )
                        .shadow(color: Color.white.opacity(0.22), radius: 24, y: 10)
                }
                .buttonStyle(PressScaleStyle())
                .padding(.horizontal, 26)
                .padding(.top, 16)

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
