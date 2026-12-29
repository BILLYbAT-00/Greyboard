import Darwin
import Cocoa
import CoreGraphics
import CoreImage
import Metal
import QuartzCore
import ScreenCaptureKit
import Vision
import VisionKit


/// Samples average perceived luminance (0.0 = black, 1.0 = white) of a region in the frozen screenshot.
func greyboardSampleLuminance(in cgImage: CGImage, viewRect: CGRect, viewSize: CGSize) -> CGFloat {
    let imgW = CGFloat(cgImage.width)
    let imgH = CGFloat(cgImage.height)
    guard viewSize.width > 0, viewSize.height > 0 else { return 0.5 }
    let sx = imgW / viewSize.width
    let sy = imgH / viewSize.height
    let crop = CGRect(
        x: max(0, min(imgW - 1, viewRect.origin.x * sx)),
        y: max(0, min(imgH - 1, imgH - (viewRect.origin.y + viewRect.height) * sy)),
        width: max(1, min(imgW, viewRect.width * sx)),
        height: max(1, min(imgH, viewRect.height * sy))
    ).integral
    guard let patch = cgImage.cropping(to: crop) else { return 0.5 }
    var pixel = [UInt8](repeating: 0, count: 4)
    guard let ctx = CGContext(
        data: &pixel,
        width: 1,
        height: 1,
        bitsPerComponent: 8,
        bytesPerRow: 4,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return 0.5 }
    ctx.interpolationQuality = .low
    ctx.draw(patch, in: CGRect(x: 0, y: 0, width: 1, height: 1))
    let r = CGFloat(pixel[0]) / 255.0
    let g = CGFloat(pixel[1]) / 255.0
    let b = CGFloat(pixel[2]) / 255.0
    return 0.2126 * r + 0.7152 * g + 0.0722 * b
}

/// Real 2D Liquid Glass container: refracts actual pixels behind the pill via CoreImage, flat 2D hairline border.
final class GreyboardLiquidGlassContainer: NSView {
    private static let greyboardBlurCIContext = CIContext(options: [.useSoftwareRenderer: true, .cacheIntermediates: false])
    private let backdropView = NSVisualEffectView()
    private let refractionLayer = CALayer()
    private let tintLayer = CALayer()
    private let borderLayer = CAShapeLayer()
    private let bevelLayer = CAShapeLayer()
    private let glintLayer = CAGradientLayer()
    private let glintMask = CAShapeLayer()
    private var trackingArea: NSTrackingArea?
    private let radius: CGFloat
    var contentHost: NSView { backdropView }
    private(set) var isLightSurface: Bool = false

    init(frame: NSRect, cornerRadius: CGFloat) {
        self.radius = cornerRadius
        super.init(frame: frame)
        self.wantsLayer = true
        self.layer?.masksToBounds = false
        self.layer?.shadowColor = NSColor.black.cgColor
        self.layer?.shadowOpacity = 0.14
        self.layer?.shadowRadius = 10
        self.layer?.shadowOffset = CGSize(width: 0, height: -2)

        backdropView.frame = bounds
        backdropView.autoresizingMask = [.width, .height]
        backdropView.material = .popover
        backdropView.blendingMode = .withinWindow
        backdropView.state = .active
        backdropView.wantsLayer = true
        backdropView.layer?.cornerRadius = cornerRadius
        backdropView.layer?.masksToBounds = true
        addSubview(backdropView)

        refractionLayer.contentsGravity = .resizeAspectFill
        refractionLayer.masksToBounds = true
        backdropView.layer?.addSublayer(refractionLayer)

        tintLayer.backgroundColor = NSColor.white.withAlphaComponent(0.10).cgColor
        backdropView.layer?.addSublayer(tintLayer)

        borderLayer.fillColor = NSColor.clear.cgColor
        borderLayer.strokeColor = NSColor.white.withAlphaComponent(0.45).cgColor
        borderLayer.lineWidth = 1.0
        backdropView.layer?.addSublayer(borderLayer)

        // 03: Subtle inner bevel highlight
        bevelLayer.fillColor = NSColor.clear.cgColor
        bevelLayer.strokeColor = NSColor.white.withAlphaComponent(0.35).cgColor
        bevelLayer.lineWidth = 1.0
        backdropView.layer?.addSublayer(bevelLayer)

        // 07: Magnetic hover glint along the pill border
        glintLayer.type = .radial
        glintLayer.colors = [
            NSColor(white: 1.0, alpha: 0.92).cgColor,
            NSColor(white: 1.0, alpha: 0.0).cgColor
        ]
        glintLayer.startPoint = CGPoint(x: 0.5, y: 0.5)
        glintLayer.endPoint = CGPoint(x: 0.85, y: 0.85)
        glintLayer.opacity = 0.0
        glintLayer.mask = glintMask

        glintMask.fillColor = NSColor.clear.cgColor
        glintMask.strokeColor = NSColor.white.cgColor
        glintMask.lineWidth = 2.0
        backdropView.layer?.addSublayer(glintLayer)

        startBorderBreathing(isLight: false)
    }

    required init?(coder: NSCoder) { fatalError() }

    func applyRealRefraction(from cgImage: CGImage, viewRect: CGRect, viewSize: CGSize) {
        let lum = greyboardSampleLuminance(in: cgImage, viewRect: viewRect, viewSize: viewSize)
        adaptToBackgroundLuminance(lum)

        let imgW = CGFloat(cgImage.width)
        let imgH = CGFloat(cgImage.height)
        guard viewSize.width > 0, viewSize.height > 0 else { return }
        let sx = imgW / viewSize.width
        let sy = imgH / viewSize.height

        // Slightly inset crop (1.04x optical magnification) for real 2D glass refraction
        let insetX = viewRect.width * 0.02
        let insetY = viewRect.height * 0.02
        let crop = CGRect(
            x: max(0, (viewRect.origin.x + insetX) * sx),
            y: max(0, imgH - (viewRect.origin.y + viewRect.height - insetY) * sy),
            width: max(2, (viewRect.width - insetX * 2) * sx),
            height: max(2, (viewRect.height - insetY * 2) * sy)
        ).integral

        guard let patch = cgImage.cropping(to: crop) else { return }
        autoreleasepool {
            let ci = CIImage(cgImage: patch).clampedToExtent()
            if let blur = CIFilter(name: "CIGaussianBlur") {
                blur.setValue(ci, forKey: kCIInputImageKey)
                blur.setValue(10.0, forKey: kCIInputRadiusKey)
                if let out = blur.outputImage?.cropped(to: CGRect(x: 0, y: 0, width: patch.width, height: patch.height)),
                   let rendered = Self.greyboardBlurCIContext.createCGImage(out, from: out.extent) {
                    refractionLayer.contents = rendered
                }
            }
        }
    }

    func adaptToBackgroundLuminance(_ lum: CGFloat) {
        let light = lum > 0.56
        isLightSurface = light
        if light {
            backdropView.appearance = NSAppearance(named: .aqua)
            tintLayer.backgroundColor = NSColor.white.withAlphaComponent(0.52).cgColor
            borderLayer.strokeColor = NSColor.black.withAlphaComponent(0.24).cgColor
            bevelLayer.strokeColor = NSColor.white.withAlphaComponent(0.60).cgColor
        } else {
            backdropView.appearance = NSAppearance(named: .darkAqua)
            tintLayer.backgroundColor = NSColor(calibratedWhite: 0.08, alpha: 0.48).cgColor
            borderLayer.strokeColor = NSColor.white.withAlphaComponent(0.42).cgColor
            bevelLayer.strokeColor = NSColor.white.withAlphaComponent(0.32).cgColor
        }
        startBorderBreathing(isLight: light)
    }

    private func startBorderBreathing(isLight: Bool) {
        borderLayer.removeAnimation(forKey: "mercuryBorderBreath")
        let breath = CABasicAnimation(keyPath: "strokeColor")
        if isLight {
            breath.fromValue = NSColor.black.withAlphaComponent(0.22).cgColor
            breath.toValue = NSColor(calibratedRed: 0.30, green: 0.62, blue: 0.92, alpha: 0.52).cgColor
        } else {
            breath.fromValue = NSColor.white.withAlphaComponent(0.32).cgColor
            breath.toValue = NSColor(calibratedRed: 0.69, green: 0.88, blue: 1.0, alpha: 0.78).cgColor
        }
        breath.duration = 5.5
        breath.autoreverses = true
        breath.repeatCount = .infinity
        breath.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        borderLayer.add(breath, forKey: "mercuryBorderBreath")
    }

    override func layout() {
        super.layout()
        backdropView.frame = bounds
        refractionLayer.frame = backdropView.bounds
        tintLayer.frame = backdropView.bounds
        let outerPath = CGPath(roundedRect: backdropView.bounds.insetBy(dx: 0.5, dy: 0.5), cornerWidth: radius, cornerHeight: radius, transform: nil)
        borderLayer.frame = backdropView.bounds
        borderLayer.path = outerPath
        bevelLayer.frame = backdropView.bounds
        bevelLayer.path = CGPath(roundedRect: backdropView.bounds.insetBy(dx: 1.5, dy: 1.5), cornerWidth: max(0, radius - 1), cornerHeight: max(0, radius - 1), transform: nil)
        glintMask.frame = backdropView.bounds
        glintMask.path = outerPath
        glintLayer.frame = backdropView.bounds
        self.layer?.shadowPath = CGPath(roundedRect: bounds, cornerWidth: radius, cornerHeight: radius, transform: nil)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea { removeTrackingArea(existing) }
        trackingArea = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(trackingArea!)
    }

    override func mouseEntered(with event: NSEvent) {
        glintLayer.opacity = 1.0
    }

    override func mouseExited(with event: NSEvent) {
        glintLayer.opacity = 0.0
    }

    override func mouseMoved(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        let nx = max(0, min(1, p.x / max(1, bounds.width)))
        let ny = max(0, min(1, p.y / max(1, bounds.height)))

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        glintLayer.startPoint = CGPoint(x: nx, y: ny)
        glintLayer.endPoint = CGPoint(x: nx + 0.35, y: ny + 0.35)
        CATransaction.commit()
    }
}

final class GreyboardGlassPillButton: NSButton {
    var isSelectedPill: Bool = false {
        didSet { updateAppearance() }
    }
    var isLightSurface: Bool = false {
        didSet { updateAppearance() }
    }
    var customTextColor: NSColor? {
        didSet { updateAppearance() }
    }
    private var isHovered = false

    init(title: String, symbol: String? = nil, target: AnyObject?, action: Selector?) {
        super.init(frame: .zero)
        self.title = title
        self.target = target
        self.action = action
        self.isBordered = false
        self.wantsLayer = true
        self.font = NSFont.systemFont(ofSize: 12.5, weight: .semibold)
        self.layer?.cornerRadius = 15
        self.layer?.masksToBounds = true

        if let sym = symbol, let img = NSImage(systemSymbolName: sym, accessibilityDescription: title) {
            let cfg = NSImage.SymbolConfiguration(pointSize: 12.5, weight: .semibold)
            self.image = img.withSymbolConfiguration(cfg)
            self.imagePosition = title.isEmpty ? .imageOnly : .imageLeading
            self.imageHugsTitle = true
        }
        updateAppearance()
    }

    required init?(coder: NSCoder) { fatalError() }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach { removeTrackingArea($0) }
        addTrackingArea(NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        ))
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        updateAppearance()
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        updateAppearance()
    }

    func updateAppearance() {
        let fg: NSColor = customTextColor ?? (isLightSurface ? NSColor(calibratedWhite: 0.10, alpha: 0.96) : NSColor.white)
        contentTintColor = fg
        let para = NSMutableParagraphStyle()
        para.alignment = .center
        let shadow = NSShadow()
        shadow.shadowColor = isLightSurface
            ? NSColor.white.withAlphaComponent(0.65)
            : NSColor.black.withAlphaComponent(0.70)
        shadow.shadowBlurRadius = 2.0
        shadow.shadowOffset = NSSize(width: 0, height: -0.5)
        attributedTitle = NSAttributedString(
            string: title,
            attributes: [
                .font: font ?? NSFont.systemFont(ofSize: 12.5, weight: .semibold),
                .foregroundColor: fg,
                .paragraphStyle: para,
                .shadow: shadow
            ]
        )
        let baseFill: NSColor = isLightSurface ? .black : .white
        if isSelectedPill {
            layer?.backgroundColor = baseFill.withAlphaComponent(isLightSurface ? 0.12 : 0.24).cgColor
            layer?.borderColor = (isLightSurface ? NSColor.white.withAlphaComponent(0.85) : NSColor.white.withAlphaComponent(0.50)).cgColor
            layer?.borderWidth = 0.9
        } else if isHovered {
            layer?.backgroundColor = baseFill.withAlphaComponent(isLightSurface ? 0.08 : 0.14).cgColor
            layer?.borderColor = baseFill.withAlphaComponent(0.18).cgColor
            layer?.borderWidth = 0.65
        } else {
            layer?.backgroundColor = NSColor.clear.cgColor
            layer?.borderColor = NSColor.clear.cgColor
            layer?.borderWidth = 0
        }
    }
}

/// Subtle Greyboard monochrome glass-dot screen frame
final class GreyboardDotGlassFrameView: NSView {
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
    }
    required init?(coder: NSCoder) { fatalError() }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let inset = bounds.insetBy(dx: 4, dy: 4)
        let path = CGPath(roundedRect: inset, cornerWidth: 14, cornerHeight: 14, transform: nil)

        ctx.saveGState()
        ctx.setLineDash(phase: 0, lengths: [2.0, 6.0])
        ctx.setLineCap(.round)
        ctx.setStrokeColor(NSColor.black.withAlphaComponent(0.28).cgColor)
        ctx.setLineWidth(2.6)
        ctx.addPath(path)
        ctx.strokePath()

        ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.72).cgColor)
        ctx.setLineWidth(1.5)
        ctx.addPath(path)
        ctx.strokePath()
        ctx.restoreGState()
    }
}


// ------------------------------------------------------------
// NON-ACTIVATING LIQUID GLASS SCREENSCAN PANEL
// ------------------------------------------------------------

final class GreyboardScreenScanPanel: NSPanel {
    private let scanView: GreyboardScreenScanView

    init(
        screen: NSScreen,
        frozenImage: CGImage,
        onCopyImage: @escaping (CGImage) -> Void,
        onCopyText: @escaping (String) -> Void,
        onAnnotateImage: @escaping (CGImage) -> Void,
        onGoogleLensImage: @escaping (CGImage) -> Void,
        onGeminiImage: @escaping (CGImage) -> Void,
        onExtractOCR: @escaping (CGImage, @escaping (String) -> Void) -> Void,
        onOpenQRPayload: @escaping (String) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.scanView = GreyboardScreenScanView(
            frame: NSRect(origin: .zero, size: screen.frame.size),
            frozenImage: frozenImage,
            scaleFactor: screen.backingScaleFactor,
            onCopyImage: onCopyImage,
            onCopyText: onCopyText,
            onAnnotateImage: onAnnotateImage,
            onGoogleLensImage: onGoogleLensImage,
            onGeminiImage: onGeminiImage,
            onExtractOCR: onExtractOCR,
            onOpenQRPayload: onOpenQRPayload,
            onDismiss: onDismiss
        )
        super.init(
            contentRect: screen.frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        self.isReleasedWhenClosed = false
        self.setFrame(screen.frame, display: true)
        self.level = .screenSaver
        self.isOpaque = true
        self.hasShadow = false
        self.backgroundColor = .clear
        self.acceptsMouseMovedEvents = true
        self.hidesOnDeactivate = false
        self.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        self.contentView = scanView
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let mods = event.modifierFlags.intersection([.command, .control, .option, .shift])
        let key = event.charactersIgnoringModifiers?.lowercased()
        if key == "c", (mods == [.command] || mods == [.control]) {
            if scanView.copySelectedLiveText() {
                return true
            }
        }
        return super.performKeyEquivalent(with: event)
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown {
            if scanView.shouldDismissOnEmptyTextClick(at: event.locationInWindow) {
                scanView.dismissOverlay()
                return
            }
        } else if event.type == .rightMouseDown {
            if scanView.handleRightClickDismiss() {
                return
            }
        }
        super.sendEvent(event)
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { // Escape
            scanView.dismissOverlay()
            return
        }
        let mods = event.modifierFlags.intersection([.command, .control, .option, .shift])
        let key = event.charactersIgnoringModifiers?.lowercased()
        if key == "c", (mods == [.command] || mods == [.control]) {
            if scanView.copySelectedLiveText() {
                return
            }
        }
        scanView.handleKey(event)
    }
}

enum GreyboardScanMode {
    case text
    case capture
}

final class GreyboardScreenScanView: NSView {
    private let frozenImage: CGImage
    private let scaleFactor: CGFloat
    private let onCopyImage: (CGImage) -> Void
    private let onCopyText: (String) -> Void
    private let onAnnotateImage: (CGImage) -> Void
    private let onGoogleLensImage: (CGImage) -> Void
    private let onGeminiImage: (CGImage) -> Void
    private let onExtractOCR: (CGImage, @escaping (String) -> Void) -> Void
    private let onOpenQRPayload: (String) -> Void
    private let onDismiss: () -> Void

    private var mode: GreyboardScanMode = .text
    private let liveTextOverlay = ImageAnalysisOverlayView()
    private let captureCanvas = GreyboardCaptureDragCanvas()
    private let modePill = GreyboardLiquidGlassContainer(frame: .zero, cornerRadius: 23)
    private var closeBtn: GreyboardGlassPillButton!
    private var textModeBtn: GreyboardGlassPillButton!
    private var captureModeBtn: GreyboardGlassPillButton!
    private var fullScreenBtn: GreyboardGlassPillButton!
    private var qrPillViews: [NSView] = []
    private var detectedTextRects: [CGRect] = []
    private var lastLiveTextAppearanceWasLight: Bool?

    init(
        frame: NSRect,
        frozenImage: CGImage,
        scaleFactor: CGFloat,
        onCopyImage: @escaping (CGImage) -> Void,
        onCopyText: @escaping (String) -> Void,
        onAnnotateImage: @escaping (CGImage) -> Void,
        onGoogleLensImage: @escaping (CGImage) -> Void,
        onGeminiImage: @escaping (CGImage) -> Void,
        onExtractOCR: @escaping (CGImage, @escaping (String) -> Void) -> Void,
        onOpenQRPayload: @escaping (String) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.frozenImage = frozenImage
        self.scaleFactor = scaleFactor
        self.onCopyImage = onCopyImage
        self.onCopyText = onCopyText
        self.onAnnotateImage = onAnnotateImage
        self.onGoogleLensImage = onGoogleLensImage
        self.onGeminiImage = onGeminiImage
        self.onExtractOCR = onExtractOCR
        self.onOpenQRPayload = onOpenQRPayload
        self.onDismiss = onDismiss
        super.init(frame: frame)
        wantsLayer = true

        setupFrozenBackdrop()
        setupLiveTextOverlay()
        setupCaptureCanvas()
        setupDotGlassFrame()
        setupBottomModePill()
        analyzeTextRegionsAndQRsInBackground()
        applyMode(.text)
    }

    required init?(coder: NSCoder) { fatalError() }

    private func setupFrozenBackdrop() {
        let imgView = NSImageView(frame: bounds)
        imgView.image = NSImage(cgImage: frozenImage, size: bounds.size)
        imgView.imageScaling = .scaleAxesIndependently
        imgView.autoresizingMask = [.width, .height]
        addSubview(imgView)
    }

    private func setupLiveTextOverlay() {
        liveTextOverlay.frame = bounds
        liveTextOverlay.autoresizingMask = [.width, .height]
        liveTextOverlay.preferredInteractionTypes = [.textSelection]
        addSubview(liveTextOverlay)

        let cg = frozenImage
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 150_000_000)
            guard let self = self, self.window != nil else { return }
            let analyzer = ImageAnalyzer()
            let config = ImageAnalyzer.Configuration([.text])
            if let analysis = try? await analyzer.analyze(cg, orientation: .up, configuration: config),
               self.window != nil {
                self.liveTextOverlay.analysis = analysis
            }
        }
    }

    private func setupCaptureCanvas() {
        captureCanvas.frame = bounds
        captureCanvas.autoresizingMask = [.width, .height]
        captureCanvas.configure(
            frozenImage: frozenImage,
            scaleFactor: scaleFactor,
            onCopyImage: onCopyImage,
            onAnnotateImage: onAnnotateImage,
            onGoogleLensImage: onGoogleLensImage,
            onGeminiImage: onGeminiImage,
            onExtractOCR: { [weak self] cg in
                guard let self = self else { return }
                self.onExtractOCR(cg) { extracted in
                    _ = extracted
                }
            },
            onDismiss: onDismiss
        )
        addSubview(captureCanvas)
    }

    private func setupDotGlassFrame() {
        let animateEdge = !CommandLine.arguments.contains("--no-scan-animation")
        if animateEdge {
            let frameView = GreyboardCalmTidalEdgeView(frame: bounds, frozenImage: frozenImage)
            frameView.autoresizingMask = [.width, .height]
            addSubview(frameView)
        } else {
            let rimView = GreyboardStaticThinRimView(frame: bounds)
            rimView.autoresizingMask = [.width, .height]
            addSubview(rimView)
        }
    }

    private func setupBottomModePill() {
        let pillW: CGFloat = 294
        let pillH: CGFloat = 46
        let pillFrame = NSRect(x: (bounds.width - pillW) * 0.5, y: 28, width: pillW, height: pillH)
        modePill.frame = pillFrame
        modePill.applyRealRefraction(from: frozenImage, viewRect: pillFrame, viewSize: bounds.size)
        let isLight = modePill.isLightSurface

        closeBtn = GreyboardGlassPillButton(title: "", symbol: "xmark", target: self, action: #selector(dismissOverlay))
        closeBtn.frame = NSRect(x: 8, y: 8, width: 32, height: 30)
        closeBtn.isLightSurface = isLight
        closeBtn.toolTip = "Close (Esc)"

        let divider = NSView(frame: NSRect(x: 47, y: 12, width: 1, height: 22))
        divider.wantsLayer = true
        divider.layer?.backgroundColor = (isLight ? NSColor.black : NSColor.white).withAlphaComponent(0.22).cgColor

        textModeBtn = GreyboardGlassPillButton(title: "Copy Text", symbol: "text.viewfinder", target: self, action: #selector(switchToText))
        textModeBtn.frame = NSRect(x: 56, y: 8, width: 102, height: 30)
        textModeBtn.isLightSurface = isLight

        captureModeBtn = GreyboardGlassPillButton(title: "Capture", symbol: "viewfinder", target: self, action: #selector(switchToCapture))
        captureModeBtn.frame = NSRect(x: 164, y: 8, width: 84, height: 30)
        captureModeBtn.isLightSurface = isLight

        fullScreenBtn = GreyboardGlassPillButton(title: "", symbol: "rectangle.dashed", target: self, action: #selector(triggerFullScreenCapture))
        fullScreenBtn.frame = NSRect(x: 254, y: 8, width: 32, height: 30)
        fullScreenBtn.isLightSurface = isLight
        fullScreenBtn.toolTip = "Full Screen Capture"

        [closeBtn, divider, textModeBtn, captureModeBtn, fullScreenBtn].forEach {
            modePill.contentHost.addSubview($0)
        }
        addSubview(modePill)
    }

    func copySelectedLiveText() -> Bool {
        guard mode == .text else { return false }
        let selected = liveTextOverlay.selectedText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !selected.isEmpty else { return false }
        onCopyText(selected)
        return true
    }

    func handleGlobalPointerMove(_ windowPoint: NSPoint) {
        guard mode == .text else { return }
        let pt = convert(windowPoint, from: nil)
        let sampleRect = CGRect(x: pt.x - 16, y: pt.y - 16, width: 32, height: 32)
        let lum = greyboardSampleLuminance(in: frozenImage, viewRect: sampleRect, viewSize: bounds.size)
        let isLight = lum > 0.52
        if lastLiveTextAppearanceWasLight != isLight {
            lastLiveTextAppearanceWasLight = isLight
            liveTextOverlay.appearance = NSAppearance(named: isLight ? .aqua : .darkAqua)
        }
    }

    func shouldDismissOnEmptyTextClick(at windowPoint: NSPoint) -> Bool {
        guard mode == .text else { return false }
        let pt = convert(windowPoint, from: nil)
        if modePill.frame.contains(pt) { return false }
        if qrPillViews.contains(where: { $0.frame.contains(pt) }) { return false }
        guard !detectedTextRects.isEmpty else { return false }
        let hitText = detectedTextRects.contains { $0.insetBy(dx: -28, dy: -18).contains(pt) }
        return !hitText
    }

    func handleRightClickDismiss() -> Bool {
        if mode == .capture {
            dismissOverlay()
            return true
        }
        return false
    }

    private func applyMode(_ newMode: GreyboardScanMode) {
        mode = newMode
        let isText = (newMode == .text)
        liveTextOverlay.isHidden = !isText
        captureCanvas.isHidden = isText

        textModeBtn.isSelectedPill = isText
        captureModeBtn.isSelectedPill = !isText

        if isText {
            NSCursor.arrow.set()
            captureCanvas.setCaptureActive(false)
        } else {
            NSCursor.crosshair.set()
            captureCanvas.setCaptureActive(true)
            window?.invalidateCursorRects(for: captureCanvas)
        }
    }

    @objc private func switchToText() { applyMode(.text) }
    @objc private func switchToCapture() { applyMode(.capture) }

    @objc private func triggerFullScreenCapture() {
        applyMode(.capture)
        captureCanvas.selectFullScreen()
    }

    @objc func dismissOverlay() {
        onDismiss()
    }

    func handleKey(_ event: NSEvent) {
        if event.keyCode == 48 { // Tab switches between Copy Text and Capture
            applyMode(mode == .text ? .capture : .text)
            return
        }
        if mode == .capture {
            captureCanvas.handleKey(event)
        }
    }

    private func classifyQRPayload(_ payload: String, isLight: Bool) -> (label: String, color: NSColor, symbol: String) {
        let trimmed = payload.trimmingCharacters(in: .whitespacesAndNewlines)
        if let url = URL(string: trimmed), let scheme = url.scheme?.lowercased() {
            let host = url.host ?? trimmed
            let isIPHost = host.range(of: #"^\d{1,3}(\.\d{1,3}){3}$"#, options: .regularExpression) != nil
            if scheme == "http" || isIPHost || scheme == "javascript" || scheme == "data" {
                return ("\(host) ↗", NSColor(calibratedRed: 0.92, green: 0.22, blue: 0.24, alpha: 1.0), "exclamationmark.triangle.fill")
            }
            if scheme == "https" {
                let safeColor = isLight
                    ? NSColor(calibratedRed: 0.04, green: 0.42, blue: 0.85, alpha: 1.0)
                    : NSColor(calibratedRed: 0.56, green: 0.90, blue: 1.0, alpha: 1.0)
                return ("\(host) ↗", safeColor, "qrcode")
            }
        }
        let preview = String(trimmed.prefix(22)) + (trimmed.count > 22 ? "…" : "")
        return (preview, isLight ? NSColor(calibratedWhite: 0.12, alpha: 1.0) : NSColor.white, "qrcode")
    }

    private func analyzeTextRegionsAndQRsInBackground() {
        let cg = frozenImage
        let viewSize = bounds.size
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard self != nil else { return }
            func downscaledForVision(_ img: CGImage, maxLongEdge: CGFloat = 1600) -> CGImage {
                let w = CGFloat(img.width)
                let h = CGFloat(img.height)
                let longest = max(w, h)
                guard longest > maxLongEdge else { return img }
                let scale = maxLongEdge / longest
                let nw = max(1, Int((w * scale).rounded()))
                let nh = max(1, Int((h * scale).rounded()))
                guard let cs = CGColorSpace(name: CGColorSpace.sRGB),
                      let ctx = CGContext(
                          data: nil,
                          width: nw,
                          height: nh,
                          bitsPerComponent: 8,
                          bytesPerRow: 0,
                          space: cs,
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                      ) else {
                    return img
                }
                ctx.interpolationQuality = .medium
                ctx.draw(img, in: CGRect(x: 0, y: 0, width: nw, height: nh))
                return ctx.makeImage() ?? img
            }

            var qrs: [(String, CGRect)] = []
            var textBoxes: [CGRect] = []
            autoreleasepool {
                let scanCG = downscaledForVision(cg)
                let qrReq = VNDetectBarcodesRequest()
                let textReq = VNRecognizeTextRequest()
                textReq.recognitionLevel = .fast
                let handler = VNImageRequestHandler(cgImage: scanCG, options: [:])
                try? handler.perform([qrReq, textReq])

                qrs = (qrReq.results ?? []).compactMap { obs -> (String, CGRect)? in
                    guard let payload = obs.payloadStringValue, !payload.isEmpty else { return nil }
                    return (payload, obs.boundingBox)
                }
                textBoxes = (textReq.results ?? []).map { obs -> CGRect in
                    let b = obs.boundingBox
                    return CGRect(
                        x: b.origin.x * viewSize.width,
                        y: b.origin.y * viewSize.height,
                        width: b.size.width * viewSize.width,
                        height: b.size.height * viewSize.height
                    )
                }
            }
            Darwin.malloc_zone_pressure_relief(nil, 0)

            DispatchQueue.main.async {
                guard let self = self, self.window != nil else { return }
                self.detectedTextRects = textBoxes
                self.renderQRHoverPills(qrs, viewSize: viewSize)
            }
        }
    }

    private func renderQRHoverPills(_ items: [(String, CGRect)], viewSize: CGSize) {
        qrPillViews.forEach { $0.removeFromSuperview() }
        qrPillViews.removeAll()

        for (payload, normBox) in items {
            let cx = (normBox.origin.x + normBox.size.width * 0.5) * viewSize.width
            let cy = (normBox.origin.y + normBox.size.height * 0.5) * viewSize.height
            let approxRect = NSRect(x: max(12, cx - 90), y: max(90, cy - 17), width: 180, height: 34)
            let lum = greyboardSampleLuminance(in: frozenImage, viewRect: approxRect, viewSize: viewSize)
            let isLight = lum > 0.56
            let info = classifyQRPayload(payload, isLight: isLight)

            let textSize = info.label.size(withAttributes: [.font: NSFont.systemFont(ofSize: 12.5, weight: .semibold)])
            let pw = min(260, max(112, textSize.width + 46))
            let ph: CGFloat = 34
            let px = max(12, min(viewSize.width - pw - 12, cx - pw * 0.5))
            let py = max(90, min(viewSize.height - ph - 12, cy - ph * 0.5))
            let pillFrame = NSRect(x: px, y: py, width: pw, height: ph)

            let container = GreyboardLiquidGlassContainer(frame: pillFrame, cornerRadius: 17)
            container.applyRealRefraction(from: frozenImage, viewRect: pillFrame, viewSize: viewSize)

            let btn = GreyboardGlassPillButton(title: info.label, symbol: info.symbol, target: self, action: #selector(qrPillClicked(_:)))
            btn.frame = container.bounds.insetBy(dx: 3, dy: 2)
            btn.isLightSurface = isLight
            btn.customTextColor = info.color
            btn.toolTip = payload
            btn.identifier = NSUserInterfaceItemIdentifier(payload)
            container.contentHost.addSubview(btn)

            addSubview(container)
            qrPillViews.append(container)
        }
    }

    @objc private func qrPillClicked(_ sender: NSButton) {
        guard let payload = sender.identifier?.rawValue else { return }
        onOpenQRPayload(payload)
    }
}

final class GreyboardCaptureDragCanvas: NSView {
    private var frozenImage: CGImage?
    private var scaleFactor: CGFloat = 2.0
    private var onCopyImage: ((CGImage) -> Void)?
    private var onAnnotateImage: ((CGImage) -> Void)?
    private var onGoogleLensImage: ((CGImage) -> Void)?
    private var onGeminiImage: ((CGImage) -> Void)?
    private var onExtractOCR: ((CGImage) -> Void)?
    private var onDismiss: (() -> Void)?

    private var pointerPoint: NSPoint = .zero
    private var dragStart: NSPoint?
    private var selectionRect: NSRect = .zero
    private var isDragging = false
    private var captureModeActive = false
    private let actionBar = GreyboardLiquidGlassContainer(frame: .zero, cornerRadius: 21)
    private var actionButtons: [GreyboardGlassPillButton] = []

    func configure(
        frozenImage: CGImage,
        scaleFactor: CGFloat,
        onCopyImage: @escaping (CGImage) -> Void,
        onAnnotateImage: @escaping (CGImage) -> Void,
        onGoogleLensImage: @escaping (CGImage) -> Void,
        onGeminiImage: @escaping (CGImage) -> Void,
        onExtractOCR: @escaping (CGImage) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.frozenImage = frozenImage
        self.scaleFactor = scaleFactor
        self.onCopyImage = onCopyImage
        self.onAnnotateImage = onAnnotateImage
        self.onGoogleLensImage = onGoogleLensImage
        self.onGeminiImage = onGeminiImage
        self.onExtractOCR = onExtractOCR
        self.onDismiss = onDismiss
        setupActionBar()
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        if captureModeActive && actionBar.isHidden {
            addCursorRect(bounds, cursor: .crosshair)
        }
    }

    func setCaptureActive(_ active: Bool) {
        captureModeActive = active
        if active, let win = window {
            let screenPt = NSEvent.mouseLocation
            let winPt = win.convertPoint(fromScreen: screenPt)
            pointerPoint = convert(winPt, from: nil)
            NSCursor.crosshair.set()
            win.invalidateCursorRects(for: self)
        }
        needsDisplay = true
    }

    func selectFullScreen() {
        selectionRect = bounds.insetBy(dx: 4, dy: 4)
        isDragging = false
        showActionBar(centered: true)
        needsDisplay = true
    }

    private func setupActionBar() {
        actionBar.isHidden = true
        actionButtons.removeAll()

        let specs: [(String, String, CGFloat, Selector)] = [
            ("Copy", "doc.on.doc", 76, #selector(actCopy)),
            ("Annotate", "pencil.tip.crop.circle", 96, #selector(actAnnotate)),
            ("Google This", "magnifyingglass", 108, #selector(actLens)),
            ("Ask Gemini", "sparkles", 104, #selector(actGemini)),
            ("Copy Text", "text.viewfinder", 98, #selector(actOCR))
        ]
        var x: CGFloat = 8
        for (title, sym, w, sel) in specs {
            let btn = GreyboardGlassPillButton(title: title, symbol: sym, target: self, action: sel)
            btn.frame = NSRect(x: x, y: 6, width: w, height: 30)
            actionBar.contentHost.addSubview(btn)
            actionButtons.append(btn)
            x += w + 6
        }
        actionBar.frame = NSRect(x: 0, y: 0, width: x + 2, height: 42)
        addSubview(actionBar)
    }

    private func showActionBar(centered: Bool) {
        let barSize = actionBar.frame.size
        let bx: CGFloat
        let by: CGFloat
        if centered {
            bx = (bounds.width - barSize.width) * 0.5
            by = 92
        } else {
            bx = max(12, min(bounds.width - barSize.width - 12, selectionRect.midX - barSize.width * 0.5))
            by = selectionRect.minY > barSize.height + 92
                ? selectionRect.minY - barSize.height - 12
                : min(bounds.height - barSize.height - 12, selectionRect.maxY + 12)
        }
        let frame = NSRect(x: bx, y: by, width: barSize.width, height: barSize.height)
        actionBar.frame = frame
        if let img = frozenImage {
            actionBar.applyRealRefraction(from: img, viewRect: frame, viewSize: bounds.size)
            let isLight = actionBar.isLightSurface
            actionButtons.forEach { $0.isLightSurface = isLight }
        }
        actionBar.isHidden = false
        window?.invalidateCursorRects(for: self)
    }

    func handleKey(_ event: NSEvent) {
        guard selectionRect.width > 4, selectionRect.height > 4 else { return }
        switch event.charactersIgnoringModifiers?.lowercased() {
        case "c": actCopy()
        case "e": actAnnotate()
        case "g": actLens()
        case "t": actOCR()
        default: break
        }
    }

    override func mouseMoved(with event: NSEvent) {
        guard captureModeActive else { return }
        pointerPoint = convert(event.locationInWindow, from: nil)
        if actionBar.isHidden {
            NSCursor.crosshair.set()
        }
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        dragStart = pt
        pointerPoint = pt
        selectionRect = NSRect(origin: pt, size: .zero)
        isDragging = true
        actionBar.isHidden = true
        window?.invalidateCursorRects(for: self)
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = dragStart else { return }
        let cur = convert(event.locationInWindow, from: nil)
        pointerPoint = cur
        selectionRect = NSRect(
            x: min(start.x, cur.x),
            y: min(start.y, cur.y),
            width: abs(cur.x - start.x),
            height: abs(cur.y - start.y)
        )
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        isDragging = false
        guard selectionRect.width > 6, selectionRect.height > 6 else {
            selectionRect = .zero
            actionBar.isHidden = true
            needsDisplay = true
            return
        }
        showActionBar(centered: false)
        needsDisplay = true
    }

    private func croppedSelectionCGImage() -> CGImage? {
        guard let img = frozenImage, selectionRect.width > 2, selectionRect.height > 2 else { return nil }
        let imgH = CGFloat(img.height)
        let cropRect = CGRect(
            x: selectionRect.origin.x * scaleFactor,
            y: imgH - (selectionRect.origin.y + selectionRect.height) * scaleFactor,
            width: selectionRect.width * scaleFactor,
            height: selectionRect.height * scaleFactor
        ).integral
        return img.cropping(to: cropRect)
    }

    @objc private func actCopy() {
        guard let cg = croppedSelectionCGImage() else { return }
        onCopyImage?(cg)
        onDismiss?()
    }

    @objc private func actAnnotate() {
        guard let cg = croppedSelectionCGImage() else { return }
        onAnnotateImage?(cg)
    }

    @objc private func actLens() {
        guard let cg = croppedSelectionCGImage() else { return }
        onGoogleLensImage?(cg)
        onDismiss?()
    }

    @objc private func actGemini() {
        guard let cg = croppedSelectionCGImage() else { return }
        onGeminiImage?(cg)
        onDismiss?()
    }

    @objc private func actOCR() {
        guard let cg = croppedSelectionCGImage() else { return }
        onExtractOCR?(cg)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }

        if selectionRect.width > 2, selectionRect.height > 2 {
            ctx.setStrokeColor(NSColor.black.withAlphaComponent(0.45).cgColor)
            ctx.setLineWidth(3.0)
            ctx.stroke(selectionRect)

            ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.96).cgColor)
            ctx.setLineWidth(1.5)
            ctx.stroke(selectionRect)

            let dimText = "\(Int(selectionRect.width)) × \(Int(selectionRect.height))"
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.monospacedSystemFont(ofSize: 11, weight: .semibold),
                .foregroundColor: NSColor.white
            ]
            let labelSize = dimText.size(withAttributes: attrs)
            let pill = NSRect(
                x: selectionRect.minX,
                y: min(bounds.height - labelSize.height - 10, selectionRect.maxY + 8),
                width: labelSize.width + 16,
                height: labelSize.height + 6
            )
            let pillPath = CGPath(roundedRect: pill, cornerWidth: 9, cornerHeight: 9, transform: nil)
            ctx.setFillColor(NSColor(calibratedWhite: 0.08, alpha: 0.65).cgColor)
            ctx.addPath(pillPath)
            ctx.fillPath()
            ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.45).cgColor)
            ctx.setLineWidth(0.85)
            ctx.addPath(pillPath)
            ctx.strokePath()
            dimText.draw(at: NSPoint(x: pill.minX + 8, y: pill.minY + 3), withAttributes: attrs)
        }

        if captureModeActive && actionBar.isHidden, let img = frozenImage {
            let loupeSize: CGFloat = 114
            let lx = pointerPoint.x + 24 + loupeSize > bounds.width ? pointerPoint.x - loupeSize - 24 : pointerPoint.x + 24
            let ly = pointerPoint.y - loupeSize - 24 < 90 ? pointerPoint.y + 24 : pointerPoint.y - loupeSize - 24
            let loupeRect = NSRect(x: lx, y: ly, width: loupeSize, height: loupeSize)

            let sampleSpan: CGFloat = 18
            let imgH = CGFloat(img.height)
            let sampleRect = CGRect(
                x: (pointerPoint.x - sampleSpan * 0.5) * scaleFactor,
                y: imgH - (pointerPoint.y + sampleSpan * 0.5) * scaleFactor,
                width: sampleSpan * scaleFactor,
                height: sampleSpan * scaleFactor
            ).integral

            if let patch = img.cropping(to: sampleRect) {
                ctx.saveGState()
                let circle = CGPath(ellipseIn: loupeRect, transform: nil)
                ctx.addPath(circle)
                ctx.clip()
                ctx.interpolationQuality = .none
                ctx.draw(patch, in: loupeRect)

                let sheenRect = CGRect(x: loupeRect.minX, y: loupeRect.midY, width: loupeRect.width, height: loupeRect.height * 0.5)
                ctx.setFillColor(NSColor.white.withAlphaComponent(0.14).cgColor)
                ctx.fill(sheenRect)
                ctx.restoreGState()

                ctx.setStrokeColor(NSColor.black.withAlphaComponent(0.42).cgColor)
                ctx.setLineWidth(3.2)
                ctx.strokeEllipse(in: loupeRect)

                ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.94).cgColor)
                ctx.setLineWidth(1.5)
                ctx.strokeEllipse(in: loupeRect.insetBy(dx: 0.75, dy: 0.75))

                ctx.setStrokeColor(NSColor.black.withAlphaComponent(0.65).cgColor)
                ctx.setLineWidth(2.4)
                ctx.move(to: CGPoint(x: loupeRect.midX - 7, y: loupeRect.midY))
                ctx.addLine(to: CGPoint(x: loupeRect.midX + 7, y: loupeRect.midY))
                ctx.move(to: CGPoint(x: loupeRect.midX, y: loupeRect.midY - 7))
                ctx.addLine(to: CGPoint(x: loupeRect.midX, y: loupeRect.midY + 7))
                ctx.strokePath()

                ctx.setStrokeColor(NSColor.white.cgColor)
                ctx.setLineWidth(1.0)
                ctx.move(to: CGPoint(x: loupeRect.midX - 7, y: loupeRect.midY))
                ctx.addLine(to: CGPoint(x: loupeRect.midX + 7, y: loupeRect.midY))
                ctx.move(to: CGPoint(x: loupeRect.midX, y: loupeRect.midY - 7))
                ctx.addLine(to: CGPoint(x: loupeRect.midX, y: loupeRect.midY + 7))
                ctx.strokePath()
            }
        }
    }
}



// Pure CoreAnimation thin static glass rim used when Scan Animation is turned OFF (zero Metal / zero timer)
final class GreyboardStaticThinRimView: NSView {
    private let outerRim = CAShapeLayer()
    private let innerHairline = CAShapeLayer()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor

        outerRim.fillColor = NSColor.clear.cgColor
        outerRim.strokeColor = NSColor(calibratedRed: 0.78, green: 0.91, blue: 1.0, alpha: 0.52).cgColor
        outerRim.lineWidth = 2.6
        outerRim.shadowColor = NSColor(calibratedRed: 0.62, green: 0.85, blue: 1.0, alpha: 0.55).cgColor
        outerRim.shadowOpacity = 0.45
        outerRim.shadowRadius = 4.5
        outerRim.shadowOffset = .zero
        layer?.addSublayer(outerRim)

        innerHairline.fillColor = NSColor.clear.cgColor
        innerHairline.strokeColor = NSColor.white.withAlphaComponent(0.34).cgColor
        innerHairline.lineWidth = 0.85
        layer?.addSublayer(innerHairline)

        updatePaths()
    }

    required init?(coder: NSCoder) { fatalError() }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override func layout() {
        super.layout()
        updatePaths()
    }

    private func updatePaths() {
        outerRim.frame = bounds
        innerHairline.frame = bounds
        guard bounds.width > 12, bounds.height > 12 else { return }
        outerRim.path = CGPath(roundedRect: bounds.insetBy(dx: 1.4, dy: 1.4), cornerWidth: 8, cornerHeight: 8, transform: nil)
        innerHairline.path = CGPath(roundedRect: bounds.insetBy(dx: 3.1, dy: 3.1), cornerWidth: 7, cornerHeight: 7, transform: nil)
    }
}
