NAME = "glass-skin-23"

OLD_PASTE_AND_HIDE = r'''    private static var greyboardStayPinned = false
    private weak var greyboardStayButtonRef: NSButton?

    private func greyboardIsStayActive() -> Bool {
        return Self.greyboardStayPinned || NSEvent.modifierFlags.contains(.capsLock)
    }

    private func greyboardSyncStayButton() {
        let active = greyboardIsStayActive()
        if let btn = greyboardStayButtonRef {
            btn.title = active ? "Stay ●" : "Stay"
            btn.layer?.backgroundColor = (
                active
                ? NSColor.white.withAlphaComponent(0.24)
                : NSColor(calibratedWhite: 0.07, alpha: 0.85)
            ).cgColor
            btn.layer?.borderColor = (
                active
                ? NSColor.white.withAlphaComponent(0.65)
                : NSColor.white.withAlphaComponent(0.18)
            ).cgColor
        }
    }

    @objc private func greyboardToggleStay(_ sender: NSButton) {
        Self.greyboardStayPinned.toggle()
        greyboardSyncStayButton()
    }'''

NEW_PASTE_AND_HIDE = r'''    private static var greyboardStayPinned = false
    private weak var greyboardStayButtonRef: NSButton?
    private var greyboardAllowForceHide = false

    private func greyboardIsStayActive() -> Bool {
        return Self.greyboardStayPinned || NSEvent.modifierFlags.contains(.capsLock)
    }

    private func greyboardSyncStayButton() {
        let active = greyboardIsStayActive()
        if let btn = greyboardStayButtonRef {
            btn.title = active ? "Stay ●" : "Stay"
            btn.layer?.backgroundColor = (
                active
                ? NSColor.white.withAlphaComponent(0.26)
                : NSColor(calibratedWhite: 0.10, alpha: 0.95)
            ).cgColor
            btn.layer?.borderColor = (
                active
                ? NSColor.white.withAlphaComponent(0.75)
                : NSColor.white.withAlphaComponent(0.24)
            ).cgColor
        }
    }

    @objc private func greyboardToggleStay(_ sender: NSButton) {
        Self.greyboardStayPinned.toggle()
        greyboardSyncStayButton()
        if !greyboardIsStayActive(), let w = window, !w.isKeyWindow {
            greyboardAllowForceHide = true
            w.orderOut(nil)
            greyboardAllowForceHide = false
        }
    }'''

OLD_HIDE_FN = r'''    func hideClipboardPopover() {

        window?.orderOut(nil)
    }'''

NEW_HIDE_FN = r'''    func hideClipboardPopover() {
        if greyboardIsStayActive() && !greyboardAllowForceHide {
            return
        }
        window?.orderOut(nil)
    }'''

OLD_LATCH_END = r'''    // Sculpted clamp plate
    let bodyPath = CGMutablePath()
    bodyPath.move(to: CGPoint(x: 20, y: 20))
    bodyPath.addQuadCurve(to: CGPoint(x: 24, y: 24), control: CGPoint(x: 20, y: 24))
    bodyPath.addLine(to: CGPoint(x: 108, y: 24))'''

NEW_LATCH_END = r'''    // Solid dark carbon backing plate so latch reads cleanly on white and dark surfaces
    let plateBack = CAShapeLayer()
    let plateRect = NSRect(x: 18, y: 4, width: 96, height: 22)
    plateBack.path = CGPath(roundedRect: plateRect, cornerWidth: 6, cornerHeight: 6, transform: nil)
    plateBack.fillColor = NSColor(calibratedWhite: 0.08, alpha: 0.96).cgColor
    plateBack.strokeColor = NSColor.white.withAlphaComponent(0.28).cgColor
    plateBack.lineWidth = 1.0
    latch.layer?.addSublayer(plateBack)

    // Sculpted clamp plate
    let bodyPath = CGMutablePath()
    bodyPath.move(to: CGPoint(x: 20, y: 20))
    bodyPath.addQuadCurve(to: CGPoint(x: 24, y: 24), control: CGPoint(x: 20, y: 24))
    bodyPath.addLine(to: CGPoint(x: 108, y: 24))'''

OLD_SCROLL_ADD = r'''        scroll.documentView =
            tableView

        surfaceHost.addSubview(scroll)'''

NEW_SCROLL_ADD = r'''        scroll.documentView =
            tableView

        surfaceHost.addSubview(scroll)

        scroll.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(
            forName: NSView.boundsDidChangeNotification,
            object: scroll.contentView,
            queue: .main
        ) { [weak self, weak clipView = scroll.contentView, weak tv = tableView] _ in
            guard let self = self, let cv = clipView, let table = tv else { return }
            let clipBounds = cv.bounds
            if clipBounds.origin.x < 0 {
                var fixed = clipBounds
                fixed.origin.x = 0
                cv.bounds = fixed
            }
            let panX = max(0, cv.bounds.origin.x)
            let iconId = NSUserInterfaceItemIdentifier("GreyboardTileIcon")
            for rowIdx in 0..<table.numberOfRows {
                if let rowView = table.rowView(atRow: rowIdx, makeIfNecessary: false) {
                    for cellIdx in 0..<rowView.numberOfColumns {
                        if let cell = rowView.view(atColumn: cellIdx) as? NSTableCellView {
                            for sub in cell.subviews where sub.identifier == iconId {
                                var f = sub.frame
                                f.origin.x = 4 + panX
                                sub.frame = f
                            }
                        }
                    }
                }
            }
        }'''

EDITS = [
    ("extend Stay helpers with force-hide flag and high-contrast button state", OLD_PASTE_AND_HIDE, NEW_PASTE_AND_HIDE),
    ("respect Stay mode in hideClipboardPopover", OLD_HIDE_FN, NEW_HIDE_FN),
    ("add solid carbon plate behind top latch for high contrast on light/dark backgrounds", OLD_LATCH_END, NEW_LATCH_END),
    ("prevent leftward overscroll and keep left icons anchored during horizontal pan", OLD_SCROLL_ADD, NEW_SCROLL_ADD),
]
