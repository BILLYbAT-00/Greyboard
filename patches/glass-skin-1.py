NAME = "glass-skin-1"

GLASS_HELPER = r'''
private func greyboardMakeGlassLatch(frame: NSRect) -> NSView {
    let latch = NSView(frame: frame)
    latch.wantsLayer = true
    latch.layer?.shadowColor = NSColor.black.cgColor
    latch.layer?.shadowOpacity = 0.42
    latch.layer?.shadowRadius = 6
    latch.layer?.shadowOffset = CGSize(width: 0, height: -3)

    // Top bail (bottom-up NSView coordinates: y=0 is bottom, y=36 is top)
    let bail = CAShapeLayer()
    let bailPath = CGMutablePath()
    bailPath.move(to: CGPoint(x: 47, y: 20))
    bailPath.addLine(to: CGPoint(x: 47, y: 26))
    bailPath.addArc(tangent1End: CGPoint(x: 47, y: 34), tangent2End: CGPoint(x: 57, y: 34), radius: 8)
    bailPath.addLine(to: CGPoint(x: 75, y: 34))
    bailPath.addArc(tangent1End: CGPoint(x: 85, y: 34), tangent2End: CGPoint(x: 85, y: 26), radius: 8)
    bailPath.addLine(to: CGPoint(x: 85, y: 20))
    bail.path = bailPath
    bail.fillColor = NSColor.clear.cgColor
    bail.strokeColor = NSColor(calibratedWhite: 0.86, alpha: 0.85).cgColor
    bail.lineWidth = 3.0
    bail.lineCap = .round
    latch.layer?.addSublayer(bail)

    // Sculpted clamp plate
    let bodyPath = CGMutablePath()
    bodyPath.move(to: CGPoint(x: 20, y: 20))
    bodyPath.addQuadCurve(to: CGPoint(x: 24, y: 24), control: CGPoint(x: 20, y: 24))
    bodyPath.addLine(to: CGPoint(x: 108, y: 24))
    bodyPath.addQuadCurve(to: CGPoint(x: 112, y: 20), control: CGPoint(x: 112, y: 24))
    bodyPath.addLine(to: CGPoint(x: 124, y: 6))
    bodyPath.addQuadCurve(to: CGPoint(x: 121.8, y: 3), control: CGPoint(x: 125.2, y: 4))
    bodyPath.addLine(to: CGPoint(x: 10.2, y: 3))
    bodyPath.addQuadCurve(to: CGPoint(x: 8, y: 6), control: CGPoint(x: 6.8, y: 4))
    bodyPath.closeSubpath()

    let grad = CAGradientLayer()
    grad.frame = latch.bounds
    grad.colors = [
        NSColor(calibratedWhite: 0.90, alpha: 0.84).cgColor,
        NSColor(calibratedWhite: 0.72, alpha: 0.70).cgColor,
        NSColor(calibratedWhite: 0.54, alpha: 0.64).cgColor,
        NSColor(calibratedWhite: 0.82, alpha: 0.80).cgColor
    ]
    let mask = CAShapeLayer()
    mask.path = bodyPath
    grad.mask = mask
    latch.layer?.addSublayer(grad)

    let stroke = CAShapeLayer()
    stroke.path = bodyPath
    stroke.fillColor = NSColor.clear.cgColor
    stroke.strokeColor = NSColor.white.withAlphaComponent(0.30).cgColor
    stroke.lineWidth = 0.8
    latch.layer?.addSublayer(stroke)

    let hinge = CAShapeLayer()
    hinge.path = CGPath(roundedRect: CGRect(x: 22, y: 14.5, width: 88, height: 3.0), cornerWidth: 1.5, cornerHeight: 1.5, transform: nil)
    hinge.fillColor = NSColor.black.withAlphaComponent(0.32).cgColor
    latch.layer?.addSublayer(hinge)

    for rx in [30.0, 102.0] {
        let rivet = CAShapeLayer()
        rivet.path = CGPath(ellipseIn: CGRect(x: rx - 2.0, y: 9.0 - 2.0, width: 4.0, height: 4.0), transform: nil)
        rivet.fillColor = NSColor.white.withAlphaComponent(0.88).cgColor
        latch.layer?.addSublayer(rivet)
    }

    return latch
}

private func greyboardStyleTileCell(_ cell: NSTableCellView, isPinned: Bool) {
    cell.wantsLayer = true
    cell.layer?.cornerRadius = 10
    cell.layer?.borderWidth = 0.5
    cell.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.14).cgColor
    cell.layer?.borderColor = (
        isPinned
        ? NSColor.white.withAlphaComponent(0.22)
        : NSColor.white.withAlphaComponent(0.10)
    ).cgColor
}
'''

BUILD_OLD = '''        let background =
            NSVisualEffectView(
                frame:
                    NSRect(
                        x: 0,
                        y: 0,
                        width: width,
                        height: height
                    )
            )

        background.material = .hudWindow
        background.blendingMode = .behindWindow
        background.state = .active

        background.wantsLayer = true
        background.layer?.cornerRadius = 13
        background.layer?.masksToBounds = true

        window.contentView = background'''

BUILD_NEW = '''        let surfaceHost = NSView(frame: NSRect(x: 0, y: 0, width: width, height: height))
        surfaceHost.wantsLayer = true
        surfaceHost.layer?.cornerRadius = 16
        surfaceHost.layer?.masksToBounds = true
        surfaceHost.layer?.borderWidth = 0.5
        surfaceHost.layer?.borderColor = NSColor.white.withAlphaComponent(0.22).cgColor

        let background =
            NSVisualEffectView(
                frame:
                    NSRect(
                        x: 0,
                        y: 0,
                        width: width,
                        height: height
                    )
            )

        background.appearance = NSAppearance(named: .darkAqua)
        background.material = .hudWindow
        background.blendingMode = .behindWindow
        background.state = .active
        background.alphaValue = 0.72
        background.wantsLayer = true
        background.layer?.cornerRadius = 16
        background.layer?.masksToBounds = true

        let glassTint = NSView(frame: NSRect(x: 0, y: 0, width: width, height: height))
        glassTint.wantsLayer = true
        glassTint.layer?.backgroundColor = NSColor(calibratedRed: 0.05, green: 0.06, blue: 0.08, alpha: 0.16).cgColor

        surfaceHost.addSubview(background)
        surfaceHost.addSubview(glassTint)

        if #available(macOS 26.0, *) {
            let nativeGlass = NSGlassEffectView(frame: NSRect(x: 0, y: 0, width: width, height: height))
            nativeGlass.style = .clear
            nativeGlass.cornerRadius = 16
            nativeGlass.tintColor = NSColor.black.withAlphaComponent(0.16)
            nativeGlass.contentView = glassTint
            surfaceHost.addSubview(nativeGlass)
        }

        let topLatch = greyboardMakeGlassLatch(frame: NSRect(x: (width - 132) / 2, y: height - 30, width: 132, height: 36))
        surfaceHost.addSubview(topLatch)

        window.contentView = surfaceHost'''

CELL_END_OLD = '''            pin.textColor =
                .secondaryLabelColor

            cell.addSubview(pin)
        }'''

CELL_END_NEW = CELL_END_OLD + '''

        greyboardStyleTileCell(cell, isPinned: entry.history.pinned)'''

EDITS = [
    ("glass helper functions", "    func buildUI() {\n", GLASS_HELPER + "\n    func buildUI() {\n"),
    ("frosted glass and latch in buildUI", BUILD_OLD, BUILD_NEW),
    ("subtle elevated tile styling on cells", CELL_END_OLD, CELL_END_NEW),
]
