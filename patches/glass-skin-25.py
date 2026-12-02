NAME = "glass-skin-25"

OLD_SCROLL_CLAMP = r'''        scroll.contentView.postsBoundsChangedNotifications = true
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

NEW_SCROLL_CLAMP = r'''        scroll.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(
            forName: NSView.boundsDidChangeNotification,
            object: scroll.contentView,
            queue: .main
        ) { [weak clipView = scroll.contentView] _ in
            guard let cv = clipView else { return }
            if cv.bounds.origin.x < 0 {
                var fixed = cv.bounds
                fixed.origin.x = 0
                cv.bounds = fixed
            }
        }'''

OLD_MULTI_AND_LASSO = r'''        // Multi-select floating action bar (Paste / Clear)
        let multiBar = NSView(frame: NSRect(x: 14, y: 12, width: width - 28, height: 34))
        multiBar.identifier = NSUserInterfaceItemIdentifier("GreyboardMultiBar")
        multiBar.wantsLayer = true
        multiBar.layer?.cornerRadius = 9
        multiBar.layer?.backgroundColor = NSColor(calibratedWhite: 0.08, alpha: 0.94).cgColor
        multiBar.layer?.borderWidth = 0.75
        multiBar.layer?.borderColor = NSColor.white.withAlphaComponent(0.24).cgColor
        multiBar.isHidden = true

        let pasteSelBtn = makeButton(title: "Paste All", action: #selector(greyboardPasteSelectedItems))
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

NEW_MULTI_AND_LASSO = r'''        // Top-bar Paste All button beside Clear All (visible only when 2+ items are selected)
        let pasteAllTopBtn = makeButton(title: "Paste All", action: #selector(greyboardPasteSelectedItems))
        pasteAllTopBtn.frame = NSRect(x: width - 170, y: height - 94, width: 84, height: 23)
        greyboardStyleGlassButton(pasteAllTopBtn)
        pasteAllTopBtn.isHidden = true
        surfaceHost.addSubview(pasteAllTopBtn)

        NotificationCenter.default.addObserver(
            forName: NSTableView.selectionDidChangeNotification,
            object: tableView,
            queue: .main
        ) { [weak self, weak pasteAllTopBtn] _ in
            guard let self = self else { return }
            let selected = self.tableView.selectedRowIndexes
            let count = selected.count
            pasteAllTopBtn?.isHidden = (count < 2)
            if count >= 2 {
                pasteAllTopBtn?.title = "Paste All (\(count))"
            }
            self.tableView.enumerateAvailableRowViews { rowView, _ in
                for col in 0..<rowView.numberOfColumns {
                    if let cell = rowView.view(atColumn: col) as? NSTableCellView {
                        for sub in cell.subviews {
                            if let card = sub as? GreyboardImageCardView {
                                card.setSelectedState(selected.contains(card.targetRow))
                            }
                        }
                    }
                }
            }
        }'''

OLD_SHIFT_MONITOR = r'''        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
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

NEW_SHIFT_MONITOR = r'''        var shiftAnchor: Int? = nil
        var shiftCursor: Int? = nil
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self = self,
                  self.window?.isVisible == true,
                  self.filteredEntries.count > 0 else {
                return event
            }
            let delta: Int
            switch event.keyCode {
            case 125: delta = 1   // Down Arrow
            case 126: delta = -1  // Up Arrow
            case 124: delta = 1   // Right Arrow
            case 123: delta = -1  // Left Arrow
            default:
                return event
            }
            if !event.modifierFlags.contains(.shift) {
                shiftAnchor = nil
                shiftCursor = nil
                return event
            }
            if shiftAnchor == nil || self.tableView.selectedRowIndexes.count <= 1 {
                let base = self.tableView.selectedRow >= 0 ? self.tableView.selectedRow : 0
                shiftAnchor = base
                shiftCursor = base
            }
            let anchor = shiftAnchor ?? 0
            let nextRow = max(0, min(self.filteredEntries.count - 1, (shiftCursor ?? anchor) + delta))
            shiftCursor = nextRow
            let lo = min(anchor, nextRow)
            let hi = max(anchor, nextRow)
            self.tableView.selectRowIndexes(IndexSet(integersIn: lo...hi), byExtendingSelection: false)
            self.tableView.scrollRowToVisible(nextRow)
            return nil
        }'''

EDITS = [
    ("allow horizontal scroll to pan content left while blocking empty leftward overscroll", OLD_SCROLL_CLAMP, NEW_SCROLL_CLAMP),
    ("remove bottom multi-select bar and lasso, place Paste All beside Clear All at top", OLD_MULTI_AND_LASSO, NEW_MULTI_AND_LASSO),
    ("fix Shift+Arrow multi-select with anchor/cursor tracking and no reloadData reset", OLD_SHIFT_MONITOR, NEW_SHIFT_MONITOR),
]
