import AVKit
import SwiftUI
import UIKit

/// Lo que se dibuja en la ventanita flotante.
struct SubtitleFrame: Equatable {
    var spanish: String = ""
    var original: String = ""
    var status: String = ""
    var showOriginal: Bool = true
    var fontScale: Double = 1.0
}

/// Ventanita flotante (Imagen en imagen) con los subtítulos. Queda encima de DramaBox.
@MainActor
final class SubtitlePiP: NSObject, ObservableObject, AVPictureInPictureControllerDelegate, AVPictureInPictureSampleBufferPlaybackDelegate {
    let displayLayer = AVSampleBufferDisplayLayer()
    static let renderSize = CGSize(width: 1280, height: 540)

    @Published private(set) var isActive = false
    @Published private(set) var isPossible = false

    /// true = seguir, false = pausar (botón de la ventanita).
    var onSetPlaying: ((Bool) -> Void)?
    var onMessage: ((String) -> Void)?

    nonisolated(unsafe) private var pausedState = false
    private var controller: AVPictureInPictureController?
    private var possibleObservation: NSKeyValueObservation?
    private var wantsStart = false
    private var lastFrame = SubtitleFrame()
    private var refreshTask: Task<Void, Never>?

    var paused: Bool {
        get { pausedState }
        set {
            pausedState = newValue
            controller?.invalidatePlaybackState()
        }
    }

    override init() {
        super.init()
        displayLayer.videoGravity = .resizeAspect
        displayLayer.backgroundColor = UIColor.black.cgColor
    }

    func setUpIfNeeded() {
        guard controller == nil else { return }
        guard AVPictureInPictureController.isPictureInPictureSupported() else {
            onMessage?("Este iPhone no permite la ventanita flotante.")
            return
        }
        let source = AVPictureInPictureController.ContentSource(sampleBufferDisplayLayer: displayLayer,
                                                                playbackDelegate: self)
        let controller = AVPictureInPictureController(contentSource: source)
        controller.delegate = self
        controller.canStartPictureInPictureAutomaticallyFromInline = true
        self.controller = controller
        possibleObservation = controller.observe(\.isPictureInPicturePossible, options: [.initial, .new]) { [weak self] _, _ in
            Task { @MainActor in
                self?.updatePossible()
            }
        }
        render(lastFrame)
    }

    private func updatePossible() {
        guard let controller else { return }
        let possible = controller.isPictureInPicturePossible
        isPossible = possible
        if possible && wantsStart {
            wantsStart = false
            controller.startPictureInPicture()
        }
    }

    func start() {
        setUpIfNeeded()
        guard let controller else { return }
        render(lastFrame)
        if controller.isPictureInPictureActive { return }
        if controller.isPictureInPicturePossible {
            controller.startPictureInPicture()
        } else {
            wantsStart = true
        }
        startRefreshing()
    }

    func stop() {
        wantsStart = false
        controller?.stopPictureInPicture()
        stopRefreshing()
    }

    /// Vuelve a mandar la imagen cada tanto para que la ventanita no quede en negro.
    func startRefreshing() {
        guard refreshTask == nil else { return }
        refreshTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                guard let self else { return }
                self.render(self.lastFrame)
            }
        }
    }

    func stopRefreshing() {
        refreshTask?.cancel()
        refreshTask = nil
    }

    // MARK: - Dibujo

    func render(_ frame: SubtitleFrame) {
        lastFrame = frame
        guard let pixelBuffer = Self.makePixelBuffer(frame) else { return }
        enqueue(pixelBuffer)
    }

    private func enqueue(_ pixelBuffer: CVPixelBuffer) {
        var formatDescription: CMVideoFormatDescription?
        CMVideoFormatDescriptionCreateForImageBuffer(allocator: kCFAllocatorDefault,
                                                     imageBuffer: pixelBuffer,
                                                     formatDescriptionOut: &formatDescription)
        guard let formatDescription else { return }
        let now = CMClockGetTime(CMClockGetHostTimeClock())
        var timing = CMSampleTimingInfo(duration: CMTime(value: 1, timescale: 30),
                                        presentationTimeStamp: now,
                                        decodeTimeStamp: .invalid)
        var sampleBuffer: CMSampleBuffer?
        CMSampleBufferCreateReadyWithImageBuffer(allocator: kCFAllocatorDefault,
                                                 imageBuffer: pixelBuffer,
                                                 formatDescription: formatDescription,
                                                 sampleTiming: &timing,
                                                 sampleBufferOut: &sampleBuffer)
        guard let sampleBuffer else { return }
        if let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: true),
           CFArrayGetCount(attachments) > 0 {
            let dictionary = unsafeBitCast(CFArrayGetValueAtIndex(attachments, 0), to: CFMutableDictionary.self)
            CFDictionarySetValue(dictionary,
                                 Unmanaged.passUnretained(kCMSampleAttachmentKey_DisplayImmediately).toOpaque(),
                                 Unmanaged.passUnretained(kCFBooleanTrue).toOpaque())
        }
        let renderer = displayLayer.sampleBufferRenderer
        if renderer.status == .failed {
            renderer.flush()
        }
        renderer.enqueue(sampleBuffer)
    }

    static func makePixelBuffer(_ frame: SubtitleFrame) -> CVPixelBuffer? {
        let width = Int(renderSize.width)
        let height = Int(renderSize.height)
        let attributes: [CFString: Any] = [
            kCVPixelBufferCGImageCompatibilityKey: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey: true,
            kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary
        ]
        var buffer: CVPixelBuffer?
        CVPixelBufferCreate(kCFAllocatorDefault, width, height, kCVPixelFormatType_32BGRA,
                            attributes as CFDictionary, &buffer)
        guard let buffer else { return nil }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let context = CGContext(data: CVPixelBufferGetBaseAddress(buffer),
                                      width: width,
                                      height: height,
                                      bitsPerComponent: 8,
                                      bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else {
            return nil
        }
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: 1, y: -1)
        UIGraphicsPushContext(context)
        draw(frame, in: CGRect(origin: .zero, size: renderSize))
        UIGraphicsPopContext()
        return buffer
    }

    private static func draw(_ frame: SubtitleFrame, in rect: CGRect) {
        UIColor.black.setFill()
        UIRectFill(rect)

        let inset = rect.insetBy(dx: 48, dy: 30)
        let scale = CGFloat(frame.fontScale)
        let spanish = frame.spanish.trimmingCharacters(in: .whitespacesAndNewlines)
        let original = frame.original.trimmingCharacters(in: .whitespacesAndNewlines)

        if spanish.isEmpty {
            let status = frame.status.isEmpty ? "Escuchando…" : frame.status
            let text = fitted(status, maxSize: 46, minSize: 26, weight: .medium,
                              color: UIColor(white: 0.62, alpha: 1), in: inset)
            drawCentered(text, in: inset)
            return
        }

        var spanishRect = inset
        if frame.showOriginal && !original.isEmpty {
            let originalHeight = min(inset.height * 0.28, 44 * scale + 16)
            let originalRect = CGRect(x: inset.minX, y: inset.minY, width: inset.width, height: originalHeight)
            let originalText = fitted(original, maxSize: 38 * scale, minSize: 24, weight: .regular,
                                      color: UIColor(red: 0.98, green: 0.72, blue: 0.62, alpha: 1),
                                      in: originalRect, keepEnd: true)
            drawCentered(originalText, in: originalRect)
            spanishRect = CGRect(x: inset.minX, y: originalRect.maxY + 8,
                                 width: inset.width, height: inset.height - originalHeight - 8)
        }
        let spanishText = fitted(spanish, maxSize: 76 * scale, minSize: 34, weight: .bold,
                                 color: .white, in: spanishRect, keepEnd: true)
        drawCentered(spanishText, in: spanishRect)
    }

    private static func attributed(_ text: String, size: CGFloat, weight: UIFont.Weight, color: UIColor) -> NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineBreakMode = .byWordWrapping
        paragraph.lineSpacing = 2
        return NSAttributedString(string: text, attributes: [
            .font: UIFont.systemFont(ofSize: size, weight: weight),
            .foregroundColor: color,
            .paragraphStyle: paragraph
        ])
    }

    private static func height(of text: NSAttributedString, width: CGFloat) -> CGFloat {
        let bounds = text.boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude),
                                       options: [.usesLineFragmentOrigin, .usesFontLeading],
                                       context: nil)
        return ceil(bounds.height)
    }

    /// Achica la letra hasta que entre; si igual no entra, muestra el final de la frase.
    private static func fitted(_ text: String, maxSize: CGFloat, minSize: CGFloat, weight: UIFont.Weight,
                               color: UIColor, in rect: CGRect, keepEnd: Bool = false) -> NSAttributedString {
        var size = max(maxSize, minSize)
        while size > minSize {
            let candidate = attributed(text, size: size, weight: weight, color: color)
            if height(of: candidate, width: rect.width) <= rect.height { return candidate }
            size -= 3
        }
        var current = text
        var candidate = attributed(current, size: minSize, weight: weight, color: color)
        guard keepEnd else { return candidate }
        while height(of: candidate, width: rect.width) > rect.height && current.count > 4 {
            if let space = current.firstIndex(of: " "), current.distance(from: current.startIndex, to: space) < 18 {
                current = String(current[current.index(after: space)...])
            } else {
                current = String(current.dropFirst(2))
            }
            candidate = attributed("…" + current, size: minSize, weight: weight, color: color)
        }
        return candidate
    }

    private static func drawCentered(_ text: NSAttributedString, in rect: CGRect) {
        let textHeight = min(height(of: text, width: rect.width), rect.height)
        let drawRect = CGRect(x: rect.minX, y: rect.midY - textHeight / 2, width: rect.width, height: textHeight)
        text.draw(with: drawRect, options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
    }

    // MARK: - AVPictureInPictureControllerDelegate

    nonisolated func pictureInPictureControllerDidStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        Task { @MainActor in self.isActive = true }
    }

    nonisolated func pictureInPictureControllerDidStopPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        Task { @MainActor in self.isActive = false }
    }

    nonisolated func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                                failedToStartPictureInPictureWithError error: Error) {
        let message = error.localizedDescription
        Task { @MainActor in
            self.isActive = false
            self.onMessage?("No se pudo abrir la ventanita flotante: \(message)")
        }
    }

    nonisolated func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                                restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completionHandler: @escaping (Bool) -> Void) {
        completionHandler(true)
    }

    // MARK: - AVPictureInPictureSampleBufferPlaybackDelegate

    nonisolated func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController, setPlaying playing: Bool) {
        pausedState = !playing
        Task { @MainActor in
            self.paused = !playing
            self.onSetPlaying?(playing)
        }
    }

    nonisolated func pictureInPictureControllerTimeRangeForPlayback(_ pictureInPictureController: AVPictureInPictureController) -> CMTimeRange {
        CMTimeRange(start: .negativeInfinity, duration: .positiveInfinity)
    }

    nonisolated func pictureInPictureControllerIsPlaybackPaused(_ pictureInPictureController: AVPictureInPictureController) -> Bool {
        pausedState
    }

    nonisolated func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                                didTransitionToRenderSize newRenderSize: CMVideoDimensions) {}

    nonisolated func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                                skipByInterval skipInterval: CMTime,
                                                completion completionHandler: @escaping () -> Void) {
        completionHandler()
    }
}

/// Muestra en la app la misma imagen que va a la ventanita flotante.
struct SubtitleLayerView: UIViewRepresentable {
    let pip: SubtitlePiP

    final class HostView: UIView {
        var hostedLayer: CALayer? {
            didSet {
                oldValue?.removeFromSuperlayer()
                if let hostedLayer { layer.addSublayer(hostedLayer) }
                setNeedsLayout()
            }
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            hostedLayer?.frame = bounds
        }
    }

    func makeUIView(context: Context) -> HostView {
        let view = HostView()
        view.backgroundColor = .black
        view.clipsToBounds = true
        view.hostedLayer = pip.displayLayer
        DispatchQueue.main.async {
            pip.setUpIfNeeded()
        }
        return view
    }

    func updateUIView(_ uiView: HostView, context: Context) {
        if uiView.hostedLayer !== pip.displayLayer {
            uiView.hostedLayer = pip.displayLayer
        }
    }
}
