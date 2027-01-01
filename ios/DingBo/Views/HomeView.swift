import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                header
                WatchHeroCard()
                RoomInputCard()
                RecentRoomsCard()
                footer
            }
            .padding(.horizontal, 18)
            .padding(.top, 8)
            .padding(.bottom, 120)
        }
    }

    // MARK: - 顶部品牌栏

    private var header: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Palette.accentGradient)
                    .frame(width: 40, height: 40)
                    .shadow(color: Palette.accent.opacity(0.28), radius: 12, y: 5)
                Image(systemName: "dot.radiowaves.left.and.right")
                    .font(.system(size: 17, weight: .heavy))
                    .foregroundStyle(.white)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text("盯播")
                    .font(.system(size: 25, weight: .heavy))
                    .foregroundStyle(Palette.text)
                Text("直播结束，叫醒你")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Palette.text3)
            }
            Spacer()
            Button {
                store.showSelfTest = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "viewfinder")
                        .font(.system(size: 12.5, weight: .bold))
                    Text("自检")
                        .font(.system(size: 13, weight: .bold))
                }
                .foregroundStyle(Palette.accent)
                .padding(.horizontal, 13)
                .padding(.vertical, 9)
                .background(Capsule().fill(Palette.accent.opacity(0.10)))
                .overlay(Capsule().strokeBorder(Palette.accent.opacity(0.18), lineWidth: 1))
            }
            .buttonStyle(PressScaleStyle())
        }
    }

    // MARK: - 底部小入口

    private var footer: some View {
        HStack(spacing: 10) {
            Button {
                store.showLogs = true
            } label: {
                footerChip(icon: "list.bullet.rectangle", text: store.logs.isEmpty ? "识别记录" : "识别记录 \(store.logs.count)")
            }
            Button {
                store.showUsage = true
            } label: {
                footerChip(icon: "book", text: "使用说明")
            }
            Spacer()
        }
        .padding(.top, 2)
    }

    private func footerChip(icon: String, text: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
            Text(text)
                .font(.system(size: 13, weight: .semibold))
        }
        .foregroundStyle(Palette.text2)
        .padding(.horizontal, 13)
        .padding(.vertical, 9)
        .background(Capsule().fill(Palette.fill))
        .overlay(Capsule().strokeBorder(Palette.stroke, lineWidth: 1))
    }
}

// MARK: - 守夜主卡

struct WatchHeroCard: View {
    @EnvironmentObject private var store: AppStore
    @State private var showSystemPicker = false

    private var phase: WatchPhase { store.watchPhase }

    private var signalInfo: (text: String, color: Color) {
        if phase == .reviewing {
            return ("复核中：已命中 \(store.hits)/\(store.need) 次，稳定后立即响铃", Palette.warning)
        }
        if phase == .ended {
            return ("已确认下播", Palette.danger)
        }
        if !store.lastMatched.isEmpty {
            let zone = store.lastZone == "top" ? "顶部横幅" : "整屏识别"
            return ("刚才识别到「\(store.lastMatched)」· \(zone)", Palette.text2)
        }
        return ("正在识别画面 · 约 0.9 秒一次 · 切回直播 App 并保持亮屏", Palette.text3)
    }

    var body: some View {
        VStack(spacing: 0) {
            topRow
            WatchDial(
                phase: phase,
                startedAt: store.watchStartedAt,
                hits: store.hits,
                need: store.need
            )
            .padding(.top, 14)
            .padding(.bottom, 12)
            roomLine
            cta
                .padding(.top, 14)
        }
        .padding(20)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 32, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Palette.heroTop, Palette.heroBottom],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [phase.accent.opacity(phase == .idle ? 0.05 : 0.13), Color.clear],
                            center: .center,
                            startRadius: 0,
                            endRadius: 180
                        )
                    )
                    .frame(width: 360, height: 360)
                    .blur(radius: 12)
                    .offset(y: 14)
            }
            .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
            .shadow(color: Palette.shadow, radius: 26, x: 0, y: 14)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 32, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            phase.accent.opacity(phase == .idle ? 0.20 : 0.5),
                            Palette.stroke,
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
    }

    private var topRow: some View {
        HStack {
            HStack(spacing: 6) {
                Circle()
                    .fill(phase.accent)
                    .frame(width: 7, height: 7)
                Text(store.monitoring ? store.statusLabel : "未布防")
                    .font(.system(size: 12.5, weight: .heavy))
                    .foregroundStyle(phase == .idle ? Palette.text2 : phase.accent)
                    .lineLimit(1)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(Capsule().fill(phase.accent.opacity(phase == .idle ? 0.08 : 0.12)))

            Spacer()

            if store.monitoring {
                HStack(spacing: 5) {
                    Image(systemName: "viewfinder")
                        .font(.system(size: 11, weight: .bold))
                    Text("已扫描 \(store.scans) 次")
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                }
                .foregroundStyle(Palette.text3)
            } else {
                HStack(spacing: 5) {
                    Image(systemName: "lock.shield.fill")
                        .font(.system(size: 11, weight: .bold))
                    Text("本机识别 · 不上传")
                        .font(.system(size: 12, weight: .semibold))
                }
                .foregroundStyle(Palette.text3)
            }
        }
    }

    private var roomLine: some View {
        HStack(spacing: 10) {
            if let room = store.activeRoom {
                PlatformAvatar(platform: room.platform, size: 30)
                VStack(alignment: .leading, spacing: 1) {
                    Text(room.title)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Palette.text)
                        .lineLimit(1)
                    Text(room.subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.text3)
                        .lineLimit(1)
                }
            } else {
                Image(systemName: "link")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Palette.text3)
                Text("还没选定直播间 · 用链接打开后显示主播")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Palette.text2)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(Palette.fill)
        )
    }

    @ViewBuilder
    private var cta: some View {
        if store.monitoring {
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    OutlineButton(title: "停止", systemImage: "stop.fill", tint: Palette.text, height: 54) {
                        store.stopMonitoring()
                    }
                    .frame(width: 112)

                    FilledButton(title: "回到直播间", systemImage: "arrow.up.right.square.fill", height: 54) {
                        store.returnToRoom()
                    }
                }
                Text(signalInfo.text)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(signalInfo.color)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } else {
            VStack(spacing: 10) {
                FilledButton(title: "我已进房，开始盯播", systemImage: "record.circle", height: 58) {
                    store.prepareForStart()
                    BroadcastStarter.start()
                }
                Text("会弹出系统录屏确认，选「盯播」并点「开始直播」\n然后切回直播 App，下播时立刻响铃提醒")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Palette.text3)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        showSystemPicker.toggle()
                    }
                } label: {
                    Text(showSystemPicker ? "收起系统按钮" : "弹窗没出来？用系统按钮启动")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(Palette.accent)
                        .underline()
                }
                .buttonStyle(.plain)

                if showSystemPicker {
                    VStack(spacing: 8) {
                        BroadcastPickerView()
                        Text("点上面的圆点 → 选「盯播」→ 点「开始直播」")
                            .font(.system(size: 12))
                            .foregroundStyle(Palette.text2)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.top, 2)
                }
            }
        }
    }
}

// MARK: - 状态圆环

struct WatchDial: View {
    let phase: WatchPhase
    let startedAt: Date?
    let hits: Int
    let need: Int

    private var speed: Double {
        switch phase {
        case .armed: return 24
        case .live: return 44
        case .reviewing: return 140
        case .idle, .ended: return 0
        }
    }

    private var subtitle: String {
        switch phase {
        case .idle: return "进房后点下方按钮"
        case .armed: return "已布防，等待「直播已结束」"
        case .live: return "画面正常，盯着下播"
        case .reviewing: return "命中 \(hits)/\(need) · 正在复核"
        case .ended: return "检测到「直播已结束」"
        }
    }

    var body: some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            phase == .idle ? Palette.track.opacity(0.7) : phase.accent.opacity(0.09),
                            Color.clear,
                        ],
                        center: .center,
                        startRadius: 26,
                        endRadius: 118
                    )
                )
                .frame(width: 236, height: 236)

            Circle()
                .stroke(Palette.track, lineWidth: 11)
                .frame(width: 214, height: 214)

            if phase != .idle && speed > 0 {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
                    let t = context.date.timeIntervalSinceReferenceDate
                    let angle = (t * speed).truncatingRemainder(dividingBy: 360)
                    Circle()
                        .trim(from: 0, to: phase == .reviewing ? 0.26 : 0.34)
                        .stroke(
                            AngularGradient(
                                gradient: Gradient(colors: [
                                    phase.accent.opacity(0.0),
                                    phase.accent.opacity(0.55),
                                    phase.accent,
                                ]),
                                center: .center
                            ),
                            style: StrokeStyle(lineWidth: 11, lineCap: .round)
                        )
                        .frame(width: 214, height: 214)
                        .rotationEffect(.degrees(angle))
                }
                .frame(width: 214, height: 214)
            }

            if phase == .ended {
                Circle()
                    .stroke(Palette.danger.opacity(0.75), lineWidth: 11)
                    .frame(width: 214, height: 214)
            }

            VStack(spacing: 6) {
                Image(systemName: phase.symbol)
                    .font(.system(size: 25, weight: .bold))
                    .foregroundStyle(phase.accent)
                Text(phase.headline)
                    .font(.system(size: 29, weight: .heavy))
                    .foregroundStyle(Palette.text)
                Text(subtitle)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(phase == .idle ? Palette.text3 : phase.accent)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .padding(.horizontal, 16)
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text(timerText(now: context.date))
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(Palette.text3)
                }
            }
        }
        .frame(width: 236, height: 236)
    }

    private func timerText(now: Date) -> String {
        guard phase != .idle, let startedAt else { return "00:00" }
        return "已盯 " + durationText(Int(max(0, now.timeIntervalSince(startedAt))))
    }
}
