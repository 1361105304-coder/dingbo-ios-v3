import SwiftUI

struct RootView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            AppBackdrop()

            TabView(selection: $store.tab) {
                HomeView()
                    .tabItem { Label("盯播", systemImage: "dot.radiowaves.left.and.right") }
                    .tag(AppTab.watch)

                AppsView()
                    .tabItem { Label("应用", systemImage: "square.grid.2x2.fill") }
                    .tag(AppTab.apps)

                SettingsView()
                    .tabItem { Label("设置", systemImage: "slider.horizontal.3") }
                    .tag(AppTab.settings)
            }
            .tint(Palette.accent)

            // 顶部轻提示
            if let banner = store.banner {
                VStack {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(Palette.success)
                        Text(banner)
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(Palette.text)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .background(
                        Capsule()
                            .fill(Palette.elevated)
                            .overlay(Capsule().strokeBorder(Palette.stroke, lineWidth: 1))
                    )
                    .shadow(color: .black.opacity(0.35), radius: 18, y: 8)
                    .padding(.top, 6)
                    .padding(.horizontal, 24)
                    Spacer()
                }
                .transition(.move(edge: .top).combined(with: .opacity))
                .zIndex(40)
                .allowsHitTesting(false)
            }

            // 关闭了「全屏闹钟」时：常驻顶部响铃条
            if store.isAlarming && !store.settings.fullScreenAlarm {
                VStack {
                    HStack(spacing: 10) {
                        Image(systemName: "bell.badge.fill")
                            .foregroundStyle(.white)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("直播已结束")
                                .font(.system(size: 14, weight: .heavy))
                                .foregroundStyle(.white)
                            Text("正在响铃 · 点右侧停止")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(.white.opacity(0.8))
                        }
                        Spacer()
                        Button {
                            store.stopAlarm()
                        } label: {
                            Text("停止响铃")
                                .font(.system(size: 13, weight: .heavy))
                                .foregroundStyle(Palette.danger)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(Capsule().fill(.white))
                        }
                        .buttonStyle(PressScaleStyle())
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [Color(hex: 0xE5382B), Color(hex: 0xB81C14)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .shadow(color: Palette.danger.opacity(0.35), radius: 20, y: 10)
                    )
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
                    Spacer()
                }
                .zIndex(50)
            }

            // 点了「开始盯播」后：等待系统广播开始的引导遮罩
            if store.awaitingBroadcast && !store.monitoring && !store.isAlarming {
                BroadcastGuideOverlay()
                    .transition(.opacity)
                    .zIndex(60)
            }
        }
        .preferredColorScheme(store.themeMode.colorScheme)
        .animation(.easeInOut(duration: 0.22), value: store.banner)
        .animation(.easeInOut(duration: 0.22), value: store.isAlarming)
        .animation(.easeInOut(duration: 0.2), value: store.awaitingBroadcast)
        .sheet(isPresented: $store.showSelfTest) {
            SelfTestView()
                .environmentObject(store)
        }
        .sheet(isPresented: $store.showLogs) {
            LogSheet()
                .environmentObject(store)
        }
        .sheet(isPresented: $store.showUsage) {
            UsageSheet()
        }
        .fullScreenCover(isPresented: alarmPresented) {
            AlarmView()
                .environmentObject(store)
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                store.handleForeground()
            }
        }
    }

    private var alarmPresented: Binding<Bool> {
        Binding(
            get: { store.isAlarming && store.settings.fullScreenAlarm },
            set: { newValue in
                if !newValue { store.stopAlarm() }
            }
        )
    }
}


/// 点了「我已进房，开始盯播」之后、系统广播真正开始之前的引导卡片：
/// 避免系统列表里默认选中别的 App（如抖音）导致「点了没反应」。
struct BroadcastGuideOverlay: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.42)
                .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    ProgressView()
                        .tint(Palette.accent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("等待开始屏幕识别…")
                            .font(.system(size: 17, weight: .heavy))
                            .foregroundStyle(Palette.text)
                        Text("请在系统弹窗里选中「盯播」，再点「开始直播」")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(Palette.text2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }

                VStack(alignment: .leading, spacing: 8) {
                    guideRow(number: "1", text: "系统弹出「直播屏幕」后，在列表里选中「盯播」")
                    guideRow(number: "2", text: "点最下方的「开始直播」")
                    guideRow(number: "3", text: "回到盯播看到「已扫描」后，切回直播 App")
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .top, spacing: 7) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundStyle(Palette.warning)
                            .padding(.top, 1)
                        Text("列表里如果显示的是抖音、ChatGPT 等其他 App，说明还没选到盯播，选中的话会变成它们的录屏。请重新打开弹窗并选中「盯播」；若已经误选并开始录屏，先到控制中心停止屏幕录制再来。")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Palette.text2)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if !Bundle.main.hasEmbeddedBroadcastExtension {
                        Text("当前安装包缺少屏幕识别扩展（可能签名时被移除）。请重新安装，并在签名工具里保留扩展（Sideloadly 不要勾选 Remove Extensions）。")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Palette.danger)
                            .fixedSize(horizontal: false, vertical: true)
                    } else if store.broadcastSlow {
                        Text("还没收到画面？如果列表里找不到「盯播」：① 重启手机后再试；② 删除 App 后用 Sideloadly 重新安装并保留扩展；③ 装好后先打开一次盯播再点开始。")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Palette.warning)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(11)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Palette.warning.opacity(0.09))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Palette.warning.opacity(0.22), lineWidth: 1)
                )

                HStack(spacing: 10) {
                    OutlineButton(title: "取消", height: 48) {
                        store.cancelAwaitingBroadcast()
                    }
                    .frame(width: 92)

                    FilledButton(title: "重新打开系统弹窗", systemImage: "record.circle", height: 48) {
                        store.reopenBroadcastPicker()
                    }
                }

                Text("没看到弹窗？点上面按钮再打开一次")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Palette.text3)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
            .padding(18)
            .background(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(Palette.elevated)
                    .shadow(color: Palette.shadow, radius: 30, y: 14)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .strokeBorder(Palette.stroke, lineWidth: 1)
            )
            .padding(.horizontal, 14)
            .padding(.bottom, 18)
        }
    }

    private func guideRow(number: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 9) {
            Text(number)
                .font(.system(size: 11, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .frame(width: 19, height: 19)
                .background(Circle().fill(Palette.accent))
            Text(text)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Palette.text)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
