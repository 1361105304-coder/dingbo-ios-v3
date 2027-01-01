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
        }
        .preferredColorScheme(store.themeMode.colorScheme)
        .animation(.easeInOut(duration: 0.22), value: store.banner)
        .animation(.easeInOut(duration: 0.22), value: store.isAlarming)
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
