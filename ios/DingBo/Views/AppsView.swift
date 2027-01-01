import SwiftUI

struct AppsView: View {
    @EnvironmentObject private var store: AppStore

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12),
    ]

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                header
                privacyTip

                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(Platform.allCases) { platform in
                        PlatformTile(platform: platform, installed: store.isInstalled(platform))
                    }
                }

                bottomNote
            }
            .padding(.horizontal, 18)
            .padding(.top, 8)
            .padding(.bottom, 120)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("本机应用")
                .font(.system(size: 30, weight: .heavy))
                .foregroundStyle(Palette.text)
            Text("用手机里已登录的 App 看直播，进房后回盯播开启屏幕识别。")
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(Palette.text2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var privacyTip: some View {
        HStack(spacing: 11) {
            ZStack {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(Palette.mint.opacity(0.14))
                    .frame(width: 36, height: 36)
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Palette.mint)
            }
            Text("识别全程在本机完成，不保存、不上传任何画面，只读取屏幕上的文字。")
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
                        .background(Circle().fill(Color.white.opacity(0.06)))
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(platform.name)
                        .font(.system(size: 16.5, weight: .heavy))
                        .foregroundStyle(Palette.text)
                    HStack(spacing: 5) {
                        Circle()
                            .fill(installed ? Palette.mint : Palette.text3.opacity(0.6))
                            .frame(width: 5, height: 5)
                        Text(installed ? "已安装 · 点按打开" : "未安装 · 去商店")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(installed ? Palette.mint : Palette.text3)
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
