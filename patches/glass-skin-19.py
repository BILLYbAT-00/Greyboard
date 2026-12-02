NAME = "glass-skin-19"

OLD_VIEWS = r'''private final class GreyboardHandDragView: NSView {
    override func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(bounds, cursor: .openHand)
    }

    override func mouseDown(with event: NSEvent) {
        NSCursor.closedHand.push()
        window?.performDrag(with: event)
        NSCursor.pop()
    }
}

private final class GreyboardImageCardView: NSView {
    let orderPill = NSView(frame: .zero)
    private var isPinnedCard = false

    func configureLift(orderText: String, isPinned: Bool) {
        self.isPinnedCard = isPinned
        orderPill.translatesAutoresizingMaskIntoConstraints = false
        orderPill.wantsLayer = true
        orderPill.layer?.cornerRadius = 6
        orderPill.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.72).cgColor
        orderPill.layer?.borderWidth = 0.5
        orderPill.layer?.borderColor = NSColor.white.withAlphaComponent(0.28).cgColor
        orderPill.alphaValue = 0.0

        let lbl = NSTextField(labelWithString: orderText)
        lbl.translatesAutoresizingMaskIntoConstraints = false
        lbl.font = NSFont.monospacedSystemFont(ofSize: 9.5, weight: .semibold)
        lbl.textColor = NSColor.white
        orderPill.addSubview(lbl)
        addSubview(orderPill)

        NSLayoutConstraint.activate([
            orderPill.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -7),
            orderPill.topAnchor.constraint(equalTo: topAnchor, constant: 7),
            lbl.leadingAnchor.constraint(equalTo: orderPill.leadingAnchor, constant: 6),
            lbl.trailingAnchor.constraint(equalTo: orderPill.trailingAnchor, constant: -6),
            lbl.topAnchor.constraint(equalTo: orderPill.topAnchor, constant: 2),
            lbl.bottomAnchor.constraint(equalTo: orderPill.bottomAnchor, constant: -2)
        ])
    }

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

    override func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(bounds, cursor: .openHand)
    }

    override func mouseEntered(with event: NSEvent) {
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.14
            orderPill.animator().alphaValue = 1.0
        }
        layer?.borderColor = NSColor.white.withAlphaComponent(0.45).cgColor
        layer?.transform = CATransform3DMakeTranslation(0, 2, 0)
    }

    override func mouseExited(with event: NSEvent) {
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.14
            orderPill.animator().alphaValue = 0.0
        }
        layer?.borderColor = (
            isPinnedCard
            ? NSColor.white.withAlphaComponent(0.36)
            : NSColor.white.withAlphaComponent(0.18)
        ).cgColor
        layer?.transform = CATransform3DIdentity
    }
}'''

NEW_VIEWS = r'''private final class GreyboardImageCardView: NSView {
    let orderPill = NSView(frame: .zero)
    private var isPinnedCard = false
    var targetRow: Int = -1
    var onSelect: ((Int, NSEvent) -> Void)?
    var onDoubleClick: ((Int) -> Void)?

    func configureLift(orderText: String, isPinned: Bool) {
        self.isPinnedCard = isPinned
        orderPill.translatesAutoresizingMaskIntoConstraints = false
        orderPill.wantsLayer = true
        orderPill.layer?.cornerRadius = 6
        orderPill.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.72).cgColor
        orderPill.layer?.borderWidth = 0.5
        orderPill.layer?.borderColor = NSColor.white.withAlphaComponent(0.28).cgColor
        orderPill.alphaValue = 0.0

        let lbl = NSTextField(labelWithString: orderText)
        lbl.translatesAutoresizingMaskIntoConstraints = false
        lbl.font = NSFont.monospacedSystemFont(ofSize: 9.5, weight: .semibold)
        lbl.textColor = NSColor.white
        orderPill.addSubview(lbl)
        addSubview(orderPill)

        NSLayoutConstraint.activate([
            orderPill.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -7),
            orderPill.topAnchor.constraint(equalTo: topAnchor, constant: 7),
            lbl.leadingAnchor.constraint(equalTo: orderPill.leadingAnchor, constant: 6),
            lbl.trailingAnchor.constraint(equalTo: orderPill.trailingAnchor, constant: -6),
            lbl.topAnchor.constraint(equalTo: orderPill.topAnchor, constant: 2),
            lbl.bottomAnchor.constraint(equalTo: orderPill.bottomAnchor, constant: -2)
        ])
    }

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

    override func mouseDown(with event: NSEvent) {
        if event.clickCount >= 2 {
            onDoubleClick?(targetRow)
        } else {
            onSelect?(targetRow, event)
        }
    }

    override func mouseEntered(with event: NSEvent) {
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.14
            orderPill.animator().alphaValue = 1.0
        }
        layer?.borderColor = NSColor.white.withAlphaComponent(0.45).cgColor
        layer?.transform = CATransform3DMakeTranslation(0, 2, 0)
    }

    override func mouseExited(with event: NSEvent) {
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.14
            orderPill.animator().alphaValue = 0.0
        }
        layer?.borderColor = (
            isPinnedCard
            ? NSColor.white.withAlphaComponent(0.36)
            : NSColor.white.withAlphaComponent(0.18)
        ).cgColor
        layer?.transform = CATransform3DIdentity
    }
}'''

OLD_HOST = r'''        let handDragSurface = GreyboardHandDragView(frame: surfaceHost.bounds)
        handDragSurface.autoresizingMask = [.width, .height]
        surfaceHost.addSubview(handDragSurface)
        window.isMovableByWindowBackground = true'''

NEW_HOST = r'''        window.isMovableByWindowBackground = true'''

OLD_HEIGHT = r'''    private func greyboardImageRunOffset(at row: Int) -> Int? {
        guard row >= 0, row < filteredEntries.count, filteredEntries[row].image != nil else { return nil }
        var offset = 0
        var idx = row - 1
        while idx >= 0, filteredEntries[idx].image != nil {
            offset += 1
            idx -= 1
        }
        return offset
    }

    @objc private func greyboardSelectPairedImage(_ sender: NSButton) {
        let targetRow = sender.tag
        guard targetRow >= 0, targetRow < filteredEntries.count else { return }
        tableView.selectRowIndexes(IndexSet(integer: targetRow), byExtendingSelection: false)
        if let action = tableView.action {
            NSApp.sendAction(action, to: tableView.target, from: tableView)
        }
    }

    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
        guard row >= 0 && row < filteredEntries.count else { return 62 }
        if let offset = greyboardImageRunOffset(at: row) {
            return (offset % 2 == 1) ? 0.001 : 168
        }
        return 62
    }'''

NEW_HEIGHT = r'''    private func greyboardIsMediaTile(_ entry: DisplayEntry) -> Bool {
        guard entry.image != nil else { return false }
        let mediaTypes: Set<String> = ["IMAGE", "PNG", "JPG", "JPEG", "MP4"]
        for t in entry.history.primaryTypes {
            if mediaTypes.contains(t.uppercased()) { return true }
        }
        let p = entry.preview.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return p.hasSuffix(".png") || p.hasSuffix(".jpg") || p.hasSuffix(".jpeg") || p.hasSuffix(".mp4")
    }

    private func greyboardImageRunOffset(at row: Int) -> Int? {
        guard row >= 0, row < filteredEntries.count, greyboardIsMediaTile(filteredEntries[row]) else { return nil }
        var offset = 0
        var idx = row - 1
        while idx >= 0, greyboardIsMediaTile(filteredEntries[idx]) {
            offset += 1
            idx -= 1
        }
        return offset
    }

    private func greyboardHandleSquareSelect(row: Int, event: NSEvent) {
        guard row >= 0, row < filteredEntries.count else { return }
        if event.modifierFlags.contains(.command) {
            if tableView.selectedRowIndexes.contains(row) {
                tableView.deselectRow(row)
            } else {
                tableView.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: true)
            }
        } else if event.modifierFlags.contains(.shift), tableView.selectedRow >= 0 {
            let lo = min(tableView.selectedRow, row)
            let hi = max(tableView.selectedRow, row)
            tableView.selectRowIndexes(IndexSet(integersIn: lo...hi), byExtendingSelection: true)
        } else {
            tableView.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        }
    }

    private func greyboardHandleSquareDoubleClick(row: Int) {
        guard row >= 0, row < filteredEntries.count else { return }
        tableView.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        restore(filteredEntries[row].history)
        pasteIntoPreviousApplication()
    }

    @objc private func greyboardPasteSelectedItems() {
        let rows = tableView.selectedRowIndexes.sorted().filter { $0 >= 0 && $0 < filteredEntries.count }
        guard !rows.isEmpty else { return }
        if rows.count == 1 {
            restore(filteredEntries[rows[0]].history)
            pasteIntoPreviousApplication()
            return
        }
        for (i, r) in rows.enumerated() {
            let entry = filteredEntries[r]
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.22) { [weak self] in
                guard let self = self else { return }
                self.restore(entry.history)
                self.pasteIntoPreviousApplication()
            }
        }
    }

    @objc private func greyboardClearSelectedItems() {
        deleteSelected()
    }

    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
        guard row >= 0 && row < filteredEntries.count else { return 62 }
        if let offset = greyboardImageRunOffset(at: row) {
            return (offset % 2 == 1) ? 0.001 : 168
        }
        return 62
    }'''

OLD_TABLE_SETUP = r'''        tableView.allowsMultipleSelection = true
        tableView.allowsEmptySelection = true'''

NEW_TABLE_SETUP = r'''        tableView.allowsMultipleSelection = true
        tableView.allowsEmptySelection = true

        // Multi-select floating action bar (Paste / Clear)
        let multiBar = NSView(frame: NSRect(x: 14, y: 12, width: width - 28, height: 34))
        multiBar.identifier = NSUserInterfaceItemIdentifier("GreyboardMultiBar")
        multiBar.wantsLayer = true
        multiBar.layer?.cornerRadius = 9
        multiBar.layer?.backgroundColor = NSColor(calibratedWhite: 0.08, alpha: 0.94).cgColor
        multiBar.layer?.borderWidth = 0.75
        multiBar.layer?.borderColor = NSColor.white.withAlphaComponent(0.24).cgColor
        multiBar.isHidden = true

        let pasteSelBtn = makeButton(title: "Paste Selected", action: #selector(greyboardPasteSelectedItems))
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
        }

        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self = self,
                  event.modifierFlags.contains(.control),
                  event.charactersIgnoringModifiers?.lowercased() == "v",
                  !self.tableView.selectedRowIndexes.isEmpty else {
                return event
            }
            self.greyboardPasteSelectedItems()
            return nil
        }'''

OLD_IMAGE_BRANCH = r'''        if let image = entry.image {
            if let offset = greyboardImageRunOffset(at: row), offset % 2 == 1 {
                return cell
            }'''

NEW_IMAGE_BRANCH = r'''        if greyboardIsMediaTile(entry), let image = entry.image {
            if let offset = greyboardImageRunOffset(at: row), offset % 2 == 1 {
                return cell
            }'''

OLD_OVERLAY = r'''                let clickOverlay = NSButton(title: "", target: self, action: #selector(greyboardSelectPairedImage(_:)))
                clickOverlay.translatesAutoresizingMaskIntoConstraints = false
                clickOverlay.isBordered = false
                clickOverlay.isTransparent = true
                clickOverlay.tag = targetRow
                card.addSubview(clickOverlay)

                NSLayoutConstraint.activate([
                    thumb.leadingAnchor.constraint(equalTo: card.leadingAnchor),
                    thumb.trailingAnchor.constraint(equalTo: card.trailingAnchor),
                    thumb.topAnchor.constraint(equalTo: card.topAnchor),
                    thumb.bottomAnchor.constraint(equalTo: card.bottomAnchor),

                    tagPill.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 7),
                    tagPill.topAnchor.constraint(equalTo: card.topAnchor, constant: 7),
                    tagLbl.leadingAnchor.constraint(equalTo: tagPill.leadingAnchor, constant: 5),
                    tagLbl.trailingAnchor.constraint(equalTo: tagPill.trailingAnchor, constant: -5),
                    tagLbl.topAnchor.constraint(equalTo: tagPill.topAnchor, constant: 2),
                    tagLbl.bottomAnchor.constraint(equalTo: tagPill.bottomAnchor, constant: -2),

                    bottomPill.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 7),
                    bottomPill.trailingAnchor.constraint(lessThanOrEqualTo: card.trailingAnchor, constant: -7),
                    bottomPill.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -7),
                    bottomLbl.leadingAnchor.constraint(equalTo: bottomPill.leadingAnchor, constant: 6),
                    bottomLbl.trailingAnchor.constraint(equalTo: bottomPill.trailingAnchor, constant: -6),
                    bottomLbl.topAnchor.constraint(equalTo: bottomPill.topAnchor, constant: 2),
                    bottomLbl.bottomAnchor.constraint(equalTo: bottomPill.bottomAnchor, constant: -2),

                    clickOverlay.leadingAnchor.constraint(equalTo: card.leadingAnchor),
                    clickOverlay.trailingAnchor.constraint(equalTo: card.trailingAnchor),
                    clickOverlay.topAnchor.constraint(equalTo: card.topAnchor),
                    clickOverlay.bottomAnchor.constraint(equalTo: card.bottomAnchor)
                ])'''

NEW_OVERLAY = r'''                card.targetRow = targetRow
                card.onSelect = { [weak self] r, ev in
                    self?.greyboardHandleSquareSelect(row: r, event: ev)
                }
                card.onDoubleClick = { [weak self] r in
                    self?.greyboardHandleSquareDoubleClick(row: r)
                }

                NSLayoutConstraint.activate([
                    thumb.leadingAnchor.constraint(equalTo: card.leadingAnchor),
                    thumb.trailingAnchor.constraint(equalTo: card.trailingAnchor),
                    thumb.topAnchor.constraint(equalTo: card.topAnchor),
                    thumb.bottomAnchor.constraint(equalTo: card.bottomAnchor),

                    tagPill.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 7),
                    tagPill.topAnchor.constraint(equalTo: card.topAnchor, constant: 7),
                    tagLbl.leadingAnchor.constraint(equalTo: tagPill.leadingAnchor, constant: 5),
                    tagLbl.trailingAnchor.constraint(equalTo: tagPill.trailingAnchor, constant: -5),
                    tagLbl.topAnchor.constraint(equalTo: tagPill.topAnchor, constant: 2),
                    tagLbl.bottomAnchor.constraint(equalTo: tagPill.bottomAnchor, constant: -2),

                    bottomPill.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 7),
                    bottomPill.trailingAnchor.constraint(lessThanOrEqualTo: card.trailingAnchor, constant: -7),
                    bottomPill.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -7),
                    bottomLbl.leadingAnchor.constraint(equalTo: bottomPill.leadingAnchor, constant: 6),
                    bottomLbl.trailingAnchor.constraint(equalTo: bottomPill.trailingAnchor, constant: -6),
                    bottomLbl.topAnchor.constraint(equalTo: bottomPill.topAnchor, constant: 2),
                    bottomLbl.bottomAnchor.constraint(equalTo: bottomPill.bottomAnchor, constant: -2)
                ])'''

OLD_PARTNER = r'''            let hasPartner = (row + 1 < filteredEntries.count && filteredEntries[row + 1].image != nil)'''

NEW_PARTNER = r'''            let hasPartner = (row + 1 < filteredEntries.count && greyboardIsMediaTile(filteredEntries[row + 1]))'''

OLD_ELSE_BRANCH = r'''            return cell

        } else {'''

NEW_ELSE_BRANCH = r'''            return cell

        } else {
            if let finderThumb = entry.image {
                let thumbHolder = NSImageView(frame: .zero)
                thumbHolder.identifier = NSUserInterfaceItemIdentifier("GreyboardFinderThumb")
                thumbHolder.image = finderThumb
                thumbHolder.isHidden = true
                cell.addSubview(thumbHolder)
            }'''

OLD_ICON_TILE = r'''        // Detached standalone carbon-glass tile for the logo/icon
        let iconTile = GreyboardGradientTileView(frame: NSRect(x: 4, y: 10, width: 42, height: 42))
        iconTile.identifier = iconId
        iconTile.configure(isPinned: isPinned)

        let cfg = NSImage.SymbolConfiguration(pointSize: 16, weight: .medium)
        let img = (NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)
            ?? NSImage(systemSymbolName: "doc.on.clipboard", accessibilityDescription: nil))?
            .withSymbolConfiguration(cfg)

        let iv = NSImageView(frame: NSRect(x: 10, y: 10, width: 22, height: 22))
        iv.image = img
        iv.imageScaling = .scaleProportionallyDown
        iv.contentTintColor = .white
        iconTile.addSubview(iv)

        cell.addSubview(iconTile)'''

NEW_ICON_TILE = r'''        // Detached standalone carbon-glass tile for the logo/icon or Finder thumbnail
        let iconTile = GreyboardGradientTileView(frame: NSRect(x: 4, y: 10, width: 42, height: 42))
        iconTile.identifier = iconId
        iconTile.configure(isPinned: isPinned)

        let finderThumbId = NSUserInterfaceItemIdentifier("GreyboardFinderThumb")
        if let finderImg = (cell.subviews.first(where: { $0.identifier == finderThumbId }) as? NSImageView)?.image {
            let iv = NSImageView(frame: NSRect(x: 5, y: 5, width: 32, height: 32))
            iv.image = finderImg
            iv.imageScaling = .scaleProportionallyUpOrDown
            iv.wantsLayer = true
            iv.layer?.cornerRadius = 6
            iv.layer?.masksToBounds = true
            iconTile.addSubview(iv)
        } else {
            let cfg = NSImage.SymbolConfiguration(pointSize: 16, weight: .medium)
            let img = (NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)
                ?? NSImage(systemSymbolName: "doc.on.clipboard", accessibilityDescription: nil))?
                .withSymbolConfiguration(cfg)

            let iv = NSImageView(frame: NSRect(x: 10, y: 10, width: 22, height: 22))
            iv.image = img
            iv.imageScaling = .scaleProportionallyDown
            iv.contentTintColor = .white
            iconTile.addSubview(iv)
        }

        cell.addSubview(iconTile)'''

EDITS = [
    ("remove hand cursor view and add click/double-click handlers to square image cards", OLD_VIEWS, NEW_VIEWS),
    ("remove hand drag overlay from surfaceHost", OLD_HOST, NEW_HOST),
    ("restrict square tiles to image/jpeg/png/mp4 and add multi-select paste/clear handlers", OLD_HEIGHT, NEW_HEIGHT),
    ("add multi-select Paste/Clear bar and Control+V shortcut", OLD_TABLE_SETUP, NEW_TABLE_SETUP),
    ("only enter square card branch for media items", OLD_IMAGE_BRANCH, NEW_IMAGE_BRANCH),
    ("wire single-click multi-select and double-click paste on square cards", OLD_OVERLAY, NEW_OVERLAY),
    ("only pair consecutive media items", OLD_PARTNER, NEW_PARTNER),
    ("pass Finder file thumbnail into normal horizontal rows", OLD_ELSE_BRANCH, NEW_ELSE_BRANCH),
    ("render Finder thumbnail inside detached left icon tile for non-media files", OLD_ICON_TILE, NEW_ICON_TILE),
]
