import SwiftUI

struct AppsView: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        GeometryReader { geometry in
            let wide = geometry.size.width >= 720
            let columns = Array(repeating: GridItem(.flexible(), spacing: 16), count: wide ? 3 : 2)
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    LazyVGrid(columns: columns, spacing: 16) {
                        ForEach(Platform.allCases) { platform in
                            PlatformTile(platform: platform, installed: store.isInstalled(platform))
                        }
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

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("本机应用")
                .font(.system(size: 30, weight: .heavy))
                .foregroundStyle(Palette.text)
            Text("选择直播平台，进房后回到盯播。")
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(Palette.text2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var privacyTip: some View {
        HStack(spacing: 11) {
            ZStack {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(Palette.success.opacity(0.14))
                    .frame(width: 36, height: 36)
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Palette.success)
            }
            Text("识别在本机处理；开启录像后保存到相册。")
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(Palette.text2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .glassCard(radius: 20, padding: 14)
    }

    private var bottomNote: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "info.circle")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Palette.text3)
            Text("没检测到已安装的 App 时，会跳转到 App Store。进入直播间后，回到盯播点「我已进房，开始盯播」，在系统弹窗里选择「盯播」。")
                .font(.system(size: 12))
                .foregroundStyle(Palette.text3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 6)
    }
}

struct PlatformTile: View {
    @EnvironmentObject private var store: AppStore
    let platform: Platform
    let installed: Bool

    var body: some View {
        Button {
            store.openApp(platform)
        } label: {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top) {
                    PlatformAvatar(platform: platform, size: 48)
                    Spacer()
                    Image(systemName: installed ? "arrow.up.right" : "arrow.down.circle")
                        .font(.system(size: 12, weight: .heavy))
                        .foregroundStyle(installed ? Palette.text2 : Palette.text3)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(Palette.fill))
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(platform.name)
                        .font(.system(size: 16.5, weight: .heavy))
                        .foregroundStyle(Palette.text)
                    HStack(spacing: 5) {
                        Circle()
                            .fill(installed ? Palette.success : Palette.text3.opacity(0.6))
                            .frame(width: 5, height: 5)
                        Text(installed ? "打开" : "安装")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(installed ? Palette.success : Palette.text3)
                            .lineLimit(1)
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Palette.cardTop, Palette.cardBottom],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(Palette.stroke, lineWidth: 1)
            )
        }
        .buttonStyle(PressScaleStyle())
    }
}

