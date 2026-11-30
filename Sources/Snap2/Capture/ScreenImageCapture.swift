import CoreGraphics
import CoreMedia
@preconcurrency import ScreenCaptureKit
import VideoToolbox

/// 两条路径共用调用方的过滤器与像素配置；12.3–13.x 不能直接调用 SCScreenshotManager。
enum ScreenImageCapture {
    static func captureImage(contentFilter: SCContentFilter,
                             configuration: SCStreamConfiguration) async throws -> CGImage {
        if #available(macOS 14.0, *) {
            return try await SCScreenshotManager.captureImage(contentFilter: contentFilter,
                                                              configuration: configuration)
        }
        return try await captureStreamImage(contentFilter: contentFilter, configuration: configuration)
    }

    /// 单独保留入口，便于在新系统上也验证 macOS 12.3–13.x 使用的捕获路径。
    static func captureStreamImage(contentFilter: SCContentFilter,
                                   configuration: SCStreamConfiguration) async throws -> CGImage {
        let capture = SingleFrameCapture()
        // SCStream 不负责持有 delegate/output；等待期间必须保持它们存活。
        defer { withExtendedLifetime(capture) {} }
        return try await capture.capture(contentFilter: contentFilter, configuration: configuration)
    }
}

/// 所有 continuation / stream 状态仅在 queue 上访问，首帧、失败和超时只能结束一次。
private final class SingleFrameCapture: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.chuer.snap2.single-frame", qos: .userInitiated)
    private var continuation: CheckedContinuation<CGImage, Error>?
    private var stream: SCStream?
    private var timeout: DispatchWorkItem?
    private var isCancelled = false

    func capture(contentFilter: SCContentFilter,
                 configuration: SCStreamConfiguration) async throws -> CGImage {
        try Task.checkCancellation()
        return try await withTaskCancellationHandler {
            try await waitForFrame(contentFilter: contentFilter, configuration: configuration)
        } onCancel: {
            self.queue.async {
                self.isCancelled = true
                self.finish(.failure(CancellationError()))
            }
        }
    }

    private func waitForFrame(contentFilter: SCContentFilter,
                              configuration: SCStreamConfiguration) async throws -> CGImage {
        try await withCheckedThrowingContinuation { continuation in
            let stream = SCStream(filter: contentFilter, configuration: configuration, delegate: self)
            queue.async { [self, stream] in
                self.continuation = continuation
                // 取消可能先于这段启动代码入队，不能丢掉提前到达的取消信号。
                guard !self.isCancelled else {
                    self.finish(.failure(CancellationError()))
                    return
                }
                self.stream = stream
                do {
                    try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: self.queue)
                } catch {
                    self.finish(.failure(error))
                    return
                }

                let timeout = DispatchWorkItem { [weak self] in
                    self?.finish(.failure(NSError(domain: "ScreenImageCapture", code: -1,
                        userInfo: [NSLocalizedDescriptionKey: "等待截图画面超时，请重试"])))
                }
                self.timeout = timeout
                self.queue.asyncAfter(deadline: .now() + 5, execute: timeout)
                stream.startCapture { [weak self, stream] error in
                    guard let self else {
                        // 超时结束后才启动成功，也必须关掉迟到的捕获。
                        if error == nil { stream.stopCapture { _ in } }
                        return
                    }
                    self.queue.async {
                        guard self.continuation != nil else {
                            if error == nil { stream.stopCapture { _ in } }
                            return
                        }
                        if let error { self.finish(.failure(error)) }
                    }
                }
            }
        }
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer,
                of type: SCStreamOutputType) {
        guard continuation != nil, type == .screen, sampleBuffer.isValid,
              let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false)
                as? [[SCStreamFrameInfo: Any]],
              let rawStatus = attachments.first?[.status] as? Int,
              SCFrameStatus(rawValue: rawStatus) == .complete,
              let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

        var image: CGImage?
        let status = VTCreateCGImageFromCVPixelBuffer(pixelBuffer, options: nil, imageOut: &image)
        if status == noErr, let image {
            finish(.success(image))
        } else {
            finish(.failure(NSError(domain: NSOSStatusErrorDomain, code: Int(status),
                userInfo: [NSLocalizedDescriptionKey: "无法转换截图画面"])))
        }
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        queue.async { self.finish(.failure(error)) }
    }

    private func finish(_ result: Result<CGImage, Error>) {
        dispatchPrecondition(condition: .onQueue(queue))
        guard let continuation else { return }
        self.continuation = nil
        timeout?.cancel()
        timeout = nil
        if let stream {
            self.stream = nil
            // 不让停止回调阻塞结果交付；所有迟到回调由 continuation == nil 丢弃。
            stream.stopCapture { _ in }
        }
        continuation.resume(with: result)
    }
}
