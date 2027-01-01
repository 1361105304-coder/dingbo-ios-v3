import Foundation
import Vision
import CoreGraphics
import ImageIO

/// 本机文字识别（系统 Vision，不联网、不落盘）
enum OcrEngine {

    /// 识别一张图里的文字，返回带位置的结果（按从上到下、从左到右排序）
    static func recognize(cgImage: CGImage, fast: Bool = false) -> [OCRLine] {
        let primary = perform(cgImage: cgImage, orientation: .up, fast: fast)
        if !primary.isEmpty { return primary }

        // 横屏帧文字是旋转的：换方向再试一次（此时位置信息不再可靠，仅用于兜底判定）
        if cgImage.width > cgImage.height {
            let right = perform(cgImage: cgImage, orientation: .right, fast: fast)
            if !right.isEmpty { return right }
            let left = perform(cgImage: cgImage, orientation: .left, fast: fast)
            if !left.isEmpty { return left }
        }
        return []
    }

    private static func perform(cgImage: CGImage,
                                orientation: CGImagePropertyOrientation,
                                fast: Bool) -> [OCRLine] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = fast ? .fast : .accurate
        request.usesLanguageCorrection = true
        request.recognitionLanguages = ["zh-Hans", "en-US"]
        request.minimumTextHeight = 0.008

        let handler = VNImageRequestHandler(cgImage: cgImage, orientation: orientation, options: [:])
        do {
            try handler.perform([request])
        } catch {
            return []
        }
        guard let results = request.results, !results.isEmpty else { return [] }

        var items: [OCRLine] = []
        items.reserveCapacity(results.count)
        for observation in results {
            guard let top = observation.topCandidates(1).first else { continue }
            let text = top.string.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }
            items.append(OCRLine(text: text, box: observation.boundingBox, confidence: top.confidence))
        }

        items.sort { a, b in
            if abs(a.box.midY - b.box.midY) > 0.012 {
                return a.box.midY > b.box.midY
            }
            return a.box.minX < b.box.minX
        }
        return items
    }
}

