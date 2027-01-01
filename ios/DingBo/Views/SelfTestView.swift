import SwiftUI
import PhotosUI
import UIKit

/// 识别自检：选一张截图或输入文字，看会不会被判定为下播。只做识别与判定，不响铃、不保存。
struct SelfTestView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var pickerItem: PhotosPickerItem?
    @State private var previewImage: UIImage?
    @State private var ocrLines: [OCRLine] = []
    @State private var analysis: Analysis?
    @State private var loading = false
    @State private var errorText: String?
    @State private var imageSource = ""
    @State private var textInput = "直播已结束\n1人看过\n多人想看"
    @State private var textVerdict: Verdict?

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackdrop()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        intro
                        pickerCard
                        if let analysis {
                            imageResultCard(analysis)
                        }
                        textTestCard
                        if let textVerdict {
                            textResultCard(textVerdict)
                        }
                        privacyNote
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 8)
                    .padding(.bottom, 40)
                }
            }
            .navigationTitle("识别自检")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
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
        .onChange(of: pickerItem) { _, newItem in
            guard let newItem else { return }
            loadPhotosItem(newItem)
        }
    }

    // MARK: - 顶部说明

    private var intro: some View {
        Text("选一张直播画面截图（比如下播那一刻），看看盯播会不会判定为下播。也可以用下面的文字测试直接模拟 OCR 结果。")
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(Palette.text2)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var privacyNote: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "lock.shield.fill")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Palette.mint)
            Text("自检只做识别与判定：不会响铃、不保存图片，也不会上传任何内容。")
                .font(.system(size: 12))
                .foregroundStyle(Palette.text3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 6)
    }

    // MARK: - 截图自检

    private var pickerCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "截图自检", trailing: imageSource.isEmpty ? "不保存图片" : imageSource)

            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    PhotosPicker(selection: $pickerItem, matching: .images, photoLibrary: .shared()) {
                        HStack(spacing: 6) {
                            Image(systemName: "photo.on.rectangle")
                                .font(.system(size: 14, weight: .bold))
                            Text("选相册截图")
                                .font(.system(size: 14.5, weight: .bold))
                        }
                        .foregroundStyle(Palette.text)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.08)))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Palette.stroke, lineWidth: 1))
                    }

                    Button {
                        loadSample()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "photo.stack")
                                .font(.system(size: 14, weight: .bold))
                            Text("用样例图")
                                .font(.system(size: 14.5, weight: .bold))
                        }
                        .foregroundStyle(Palette.text)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.08)))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Palette.stroke, lineWidth: 1))
                    }
                    .buttonStyle(PressScaleStyle())
                }

                if let previewImage {
                    Image(uiImage: previewImage)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 250)
                        .frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .strokeBorder(Palette.stroke, lineWidth: 1)
                        )
                }

                if loading {
                    HStack(spacing: 8) {
                        ProgressView()
                            .tint(Palette.amber)
                        Text("正在识别画面文字…")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Palette.text2)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
                }

                if let errorText {
                    Text(errorText)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(Palette.amber)
                }
            }
            .glassCard()
        }
    }

    private func imageResultCard(_ analysis: Analysis) -> some View {
        let badge = badgeInfo(for: analysis.verdict)
        return VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "判定结果")
            VStack(alignment: .leading, spacing: 10) {
                resultBadge(badge, matched: analysis.verdict.matched)
                Text(explain(analysis.verdict))
                    .font(.system(size: 12.5))
                    .foregroundStyle(Palette.text2)
                    .fixedSize(horizontal: false, vertical: true)
                if analysis.verdict.zone != nil {
                    infoRow("命中位置", analysis.verdict.zone == "top" ? "顶部横幅（强信号）" : "整屏兜底（普通信号）")
                }
                if !analysis.topText.isEmpty {
                    infoRow("顶部文字", analysis.topText)
                }
                infoRow("读到文字", analysis.allText.isEmpty ? "（无）" : analysis.allText)
                infoRow("识别行数", "\(ocrLines.count) 行")
            }
            .glassCard()
        }
    }

    // MARK: - 文字测试

    private var textTestCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "文字测试", trailing: "没有位置信息 · 按整屏规则")
            VStack(alignment: .leading, spacing: 10) {
                TextEditor(text: $textInput)
                    .font(.system(size: 14))
                    .foregroundStyle(Palette.text)
                    .scrollContentBackground(.hidden)
                    .autocorrectionDisabled()
                    .frame(height: 82)
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(hex: 0x0A0C12)))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Palette.stroke, lineWidth: 1))

                OutlineButton(title: "测试这段文字", systemImage: "text.magnifyingglass", height: 46) {
                    let lines = textInput
                        .components(separatedBy: .newlines)
                        .map { $0.trimmingCharacters(in: .whitespaces) }
                        .filter { !$0.isEmpty }
                        .map { OCRLine(text: $0, box: .zero) }
                    textVerdict = DetectionRules.classify(lines: lines)
                }
            }
            .glassCard()
        }
    }

    private func textResultCard(_ verdict: Verdict) -> some View {
        let badge = badgeInfo(for: verdict)
        return VStack(alignment: .leading, spacing: 10) {
            resultBadge(badge, matched: verdict.matched)
            Text("文字测试没有位置和字号信息，按整屏兜底规则判定。\n" + explain(verdict))
                .font(.system(size: 12.5))
                .foregroundStyle(Palette.text2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .glassCard()
    }

    // MARK: - 结果样式与文案

    private func badgeInfo(for verdict: Verdict) -> (title: String, symbol: String, color: Color) {
        switch verdict.kind {
        case .strongEnded:
            return ("会提醒 · 顶部横幅强信号", "bell.badge.fill", Palette.amber)
        case .ended:
            return ("会提醒 · 整屏兜底信号", "bell.fill", Palette.violet)
        case .live:
            return ("不会提醒 · 看到直播画面", "dot.radiowaves.left.and.right", Palette.mint)
        case .notLive:
            return ("不会提醒 · 未开播 / 预约页", "clock", Palette.text2)
        case .unclear:
            return ("不会提醒 · 没读到有效信号", "questionmark", Palette.text3)
        }
    }

    private func resultBadge(_ badge: (title: String, symbol: String, color: Color), matched: String?) -> some View {
        HStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(badge.color.opacity(0.16))
                    .frame(width: 36, height: 36)
                Image(systemName: badge.symbol)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(badge.color)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(badge.title)
                    .font(.system(size: 15.5, weight: .heavy))
                    .foregroundStyle(Palette.text)
                if let matched, !matched.isEmpty {
                    Text("命中「\(matched)」")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(badge.color)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
    }

    private func explain(_ verdict: Verdict) -> String {
        switch verdict.kind {
        case .strongEnded:
            return "顶部的大字横幅是最优先的信号：按当前设置连续命中 \(store.settings.confirmCount) 次并持续 \(store.settings.confirmSeconds) 秒后响铃。"
        case .ended:
            return "这条提示不在顶部横幅区域，按整屏兜底规则处理：需要连续命中 \(max(3, store.settings.confirmCount + 1)) 次并持续 \(String(format: "%.1f", Double(store.settings.confirmSeconds) + 1.5)) 秒，避免弹幕误报。"
        case .live:
            return "读到「N 人看过 / 观看过」等直播信号，说明直播还在进行，盯播会继续等待下播提示。"
        case .notLive:
            return "读到「N 人想看」等未开播信号，会撤销正在进行的复核，继续盯播。"
        case .unclear:
            return "没有读到下播或直播相关文字。可能截图里没有这些提示，或文字太小。"
        }
    }

    private func infoRow(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 11.5, weight: .bold))
                .foregroundStyle(Palette.text3)
            Text(value)
                .font(.system(size: 12.5))
                .foregroundStyle(Palette.text2)
                .lineLimit(4)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 2)
    }

    // MARK: - 取图与识别

    private func loadPhotosItem(_ item: PhotosPickerItem) {
        loading = true
        errorText = nil
        analysis = nil
        ocrLines = []
        textVerdict = nil
        imageSource = "相册截图"
        Task {
            do {
                let data = try await item.loadTransferable(type: Data.self)
                await MainActor.run {
                    guard let data, let ui = UIImage(data: data) else {
                        loading = false
                        errorText = "读取图片失败，换一张试试"
                        return
                    }
                    previewImage = ui
                    runOCR(on: ui)
                }
            } catch {
                await MainActor.run {
                    loading = false
                    errorText = "读取图片失败：\(error.localizedDescription)"
                }
            }
        }
    }

    private func loadSample() {
        pickerItem = nil
        errorText = nil
        analysis = nil
        ocrLines = []
        textVerdict = nil
        guard let url = Bundle.main.url(forResource: "sample_ended", withExtension: "png"),
              let data = try? Data(contentsOf: url),
              let image = UIImage(data: data) else {
            errorText = "缺少内置样例图"
            return
        }
        previewImage = image
        imageSource = "内置样例 · 抖音下播页"
        runOCR(on: image)
    }

    private func runOCR(on image: UIImage) {
        loading = true
        errorText = nil
        analysis = nil
        ocrLines = []
        textVerdict = nil
        let cg = Self.normalizedCGImage(from: image, maxSide: 1280)
        DispatchQueue.global(qos: .userInitiated).async {
            var lines: [OCRLine] = []
            var result: Analysis?
            if let cg {
                lines = OcrEngine.recognize(cgImage: cg)
                result = DetectionRules.analyze(lines: lines)
            }
            DispatchQueue.main.async {
                self.ocrLines = lines
                self.analysis = result
                self.loading = false
                if result == nil {
                    self.errorText = "图片无法读取，换一张试试"
                }
            }
        }
    }

    /// 把任意来源的图片统一成「正向、最长边不超过 maxSide」的 CGImage
    static func normalizedCGImage(from image: UIImage, maxSide: CGFloat) -> CGImage? {
        let pxW = image.size.width * image.scale
        let pxH = image.size.height * image.scale
        guard pxW > 1, pxH > 1 else { return nil }
        let factor = min(1, maxSide / max(pxW, pxH))
        let target = CGSize(
            width: max(1, (pxW * factor).rounded()),
            height: max(1, (pxH * factor).rounded())
        )
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: target, format: format)
        let out = renderer.image { _ in
            UIColor.black.setFill()
            UIRectFill(CGRect(origin: .zero, size: target))
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        return out.cgImage
    }
}
