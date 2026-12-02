NAME = "glass-skin-22"

OLD_ROW_VIEW = r'''private final class GreyboardCleanRowView: NSTableRowView {
    override func drawSelection(in dirtyRect: NSRect) {
        // Handled per-card with independent selection states instead of a full-row blue bar
    }

    override var isEmphasized: Bool {
        get { false }
        set {}
    }
}'''

NEW_ROW_VIEW = r'''private final class GreyboardCleanRowView: NSTableRowView {
    override func drawSelection(in dirtyRect: NSRect) {
        guard isSelected else { return }
        let rect = bounds.insetBy(dx: 3, dy: 2)
        let path = NSBezierPath(roundedRect: rect, xRadius: 10, yRadius: 10)
        NSColor.white.withAlphaComponent(0.14).setFill()
        path.fill()
        NSColor.white.withAlphaComponent(0.32).setStroke()
        path.lineWidth = 1.0
        path.stroke()
    }

    override var isEmphasized: Bool {
        get { false }
        set {}
    }
}

private final class GreyboardLassoOverlayView: NSView {
    var lassoRect: NSRect? {
        didSet { needsDisplay = true }
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        return nil
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard let r = lassoRect, r.width > 1 || r.height > 1 else { return }
        let path = NSBezierPath(roundedRect: r, xRadius: 5, yRadius: 5)
        NSColor.white.withAlphaComponent(0.14).setFill()
        path.fill()
        NSColor.white.withAlphaComponent(0.45).setStroke()
        path.lineWidth = 1.0
        path.stroke()
    }
}'''

OLD_PASTE_FN = r'''    func pasteIntoPreviousApplication() {'''

NEW_PASTE_FN = r'''    private static var greyboardStayPinned = false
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
    }

    func pasteIntoPreviousApplication() {'''

OLD_TABS_BLOCK = r'''        let clear =
            makeButton(
                title: "Clear All",
                action: #selector(clearAll)
            )

        clear.frame =
            NSRect(
                x: width - 82,
                y: height - 94,
                width: 68,
                height: 23
            )

        greyboardStyleGlassButton(clear)
        surfaceHost.addSubview(clear)'''

NEW_TABS_BLOCK = r'''        let stayBtn =
            makeButton(
                title: "Stay",
                action: #selector(greyboardToggleStay(_:))
            )
        stayBtn.identifier = NSUserInterfaceItemIdentifier("GreyboardStayBtn")
        stayBtn.frame =
            NSRect(
                x: width - 68,
                y: height - 30,
                width: 54,
                height: 20
            )
        greyboardStyleGlassButton(stayBtn)
        surfaceHost.addSubview(stayBtn)
        greyboardStayButtonRef = stayBtn
        greyboardSyncStayButton()

        NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            self?.greyboardSyncStayButton()
            return event
        }
        NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] _ in
            DispatchQueue.main.async {
                self?.greyboardSyncStayButton()
            }
        }

        let clear =
            makeButton(
                title: "Clear All",
                action: #selector(clearAll)
            )

        clear.frame =
            NSRect(
                x: width - 82,
                y: height - 94,
                width: 68,
                height: 23
            )

        greyboardStyleGlassButton(clear)
        surfaceHost.addSubview(clear)'''

OLD_MULTI_BAR = r'''        let pasteSelBtn = makeButton(title: "Paste Selected", action: #selector(greyboardPasteSelectedItems))
        pasteSelBtn.frame = NSRect(x: 8, y: 5, width: 168, height: 24)
        greyboardStyleGlassButton(pasteSelBtn)
        multiBar.addSubview(pasteSelBtn)

        let clearSelBtn = makeButton(title: "Clear Selected", action: #selector(greyboardClearSelectedItems))
        clearSelBtn.frame = NSRect(x: width - 28 - 176, y: 5, width: 168, height: 24)
        greyboardStyleGlassButton(clearSelBtn)
        multiBar.addSubview(clearSelBtn)

        surfaceHost.addSubview(multiBar)

        NotificationCenter.default.addObserver(
            forName: NSTableView.selectionDidChangeNotification,
            object: tableView,
            queue: .main
        ) { [weak self, weak multiBar, weak pasteSelBtn, weak clearSelBtn] _ in
            guard let self = self else { return }
            let count = self.tableView.selectedRowIndexes.count
            multiBar?.isHidden = (count < 2)
            if count >= 2 {
                pasteSelBtn?.title = "Paste (\(count))"
                clearSelBtn?.title = "Clear (\(count))"
            }
        }'''

NEW_MULTI_BAR = r'''        let pasteSelBtn = makeButton(title: "Paste All", action: #selector(greyboardPasteSelectedItems))
        pasteSelBtn.frame = NSRect(x: 8, y: 5, width: 168, height: 24)
        greyboardStyleGlassButton(pasteSelBtn)
        multiBar.addSubview(pasteSelBtn)

        let clearSelBtn = makeButton(title: "Clear Selected", action: #selector(greyboardClearSelectedItems))
        clearSelBtn.frame = NSRect(x: width - 28 - 176, y: 5, width: 168, height: 24)
        greyboardStyleGlassButton(clearSelBtn)
        multiBar.addSubview(clearSelBtn)

        surfaceHost.addSubview(multiBar)

        let lassoOverlay = GreyboardLassoOverlayView(frame: scroll.bounds)
        lassoOverlay.autoresizingMask = [.width, .height]
        scroll.addSubview(lassoOverlay, positioned: .above, relativeTo: nil)

        var lassoStartInDoc: NSPoint? = nil
        NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]) { [weak self, weak lassoOverlay] event in
            guard let self = self,
                  let docView = self.tableView,
                  let overlay = lassoOverlay,
                  event.window == self.window else {
                return event
            }
            let ptInDoc = docView.convert(event.locationInWindow, from: nil)
            if event.type == .leftMouseDown {
                if event.modifierFlags.contains(.shift) || event.modifierFlags.contains(.command) {
                    lassoStartInDoc = ptInDoc
                    overlay.lassoRect = overlay.convert(NSRect(origin: ptInDoc, size: .zero), from: docView)
                } else {
                    lassoStartInDoc = nil
                    overlay.lassoRect = nil
                }
            } else if event.type == .leftMouseDragged, let start = lassoStartInDoc {
                let box = NSRect(
                    x: min(start.x, ptInDoc.x),
                    y: min(start.y, ptInDoc.y),
                    width: abs(ptInDoc.x - start.x),
                    height: abs(ptInDoc.y - start.y)
                )
                overlay.lassoRect = overlay.convert(box, from: docView)
                var hitRows = IndexSet()
                for r in 0..<self.filteredEntries.count {
                    let rowRect = docView.rect(ofRow: r)
                    if rowRect.intersects(box) {
                        hitRows.insert(r)
                    }
                }
                self.tableView.selectRowIndexes(hitRows, byExtendingSelection: false)
                self.tableView.reloadData()
            } else if event.type == .leftMouseUp {
                lassoStartInDoc = nil
                overlay.lassoRect = nil
            }
            return event
        }

        NotificationCenter.default.addObserver(
            forName: NSTableView.selectionDidChangeNotification,
            object: tableView,
            queue: .main
        ) { [weak self, weak multiBar, weak pasteSelBtn, weak clearSelBtn] _ in
            guard let self = self else { return }
            let count = self.tableView.selectedRowIndexes.count
            multiBar?.isHidden = (count < 2)
            if count >= 2 {
                pasteSelBtn?.title = "Paste All (\(count))"
                clearSelBtn?.title = "Clear (\(count))"
            }
        }'''

OLD_MENU_OPEN = r'''    func menuWillOpen(
        _ menu: NSMenu
    ) {'''

NEW_MENU_OPEN = r'''    func menuWillOpen(
        _ menu: NSMenu
    ) {
        for item in menu.items where item.title.localizedCaseInsensitiveContains("open clipboard") {
            item.isHidden = true
        }
        let selectedCount = tableView.selectedRowIndexes.count
        let pasteAllTitle = "Paste All (\(selectedCount))"
        if selectedCount >= 2 && !menu.items.contains(where: { $0.title.hasPrefix("Paste All") }) {
            let pasteAllItem = NSMenuItem(title: pasteAllTitle, action: #selector(greyboardPasteSelectedItems), keyEquivalent: "")
            pasteAllItem.target = self
            menu.insertItem(pasteAllItem, at: 0)
        }'''

EDITS = [
    ("glass-white row selection and desktop-style drag-lasso overlay", OLD_ROW_VIEW, NEW_ROW_VIEW),
    ("add Stay toggle button and Caps Lock stay-open support", OLD_PASTE_FN, NEW_PASTE_FN),
    ("place Stay button in top-right corner and monitor Caps Lock", OLD_TABS_BLOCK, NEW_TABS_BLOCK),
    ("add drag-lasso selection box and Paste All bar", OLD_MULTI_BAR, NEW_MULTI_BAR),
    ("remove Open Clipboard from context menu and add Paste All for multi-select", OLD_MENU_OPEN, NEW_MENU_OPEN),
]
