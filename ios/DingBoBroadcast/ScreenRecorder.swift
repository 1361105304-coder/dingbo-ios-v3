import AVFoundation
import AudioToolbox
import CoreImage
import Photos
import ReplayKit
import ImageIO

/// Independent from OCR. No writer or video file is created in watch-only mode.
final class ScreenRecorder {
    private let queue = DispatchQueue(label: "dingbo.recording")
    private let ci = CIContext(options: [.cacheIntermediates: false])
    private var quality: RecordingQuality?
    private var configured = false
    private var closed = false
    private let admissionLock = NSLock()
    private var acceptingFrames = true
    private var writer: AVAssetWriter?
    private var video: AVAssetWriterInput?
    private var audio: AVAssetWriterInput?
    private var adapter: AVAssetWriterInputPixelBufferAdaptor?
    private var file: URL?
    private var firstTime: CMTime?
    private var lastTime: CMTime?
    private var width = 0
    private var height = 0

    func configure(_ q: RecordingQuality?) {
        queue.sync {
            guard !configured, !closed else { return }
            configured = true
            guard let q else { return }
            let status = PHPhotoLibrary.authorizationStatus(for: .addOnly)
            guard status == .authorized || status == .limited else {
                DarwinBus.post(BusName.recordFailed)
                return
            }
            quality = q
        }
    }

    func consume(_ sample: CMSampleBuffer, _ type: RPSampleBufferType) {
        guard type == .video || type == .audioApp else { return }
        admissionLock.lock()
        let accepting = acceptingFrames
        admissionLock.unlock()
        guard accepting else { return }
        queue.sync {
            guard !closed, let quality else { return }
            autoreleasepool {
                let pts = CMSampleBufferGetPresentationTimeStamp(sample)
                guard pts.isValid, CMSampleBufferDataIsReady(sample) else { return }
                if type == .video {
                    guard let source = CMSampleBufferGetImageBuffer(sample) else { return }
                    if writer == nil {
                        do { try setup(source, sample: sample, quality: quality, pts: pts) }
                        catch { fail(); return }
                    }
                    guard let writer, writer.status == .writing, let video, video.isReadyForMoreMediaData,
                          let adapter, let pool = adapter.pixelBufferPool else {
                        if writer?.status == .failed { fail() }
                        return
                    }
                    if let lastTime, CMTimeGetSeconds(CMTimeSubtract(pts, lastTime)) < 1.0 / 30.0 { return }
                    var target: CVPixelBuffer?
                    let options = [kCVPixelBufferPoolAllocationThresholdKey as String: 2] as CFDictionary
                    guard CVPixelBufferPoolCreatePixelBufferWithAuxAttributes(nil, pool, options, &target) == kCVReturnSuccess,
                          let target else { return }
                    let image = orientedImage(source, sample: sample)
                    let e = image.extent
                    let scale = min(CGFloat(width) / e.width, CGFloat(height) / e.height)
                    let scaled = image.transformed(by: CGAffineTransform(translationX: -e.minX, y: -e.minY))
                        .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
                    let moved = scaled.transformed(by: CGAffineTransform(translationX: (CGFloat(width) - scaled.extent.width) / 2,
                                                                           y: (CGFloat(height) - scaled.extent.height) / 2))
                    let bounds = CGRect(x: 0, y: 0, width: width, height: height)
                    let black = CIImage(color: CIColor(red: 0, green: 0, blue: 0)).cropped(to: bounds)
                    ci.render(moved.composited(over: black), to: target, bounds: bounds, colorSpace: CGColorSpaceCreateDeviceRGB())
                    if adapter.append(target, withPresentationTime: pts) { lastTime = pts }
                    else if writer.status == .failed { fail() }
                } else if let firstTime, CMTimeCompare(pts, firstTime) >= 0, let audio, audio.isReadyForMoreMediaData {
                    _ = audio.append(sample)
                }
            }
        }
    }

    private func orientedImage(_ source: CVPixelBuffer, sample: CMSampleBuffer) -> CIImage {
        let image = CIImage(cvPixelBuffer: source)
        if let value = CMGetAttachment(sample, key: RPVideoSampleOrientationKey as CFString, attachmentModeOut: nil) as? NSNumber,
           let orientation = CGImagePropertyOrientation(rawValue: value.uint32Value) {
            return image.oriented(orientation)
        }
        return image
    }

    private func setup(_ source: CVPixelBuffer, sample: CMSampleBuffer, quality: RecordingQuality, pts: CMTime) throws {
        let extent = orientedImage(source, sample: sample).extent
        (width, height) = quality.dimensions(width: Int(extent.width), height: Int(extent.height))
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mp4")
        let w = try AVAssetWriter(outputURL: url, fileType: .mp4)
        file = url
        let v = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: quality.bitrate, AVVideoExpectedSourceFrameRateKey: 30]
        ])
        v.expectsMediaDataInRealTime = true
        let a = AVAssetWriterInput(mediaType: .audio, outputSettings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44100, AVNumberOfChannelsKey: 2,
            AVEncoderBitRateKey: 128000
        ])
        a.expectsMediaDataInRealTime = true
        guard w.canAdd(v) else { throw NSError(domain: "DingBoRecording", code: 1) }
        w.add(v)
        if w.canAdd(a) { w.add(a); audio = a }
        adapter = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: v, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height,
            kCVPixelBufferIOSurfacePropertiesKey as String: [:]
        ])
        guard w.startWriting() else { throw w.error ?? NSError(domain: "DingBoRecording", code: 2) }
        w.startSession(atSourceTime: pts)
        writer = w
        video = v
        firstTime = pts
        DarwinBus.post(BusName.recordStarted)
    }

    private func fail() {
        writer?.cancelWriting()
        if let file { try? FileManager.default.removeItem(at: file) }
        writer = nil
        quality = nil
        closed = true
        DarwinBus.post(BusName.recordFailed)
    }

    /// Finish before the broadcast extension is torn down. Photos completion is bounded.
    func finish() {
        admissionLock.lock()
        acceptingFrames = false
        admissionLock.unlock()
        queue.sync {
            guard !closed else { return }
            closed = true
            guard let writer, let file, lastTime != nil else {
                if quality != nil { DarwinBus.post(BusName.recordFailed) }
                self.writer?.cancelWriting()
                if let tmp = self.file { try? FileManager.default.removeItem(at: tmp) }
                return
            }
            DarwinBus.post(BusName.recordSaving)
            video?.markAsFinished()
            audio?.markAsFinished()
            let written = DispatchSemaphore(value: 0)
            writer.finishWriting { written.signal() }
            guard written.wait(timeout: .now() + 10) == .success, writer.status == .completed else {
                writer.cancelWriting()
                DarwinBus.post(BusName.recordFailed)
                return
            }
            let saved = DispatchSemaphore(value: 0)
            PHPhotoLibrary.shared().performChanges({
                _ = PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: file)
            }) { ok, _ in
                if ok { try? FileManager.default.removeItem(at: file) }
                DarwinBus.post(ok ? BusName.recordSaved : BusName.recordFailed)
                saved.signal()
            }
            if saved.wait(timeout: .now() + 12) == .timedOut { DarwinBus.post(BusName.recordFailed) }
        }
    }
}
