import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject private var store: AppStore
    @State private var showRingtoneImporter = false
    @State private var showDiagnostics = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                header
                appearanceSection
                reminderSection
                detectSection
                toolsSection
                aboutCard
            }
            .padding(.horizontal, 18)
            .padding(.top, 8)
            .padding(.bottom, 120)
        }
        .fileImporter(
            isPresented: $showRingtoneImporter,
            allowedContentTypes: [.audio],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                if let url = urls.first {
                    store.importCustomRingtone(from: url)
                }
            case .failure:
                store.showBanner("选择文件失败，请重试")
            }
        }
        .alert("屏幕识别诊断", isPresented: $showDiagnostics) {
            Button("好", role: .cancel) {}
        } message: {
            Text(diagnosticText)
        }
    }

    private var diagnosticText: String {
        let mainID = Bundle.main.bundleIdentifier ?? "未知"
        let embedded = Bundle.hasEmbeddedBroadcastExtension
        let extID = Bundle.broadcastExtensionID
        let prefixOK = extID.hasPrefix(mainID + ".")
        let extLine = embedded ? "已嵌入" : "未找到（签名时可能被移除）"
        let prefixLine = prefixOK ? "正常" : "不一致（主包被改过 Bundle ID 时，系统会忽略扩展）"
        return """
        主 App：\(mainID)
        屏幕识别扩展：\(extLine)
        扩展 Bundle ID：\(extID)
        前缀匹配：\(prefixLine)

        在系统「直播屏幕」列表里要选中「盯播」再点「开始直播」；若列表里没有「盯播」，请重启手机或重新安装（Sideloadly 不要改 Bundle ID、不要勾选 Remove Extensions）。
        """
    }

    private var divider: some View {
        Divider().overlay(Palette.stroke)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("设置")
                .font(.system(size: 30, weight: .heavy))
                .foregroundStyle(Palette.text)
            Text("让提醒更合你的习惯。")
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(Palette.text2)
        }
    }

    // MARK: - 外观

    private var appearanceSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "外观", trailing: "默认跟随系统")
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    ForEach(ThemeMode.allCases) { mode in
                        modeButton(mode)
                    }
                }
                Text("跟随系统时，手机切换深色 / 浅色后 App 会自动跟着变；也可以在这里固定用一版。")
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.text3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .glassCard(padding: 14)
        }
    }

    private func modeButton(_ mode: ThemeMode) -> some View {
        let selected = store.themeMode == mode
        return Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                store.themeMode = mode
            }
        } label: {
            VStack(spacing: 6) {
                Image(systemName: mode.symbol)
                    .font(.system(size: 15, weight: .bold))
                Text(mode.title)
                    .font(.system(size: 13, weight: .bold))
            }
            .foregroundStyle(selected ? Color.white : Palette.text2)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(selected ? AnyShapeStyle(Palette.accentGradient) : AnyShapeStyle(Palette.fill))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .strokeBorder(selected ? Color.clear : Palette.stroke, lineWidth: 1)
            )
            .shadow(color: selected ? Palette.accent.opacity(0.25) : .clear, radius: 10, y: 4)
        }
        .buttonStyle(PressScaleStyle())
    }

    // MARK: - 下播提醒

    private var reminderSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "下播提醒")
            VStack(spacing: 0) {
                ToggleRow(
                    title: "循环响铃",
                    subtitle: "静音键打开也会响，音量为媒体音量",
                    isOn: $store.settings.ringEnabled
                )
                divider
                ringtoneRow
                divider
                ToggleRow(
                    title: "振动",
                    subtitle: "响铃时每秒振动一次，直到停止",
                    isOn: $store.settings.vibrateEnabled
                )
                divider
                ToggleRow(
                    title: "全屏闹钟",
                    subtitle: "响铃时 App 在前台会弹出全屏提醒",
                    isOn: $store.settings.fullScreenAlarm
                )
                divider
                ToggleRow(
                    title: "来电式全屏提醒",
                    subtitle: "你在别的 App 或锁屏时，以系统来电样式全屏弹出（接听进盯播 / 拒绝停止）；响铃仍用上面选的铃声",
                    isOn: $store.settings.callStyleAlert
                )
            }
            .glassCard(padding: 16)
        }
    }

    private var ringtoneSubtitle: String {
        switch store.settings.ringtone {
        case .ringtone: return Ringtone.ringtone.subtitle
        case .classic: return Ringtone.classic.subtitle
        case .siren: return Ringtone.siren.subtitle
        case .custom:
            if let name = store.customRingtoneName, !name.isEmpty {
                return "自定义：\(name)"
            }
            return Ringtone.custom.subtitle
        }
    }

    private var ringtoneRow: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text("提醒铃声")
                    .font(.system(size: 15.5, weight: .semibold))
                    .foregroundStyle(Palette.text)
                Text(ringtoneSubtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.text3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 6)

            Button {
                store.previewRingtone()
            } label: {
                Image(systemName: "play.fill")
                    .font(.system(size: 11, weight: .heavy))
                    .foregroundStyle(Palette.accent)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(Palette.accent.opacity(0.12)))
            }
            .buttonStyle(PressScaleStyle())

            Menu {
                ForEach([Ringtone.ringtone, .classic, .siren]) { tone in
                    Button {
                        store.settings.ringtone = tone
                    } label: {
                        if store.settings.ringtone == tone {
                            Label(tone.title, systemImage: "checkmark")
                        } else {
                            Text(tone.title)
                        }
                    }
                }
                Divider()
                Button {
                    showRingtoneImporter = true
                } label: {
                    Label(store.customRingtoneName == nil ? "从文件选择自定义铃声…" : "更换自定义铃声…", systemImage: "folder")
                }
                if let name = store.customRingtoneName, !name.isEmpty {
                    Button {
                        store.settings.ringtone = .custom
                    } label: {
                        if store.settings.ringtone == .custom {
                            Label("使用自定义：\(name)", systemImage: "checkmark")
                        } else {
                            Label("使用自定义：\(name)", systemImage: "music.note")
                        }
                    }
                    Button(role: .destructive) {
                        store.clearCustomRingtone()
                    } label: {
                        Label("清除自定义铃声", systemImage: "trash")
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(store.settings.ringtone.title)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Palette.accent)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Palette.text3)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(Capsule().fill(Palette.accent.opacity(0.10)))
            }
        }
        .padding(.vertical, 11)
    }

    // MARK: - 识别

    private var detectSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "识别")
            VStack(spacing: 0) {
                StepperRow(
                    title: "确认次数",
                    subtitle: "「直播已结束」横幅连续命中几次才提醒",
                    valueText: "\(store.settings.confirmCount) 次",
                    canDecrease: store.settings.confirmCount > 1,
                    canIncrease: store.settings.confirmCount < 5,
                    onDecrease: { store.settings.confirmCount -= 1 },
                    onIncrease: { store.settings.confirmCount += 1 }
                )
                divider
                StepperRow(
                    title: "确认时长",
                    subtitle: "首次命中后至少持续多少秒",
                    valueText: "\(store.settings.confirmSeconds) 秒",
                    canDecrease: store.settings.confirmSeconds > 0,
                    canIncrease: store.settings.confirmSeconds < 8,
                    onDecrease: { store.settings.confirmSeconds -= 1 },
                    onIncrease: { store.settings.confirmSeconds += 1 }
                )
                divider
                ToggleRow(
                    title: "开播确认提醒",
                    subtitle: "第一次读到直播画面时提示一次，不响铃",
                    isOn: $store.settings.notifyLive
                )
                divider
                ToggleRow(
                    title: "保持屏幕常亮",
                    subtitle: "盯播期间不自动锁屏；锁屏会中断识别",
                    isOn: $store.settings.keepScreenOn
                )
            }
            .glassCard(padding: 16)

            Text("核心只认「直播已结束」这些字样：屏幕顶部的大字横幅最优先，其他位置出现时按整屏兜底多复核 1 次、多等 1.5 秒，避免把评论里的「直播结束了吗」误判成下播。修改在下一次开始盯播时生效。")
                .font(.system(size: 12))
                .foregroundStyle(Palette.text3)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 6)
        }
    }

    // MARK: - 工具

    private var toolsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "工具")
            VStack(spacing: 0) {
                toolRow(icon: "viewfinder", title: "识别自检", detail: nil, tint: Palette.accent) {
                    store.showSelfTest = true
                }
                divider
                toolRow(icon: "bell.badge.fill", title: "测试下播提醒", detail: "响铃 / 振动 / 全屏提醒", tint: Palette.danger) {
                    store.testAlarm()
                }
                divider
                toolRow(icon: "waveform.path.ecg", title: "屏幕识别诊断", detail: "扩展 / Bundle ID", tint: Palette.success) {
                    showDiagnostics = true
                }
                divider
                toolRow(icon: "list.bullet.rectangle", title: "识别记录", detail: store.logs.isEmpty ? "暂无" : "\(store.logs.count) 条", tint: Palette.cyan) {
                    store.showLogs = true
                }
                divider
                toolRow(icon: "clock.arrow.circlepath", title: "清空最近链接", detail: store.rooms.isEmpty ? "暂无" : "\(store.rooms.count) 个", tint: Palette.text2) {
                    store.clearRooms()
                }
                divider
                toolRow(icon: "arrow.counterclockwise", title: "恢复默认设置", detail: nil, tint: Palette.text2) {
                    store.resetSettings()
                }
            }
            .glassCard(padding: 16)
        }
    }

    private func toolRow(icon: String, title: String, detail: String?, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(tint.opacity(0.12))
                        .frame(width: 32, height: 32)
                    Image(systemName: icon)
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundStyle(tint)
                }
                Text(title)
                    .font(.system(size: 15.5, weight: .semibold))
                    .foregroundStyle(Palette.text)
                Spacer(minLength: 6)
                if let detail {
                    Text(detail)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(Palette.text3)
                        .lineLimit(1)
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .heavy))
                    .foregroundStyle(Palette.text3)
            }
            .padding(.vertical, 11)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - 关于

    private var aboutCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(Palette.accentGradient)
                        .frame(width: 42, height: 42)
                    Image(systemName: "dot.radiowaves.left.and.right")
                        .font(.system(size: 18, weight: .heavy))
                        .foregroundStyle(.white)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("盯播")
                        .font(.system(size: 17, weight: .heavy))
                        .foregroundStyle(Palette.text)
                    Text("版本 \(AppConfig.version)（Build \(AppConfig.build)）")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Palette.text3)
                }
                Spacer()
            }
            Text("直播结束，叫醒你。\n所有识别都在本机完成：不联网、不保存截图、不上传画面。")
                .font(.system(size: 12.5))
                .foregroundStyle(Palette.text2)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .glassCard(padding: 16)
    }
}
