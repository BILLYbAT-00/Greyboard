import Cocoa
import CoreGraphics
import Metal
import QuartzCore
import simd

// ------------------------------------------------------------
// ON-DEMAND LIQUID GLASS VECTOR ANNOTATOR PANEL
// ------------------------------------------------------------

enum GreyboardAnnotationTool: Int {
    case arrow = 0
    case rect = 1
    case pen = 2
    case redact = 3
    case text = 4
}

struct GreyboardAnnotationStroke {
    let tool: GreyboardAnnotationTool
    let color: NSColor
    let lineWidth: CGFloat
    var points: [NSPoint]
    var text: String?
}

final class GreyboardVectorAnnotatorWindow: NSPanel {
    private let canvasView: GreyboardAnnotationCanvasView
    private let onCommit: (CGImage) -> Void
    private let onCancel: () -> Void
    private var toolButtons: [GreyboardGlassPillButton] = []
    private var colorButtons: [NSButton] = []
    private var outsideClickMonitor: Any?
    private let palette: [NSColor] = [.systemRed, .systemYellow, .systemBlue, .systemGreen, .white]

    init(
        baseImage: CGImage,
        onCommit: @escaping (CGImage) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.onCommit = onCommit
        self.onCancel = onCancel

        let mouse = NSEvent.mouseLocation
        let activeScreen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main
        let vis = activeScreen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)

        let maxW = min(940, vis.width - 80)
        let maxH = min(640, vis.height - 120)
        let imgW = CGFloat(baseImage.width)
        let imgH = CGFloat(baseImage.height)
        let fitScale = min(1.0, min(maxW / max(1, imgW), maxH / max(1, imgH)))
        let canvasW = max(120, round(imgW * fitScale))
        let canvasH = max(120, round(imgH * fitScale))

        let toolbarH: CGFloat = 58
        let pad: CGFloat = 14
        let minToolbarW: CGFloat = 650
        let winW = max(minToolbarW + pad * 2, canvasW + pad * 2)
        let winH = max(260, canvasH + toolbarH + pad)

        let canvasX = round((winW - canvasW) * 0.5)
        let canvasY = pad
        self.canvasView = GreyboardAnnotationCanvasView(
            frame: NSRect(x: canvasX, y: canvasY, width: canvasW, height: canvasH),
            baseImage: baseImage
        )

        let originX = round(vis.midX - winW * 0.5)
        let originY = round(vis.midY - winH * 0.5)

        super.init(
            contentRect: NSRect(x: originX, y: originY, width: winW, height: winH),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        self.isOpaque = false
        self.backgroundColor = .clear
        self.hasShadow = true
        self.isMovableByWindowBackground = false
        self.hidesOnDeactivate = false
        self.isReleasedWhenClosed = false
        self.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]

        // Liquid Glass window shell with proper rounded-rect maskImage (eliminates boxy corners)
        let shell = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: winW, height: winH))
        shell.material = .hudWindow
        shell.blendingMode = .behindWindow
        shell.state = .active
        shell.appearance = NSAppearance(named: .darkAqua)
        shell.wantsLayer = true
        shell.layer?.cornerRadius = 18
        shell.layer?.masksToBounds = true
        let maskImg = NSImage(size: NSSize(width: winW, height: winH), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: 18, yRadius: 18).fill()
            return true
        }
        shell.maskImage = maskImg

        let borderOverlay = CAShapeLayer()
        borderOverlay.frame = NSRect(x: 0, y: 0, width: winW, height: winH)
        borderOverlay.fillColor = NSColor.clear.cgColor
        borderOverlay.strokeColor = NSColor.white.withAlphaComponent(0.34).cgColor
        borderOverlay.lineWidth = 1.0
        borderOverlay.path = CGPath(roundedRect: CGRect(x: 0.5, y: 0.5, width: winW - 1, height: winH - 1), cornerWidth: 18, cornerHeight: 18, transform: nil)
        shell.layer?.addSublayer(borderOverlay)

        canvasView.wantsLayer = true
        canvasView.layer?.cornerRadius = 10
        canvasView.layer?.masksToBounds = true
        shell.addSubview(canvasView)

        // Centered Liquid Glass toolbar (never clipped even on tiny captures)
        let pillW: CGFloat = 642
        let pillFrame = NSRect(x: round((winW - pillW) * 0.5), y: winH - toolbarH + 8, width: pillW, height: 42)
        let glassBar = GreyboardLiquidGlassContainer(frame: pillFrame, cornerRadius: 21)
        glassBar.adaptToBackgroundLuminance(0.15)

        let closeBtn = GreyboardGlassPillButton(title: "", symbol: "xmark", target: self, action: #selector(cancelAndClose))
        closeBtn.frame = NSRect(x: 8, y: 6, width: 30, height: 30)
        closeBtn.toolTip = "Close (Esc)"
        glassBar.contentHost.addSubview(closeBtn)

        let toolSpecs: [(String, String, CGFloat, Int)] = [
            ("Arrow", "arrow.up.right", 68, 0),
            ("Box", "rectangle", 58, 1),
            ("Pen", "pencil.tip", 58, 2),
            ("Redact", "eye.slash", 74, 3),
            ("Text", "textformat", 60, 4)
        ]
        var x: CGFloat = 44
        for (title, sym, w, tag) in toolSpecs {
            let btn = GreyboardGlassPillButton(title: title, symbol: sym, target: self, action: #selector(selectToolBtn(_:)))
            btn.frame = NSRect(x: x, y: 6, width: w, height: 30)
            btn.tag = tag
            btn.isSelectedPill = (tag == 0)
            glassBar.contentHost.addSubview(btn)
            toolButtons.append(btn)
            x += w + 4
        }

        // Color dot swatches
        x += 4
        for (idx, col) in palette.enumerated() {
            let dot = NSButton(frame: NSRect(x: x, y: 12, width: 18, height: 18))
            dot.title = ""
            dot.isBordered = false
            dot.wantsLayer = true
            dot.target = self
            dot.action = #selector(selectColorBtn(_:))
            dot.tag = idx
            dot.layer?.cornerRadius = 9
            dot.layer?.backgroundColor = col.cgColor
            dot.layer?.borderWidth = idx == 0 ? 2.0 : 0.75
            dot.layer?.borderColor = (idx == 0 ? NSColor.white : NSColor.white.withAlphaComponent(0.35)).cgColor
            glassBar.contentHost.addSubview(dot)
            colorButtons.append(dot)
            x += 22
        }

        x += 6
        let undoBtn = GreyboardGlassPillButton(title: "", symbol: "arrow.uturn.backward", target: self, action: #selector(undoStroke))
        undoBtn.frame = NSRect(x: x, y: 6, width: 32, height: 30)
        undoBtn.toolTip = "Undo (⌘Z)"
        glassBar.contentHost.addSubview(undoBtn)
        x += 36

        let doneBtn = GreyboardGlassPillButton(title: "Save", symbol: "checkmark", target: self, action: #selector(commitAndClose))
        doneBtn.frame = NSRect(x: x, y: 6, width: 72, height: 30)
        doneBtn.isSelectedPill = true
        doneBtn.keyEquivalent = "\r"
        glassBar.contentHost.addSubview(doneBtn)

        shell.addSubview(glassBar)
        self.contentView = shell

        installOutsideClickMonitor()
    }

    deinit {
        removeOutsideClickMonitor()
    }

    private func installOutsideClickMonitor() {
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            guard let self = self, self.isVisible, !self.canvasView.isShowingTextAlert else { return }
            let screenPt = NSEvent.mouseLocation
            if !self.frame.contains(screenPt) {
                DispatchQueue.main.async {
                    self.cancelAndClose()
                }
            }
        }
    }

    private func removeOutsideClickMonitor() {
        if let mon = outsideClickMonitor {
            NSEvent.removeMonitor(mon)
            outsideClickMonitor = nil
        }
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    func focusCanvas() {
        makeFirstResponder(canvasView)
    }

    @objc private func selectToolBtn(_ sender: GreyboardGlassPillButton) {
        canvasView.currentTool = GreyboardAnnotationTool(rawValue: sender.tag) ?? .arrow
        for btn in toolButtons {
            btn.isSelectedPill = (btn.tag == sender.tag)
        }
    }

    @objc private func selectColorBtn(_ sender: NSButton) {
        let idx = min(max(0, sender.tag), palette.count - 1)
        canvasView.currentColor = palette[idx]
        for (i, dot) in colorButtons.enumerated() {
            dot.layer?.borderWidth = (i == idx) ? 2.0 : 0.75
            dot.layer?.borderColor = (i == idx ? NSColor.white : NSColor.white.withAlphaComponent(0.35)).cgColor
        }
    }

    @objc private func undoStroke() {
        canvasView.undoLastStroke()
    }

    @objc private func cancelAndClose() {
        removeOutsideClickMonitor()
        orderOut(nil)
        contentView = nil
        close()
        CATransaction.flush()
        onCancel()
        DispatchQueue.main.async { malloc_zone_pressure_relief(nil, 0) }
    }

    @objc private func commitAndClose() {
        removeOutsideClickMonitor()
        let result = canvasView.renderCompositedCGImage()
        orderOut(nil)
        contentView = nil
        close()
        CATransaction.flush()
        if let cg = result {
            onCommit(cg)
        } else {
            onCancel()
        }
        DispatchQueue.main.async { malloc_zone_pressure_relief(nil, 0) }
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { // Escape
            cancelAndClose()
            return
        }
        if event.modifierFlags.contains(.command), event.charactersIgnoringModifiers?.lowercased() == "z" {
            canvasView.undoLastStroke()
            return
        }
        super.keyDown(with: event)
    }
}

final class GreyboardAnnotationCanvasView: NSView {
    private let baseImage: CGImage
    var currentTool: GreyboardAnnotationTool = .arrow
    var currentColor: NSColor = .systemRed
    var isShowingTextAlert: Bool = false
    private var strokes: [GreyboardAnnotationStroke] = []
    private var activeStroke: GreyboardAnnotationStroke?

    init(frame: NSRect, baseImage: CGImage) {
        self.baseImage = baseImage
        super.init(frame: frame)
    }

    required init?(coder: NSCoder) { fatalError() }

    override var acceptsFirstResponder: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    func undoLastStroke() {
        if !strokes.isEmpty {
            strokes.removeLast()
            needsDisplay = true
        }
    }

    override func mouseDown(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        if currentTool == .text {
            guard let win = self.window else { return }
            isShowingTextAlert = true
            let alert = NSAlert()
            alert.messageText = "Add Label"
            let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
            alert.accessoryView = field
            alert.addButton(withTitle: "Add")
            alert.addButton(withTitle: "Cancel")
            alert.window.initialFirstResponder = field
            alert.beginSheetModal(for: win) { [weak self] resp in
                guard let self = self else { return }
                self.isShowingTextAlert = false
                if resp == .alertFirstButtonReturn {
                    let val = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !val.isEmpty {
                        self.strokes.append(GreyboardAnnotationStroke(
                            tool: .text,
                            color: self.currentColor,
                            lineWidth: 3,
                            points: [pt],
                            text: val
                        ))
                        self.needsDisplay = true
                    }
                }
            }
            return
        }
        activeStroke = GreyboardAnnotationStroke(
            tool: currentTool,
            color: currentColor,
            lineWidth: currentTool == .redact ? 14 : 3.5,
            points: [pt],
            text: nil
        )
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard activeStroke != nil else { return }
        let pt = convert(event.locationInWindow, from: nil)
        if activeStroke?.tool == .pen {
            activeStroke?.points.append(pt)
        } else {
            if activeStroke!.points.count == 1 {
                activeStroke?.points.append(pt)
            } else {
                activeStroke?.points[1] = pt
            }
        }
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        if let done = activeStroke {
            strokes.append(done)
            activeStroke = nil
            needsDisplay = true
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        drawScene(into: ctx, targetRect: bounds, scale: 1.0)
    }

    func renderCompositedCGImage() -> CGImage? {
        let w = baseImage.width
        let h = baseImage.height
        guard let ctx = CGContext(
            data: nil,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        let target = CGRect(x: 0, y: 0, width: w, height: h)
        let scale = CGFloat(w) / max(1.0, bounds.width)
        drawScene(into: ctx, targetRect: target, scale: scale)
        return ctx.makeImage()
    }

    private func drawScene(into ctx: CGContext, targetRect: CGRect, scale: CGFloat) {
        ctx.draw(baseImage, in: targetRect)
        let all = strokes + (activeStroke.map { [$0] } ?? [])
        for stroke in all {
            drawStroke(stroke, in: ctx, scale: scale)
        }
    }

    private func drawStroke(_ stroke: GreyboardAnnotationStroke, in ctx: CGContext, scale: CGFloat) {
        guard let p0 = stroke.points.first else { return }
        let a = CGPoint(x: p0.x * scale, y: p0.y * scale)
        ctx.setStrokeColor(stroke.color.cgColor)
        ctx.setFillColor(stroke.color.cgColor)
        ctx.setLineWidth(stroke.lineWidth * scale)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        switch stroke.tool {
        case .pen:
            ctx.beginPath()
            ctx.move(to: a)
            for p in stroke.points.dropFirst() {
                ctx.addLine(to: CGPoint(x: p.x * scale, y: p.y * scale))
            }
            ctx.strokePath()

        case .rect:
            guard let p1 = stroke.points.last else { return }
            let b = CGPoint(x: p1.x * scale, y: p1.y * scale)
            let r = CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(b.x - a.x), height: abs(b.y - a.y))
            ctx.stroke(r)

        case .redact:
            guard let p1 = stroke.points.last else { return }
            let b = CGPoint(x: p1.x * scale, y: p1.y * scale)
            let r = CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(b.x - a.x), height: abs(b.y - a.y))
            ctx.setFillColor(NSColor.black.cgColor)
            ctx.fill(r)

        case .arrow:
            guard let p1 = stroke.points.last else { return }
            let b = CGPoint(x: p1.x * scale, y: p1.y * scale)
            ctx.beginPath()
            ctx.move(to: a)
            ctx.addLine(to: b)
            ctx.strokePath()

            let angle = atan2(b.y - a.y, b.x - a.x)
            let headLen: CGFloat = 14 * scale
            let spread: CGFloat = .pi / 6
            let left = CGPoint(x: b.x - headLen * cos(angle - spread), y: b.y - headLen * sin(angle - spread))
            let right = CGPoint(x: b.x - headLen * cos(angle + spread), y: b.y - headLen * sin(angle + spread))
            ctx.beginPath()
            ctx.move(to: b)
            ctx.addLine(to: left)
            ctx.addLine(to: right)
            ctx.closePath()
            ctx.fillPath()

        case .text:
            guard let txt = stroke.text else { return }
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 16 * scale, weight: .bold),
                .foregroundColor: stroke.color,
                .backgroundColor: NSColor.black.withAlphaComponent(0.65)
            ]
            (txt as NSString).draw(at: a, withAttributes: attrs)
            NSGraphicsContext.restoreGraphicsState()
        }
    }
}


/// Lightweight 03 (Bevel) + 07 (Magnetic Hover Glint) border overlay for the main Greyboard panel.



/// Native Metal "Calm Tidal" edge-flush fluid glass border + summon wave for ScreenScan.
final class GreyboardCalmTidalEdgeView: NSView {
    private struct Uniforms {
        var res: SIMD2<Float>
        var time: Float
        var summon: Float
        var mouse: SIMD2<Float>
    }

    private let device: MTLDevice?
    private let commandQueue: MTLCommandQueue?
    private var pipelineState: MTLRenderPipelineState?
    private var texture: MTLTexture?
    private var timer: Timer?
    private var steppedDownFPS = false
    private let startTime = CACurrentMediaTime()

    private static let shaderSource = """
    #include <metal_stdlib>
    using namespace metal;

    struct Uniforms {
        float2 res;
        float time;
        float summon;
        float2 mouse;
    };

    struct VSOut {
        float4 pos [[position]];
        float2 uv;
    };

    vertex VSOut calmTidalVS(uint vid [[vertex_id]]) {
        float2 pos[6] = {
            float2(-1.0, -1.0), float2( 1.0, -1.0), float2(-1.0,  1.0),
            float2(-1.0,  1.0), float2( 1.0, -1.0), float2( 1.0,  1.0)
        };
        VSOut out;
        out.pos = float4(pos[vid], 0.0, 1.0);
        out.uv = float2(pos[vid].x * 0.5 + 0.5, 0.5 - pos[vid].y * 0.5);
        return out;
    }

    static float smin(float a, float b, float k) {
        float h = max(k - abs(a - b), 0.0) / k;
        return min(a, b) - h * h * k * 0.25;
    }

    static float screenEdgeDist(float2 uv, float2 aspect) {
        float dx = min(uv.x, 1.0 - uv.x) * aspect.x;
        float dy = min(uv.y, 1.0 - uv.y) * aspect.y;
        return smin(dx, dy, 0.022);
    }

    // 2D cylindrical wave-packet heightfield: true linear superposition + 1/sqrt(r) energy spreading
    static float waveHeight(float2 p, float summon) {
        const float2 origins[3] = {
            float2(-0.24,  0.14),
            float2( 0.26, -0.12),
            float2(-0.04, -0.18)
        };
        const float delays[3] = { 0.00, 0.18, 0.36 };
        const float speeds[3] = { 0.56, 0.52, 0.48 };

        float h = 0.0;
        for (int i = 0; i < 3; i++) {
            float age = summon - delays[i];
            if (age > 0.0 && age < 3.4) {
                float r = length(p - origins[i]);
                float front = age * speeds[i];
                float distFromFront = r - front;

                // Gaussian wave packet with a leading crest and subtle trailing trough
                float sigma = 0.036 + age * 0.012; // natural dispersion broadening
                float envelope = exp(-(distFromFront * distFromFront) / (2.0 * sigma * sigma));
                float carrier = cos(distFromFront * 34.0);

                // 2D cylindrical spreading (1/sqrt(r + r0)) + smooth onset & edge-settle decay
                float spread = 1.0 / sqrt(r + 0.14);
                float fade = smoothstep(0.0, 0.16, age) * (1.0 - smoothstep(1.90, 2.85, age));
                h += 0.0085 * spread * envelope * carrier * fade;
            }
        }
        return h;
    }

    fragment float4 calmTidalFS(VSOut in [[stage_in]],
                                texture2d<float> tex [[texture(0)]],
                                constant Uniforms &u [[buffer(0)]]) {
        constexpr sampler s(address::clamp_to_edge, filter::linear);
        float2 uv = in.uv;
        float2 aspect = float2(u.res.x / max(u.res.y, 1.0), 1.0);
        float2 p = (uv - 0.5) * aspect;

        float dEdge = screenEdgeDist(uv, aspect);

        float2 eps = float2(0.0015, 0.0);
        float2 normalOut = -normalize(float2(
            screenEdgeDist(uv + eps.xy, aspect) - screenEdgeDist(uv - eps.xy, aspect),
            screenEdgeDist(uv + eps.yx, aspect) - screenEdgeDist(uv - eps.yx, aspect)
        ) + 1e-5);

        float theta = atan2(p.y, p.x);
        float mDist = length((uv - u.mouse) * aspect);
        float cursorNear = exp(-mDist * 7.5);

        // True heightfield gradient via finite differences (clean wave interference)
        float2 gradH = float2(0.0);
        float slopeMag = 0.0;
        if (u.summon < 3.4) {
            float dh = 0.002;
            float h0 = waveHeight(p, u.summon);
            float hx = waveHeight(p + float2(dh, 0.0), u.summon);
            float hy = waveHeight(p + float2(0.0, dh), u.summon);
            gradH = float2(hx - h0, hy - h0) / dh;
            slopeMag = length(gradH);
        }
        float waveMask = smoothstep(0.012, 0.18, slopeMag);

        // 04: Calm Tidal — appears only as the waves arrive and settle into the screen edge
        float edgeReveal = smoothstep(1.15, 2.10, u.summon);
        float swell  = 0.5 + 0.5 * sin(theta * 2.0 - u.time * 0.85);
        float swell2 = 0.5 + 0.5 * sin(theta * 3.0 + u.time * 0.45);
        float thickness = (0.009 + swell * 0.0045 + swell2 * 0.0015 + cursorNear * 0.004) * edgeReveal;

        float inFluid = (1.0 - smoothstep(0.0, max(thickness, 0.0001), dEdge)) * edgeReveal;
        float crest   = exp(-pow((dEdge - thickness) * 440.0, 2.0)) * edgeReveal;

        float alpha = clamp(inFluid * 1.15 + crest * 0.95 + waveMask * 0.95, 0.0, 1.0);
        if (alpha < 0.003) {
            return float4(0.0);
        }

        // Snell's-law small-angle refraction along -grad(eta)
        float2 refr = -normalOut * inFluid * (0.012 + swell * 0.008)
                    - gradH * 0.036;
        float2 dispDir = (slopeMag > 0.005) ? normalize(gradH) : normalOut;
        float chroma = inFluid * 0.0025 + slopeMag * 0.009;

        float2 uvR = clamp(uv + refr + dispDir * chroma, 0.001, 0.999);
        float2 uvG = clamp(uv + refr, 0.001, 0.999);
        float2 uvB = clamp(uv + refr - dispDir * chroma, 0.001, 0.999);

        float3 col = float3(
            tex.sample(s, uvR).r,
            tex.sample(s, uvG).g,
            tex.sample(s, uvB).b
        );

        // Directional specular highlight on the liquid surface normal
        float3 waveN = normalize(float3(-gradH * 2.2, 1.0));
        float3 lightDir = normalize(float3(0.25, -0.45, 0.85));
        float waveSpec = pow(max(0.0, dot(waveN, lightDir)), 18.0) * waveMask * 0.22;

        col = mix(col, col * float3(0.97, 1.02, 1.06) + float3(0.025, 0.04, 0.06), inFluid * 0.48);
        col += float3(0.84, 0.94, 1.0) * crest * (0.40 + 0.45 * swell + 0.40 * cursorNear);
        col += float3(0.60, 0.84, 1.0) * inFluid * (0.10 + 0.10 * swell);
        col += float3(0.82, 0.93, 1.0) * waveSpec;

        return float4(col, alpha);
    }
    """

    init(frame: NSRect, frozenImage: CGImage) {
        self.device = MTLCreateSystemDefaultDevice()
        self.commandQueue = device?.makeCommandQueue()
        super.init(frame: frame)
        self.wantsLayer = true
        setupMetal(with: frozenImage)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func makeBackingLayer() -> CALayer {
        let ml = CAMetalLayer()
        ml.device = device
        ml.pixelFormat = .bgra8Unorm
        ml.framebufferOnly = true
        ml.maximumDrawableCount = 2
        ml.isOpaque = false
        ml.backgroundColor = NSColor.clear.cgColor
        return ml
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil // Pass all clicks, text selection, and drag-capture straight through
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil {
            updateDrawableSize()
            startRenderLoop(fps: 60.0)
        } else {
            stopRenderLoop()
            texture = nil
            pipelineState = nil
            if let ml = layer as? CAMetalLayer {
                ml.drawableSize = CGSize(width: 1, height: 1)
            }
        }
    }

    override func layout() {
        super.layout()
        updateDrawableSize()
    }

    deinit {
        stopRenderLoop()
    }

    private func updateDrawableSize() {
        guard let ml = layer as? CAMetalLayer else { return }
        // 1.0x scale is visually identical for soft fluid refraction & cuts swapchain IOSurface by 75%
        ml.contentsScale = 1.0
        ml.drawableSize = CGSize(width: max(1, bounds.width), height: max(1, bounds.height))
    }

    private func setupMetal(with cgImage: CGImage) {
        guard let device = device else { return }
        do {
            let lib = try device.makeLibrary(source: Self.shaderSource, options: nil)
            let desc = MTLRenderPipelineDescriptor()
            desc.vertexFunction = lib.makeFunction(name: "calmTidalVS")
            desc.fragmentFunction = lib.makeFunction(name: "calmTidalFS")
            desc.colorAttachments[0].pixelFormat = .bgra8Unorm
            desc.colorAttachments[0].isBlendingEnabled = true
            desc.colorAttachments[0].rgbBlendOperation = .add
            desc.colorAttachments[0].alphaBlendOperation = .add
            desc.colorAttachments[0].sourceRGBBlendFactor = .sourceAlpha
            desc.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
            desc.colorAttachments[0].sourceAlphaBlendFactor = .one
            desc.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha
            self.pipelineState = try device.makeRenderPipelineState(descriptor: desc)
        } catch {
            return
        }
        self.texture = makeTexture(from: cgImage, device: device)
    }

    private func makeTexture(from cgImage: CGImage, device: MTLDevice) -> MTLTexture? {
        // 0.5x downsample cuts GPU & staging RAM by 75% with identical fluid refraction
        let w = max(2, cgImage.width / 2)
        let h = max(2, cgImage.height / 2)
        let bytesPerRow = w * 4
        var raw = [UInt8](repeating: 0, count: h * bytesPerRow)
        guard let ctx = CGContext(
            data: &raw,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: w, height: h))

        let td = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: w, height: h, mipmapped: false)
        td.usage = [.shaderRead]
        guard let tex = device.makeTexture(descriptor: td) else { return nil }
        tex.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: raw, bytesPerRow: bytesPerRow)
        return tex
    }

    private func startRenderLoop(fps: Double = 60.0) {
        stopRenderLoop()
        let t = Timer(timeInterval: 1.0 / fps, repeats: true) { [weak self] _ in
            self?.renderFrame()
        }
        RunLoop.main.add(t, forMode: .common)
        self.timer = t
        renderFrame()
    }

    private func stopRenderLoop() {
        timer?.invalidate()
        timer = nil
    }

    private func renderFrame() {
        guard let ml = layer as? CAMetalLayer,
              let drawable = ml.nextDrawable(),
              let pipeline = pipelineState,
              let queue = commandQueue,
              let tex = texture,
              let cmdBuf = queue.makeCommandBuffer() else { return }

        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = drawable.texture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)

        guard let enc = cmdBuf.makeRenderCommandEncoder(descriptor: pass) else { return }
        enc.setRenderPipelineState(pipeline)
        enc.setFragmentTexture(tex, index: 0)

        let elapsed = Float(CACurrentMediaTime() - startTime)
        if !steppedDownFPS && elapsed > 3.5 {
            steppedDownFPS = true
            startRenderLoop(fps: 24.0)
        }
        var mouseUV = SIMD2<Float>(0.5, 0.5)
        if let win = window {
            let loc = win.convertPoint(fromScreen: NSEvent.mouseLocation)
            let p = convert(loc, from: nil)
            let nx = Float(max(0, min(1, p.x / max(1, bounds.width))))
            let ny = Float(max(0, min(1, 1.0 - p.y / max(1, bounds.height))))
            mouseUV = SIMD2<Float>(nx, ny)
        }

        var uniforms = Uniforms(
            res: SIMD2<Float>(Float(ml.drawableSize.width), Float(ml.drawableSize.height)),
            time: elapsed,
            summon: elapsed,
            mouse: mouseUV
        )
        enc.setFragmentBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 0)
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6)
        enc.endEncoding()

        cmdBuf.present(drawable)
        cmdBuf.commit()
    }
}
