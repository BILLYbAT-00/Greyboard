NAME = "glass-skin-24"

OLD_SCROLL_OBSERVER = r'''        scroll.contentView.postsBoundsChangedNotifications = true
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

NEW_SCROLL_OBSERVER = r'''        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = false
        scroll.scrollerStyle = .overlay
        if let vScroller = scroll.verticalScroller {
            vScroller.controlSize = .mini
        }

        scroll.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(
            forName: NSView.boundsDidChangeNotification,
            object: scroll.contentView,
            queue: .main
        ) { [weak clipView = scroll.contentView] _ in
            guard let cv = clipView else { return }
            if cv.bounds.origin.x != 0 {
                var fixed = cv.bounds
                fixed.origin.x = 0
                cv.bounds = fixed
            }
        }'''

OLD_STAY_BLOCK = r'''    private static var greyboardStayPinned = false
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

NEW_STAY_BLOCK = r'''    private static var greyboardStayPinned = false
    private static var greyboardLastCapsLock = NSEvent.modifierFlags.contains(.capsLock)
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

    private func greyboardHandleFlagsChanged(_ flags: NSEvent.ModifierFlags) {
        let capsNow = flags.contains(.capsLock)
        if capsNow != Self.greyboardLastCapsLock {
            Self.greyboardLastCapsLock = capsNow
            if capsNow {
                Self.greyboardStayPinned = true
            } else {
                Self.greyboardStayPinned = false
            }
        }
        greyboardSyncStayButton()
        if !greyboardIsStayActive(), let w = window, w.isVisible, !w.isKeyWindow {
            greyboardAllowForceHide = true
            w.orderOut(nil)
            greyboardAllowForceHide = false
        }
    }

    @objc private func greyboardToggleStay(_ sender: NSButton) {
        Self.greyboardStayPinned.toggle()
        Self.greyboardLastCapsLock = NSEvent.modifierFlags.contains(.capsLock)
        greyboardSyncStayButton()
        if !greyboardIsStayActive(), let w = window, w.isVisible, !w.isKeyWindow {
            greyboardAllowForceHide = true
            w.orderOut(nil)
            greyboardAllowForceHide = false
        }
    }'''

OLD_FLAGS_MONITORS = r'''        NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            self?.greyboardSyncStayButton()
            return event
        }
        NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] _ in
            DispatchQueue.main.async {
                self?.greyboardSyncStayButton()
            }
        }'''

NEW_FLAGS_MONITORS = r'''        greyboardSyncStayButton()

        NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            self?.greyboardHandleFlagsChanged(event.modifierFlags)
            return event
        }
        NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            let flags = event.modifierFlags
            DispatchQueue.main.async {
                self?.greyboardHandleFlagsChanged(flags)
            }
        }

        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self = self,
                  event.window == self.window,
                  event.modifierFlags.contains(.shift),
                  self.filteredEntries.count > 0 else {
                return event
            }
            let delta: Int
            switch event.keyCode {
            case 125: delta = 1   // Down Arrow
            case 126: delta = -1  // Up Arrow
            case 124: delta = 1   // Right Arrow
            case 123: delta = -1  // Left Arrow
            default: return event
            }
            let current = self.tableView.selectedRow >= 0 ? self.tableView.selectedRow : 0
            let nextRow = max(0, min(self.filteredEntries.count - 1, current + delta))
            let lo = min(current, nextRow)
            let hi = max(current, nextRow)
            var updated = self.tableView.selectedRowIndexes
            updated.formUnion(IndexSet(integersIn: lo...hi))
            self.tableView.selectRowIndexes(updated, byExtendingSelection: false)
            self.tableView.scrollRowToVisible(nextRow)
            self.tableView.reloadData()
            return nil
        }'''

OLD_CARD_CLASS = r'''private final class GreyboardImageCardView: NSView {
    let orderPill = NSView(frame: .zero)
    private var isPinnedCard = false
    private var isSelectedCard = false
    var targetRow: Int = -1
    var onSelect: ((Int, NSEvent) -> Void)?
    var onDoubleClick: ((Int) -> Void)?'''

NEW_CARD_CLASS = r'''private final class GreyboardImageCardView: NSView, NSDraggingSource {
    let orderPill = NSView(frame: .zero)
    private var isPinnedCard = false
    private var isSelectedCard = false
    private var dragStartPt: NSPoint? = nil
    private var didStartExternalDrag = false
    var targetRow: Int = -1
    var onSelect: ((Int, NSEvent) -> Void)?
    var onDoubleClick: ((Int) -> Void)?
    var onBeginExternalDrag: ((Int, NSEvent, NSView) -> Bool)?

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        return context == .outsideApplication ? [.copy, .generic] : [.move, .copy]
    }'''

OLD_CARD_MOUSEDOWN = r'''    override func mouseDown(with event: NSEvent) {
        if event.clickCount >= 2 {
            onDoubleClick?(targetRow)
        } else {
            onSelect?(targetRow, event)
        }
    }'''

NEW_CARD_MOUSEDOWN = r'''    override func mouseDown(with event: NSEvent) {
        dragStartPt = convert(event.locationInWindow, from: nil)
        didStartExternalDrag = false
        if event.clickCount >= 2 {
            onDoubleClick?(targetRow)
        } else {
            onSelect?(targetRow, event)
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard !didStartExternalDrag, let start = dragStartPt else { return }
        let cur = convert(event.locationInWindow, from: nil)
        let dist = hypot(cur.x - start.x, cur.y - start.y)
        if dist >= 4.0 {
            didStartExternalDrag = true
            _ = onBeginExternalDrag?(targetRow, event, self)
        }
    }'''

OLD_CARD_WIRE = r'''                card.targetRow = targetRow
                card.onSelect = { [weak self] r, ev in
                    self?.greyboardHandleSquareSelect(row: r, event: ev)
                }
                card.onDoubleClick = { [weak self] r in
                    self?.greyboardHandleSquareDoubleClick(row: r)
                }'''

NEW_CARD_WIRE = r'''                card.targetRow = targetRow
                card.onSelect = { [weak self] r, ev in
                    self?.greyboardHandleSquareSelect(row: r, event: ev)
                }
                card.onDoubleClick = { [weak self] r in
                    self?.greyboardHandleSquareDoubleClick(row: r)
                }
                card.onBeginExternalDrag = { [weak self] r, ev, srcView in
                    return self?.greyboardBeginExternalDrag(row: r, event: ev, sourceView: srcView) ?? false
                }'''

OLD_PASTE_HOOK = r'''    func pasteIntoPreviousApplication() {'''

NEW_PASTE_HOOK = r'''    private func greyboardWriteTempDropFile(image: NSImage, preferredName: String) -> URL? {
        guard let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let pngData = rep.representation(using: .png, properties: [:]) else {
            return nil
        }
        let clean = preferredName.replacingOccurrences(of: "/", with: "_")
        let filename = clean.lowercased().hasSuffix(".png") ? clean : "\(clean).png"
        let dir = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("GreyboardDrops", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let fileURL = dir.appendingPathComponent(filename)
        do {
            try pngData.write(to: fileURL, options: .atomic)
            return fileURL
        } catch {
            return nil
        }
    }

    func greyboardBeginExternalDrag(row: Int, event: NSEvent, sourceView: NSView) -> Bool {
        guard row >= 0, row < filteredEntries.count else { return false }
        let entry = filteredEntries[row]
        let pbItem = NSPasteboardItem()
        if !entry.preview.isEmpty {
            pbItem.setString(entry.preview, forType: .string)
        }
        if let img = entry.image {
            if let tiff = img.tiffRepresentation {
                pbItem.setData(tiff, forType: .tiff)
            }
            if let tiff = img.tiffRepresentation,
               let rep = NSBitmapImageRep(data: tiff),
               let png = rep.representation(using: .png, properties: [:]) {
                pbItem.setData(png, forType: .png)
            }
            if let url = greyboardWriteTempDropFile(image: img, preferredName: "greyboard-\(row + 1)") {
                pbItem.setString(url.absoluteString, forType: .fileURL)
            }
        }
        guard let dragSource = sourceView as? NSDraggingSource else { return false }
        let dragItem = NSDraggingItem(pasteboardWriter: pbItem)
        let rect = sourceView.bounds
        let snap: NSImage = {
            if let rep = sourceView.bitmapImageRepForCachingDisplay(in: rect) {
                sourceView.cacheDisplay(in: rect, to: rep)
                let img = NSImage(size: rect.size)
                img.addRepresentation(rep)
                return img
            }
            return entry.image ?? NSImage(size: rect.size)
        }()
        dragItem.setDraggingFrame(rect, contents: snap)
        sourceView.beginDraggingSession(with: [dragItem], event: event, source: dragSource)
        return true
    }

    func pasteIntoPreviousApplication() {'''

EDITS = [
    ("thin overlay vertical scroller and prevent leftward scroll origin drift", OLD_SCROLL_OBSERVER, NEW_SCROLL_OBSERVER),
    ("sync Stay button with Caps Lock toggles and manual Stay state", OLD_STAY_BLOCK, NEW_STAY_BLOCK),
    ("handle Caps Lock flagsChanged and Shift+Arrow multi-selection", OLD_FLAGS_MONITORS, NEW_FLAGS_MONITORS),
    ("add NSDraggingSource conformance and drag tracking to square image cards", OLD_CARD_CLASS, NEW_CARD_CLASS),
    ("trigger external drag session when pulling square image card outside", OLD_CARD_MOUSEDOWN, NEW_CARD_MOUSEDOWN),
    ("wire external drag handler on square image cards", OLD_CARD_WIRE, NEW_CARD_WIRE),
    ("provide native pasteboard types and temp PNG file URL for external drop targets", OLD_PASTE_HOOK, NEW_PASTE_HOOK),
]
