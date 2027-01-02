import SwiftUI

struct UsageSheet: View {
    @Environment(\.dismiss) private var dismiss

    private let steps: [(number: String, icon: String, title: String, detail: String)] = [
        ("1", "link", "粘贴链接，打开直播间", "在首页粘贴整段分享文案，识别出平台和主播昵称后，点「用抖音打开」。也可以直接在「应用」里打开本机 App，手动进入直播间。"),
        ("2", "record.circle", "进房后回来点「开始盯播」", "确认直播画面已经出来，回到盯播点「开始盯播」。系统弹出录屏确认后，选「盯播」并点「开始直播」。"),
        ("3", "eye.fill", "切回直播 App，交给盯播", "切回直播间并保持亮屏。识别每 0.9 秒看一次画面，屏幕出现「直播已结束」文字并稳定命中后，设备会尝试响铃和通知，支持振动的设备也会振动。"),
        ("4", "bell.badge.fill", "下播提醒：滑动停止响铃", "下播时立即尝试后台响铃与振动，失败使用有声通知；回到盯播后向右滑动关闭提醒并结束本轮盯播。"),
    ]

    private let faqs: [(question: String, answer: String)] = [
        ("每次都要手动开屏幕录制吗？", "是的。iOS 只允许由用户确认开启屏幕广播；停止录制或锁屏后，需要重新开始。"),
        ("为什么没有悬浮窗？", "iOS 不允许自定义跨 App 悬浮窗。后台优先响铃和通知；盯播内使用全屏动态提醒。系统来电仅为最后备用，由 iOS 决定是否显示。"),
        ("响铃音量有多大？", "默认倒影或自定义铃声。盯播时预备音频，下播立即尝试后台响铃与振动；有声通知备用。音量、音频路由、系统和通知权限影响实际效果。"),
        ("会不会把弹幕误判成下播？", "顶部大字「直播已结束」最可靠，优先按它判断；其他位置的提示会多复核 1 次、多等 1.5 秒。可以先用「识别自检」试一张截图。"),
        ("锁屏后还会提醒吗？", "不会。锁屏会中断屏幕录制，请保持亮屏并停留在直播间。"),
        ("我的画面会被上传吗？", "不会。文字识别全部在本机完成，不上传画面；仅在打开「同时录像」时保存录像至相册。"),
    ]

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackdrop()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("4 步盯完一场直播")
                                .font(.system(size: 24, weight: .heavy))
                                .foregroundStyle(Palette.text)
                            Text("盯播只做一件事：在你进房之后，替你盯着「直播已结束」，然后把你叫醒。")
                                .font(.system(size: 13))
                                .foregroundStyle(Palette.text2)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        VStack(spacing: 0) {
                            ForEach(steps.indices, id: \.self) { index in
                                let step = steps[index]
                                HStack(alignment: .top, spacing: 12) {
                                    ZStack {
                                        Circle()
                                            .fill(Palette.accentGradient)
                                            .frame(width: 32, height: 32)
                                        Text(step.number)
                                            .font(.system(size: 14, weight: .heavy, design: .rounded))
                                            .foregroundStyle(.white)
                                    }
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack(spacing: 6) {
                                            Image(systemName: step.icon)
                                                .font(.system(size: 12, weight: .bold))
                                                .foregroundStyle(Palette.accent)
                                            Text(step.title)
                                                .font(.system(size: 15.5, weight: .heavy))
                                                .foregroundStyle(Palette.text)
                                        }
                                        Text(step.detail)
                                            .font(.system(size: 12.5))
                                            .foregroundStyle(Palette.text2)
                                            .lineSpacing(2)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                                .padding(.vertical, 11)
                                if index < steps.count - 1 {
                                    Divider().overlay(Palette.stroke)
                                }
                            }
                        }
                        .glassCard(padding: 16)

                        SectionHeader(title: "常见问题")
                        VStack(spacing: 0) {
                            ForEach(faqs.indices, id: \.self) { index in
                                let faq = faqs[index]
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(faq.question)
                                        .font(.system(size: 14.5, weight: .bold))
                                        .foregroundStyle(Palette.text)
                                    Text(faq.answer)
                                        .font(.system(size: 12.5))
                                        .foregroundStyle(Palette.text2)
                                        .lineSpacing(2)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.vertical, 11)
                                if index < faqs.count - 1 {
                                    Divider().overlay(Palette.stroke)
                                }
                            }
                        }
                        .glassCard(padding: 16)
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 8)
                    .padding(.bottom, 40)
                }
            }
            .navigationTitle("使用说明")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") {
                        dismiss()
                    }
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Palette.accent)
                }
            }
        }
    }
}

