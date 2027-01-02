import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        GeometryReader { geometry in
            let wide = geometry.size.width >= 820
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: wide ? 24 : 16) {
                    header
                    if wide {
                        HStack(alignment: .top, spacing: 24) {
                            WatchHeroCard()
                                .frame(maxWidth: .infinity, alignment: .topLeading)
                            VStack(alignment: .leading, spacing: 20) {
                                RoomInputCard()
                                RecentRoomsCard()
                            }
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                        }
                    } else {
                        WatchHeroCard()
                        RoomInputCard()
                        RecentRoomsCard()
                    }
                }
                .frame(maxWidth: wide ? 1140 : 640, alignment: .leading)
                .padding(.horizontal, wide ? 32 : 18)
                .padding(.top, wide ? 24 : 8)
                .padding(.bottom, 120)
                .frame(maxWidth: .infinity)
            }
        }
    }

    // MARK: - 顶部品牌栏

    private var header: some View {
        HStack(spacing: 12) {
            Image("LaunchMark")
                .resizable().scaledToFit()
                .frame(width: 44, height: 44)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text("盯播")
                    .font(.system(size: 25, weight: .heavy))
                    .foregroundStyle(Palette.text)
                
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
    @State private var showQuality = false
    @State private var draftQuality: RecordingQuality = .hd
    @State private var showSystemPicker = false
    private var busy: Bool { store.monitoring || store.awaitingBroadcast }
    private var phase: WatchPhase { store.watchPhase }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .center, spacing: 15) {
                ZStack {
                    Circle().fill(phase.accent.opacity(0.12)).frame(width: 76, height: 76)
                    Circle().strokeBorder(phase.accent.opacity(0.25), lineWidth: 2).frame(width: 62, height: 62)
                    Image(systemName: phase.symbol).font(.system(size: 28, weight: .semibold))
                        .foregroundStyle(phase.accent)
                }
                VStack(alignment: .leading, spacing: 5) {
                    Text(store.monitoring ? phase.headline : store.awaitingBroadcast ? "等待授权" : "准备盯播")
                        .font(.system(size: 27, weight: .bold))
                        .foregroundStyle(Palette.text)
                    if let room = store.activeRoom {
                        Text(room.title).lineLimit(1).font(.subheadline).foregroundStyle(Palette.text2)
                    } else {
                        Text(store.monitoring ? "正在识别直播画面" : "进入直播间后启动")
                            .font(.subheadline).foregroundStyle(Palette.text2)
                    }
                    if store.monitoring {
                        TimelineView(.periodic(from: .now, by: 1)) { context in
                            Text(durationText(Int(max(0, context.date.timeIntervalSince(store.watchStartedAt ?? context.date)))) + "  ·  " + String(store.scans) + " 次扫描")
                                .font(.caption.monospacedDigit()).foregroundStyle(Palette.text3)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            if phase == .reviewing {
                Label("复核 " + String(store.hits) + "/" + String(store.need), systemImage: "waveform.badge.magnifyingglass")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Palette.warning)
            }
            Divider()
            recordingRow
            if store.monitoring {
                HStack(spacing: 10) {
                    OutlineButton(title: "停止盯播", systemImage: "stop.fill", tint: Palette.text, height: 52) { store.stopMonitoring() }
                    FilledButton(title: "回直播间", systemImage: "arrow.up.right", height: 52) { store.returnToRoom() }
                }
            } else {
                FilledButton(title: "开始盯播", systemImage: "play.fill", height: 54) {
                    store.prepareForStart()
                    BroadcastStarter.start()
                }
                .disabled(store.awaitingBroadcast)
                HStack {
                    Text("系统屏幕识别 · 本机处理")
                        .font(.caption).foregroundStyle(Palette.text3)
                    Spacer()
                    Button("系统按钮") { showSystemPicker.toggle() }
                        .font(.caption.weight(.semibold)).foregroundStyle(Palette.accent)
                }
                if showSystemPicker { BroadcastPickerView().frame(maxWidth: .infinity) }
            }
        }
        .glassCard(radius: 22, padding: 20)
        .sheet(isPresented: $showQuality) {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Text("录制画质").font(.title2.bold())
                    Spacer()
                    Button("取消") { showQuality = false }.foregroundStyle(Palette.text2)
                }
                Text("录制屏幕及直播声音，结束后保存至相册。")
                    .font(.subheadline).foregroundStyle(Palette.text2)
                ForEach(RecordingQuality.allCases) { q in
                    Button {
                        draftQuality = q
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(q.title).font(.headline).foregroundStyle(Palette.text)
                                Text(q.subtitle).font(.caption).foregroundStyle(Palette.text2)
                            }
                            Spacer()
                            Image(systemName: draftQuality == q ? "checkmark.circle.fill" : "circle")
                                .font(.title3).foregroundStyle(draftQuality == q ? Palette.accent : Palette.text3)
                        }.padding(15).background(Palette.fill, in: RoundedRectangle(cornerRadius: 14))
                    }.buttonStyle(.plain)
                }
                FilledButton(title: "开启录像", systemImage: "video.fill", height: 54) {
                    let q = draftQuality
                    showQuality = false
                    Task { await store.enableRecording(q) }
                }
            }
            .padding(24)
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
    }

    private var recordingRow: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 12) {
                Image(systemName: "video")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(store.recordingEnabled ? Palette.danger : Palette.text2)
                    .frame(width: 40, height: 40)
                    .background(Palette.fill, in: RoundedRectangle(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 4) {
                    Text("同时录像").font(.headline).foregroundStyle(Palette.text)
                    Text(store.recordingStatus ?? (store.recordingEnabled ? "盯播 + 录像" : "仅盯播，不保存画面"))
                        .font(.caption).foregroundStyle(Palette.text2)
                }
                Spacer()
                Toggle("同时录像", isOn: Binding(get: { store.recordingEnabled }, set: { enabled in
                    if enabled { draftQuality = .hd; showQuality = true }
                    else { store.recordingEnabled = false }
                }))
                .labelsHidden().tint(Palette.accent).disabled(busy)
            }
            if store.recordingEnabled {
                Button {
                    draftQuality = store.recordingQuality
                    showQuality = true
                } label: {
                    HStack {
                        Text("录制画质").foregroundStyle(Palette.text2)
                        Spacer()
                        Text(store.recordingQuality.title).fontWeight(.semibold).foregroundStyle(Palette.text)
                        if !busy { Image(systemName: "chevron.right").font(.caption).foregroundStyle(Palette.text3) }
                    }.font(.subheadline).padding(12)
                    .background(Palette.fill, in: RoundedRectangle(cornerRadius: 12))
                }.buttonStyle(.plain).disabled(busy)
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

