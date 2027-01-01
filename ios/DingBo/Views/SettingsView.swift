import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                header

                // 下播提醒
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
                            subtitle: "响铃时 App 在前台会弹出全屏提醒；在直播 App 里则响铃 + 通知",
                            isOn: $store.settings.fullScreenAlarm
                        )
                    }
                    .glassCard(padding: 16)
                }

                // 识别
                VStack(alignment: .leading, spacing: 12) {
                    SectionHeader(title: "识别")
                    VStack(spacing: 0) {
                        StepperRow(
                            title: "确认次数",
                            subtitle: "顶部结束横幅连续命中几次才提醒",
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

                    Text("优先识别屏幕顶部的「直播已结束」大字横幅；画面其他位置的下播提示会多复核 1 次、多等 1.5 秒，避免把评论里的「直播结束了吗」误判成下播。修改在下一次开始盯播时生效。")
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.text3)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 6)
                }

                // 工具
                VStack(alignment: .leading, spacing: 12) {
                    SectionHeader(title: "工具")
                    VStack(spacing: 0) {
                        toolRow(icon: "viewfinder", title: "识别自检", detail: nil, tint: Palette.amber) {
                            store.showSelfTest = true
                        }
                        divider
                        toolRow(icon: "bell.badge.fill", title: "测试下播提醒", detail: "响铃 / 振动 / 全屏提醒", tint: Palette.coral) {
                            store.testAlarm()
                        }
                        divider
                        toolRow(icon: "list.bullet.rectangle", title: "识别记录", detail: store.logs.isEmpty ? "暂无" : "\(store.logs.count) 条", tint: Palette.violet) {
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

                aboutCard
            }
            .padding(.horizontal, 18)
            .padding(.top, 8)
            .padding(.bottom, 120)
        }
    }

    private var divider: some View {
        Divider().overlay(Color.white.opacity(0.06))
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

    private var ringtoneRow: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text("提醒铃声")
                    .font(.system(size: 15.5, weight: .semibold))
                    .foregroundStyle(Palette.text)
                Text(store.settings.ringtone.subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.text3)
            }
            Spacer(minLength: 6)

            Button {
                store.previewRingtone()
            } label: {
                Image(systemName: "play.fill")
                    .font(.system(size: 11, weight: .heavy))
                    .foregroundStyle(Palette.amber)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(Palette.amber.opacity(0.14)))
            }
            .buttonStyle(PressScaleStyle())

            Menu {
                ForEach(Ringtone.allCases) { tone in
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
            } label: {
                HStack(spacing: 4) {
                    Text(store.settings.ringtone.title)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Palette.amber)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Palette.text3)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(Capsule().fill(Palette.amber.opacity(0.10)))
            }
        }
        .padding(.vertical, 11)
    }

    private func toolRow(icon: String, title: String, detail: String?, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(tint.opacity(0.14))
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

    private var aboutCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(Palette.sunset)
                        .frame(width: 42, height: 42)
                    Image(systemName: "dot.radiowaves.left.and.right")
                        .font(.system(size: 18, weight: .heavy))
                        .foregroundStyle(Color(hex: 0x1B0F06))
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
