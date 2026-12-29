import Cocoa
import QuartzCore

final class GreyboardLiquidGlassRimView: NSView {
    private let bevelLayer = CAShapeLayer()
    private let glintLayer = CAGradientLayer()
    private let glintMask = CAShapeLayer()
    private var trackingArea: NSTrackingArea?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        guard let root = layer else { return }

        bevelLayer.fillColor = nil
        bevelLayer.strokeColor = NSColor(white: 1.0, alpha: 0.45).cgColor
        bevelLayer.lineWidth = 1.0
        root.addSublayer(bevelLayer)

        glintLayer.type = .radial
        glintLayer.colors = [
            NSColor(white: 1.0, alpha: 0.90).cgColor,
            NSColor(white: 1.0, alpha: 0.0).cgColor
        ]
        glintLayer.startPoint = CGPoint(x: 0.5, y: 0.5)
        glintLayer.endPoint = CGPoint(x: 0.85, y: 0.85)
        glintLayer.opacity = 0.0
        glintLayer.mask = glintMask

        glintMask.fillColor = nil
        glintMask.strokeColor = NSColor.white.cgColor
        glintMask.lineWidth = 2.0
        root.addSublayer(glintLayer)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil // Pass all clicks/drags straight through to Greyboard controls
    }

    override func layout() {
        super.layout()
        let path = CGPath(
            roundedRect: bounds.insetBy(dx: 0.75, dy: 0.75),
            cornerWidth: 16,
            cornerHeight: 16,
            transform: nil
        )
        bevelLayer.path = path
        glintMask.frame = bounds
        glintMask.path = path
        glintLayer.frame = bounds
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
        glintLayer.endPoint = CGPoint(x: nx + 0.32, y: ny + 0.32)
        CATransaction.commit()
    }
}
