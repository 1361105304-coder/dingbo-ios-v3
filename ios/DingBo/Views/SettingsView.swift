import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject private var store: AppStore
    @State private var showDiagnostics = false
    @State private var showRingtoneImporter = false

    var body: some View {
        GeometryReader { geometry in
            let wide = geometry.size.width >= 820
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    if wide {
                        HStack(alignment: .top, spacing: 24) {
                            VStack(alignment: .leading, spacing: 18) {
                                appearanceSection
                                reminderSection
                            }
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                            VStack(alignment: .leading, spacing: 18) {
                                detectSection
                                toolsSection
                                aboutCard
                            }
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                        }
                    } else {
                        appearanceSection
                        reminderSection
                        detectSection
                        toolsSection
                        aboutCard
                    }
                }
                .frame(maxWidth: wide ? 1140 : 640, alignment: .leading)
                .padding(.horizontal, wide ? 32 : 18)
                .padding(.top, wide ? 24 : 8)
                .padding(.bottom, 120)
                .frame(maxWidth: .infinity)
            }
        }
        .fileImporter(isPresented: $showRingtoneImporter,
                      allowedContentTypes: [.audio, UTType(filenameExtension: "m4r") ?? .audio]) { result in
            switch result {
            case .success(let url):
                Task { await store.importRingtone(from: url) }
            case .failure(let error):
                store.showBanner("无法选择文件：\(error.localizedDescription)")
            }
        }
        .onDisappear { store.stopRingtonePreview() }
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
            
        }
    }

    // MARK: - 外观

    private var appearanceSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "外观")
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    ForEach(ThemeMode.allCases) { mode in
                        modeButton(mode)
                    }
                }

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
                    title: "提醒响铃",
                    subtitle: "使用所选铃声",
                    isOn: $store.settings.ringEnabled
                )
                divider
                ringtoneRow
                divider
                ToggleRow(
                    title: "振动",
                    subtitle: UIDevice.current.userInterfaceIdiom == .pad ? "部分设备不支持振动，以响铃为主" : nil,
                    isOn: $store.settings.vibrateEnabled
                )
                divider
                ToggleRow(
                    title: "全屏提醒",
                    subtitle: "后台响铃优先 · App 内滑动关闭",
                    isOn: Binding(
                        get: { store.settings.fullScreenAlarm && store.settings.callStyleAlert },
                        set: { enabled in
                            var settings = store.settings
                            settings.fullScreenAlarm = enabled
                            settings.callStyleAlert = enabled
                            store.settings = settings
                        }
                    )
                )
                Text("其他 App 使用响铃与通知；系统来电仅作失败备用。")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Palette.text3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 8)
            }
            .glassCard(padding: 16)
        }
    }

    private var ringtoneRow: some View {
        HStack(spacing: 7) {
            VStack(alignment: .leading, spacing: 3) {
                Text("提醒铃声")
                    .font(.system(size: 15.5, weight: .semibold))
                    .foregroundStyle(Palette.text)
                Text(store.ringtone.isCustom ? store.ringtone.name : "倒影 · Reflection")
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.text3)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 4)
            if store.importingRingtone {
                ProgressView().tint(Palette.accent)
                    .accessibilityLabel("正在导入铃声")
            } else {
                Menu {
                    Button { showRingtoneImporter = true } label: {
                        Label("从文件选择", systemImage: "folder")
                    }
                    Button { store.restoreDefaultRingtone() } label: {
                        Label("恢复默认倒影", systemImage: "arrow.counterclockwise")
                    }
                    .disabled(!store.ringtone.isCustom)
                } label: {
                    HStack(spacing: 4) {
                        Text("自定义")
                        Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.accent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 9)
                    .background(Capsule().fill(Palette.accent.opacity(0.12)))
                    .fixedSize()
                    .accessibilityLabel("自定义铃声")
                }
                .disabled(store.isAlarming)
            }
            Button { store.previewRingtone() } label: {
                HStack(spacing: 4) {
                    Image(systemName: store.isPreviewingRingtone ? "stop.fill" : "play.fill")
                        .font(.system(size: 10, weight: .heavy))
                    Text(store.isPreviewingRingtone ? "停止" : "试听")
                        .font(.system(size: 12, weight: .semibold))
                }
                .foregroundStyle(Palette.accent)
                .padding(.horizontal, 10)
                .padding(.vertical, 9)
                .background(Capsule().fill(Palette.accent.opacity(0.12)))
                .fixedSize()
            }
            .buttonStyle(PressScaleStyle())
            .disabled(store.isAlarming || store.importingRingtone)
            .accessibilityLabel(store.isPreviewingRingtone ? "停止试听" : "试听当前铃声")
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
                    subtitle: "连续命中",
                    valueText: "\(store.settings.confirmCount) 次",
                    canDecrease: store.settings.confirmCount > 1,
                    canIncrease: store.settings.confirmCount < 5,
                    onDecrease: { store.settings.confirmCount -= 1 },
                    onIncrease: { store.settings.confirmCount += 1 }
                )
                divider
                StepperRow(
                    title: "确认时长",
                    subtitle: "持续命中",
                    valueText: "\(store.settings.confirmSeconds) 秒",
                    canDecrease: store.settings.confirmSeconds > 0,
                    canIncrease: store.settings.confirmSeconds < 8,
                    onDecrease: { store.settings.confirmSeconds -= 1 },
                    onIncrease: { store.settings.confirmSeconds += 1 }
                )
                divider
                ToggleRow(
                    title: "开播确认提醒",
                    
                    isOn: $store.settings.notifyLive
                )
                divider
                ToggleRow(
                    title: "保持屏幕常亮",
                    subtitle: "避免锁屏中断",
                    isOn: $store.settings.keepScreenOn
                )
            }
            .glassCard(padding: 16)


        }
    }

    // MARK: - 工具

    private var toolsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "工具")
            VStack(spacing: 0) {
                toolRow(icon: "book", title: "使用说明", detail: nil, tint: Palette.text2) { store.showUsage = true }
                divider
                toolRow(icon: "viewfinder", title: "识别自检", detail: nil, tint: Palette.accent) {
                    store.showSelfTest = true
                }
                divider
                toolRow(icon: "bell.badge.fill", title: "测试下播提醒", detail: "响铃 / 振动 / 全屏提醒", tint: Palette.danger) {
                    store.testAlarm()
                }
                divider
                toolRow(icon: "timer", title: store.backgroundTestPending ? "取消后台测试" : "后台提醒测试", detail: "5 秒后响铃", tint: Palette.accent) {
                    store.testBackgroundAlarm()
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
            Text("本机识别。录像仅在主动开启后保存至相册。")
                .font(.system(size: 12.5))
                .foregroundStyle(Palette.text2)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .glassCard(padding: 16)
    }
}

