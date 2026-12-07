import AVKit
import CoreText
import SwiftUI
import UIKit

/// Lo que se dibuja en la ventanita flotante.
struct SubtitleFrame: Equatable {
    var spanish: String = ""
    var original: String = ""
    var status: String = ""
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

    private static let horizontalInset: CGFloat = 48

    private static func fontScale(_ value: Double) -> CGFloat {
        CGFloat(value.isFinite ? min(1.4, max(0.8, value)) : 1)
    }

    private static func spanishFont(_ scale: Double) -> UIFont {
        UIFont.systemFont(ofSize: 76 * fontScale(scale), weight: .bold)
    }

    static func pages(for text: String, fontScale: Double, maxLines: Int = 2) -> [String] {
        SubtitlePagination.pages(for: text, font: spanishFont(fontScale) as CTFont,
                                 width: renderSize.width - 2 * horizontalInset, maxLines: maxLines)
    }

    static func layout(for line: SubtitlePresentation.Line, fontScale: Double,
                       showOriginal: Bool) -> SubtitlePresentation.Layout {
        // No hay alineación entre oraciones cuando el reconocedor entrega varias en un turno.
        if showOriginal, let original = SubtitlePagination.singleSentence(in: line.original),
           SubtitlePagination.singleSentence(in: line.text) != nil {
            return .init(pages: pages(for: line.text, fontScale: fontScale, maxLines: 1), original: original)
        }
        return .init(pages: pages(for: line.text, fontScale: fontScale), original: "")
    }

    private static func draw(_ frame: SubtitleFrame, in rect: CGRect) {
        UIColor.black.setFill()
        UIRectFill(rect)

        let inset = rect.insetBy(dx: horizontalInset, dy: 30)
        let lines = frame.spanish.split(whereSeparator: \.isNewline)
        if lines.isEmpty {
            let status = frame.status.isEmpty ? "Escuchando…" : frame.status
            drawLine(status, font: .systemFont(ofSize: 46, weight: .medium),
                     color: UIColor(white: 0.72, alpha: 1), in: inset, truncate: true)
            return
        }

        let font = spanishFont(frame.fontScale)
        let lineGap = font.pointSize * 0.16
        let original = frame.original.split(whereSeparator: \.isNewline).joined(separator: " ")
        let showOriginal = lines.count == 1 && !original.isEmpty
        let originalFont = UIFont.systemFont(ofSize: 44 * fontScale(frame.fontScale))
        let originalSpace = showOriginal ? originalFont.lineHeight + 20 : 0
        let spanishHeight = CGFloat(lines.count) * font.lineHeight + CGFloat(lines.count - 1) * lineGap
        var y = inset.midY - (originalSpace + spanishHeight) / 2

        if showOriginal {
            drawLine(original, font: originalFont, color: UIColor(red: 0.98, green: 0.72, blue: 0.62, alpha: 1),
                     in: CGRect(x: inset.minX, y: y, width: inset.width, height: originalFont.lineHeight),
                     truncate: true)
            y += originalSpace
        }
        for line in lines {
            drawLine(String(line), font: font, color: .white,
                     in: CGRect(x: inset.minX, y: y, width: inset.width, height: font.lineHeight))
            y += font.lineHeight + lineGap
        }
    }

    /// Dibuja una línea ya medida sin volver a envolverla ni modificar el tamaño de la letra.
    private static func drawLine(_ text: String, font: UIFont, color: UIColor, in rect: CGRect,
                                 truncate: Bool = false) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font as CTFont,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color.cgColor
        ]
        func makeLine(_ string: String) -> CTLine {
            CTLineCreateWithAttributedString(NSAttributedString(string: string, attributes: attributes) as CFAttributedString)
        }
        var line = makeLine(text)
        if truncate && CTLineGetTypographicBounds(line, nil, nil, nil) > Double(rect.width) {
            let ellipsis = makeLine("…")
            line = CTLineCreateTruncatedLine(line, Double(rect.width), .end, ellipsis) ?? ellipsis
        }

        let x = rect.minX + CGFloat(CTLineGetPenOffsetForFlush(line, 0.5, Double(rect.width)))
        let baseline = rect.midY + (font.ascender + font.descender) / 2
        context.saveGState()
        context.translateBy(x: x, y: baseline)
        context.scaleBy(x: 1, y: -1)
        context.textMatrix = .identity
        context.textPosition = .zero
        CTLineDraw(line, context)
        context.restoreGState()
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
