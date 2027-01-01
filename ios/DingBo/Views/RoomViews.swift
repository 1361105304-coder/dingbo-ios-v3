import SwiftUI
import UIKit

// MARK: - 打开直播间

struct RoomInputCard: View {
    @EnvironmentObject private var store: AppStore
    @FocusState private var focused: Bool

    private var parsed: ParsedLink? { store.parsedDraft }

    private var hasInput: Bool {
        !store.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "打开直播间", trailing: "粘贴分享文案即可")

            VStack(alignment: .leading, spacing: 12) {
                ZStack(alignment: .topLeading) {
                    TextEditor(text: $store.draft)
                        .font(.system(size: 15))
                        .foregroundStyle(Palette.text)
                        .scrollContentBackground(.hidden)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .frame(height: 76)
                        .focused($focused)

                    if store.draft.isEmpty {
                        Text("粘贴直播间链接或整段分享文案")
                            .font(.system(size: 15))
                            .foregroundStyle(Palette.text3)
                            .padding(.top, 8)
                            .padding(.leading, 5)
                            .allowsHitTesting(false)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(Palette.field)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(
                            focused ? Palette.accent.opacity(0.55) : Palette.stroke,
                            lineWidth: focused ? 1.4 : 1
                        )
                )
                .animation(.easeOut(duration: 0.18), value: focused)

                HStack(spacing: 8) {
                    parsedChip
                    Spacer(minLength: 4)
                    if hasInput {
                        Button {
                            store.clearDraft()
                            focused = false
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 19))
                                .foregroundStyle(Palette.text3)
                                .frame(width: 32, height: 34)
                        }
                        .buttonStyle(.plain)
                    }
                    Button {
                        store.pasteFromPasteboard()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "doc.on.clipboard")
                                .font(.system(size: 12, weight: .bold))
                            Text("粘贴")
                                .font(.system(size: 13.5, weight: .bold))
                        }
                        .foregroundStyle(Palette.text)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 9)
                        .background(Capsule().fill(Palette.fillStrong))
                        .overlay(Capsule().strokeBorder(Palette.stroke, lineWidth: 1))
                    }
                    .buttonStyle(PressScaleStyle())
                }

                if let parsed {
                    FilledButton(
                        title: "用\(parsed.platform.name)打开",
                        systemImage: "arrow.up.right.square.fill",
                        height: 52
                    ) {
                        focused = false
                        store.openDraft()
                    }
                } else if hasInput {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "exclamationmark.circle.fill")
                            .font(.system(size: 12.5, weight: .bold))
                        Text("没识别到直播平台链接，试试只粘贴 v.douyin.com/… 这一段")
                            .font(.system(size: 12.5, weight: .medium))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .foregroundStyle(Palette.accent)
                } else {
                    Text("支持抖音、快手、小红书、淘宝、视频号、哔哩哔哩的直播间链接或分享文案")
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.text3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .glassCard()
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("完成") {
                    focused = false
                }
                .font(.system(size: 15, weight: .bold))
            }
        }
    }

    @ViewBuilder
    private var parsedChip: some View {
        if let parsed {
            HStack(spacing: 8) {
                PlatformAvatar(platform: parsed.platform, size: 28)
                VStack(alignment: .leading, spacing: 1) {
                    Text(chipTitle(parsed))
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Palette.text)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(chipSubtitle(parsed))
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(chipSubtitleColor(parsed))
                        .lineLimit(1)
                }
            }
            .layoutPriority(1)
        } else {
            Text(hasInput ? "识别中…" : "等待粘贴")
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(Palette.text3)
        }
    }

    /// 打开前只显示平台；用链接打开过（历史里有记录）才展示主播昵称
    private func isOpened(_ parsed: ParsedLink) -> Bool {
        store.rooms.contains(where: { $0.urlString == parsed.urlString })
    }

    private func chipTitle(_ parsed: ParsedLink) -> String {
        if let name = store.openedNickname(for: parsed), !name.isEmpty {
            return "\(parsed.platform.name) · \(name)"
        }
        return parsed.platform.name
    }

    private func chipSubtitle(_ parsed: ParsedLink) -> String {
        if isOpened(parsed) {
            return store.openedNickname(for: parsed) == nil ? "已识别 · 已打开过 · 点下方可再次打开" : "已识别 · 点下方按钮打开"
        }
        return "已识别 · 打开后显示主播昵称"
    }

    private func chipSubtitleColor(_ parsed: ParsedLink) -> Color {
        isOpened(parsed) ? Palette.success : Palette.accent
    }
}

// MARK: - 最近盯过

struct RecentRoomsCard: View {
    @EnvironmentObject private var store: AppStore
    @State private var renaming: RoomLink?
    @State private var renameText: String = ""
    @State private var showAll = false

    private let previewCount = 4

    private var shownRooms: [RoomLink] {
        Array(store.rooms.prefix(previewCount))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: "最近盯过",
                trailing: store.rooms.isEmpty ? nil : "\(store.rooms.count) 个直播间"
            )

            if store.rooms.isEmpty {
                emptyState
            } else {
                VStack(spacing: 0) {
                    ForEach(shownRooms) { room in
                        roomRow(room)
                        if room.id != shownRooms.last?.id {
                            Divider()
                                .overlay(Palette.stroke)
                                .padding(.leading, 62)
                        }
                    }
                }
                .glassCard(padding: 8)

                if store.rooms.count > previewCount {
                    Button {
                        showAll = true
                    } label: {
                        HStack(spacing: 4) {
                            Text("查看全部 \(store.rooms.count) 个直播间")
                            Image(systemName: "chevron.right")
                                .font(.system(size: 10, weight: .heavy))
                        }
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Palette.accent)
                    }
                    .buttonStyle(.plain)
                    .padding(.leading, 6)
                }
            }
        }
        .alert(
            "修改备注",
            isPresented: Binding(
                get: { renaming != nil },
                set: { if !$0 { renaming = nil } }
            )
        ) {
            TextField("备注名，例如：老板的号", text: $renameText)
            Button("保存") {
                if let room = renaming {
                    store.renameRoom(room, to: renameText)
                }
                renaming = nil
            }
            Button("取消", role: .cancel) {
                renaming = nil
            }
        } message: {
            Text("备注会显示在列表和提醒里，留空则显示主播昵称")
        }
        .sheet(isPresented: $showAll) {
            AllRoomsSheet()
                .environmentObject(store)
        }
    }

    private var emptyState: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(Palette.stroke)
                    .frame(width: 42, height: 42)
                Image(systemName: "clock.arrow.circlepath")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Palette.text3)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("还没有盯过的直播间")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Palette.text2)
                Text("打开过的直播链接会保存在这里，下次一键进入")
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.text3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .glassCard(padding: 14)
    }

    private func roomRow(_ room: RoomLink) -> some View {
        HStack(spacing: 0) {
            Button {
                store.openRoom(room)
            } label: {
                HStack(spacing: 12) {
                    PlatformAvatar(platform: room.platform, size: 42)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(room.title)
                                .font(.system(size: 15.5, weight: .bold))
                                .foregroundStyle(Palette.text)
                                .lineLimit(1)
                            if room.note != nil, let nick = room.nickname, !nick.isEmpty {
                                Text(nick)
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(Palette.text3)
                                    .lineLimit(1)
                            }
                        }
                        Text(room.subtitle)
                            .font(.system(size: 12))
                            .foregroundStyle(Palette.text3)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    if store.activeRoomID == room.id {
                        Circle()
                            .fill(Palette.accent)
                            .frame(width: 6, height: 6)
                    }
                }
                .padding(.leading, 8)
                .padding(.vertical, 10)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Menu {
                Button {
                    store.openRoom(room)
                } label: {
                    Label("打开直播间", systemImage: "arrow.up.right.square")
                }
                Button {
                    renameText = room.note ?? room.nickname ?? ""
                    renaming = room
                } label: {
                    Label("修改备注", systemImage: "pencil")
                }
                Button {
                    UIPasteboard.general.string = room.urlString
                    store.showBanner("链接已复制")
                } label: {
                    Label("复制链接", systemImage: "doc.on.doc")
                }
                Button(role: .destructive) {
                    store.removeRoom(room)
                } label: {
                    Label("移除直播间", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Palette.text3)
                    .frame(width: 40, height: 44)
                    .contentShape(Rectangle())
            }
        }
    }
}

// MARK: - 全部直播间

struct AllRoomsSheet: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackdrop()
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        ForEach(store.rooms) { room in
                            HStack(spacing: 12) {
                                Button {
                                    dismiss()
                                    Task { @MainActor in
                                        try? await Task.sleep(nanoseconds: 280_000_000)
                                        store.openRoom(room)
                                    }
                                } label: {
                                    HStack(spacing: 12) {
                                        PlatformAvatar(platform: room.platform, size: 40)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(room.title)
                                                .font(.system(size: 15, weight: .bold))
                                                .foregroundStyle(Palette.text)
                                                .lineLimit(1)
                                            Text(room.subtitle)
                                                .font(.system(size: 11.5))
                                                .foregroundStyle(Palette.text3)
                                                .lineLimit(1)
                                        }
                                        Spacer(minLength: 4)
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)

                                Button {
                                    store.removeRoom(room)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(Palette.text3)
                                        .frame(width: 34, height: 34)
                                        .background(Circle().fill(Palette.fill))
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.vertical, 10)

                            if room.id != store.rooms.last?.id {
                                Divider().overlay(Palette.stroke)
                            }
                        }
                    }
                    .glassCard(padding: 14)
                    .padding(.horizontal, 18)
                    .padding(.top, 10)
                    .padding(.bottom, 40)
                }
            }
            .navigationTitle("最近盯过")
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
