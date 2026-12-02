NAME = "glass-skin-17"

OLD_HEIGHT = '''    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
        guard row >= 0 && row < filteredEntries.count else { return 62 }
        return filteredEntries[row].image != nil ? 122 : 62
    }'''

NEW_HEIGHT = '''    private func greyboardImageRunOffset(at row: Int) -> Int? {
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

OLD_SIZE = '''        let width: CGFloat = 364
        let height: CGFloat = 468'''

NEW_SIZE = '''        let width: CGFloat = 390
        let height: CGFloat = 500'''

OLD_LATCH = '''        // Compact top latch tucked cleanly at the top edge
        let topLatch = greyboardMakeGlassLatch(frame: NSRect(x: (width - 132) / 2, y: height - 33, width: 132, height: 36))
        topLatch.layer?.sublayerTransform = CATransform3DMakeScale(0.88, 0.88, 1.0)'''

NEW_LATCH = '''        // Tucked top latch with minimal space above it
        let topLatch = greyboardMakeGlassLatch(frame: NSRect(x: (width - 132) / 2, y: height - 30, width: 132, height: 36))
        topLatch.layer?.sublayerTransform = CATransform3DMakeScale(0.88, 0.88, 1.0)'''

OLD_SEARCH_Y = '''                        x: 14,
                        y: height - 67,
                        width: width - 28,
                        height: 28'''

NEW_SEARCH_Y = '''                        x: 14,
                        y: height - 62,
                        width: width - 28,
                        height: 28'''

OLD_TABS_AND_SCROLL = '''        recent.frame =
            NSRect(
                x: 14,
                y: height - 98,
                width: 68,
                height: 24
            )

        greyboardStyleGlassButton(recent)
        surfaceHost.addSubview(recent)

        // Pinned

        let pinned =
            makeButton(
                title: "Pinned",
                action: #selector(showPinned)
            )

        pinned.frame =
            NSRect(
                x: 86,
                y: height - 98,
                width: 68,
                height: 24
            )

        greyboardStyleGlassButton(pinned)
        surfaceHost.addSubview(pinned)

        // Clear All

        let clear =
            makeButton(
                title: "Clear All",
                action: #selector(clearAll)
            )

        clear.frame =
            NSRect(
                x: width - 80,
                y: height - 98,
                width: 66,
                height: 24
            )

        greyboardStyleGlassButton(clear)
        surfaceHost.addSubview(clear)

        // Table

        let scroll =
            NSScrollView(
                frame:
                    NSRect(
                        x: 8,
                        y: 8,
                        width: width - 16,
                        height: height - 112
                    )
            )'''

NEW_TABS_AND_SCROLL = '''        recent.frame =
            NSRect(
                x: 14,
                y: height - 92,
                width: 72,
                height: 24
            )

        greyboardStyleGlassButton(recent)
        surfaceHost.addSubview(recent)

        // Pinned

        let pinned =
            makeButton(
                title: "Pinned",
                action: #selector(showPinned)
            )

        pinned.frame =
            NSRect(
                x: 90,
                y: height - 92,
                width: 72,
                height: 24
            )

        greyboardStyleGlassButton(pinned)
        surfaceHost.addSubview(pinned)

        // Clear All

        let clear =
            makeButton(
                title: "Clear All",
                action: #selector(clearAll)
            )

        clear.frame =
            NSRect(
                x: width - 82,
                y: height - 92,
                width: 68,
                height: 24
            )

        greyboardStyleGlassButton(clear)
        surfaceHost.addSubview(clear)

        // Table

        let scroll =
            NSScrollView(
                frame:
                    NSRect(
                        x: 8,
                        y: 8,
                        width: width - 16,
                        height: height - 106
                    )
            )'''

OLD_IMAGE_CELL = '''        if let image = entry.image {

            let card = NSView(frame: .zero)
            card.identifier = NSUserInterfaceItemIdentifier("GreyboardImageCard")
            card.translatesAutoresizingMaskIntoConstraints = false
            card.wantsLayer = true
            card.layer?.cornerRadius = 11
            card.layer?.masksToBounds = true
            card.layer?.borderWidth = 0.75
            card.layer?.borderColor = (
                entry.history.pinned
                ? NSColor.white.withAlphaComponent(0.36)
                : NSColor.white.withAlphaComponent(0.18)
            ).cgColor

            let thumb = NSView(frame: .zero)
            thumb.translatesAutoresizingMaskIntoConstraints = false
            thumb.wantsLayer = true
            thumb.layer?.contentsGravity = .resizeAspectFill
            thumb.layer?.contents = image
            thumb.layer?.masksToBounds = true
            card.addSubview(thumb)

            let rawTag = entry.history.primaryTypes.first(where: { $0 != "OTHER" }) ?? "IMAGE"
            let badgeText = rawTag.uppercased()
            let tagPill = NSView(frame: .zero)
            tagPill.translatesAutoresizingMaskIntoConstraints = false
            tagPill.wantsLayer = true
            tagPill.layer?.cornerRadius = 6
            tagPill.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.62).cgColor
            tagPill.layer?.borderWidth = 0.5
            tagPill.layer?.borderColor = NSColor.white.withAlphaComponent(0.18).cgColor

            let tagLbl = NSTextField(labelWithString: badgeText)
            tagLbl.translatesAutoresizingMaskIntoConstraints = false
            tagLbl.font = NSFont.monospacedSystemFont(ofSize: 9, weight: .semibold)
            tagLbl.textColor = .white
            tagPill.addSubview(tagLbl)
            card.addSubview(tagPill)

            let bottomPill = NSView(frame: .zero)
            bottomPill.translatesAutoresizingMaskIntoConstraints = false
            bottomPill.wantsLayer = true
            bottomPill.layer?.cornerRadius = 6
            bottomPill.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.60).cgColor
            bottomPill.layer?.borderWidth = 0.5
            bottomPill.layer?.borderColor = NSColor.white.withAlphaComponent(0.14).cgColor

            let caption = entry.preview.isEmpty || entry.preview.lowercased() == "image"
                ? "Image · \(Int(image.size.width))×\(Int(image.size.height))"
                : entry.preview
            let bottomLbl = NSTextField(labelWithString: caption)
            bottomLbl.translatesAutoresizingMaskIntoConstraints = false
            bottomLbl.font = NSFont.systemFont(ofSize: 10, weight: .medium)
            bottomLbl.textColor = NSColor.white.withAlphaComponent(0.95)
            bottomLbl.lineBreakMode = .byTruncatingTail
            bottomPill.addSubview(bottomLbl)
            card.addSubview(bottomPill)

            cell.addSubview(card)

            NSLayoutConstraint.activate([
                card.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 4),
                card.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -4),
                card.topAnchor.constraint(equalTo: cell.topAnchor, constant: 4),
                card.bottomAnchor.constraint(equalTo: cell.bottomAnchor, constant: -4),

                thumb.leadingAnchor.constraint(equalTo: card.leadingAnchor),
                thumb.trailingAnchor.constraint(equalTo: card.trailingAnchor),
                thumb.topAnchor.constraint(equalTo: card.topAnchor),
                thumb.bottomAnchor.constraint(equalTo: card.bottomAnchor),

                tagPill.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 8),
                tagPill.topAnchor.constraint(equalTo: card.topAnchor, constant: 8),
                tagLbl.leadingAnchor.constraint(equalTo: tagPill.leadingAnchor, constant: 6),
                tagLbl.trailingAnchor.constraint(equalTo: tagPill.trailingAnchor, constant: -6),
                tagLbl.topAnchor.constraint(equalTo: tagPill.topAnchor, constant: 2),
                tagLbl.bottomAnchor.constraint(equalTo: tagPill.bottomAnchor, constant: -2),

                bottomPill.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 8),
                bottomPill.trailingAnchor.constraint(lessThanOrEqualTo: card.trailingAnchor, constant: -8),
                bottomPill.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -8),
                bottomLbl.leadingAnchor.constraint(equalTo: bottomPill.leadingAnchor, constant: 7),
                bottomLbl.trailingAnchor.constraint(equalTo: bottomPill.trailingAnchor, constant: -7),
                bottomLbl.topAnchor.constraint(equalTo: bottomPill.topAnchor, constant: 2),
                bottomLbl.bottomAnchor.constraint(equalTo: bottomPill.bottomAnchor, constant: -2)
            ])

            if entry.history.pinned {
                let pinDot = NSTextField(labelWithString: "●")
                pinDot.translatesAutoresizingMaskIntoConstraints = false
                pinDot.font = NSFont.systemFont(ofSize: 8)
                pinDot.textColor = .white
                card.addSubview(pinDot)
                NSLayoutConstraint.activate([
                    pinDot.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -10),
                    pinDot.topAnchor.constraint(equalTo: card.topAnchor, constant: 9)
                ])
            }

            return cell

        } else {'''

NEW_IMAGE_CELL = '''        if let image = entry.image {
            if let offset = greyboardImageRunOffset(at: row), offset % 2 == 1 {
                return cell
            }

            func makeSquareImageCard(item: ClipboardEntry, itemImage: NSImage, targetRow: Int) -> NSView {
                let card = NSView(frame: .zero)
                card.translatesAutoresizingMaskIntoConstraints = false
                card.wantsLayer = true
                card.layer?.cornerRadius = 11
                card.layer?.masksToBounds = true
                card.layer?.borderWidth = 0.75
                card.layer?.borderColor = (
                    item.history.pinned
                    ? NSColor.white.withAlphaComponent(0.36)
                    : NSColor.white.withAlphaComponent(0.18)
                ).cgColor

                let thumb = NSView(frame: .zero)
                thumb.translatesAutoresizingMaskIntoConstraints = false
                thumb.wantsLayer = true
                thumb.layer?.contentsGravity = .resizeAspectFill
                thumb.layer?.contents = itemImage
                thumb.layer?.masksToBounds = true
                card.addSubview(thumb)

                let rawTag = item.history.primaryTypes.first(where: { $0 != "OTHER" }) ?? "IMAGE"
                let tagPill = NSView(frame: .zero)
                tagPill.translatesAutoresizingMaskIntoConstraints = false
                tagPill.wantsLayer = true
                tagPill.layer?.cornerRadius = 6
                tagPill.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.62).cgColor
                tagPill.layer?.borderWidth = 0.5
                tagPill.layer?.borderColor = NSColor.white.withAlphaComponent(0.18).cgColor

                let tagLbl = NSTextField(labelWithString: rawTag.uppercased())
                tagLbl.translatesAutoresizingMaskIntoConstraints = false
                tagLbl.font = NSFont.monospacedSystemFont(ofSize: 9, weight: .semibold)
                tagLbl.textColor = .white
                tagPill.addSubview(tagLbl)
                card.addSubview(tagPill)

                let bottomPill = NSView(frame: .zero)
                bottomPill.translatesAutoresizingMaskIntoConstraints = false
                bottomPill.wantsLayer = true
                bottomPill.layer?.cornerRadius = 6
                bottomPill.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.60).cgColor
                bottomPill.layer?.borderWidth = 0.5
                bottomPill.layer?.borderColor = NSColor.white.withAlphaComponent(0.14).cgColor

                let caption = item.preview.isEmpty || item.preview.lowercased() == "image"
                    ? "\(Int(itemImage.size.width))×\(Int(itemImage.size.height))"
                    : item.preview
                let bottomLbl = NSTextField(labelWithString: caption)
                bottomLbl.translatesAutoresizingMaskIntoConstraints = false
                bottomLbl.font = NSFont.systemFont(ofSize: 9.5, weight: .medium)
                bottomLbl.textColor = NSColor.white.withAlphaComponent(0.95)
                bottomLbl.lineBreakMode = .byTruncatingTail
                bottomPill.addSubview(bottomLbl)
                card.addSubview(bottomPill)

                let clickOverlay = NSButton(title: "", target: self, action: #selector(greyboardSelectPairedImage(_:)))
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
                ])

                if item.history.pinned {
                    let pinDot = NSTextField(labelWithString: "●")
                    pinDot.translatesAutoresizingMaskIntoConstraints = false
                    pinDot.font = NSFont.systemFont(ofSize: 8)
                    pinDot.textColor = .white
                    card.addSubview(pinDot)
                    NSLayoutConstraint.activate([
                        pinDot.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -8),
                        pinDot.topAnchor.constraint(equalTo: card.topAnchor, constant: 8)
                    ])
                }

                return card
            }

            let leftCard = makeSquareImageCard(item: entry, itemImage: image, targetRow: row)
            cell.addSubview(leftCard)

            if row + 1 < filteredEntries.count, let partnerImage = filteredEntries[row + 1].image {
                let rightCard = makeSquareImageCard(item: filteredEntries[row + 1], itemImage: partnerImage, targetRow: row + 1)
                cell.addSubview(rightCard)

                NSLayoutConstraint.activate([
                    leftCard.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 4),
                    leftCard.topAnchor.constraint(equalTo: cell.topAnchor, constant: 4),
                    leftCard.bottomAnchor.constraint(equalTo: cell.bottomAnchor, constant: -4),

                    rightCard.leadingAnchor.constraint(equalTo: leftCard.trailingAnchor, constant: 6),
                    rightCard.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -4),
                    rightCard.topAnchor.constraint(equalTo: cell.topAnchor, constant: 4),
                    rightCard.bottomAnchor.constraint(equalTo: cell.bottomAnchor, constant: -4),
                    rightCard.widthAnchor.constraint(equalTo: leftCard.widthAnchor)
                ])
            } else {
                NSLayoutConstraint.activate([
                    leftCard.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 4),
                    leftCard.topAnchor.constraint(equalTo: cell.topAnchor, constant: 4),
                    leftCard.bottomAnchor.constraint(equalTo: cell.bottomAnchor, constant: -4),
                    leftCard.widthAnchor.constraint(equalTo: cell.widthAnchor, multiplier: 0.5, constant: -7)
                ])
            }

            return cell

        } else {'''

OLD_PREVIEW_FRAME = '''        preview.frame =
            NSRect(
                x: 62,
                y: 29,
                width: 260,
                height: 27
            )'''

NEW_PREVIEW_FRAME = '''        preview.frame =
            NSRect(
                x: 62,
                y: 29,
                width: 285,
                height: 27
            )'''

OLD_LINK_FRAME = '''            linkButton.frame =
                NSRect(
                    x: 62,
                    y: 29,
                    width: 260,
                    height: 27
                )'''

NEW_LINK_FRAME = '''            linkButton.frame =
                NSRect(
                    x: 62,
                    y: 29,
                    width: 285,
                    height: 27
                )'''

OLD_META_FRAME = '''            metadata.frame =
                NSRect(
                    x: 62,
                    y: 10,
                    width: 260,
                    height: 16
                )'''

NEW_META_FRAME = '''            metadata.frame =
                NSRect(
                    x: 62,
                    y: 10,
                    width: 285,
                    height: 16
                )'''

OLD_PIN_FRAME = '''            pin.frame =
                NSRect(
                    x: 326,
                    y: 22,
                    width: 12,
                    height: 16
                )'''

NEW_PIN_FRAME = '''            pin.frame =
                NSRect(
                    x: 352,
                    y: 22,
                    width: 12,
                    height: 16
                )'''

EDITS = [
    ("pair consecutive images side-by-side with squarish row height", OLD_HEIGHT, NEW_HEIGHT),
    ("restore original 390x500 clipboard dimensions", OLD_SIZE, NEW_SIZE),
    ("tuck top latch closer to top edge", OLD_LATCH, NEW_LATCH),
    ("reduce gap between latch and search bar", OLD_SEARCH_Y, NEW_SEARCH_Y),
    ("tighten tabs and expand scroll height", OLD_TABS_AND_SCROLL, NEW_TABS_AND_SCROLL),
    ("render consecutive images as side-by-side squarish tiles", OLD_IMAGE_CELL, NEW_IMAGE_CELL),
    ("restore preview width for 390 board", OLD_PREVIEW_FRAME, NEW_PREVIEW_FRAME),
    ("restore link button width for 390 board", OLD_LINK_FRAME, NEW_LINK_FRAME),
    ("restore metadata width for 390 board", OLD_META_FRAME, NEW_META_FRAME),
    ("restore pin indicator position for 390 board", OLD_PIN_FRAME, NEW_PIN_FRAME),
]
