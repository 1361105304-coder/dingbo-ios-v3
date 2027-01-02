import ReplayKit
import CoreMedia
import CoreVideo
import CoreImage
import UIKit
import ImageIO
import Foundation

/// 屏幕广播上传扩展：系统屏幕帧 → 降采样 → 本机 Vision OCR → 顶部横幅优先判定 → 固定名 Darwin 通知回传宿主
final class BroadcastSampleHandler: RPBroadcastSampleHandler {

    private let engine = WatchEngine()
    private let recorder = ScreenRecorder()
    private let ciContext = CIContext(options: [.cacheIntermediates: false])
    private let processingQueue = DispatchQueue(label: "com.example.dingbo.broadcast.ocr", qos: .userInitiated)
    private let stateLock = NSLock()

    private var observation: DarwinObservation?
    private var lastFrameAt: CFTimeInterval = 0
    private var busy = false
    private var finished = false

    /// 上次通知宿主的命中次数 / 下播通知时间（避免重复刷屏，同时在宿主漏收时重发）
    private var lastPostedHits = 0
    private var lastEndedPostAt: Date?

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
        lastPostedHits = 0
        lastEndedPostAt = nil

        // 先注册对宿主指令的监听（停止 / 设置），再通知宿主
        observation = DarwinBus.observe(BusName.extensionObserved) { [weak self] name in
            self?.handleControl(name)
        }

        // 通知宿主：广播真的开始了（宿主靠这条结束「等待开始屏幕识别」）
        DarwinBus.post(BusName.ready)
        // 请宿主把当前设置（确认次数 / 确认时长）发过来
        DarwinBus.post(BusName.configRequest)
    }

    override func broadcastPaused() {
        DarwinBus.post(BusName.paused)
    }

    override func broadcastResumed() {
        DarwinBus.post(BusName.resumed)
    }

    override func broadcastFinished() {
        recorder.finish()
        observation?.invalidate()
        observation = nil
        stateLock.lock()
        let alreadyFinished = finished
        finished = true
        stateLock.unlock()
        if !alreadyFinished {
            DarwinBus.post(BusName.stopped)
        }
    }

    // MARK: - 宿主指令

    private func handleControl(_ name: String) {
        if name == BusName.recordOff { recorder.configure(nil); return }
        if let quality = BusName.parseRecordMode(name) { recorder.configure(quality); return }
        if name == BusName.commandStop {
            finish(message: "已停止盯播")
            return
        }
        if let count = BusName.parseConfigCount(name) {
            processingQueue.async { [weak self] in
                guard let self else { return }
                var config = self.engine.config
                config.confirmCount = count
                self.engine.setConfig(config)
            }
            return
        }
        if let seconds = BusName.parseConfigSeconds(name) {
            processingQueue.async { [weak self] in
                guard let self else { return }
                var config = self.engine.config
                config.confirmSeconds = Double(seconds)
                self.engine.setConfig(config)
            }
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
        recorder.finish()
        DarwinBus.post(BusName.stopped)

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
        guard !isFinished() else { return }
        recorder.consume(sampleBuffer, sampleBufferType)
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

        let orientation: CGImagePropertyOrientation
        if let value = CMGetAttachment(sampleBuffer, key: RPVideoSampleOrientationKey as CFString, attachmentModeOut: nil) as? NSNumber,
           let attached = CGImagePropertyOrientation(rawValue: value.uint32Value) {
            orientation = attached
        } else {
            orientation = .up
        }
        processingQueue.async { [weak self] in
            guard let self else { return }
            autoreleasepool {
                self.handleFrame(pixelBuffer, orientation: orientation)
            }
            self.stateLock.lock()
            self.busy = false
            self.stateLock.unlock()
        }
    }

    private func handleFrame(_ pixelBuffer: CVPixelBuffer, orientation: CGImagePropertyOrientation) {
        guard !isFinished() else { return }

        // 已确认下播：不再识别，但每 2 秒重发一次「下播」，防止宿主漏收这一条关键提醒
        if engine.phase == .ended {
            let now = Date()
            if let last = lastEndedPostAt, now.timeIntervalSince(last) < 2.0 { return }
            lastEndedPostAt = now
            DarwinBus.post(engine.lastVerdict.kind == .strongEnded ? BusName.endedTop : BusName.endedFull)
            return
        }
        if engine.phase == .idle { return }

        guard let cgImage = makeDownscaledImage(pixelBuffer, orientation: orientation) else { return }
        let lines = OcrEngine.recognize(cgImage: cgImage)
        let events = engine.process(lines: lines, at: Date())

        // 命中次数变化时通知宿主：宿主靠通知条数计数，不传负载
        let hits = engine.pendingHits
        if hits != lastPostedHits {
            lastPostedHits = hits
            if hits > 0 {
                DarwinBus.post(engine.lastVerdict.kind == .strongEnded ? BusName.reviewTop : BusName.reviewFull)
            } else {
                DarwinBus.post(BusName.reviewCancel)
            }
        }

        if events.contains(where: { event in
            if case .endedConfirmed = event { return true }
            return false
        }) {
            lastEndedPostAt = Date()
            DarwinBus.post(engine.lastVerdict.kind == .strongEnded ? BusName.endedTop : BusName.endedFull)
            recorder.finish()
            return
        }

        if events.contains(where: { event in
            if case .liveStarted = event { return true }
            return false
        }) {
            DarwinBus.post(BusName.live)
            return
        }

        DarwinBus.post(BusName.scan)
    }

    private func makeDownscaledImage(_ pixelBuffer: CVPixelBuffer, orientation: CGImagePropertyOrientation) -> CGImage? {
        let source = CIImage(cvPixelBuffer: pixelBuffer).oriented(orientation)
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

