import SwiftUI

struct LogSheet: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackdrop()
                if store.logs.isEmpty {
                    ContentUnavailableView(
                        "还没有记录",
                        systemImage: "list.bullet.rectangle",
                        description: Text("开始盯播后，这里会记录直播中、复核、下播等信号")
                    )
                } else {
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 0) {
                            ForEach(store.logs) { log in
                                HStack(alignment: .top, spacing: 10) {
                                    Image(systemName: log.kind.symbol)
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(log.kind.color)
                                        .frame(width: 16, height: 20)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(log.title)
                                            .font(.system(size: 14, weight: .bold))
                                            .foregroundStyle(Palette.text)
                                        if let detail = log.detail, !detail.isEmpty {
                                            Text(detail)
                                                .font(.system(size: 12))
                                                .foregroundStyle(Palette.text2)
                                                .lineLimit(3)
                                                .fixedSize(horizontal: false, vertical: true)
                                        }
                                    }
                                    Spacer(minLength: 4)
                                    Text(clockString(log.date))
                                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                                        .foregroundStyle(Palette.text3)
                                }
                                .padding(.vertical, 9)

                                if log.id != store.logs.last?.id {
                                    Divider().overlay(Color.white.opacity(0.06))
                                }
                            }
                        }
                        .glassCard(padding: 14)
                        .padding(.horizontal, 18)
                        .padding(.top, 10)
                        .padding(.bottom, 40)
                    }
                }
            }
            .navigationTitle("识别记录")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if !store.logs.isEmpty {
                        Button("清空") {
                            store.clearLogs()
                        }
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Palette.text2)
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") {
                        dismiss()
                    }
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Palette.amber)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
