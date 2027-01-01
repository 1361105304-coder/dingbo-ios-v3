import ReplayKit
import CoreMedia
import CoreVideo
import CoreImage
import UIKit
import Foundation

/// 屏幕广播上传扩展：系统屏幕帧 → 降采样 → 本机 Vision OCR → 顶部横幅优先判定 → Darwin 通知回传宿主
final class BroadcastSampleHandler: RPBroadcastSampleHandler {

    private let engine = WatchEngine()
    private let ciContext = CIContext(options: nil)
    private let processingQueue = DispatchQueue(label: "com.example.dingbo.broadcast.ocr", qos: .userInitiated)
    private let stateLock = NSLock()

    private var observation: DarwinObservation?
    private var lastFrameAt: CFTimeInterval = 0
    private var busy = false
    private var finished = false

    /// 采样节流：约 0.9 秒识别一帧，兼顾及时性与耗电
    private let minInterval: CFTimeInterval = 0.9
    /// 识别前把画面缩到最长边不超过该尺寸，控制扩展内存占用（上限约 50MB）
    private let maxSide: CGFloat = 1080

    // MARK: - 广播生命周期

    override func broadcastStarted(withSetupInfo setupInfo: [String: NSObject]?) {
        stateLock.lock()
        finished = false
        stateLock.unlock()

        engine.arm()
        observation = DarwinBus.observe(prefix: DarwinBus.controlPrefix) { [weak self] payload in
            guard let self, let evt = DarwinBus.decode(BusEvent.self, payload) else { return }
            self.handleControl(evt)
        }
        Bus.toHost(snapshot("ready"))
        // 向宿主取一次最新配置（确认次数 / 确认时长）
        Bus.toExtension(BusEvent(t: "cfgReq"))
    }

    override func broadcastPaused() {
        Bus.toHost(BusEvent(t: "paused", phase: engine.phase.rawValue, label: "已暂停"))
    }

    override func broadcastResumed() {
        Bus.toHost(snapshot("resumed"))
    }

    override func broadcastFinished() {
        observation?.invalidate()
        observation = nil
        stateLock.lock()
        let alreadyFinished = finished
        finished = true
        stateLock.unlock()
        if !alreadyFinished {
            Bus.toHost(BusEvent(t: "stopped", phase: "idle", label: "已停止"))
        }
    }

    // MARK: - 宿主指令

    private func handleControl(_ evt: BusEvent) {
        switch evt.t {
        case "cfg":
            let count = evt.count ?? 2
            let seconds = evt.seconds ?? 2
            processingQueue.async { [weak self] in
                self?.engine.setConfig(EngineConfig(confirmCount: count, confirmSeconds: seconds))
            }
        case "stop":
            finish(message: "已停止盯播")
        default:
            break
        }
    }

    private func finish(message: String) {
        stateLock.lock()
        if finished {
            stateLock.unlock()
            return
        }
        finished = true
        stateLock.unlock()

        observation?.invalidate()
        observation = nil
        Bus.toHost(BusEvent(t: "stopped", phase: "idle", label: "已停止"))

        let error = NSError(
            domain: "com.example.dingbo.broadcast",
            code: 0,
            userInfo: [NSLocalizedDescriptionKey: message]
        )
        finishBroadcastWithError(error)
    }

    private func isFinished() -> Bool {
        stateLock.lock()
        defer { stateLock.unlock() }
        return finished
    }

    // MARK: - 屏幕帧处理

    override func processSampleBuffer(_ sampleBuffer: CMSampleBuffer, with sampleBufferType: RPSampleBufferType) {
        guard sampleBufferType == .video else { return }

        let now = CACurrentMediaTime()
        guard now - lastFrameAt >= minInterval else { return }

        stateLock.lock()
        if busy || finished {
            stateLock.unlock()
            return
        }
        busy = true
        stateLock.unlock()
        lastFrameAt = now

        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else {
            stateLock.lock()
            busy = false
            stateLock.unlock()
            return
        }

        processingQueue.async { [weak self] in
            guard let self else { return }
            autoreleasepool {
                self.handleFrame(pixelBuffer)
            }
            self.stateLock.lock()
            self.busy = false
            self.stateLock.unlock()
        }
    }

    private func handleFrame(_ pixelBuffer: CVPixelBuffer) {
        guard !isFinished() else { return }

        // 已确认下播后不再识别，等宿主停止广播或用户重新开始
        if engine.phase == .ended || engine.phase == .idle { return }

        guard let cgImage = makeDownscaledImage(pixelBuffer) else { return }
        let lines = OcrEngine.recognize(cgImage: cgImage)
        let events = engine.process(lines: lines, at: Date())

        if events.contains(where: { event in
            if case .endedConfirmed(_) = event { return true }
            return false
        }) {
            Bus.toHost(snapshot("ended"))
            return
        }

        if events.contains(where: { event in
            if case .liveStarted = event { return true }
            return false
        }) {
            Bus.toHost(snapshot("live"))
            return
        }

        Bus.toHost(snapshot("scan"))
    }

    private func snapshot(_ type: String) -> BusEvent {
        let analysis = engine.lastAnalysis
        let snippet = String((analysis?.allText ?? "").prefix(72))
        let matchedText = String((analysis?.verdict.matched ?? "").prefix(24))
        return BusEvent(
            t: type,
            phase: engine.phase.rawValue,
            label: engine.statusLabel,
            snippet: snippet.isEmpty ? nil : snippet,
            matched: matchedText.isEmpty ? nil : matchedText,
            zone: analysis?.verdict.zone,
            scans: engine.scans,
            hits: engine.pendingHits,
            need: engine.needForCurrentSignal
        )
    }

    private func makeDownscaledImage(_ pixelBuffer: CVPixelBuffer) -> CGImage? {
        let source = CIImage(cvPixelBuffer: pixelBuffer)
        let extent = source.extent
        guard extent.width > 0, extent.height > 0 else { return nil }
        let longest = max(extent.width, extent.height)
        let image: CIImage
        if longest > maxSide {
            let scale = maxSide / longest
            image = source.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        } else {
            image = source
        }
        return ciContext.createCGImage(image, from: image.extent)
    }
}
