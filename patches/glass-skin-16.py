NAME = "glass-skin-16"

HEIGHT_DELEGATE = '''    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
        guard row >= 0 && row < filteredEntries.count else { return 62 }
        return filteredEntries[row].image != nil ? 122 : 62
    }

    func buildUI() {'''

OLD_SIZE = '''        let width: CGFloat = 390
        let height: CGFloat = 500'''

NEW_SIZE = '''        let width: CGFloat = 364
        let height: CGFloat = 468'''

OLD_LATCH = '''        // Place latch inside the top edge so masksToBounds never clips its arch
        let topLatch = greyboardMakeGlassLatch(frame: NSRect(x: (width - 132) / 2, y: height - 36, width: 132, height: 36))'''

NEW_LATCH = '''        // Compact top latch tucked cleanly at the top edge
        let topLatch = greyboardMakeGlassLatch(frame: NSRect(x: (width - 132) / 2, y: height - 33, width: 132, height: 36))
        topLatch.layer?.sublayerTransform = CATransform3DMakeScale(0.88, 0.88, 1.0)'''

OLD_SEARCH_Y = '''                        x: 15,
                        y: height - 76,
                        width: width - 30,
                        height: 30'''

NEW_SEARCH_Y = '''                        x: 14,
                        y: height - 67,
                        width: width - 28,
                        height: 28'''

OLD_TABS_AND_SCROLL = '''        recent.frame =
            NSRect(
                x: 15,
                y: height - 108,
                width: 72,
                height: 25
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
                x: 91,
                y: height - 108,
                width: 72,
                height: 25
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
                y: height - 108,
                width: 67,
                height: 25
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
                        height: height - 124
                    )
            )'''

NEW_TABS_AND_SCROLL = '''        recent.frame =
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

OLD_IMAGE_CELL = '''        if let image = entry.image {

            let imageView =
                NSImageView(
                    frame:
                        NSRect(
                            x: 10,
                            y: 8,
                            width: 48,
                            height: 48
                        )
                )

            imageView.image = image
            imageView.imageScaling =
                .scaleProportionallyUpOrDown

            imageView.wantsLayer = true
            imageView.layer?.cornerRadius = 7
            imageView.layer?.masksToBounds = true

            cell.addSubview(imageView)

        } else {'''

NEW_IMAGE_CELL = '''        if let image = entry.image {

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

OLD_TILE_STYLE = '''    NSLayoutConstraint.activate([
        backView.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 2),
        backView.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -2),
        backView.topAnchor.constraint(equalTo: cell.topAnchor, constant: 2),
        backView.bottomAnchor.constraint(equalTo: cell.bottomAnchor, constant: -2)
    ])

    var symbolField: NSTextField?
    var typeHints: [String] = []
    var hasLinkButton = false

    for sub in cell.subviews {
        if let field = sub as? NSTextField {
            field.alphaValue = 1.0
            if field.alignment == .center {
                symbolField = field
                typeHints.append(field.stringValue)
            } else if field.font?.pointSize ?? 12 >= 11 {
                field.textColor = NSColor.white
            } else {
                field.textColor = NSColor(calibratedWhite: 0.78, alpha: 1.0)
                if field.stringValue != "●" {
                    typeHints.append(field.stringValue)
                }
            }
        } else if let btn = sub as? NSButton {
            btn.alphaValue = 1.0
            hasLinkButton = true
        }
    }

    if let sym = symbolField {
        sym.isHidden = true
        if hasLinkButton { typeHints.insert("url", at: 0) }
        let symbolName = greyboardSymbolName(for: typeHints.joined(separator: " "))

        let iconBox = NSView(frame: NSRect(x: 12, y: 13, width: 38, height: 38))
        iconBox.identifier = iconId
        iconBox.wantsLayer = true
        iconBox.layer?.cornerRadius = 9
        iconBox.layer?.backgroundColor = NSColor(calibratedWhite: 1.0, alpha: 0.08).cgColor
        iconBox.layer?.borderWidth = 0.5
        iconBox.layer?.borderColor = NSColor(calibratedWhite: 1.0, alpha: 0.16).cgColor

        let cfg = NSImage.SymbolConfiguration(pointSize: 15, weight: .medium)
        let img = (NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)
            ?? NSImage(systemSymbolName: "doc.on.clipboard", accessibilityDescription: nil))?
            .withSymbolConfiguration(cfg)

        let iv = NSImageView(frame: NSRect(x: 8, y: 8, width: 22, height: 22))
        iv.image = img
        iv.imageScaling = .scaleProportionallyDown
        iv.contentTintColor = .white
        iconBox.addSubview(iv)

        cell.addSubview(iconBox)
    }'''

NEW_TILE_STYLE = '''    NSLayoutConstraint.activate([
        backView.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 52),
        backView.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -2),
        backView.topAnchor.constraint(equalTo: cell.topAnchor, constant: 2),
        backView.bottomAnchor.constraint(equalTo: cell.bottomAnchor, constant: -2)
    ])

    var symbolField: NSTextField?
    var typeHints: [String] = []
    var hasLinkButton = false

    for sub in cell.subviews {
        if let field = sub as? NSTextField {
            field.alphaValue = 1.0
            if field.alignment == .center {
                symbolField = field
                typeHints.append(field.stringValue)
            } else if field.font?.pointSize ?? 12 >= 11 {
                field.textColor = NSColor.white
            } else {
                field.textColor = NSColor(calibratedWhite: 0.78, alpha: 1.0)
                if field.stringValue != "●" {
                    typeHints.append(field.stringValue)
                }
            }
        } else if let btn = sub as? NSButton {
            btn.alphaValue = 1.0
            hasLinkButton = true
        }
    }

    if let sym = symbolField {
        sym.isHidden = true
        if hasLinkButton { typeHints.insert("url", at: 0) }
        let symbolName = greyboardSymbolName(for: typeHints.joined(separator: " "))

        // Detached standalone carbon-glass tile for the logo/icon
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

        cell.addSubview(iconTile)
    }'''

OLD_PREVIEW_FRAME = '''        preview.frame =
            NSRect(
                x: 62,
                y: 31,
                width: 285,
                height: 27
            )'''

NEW_PREVIEW_FRAME = '''        preview.frame =
            NSRect(
                x: 62,
                y: 29,
                width: 260,
                height: 27
            )'''

OLD_LINK_FRAME = '''            linkButton.frame =
                NSRect(
                    x: 62,
                    y: 31,
                    width: 285,
                    height: 27
                )'''

NEW_LINK_FRAME = '''            linkButton.frame =
                NSRect(
                    x: 62,
                    y: 29,
                    width: 260,
                    height: 27
                )'''

OLD_META_FRAME = '''            metadata.frame =
                NSRect(
                    x: 62,
                    y: 11,
                    width: 285,
                    height: 16
                )'''

NEW_META_FRAME = '''            metadata.frame =
                NSRect(
                    x: 62,
                    y: 10,
                    width: 260,
                    height: 16
                )'''

OLD_PIN_FRAME = '''            pin.frame =
                NSRect(
                    x: 352,
                    y: 23,
                    width: 12,
                    height: 16
                )'''

NEW_PIN_FRAME = '''            pin.frame =
                NSRect(
                    x: 326,
                    y: 22,
                    width: 12,
                    height: 16
                )'''

EDITS = [
    ("dynamic row height for image thumbnail cards", "    func buildUI() {", HEIGHT_DELEGATE),
    ("slightly more compact clipboard dimensions", OLD_SIZE, NEW_SIZE),
    ("compact top latch", OLD_LATCH, NEW_LATCH),
    ("tighter search bar placement", OLD_SEARCH_Y, NEW_SEARCH_Y),
    ("tighter tabs and scroll area", OLD_TABS_AND_SCROLL, NEW_TABS_AND_SCROLL),
    ("full-width aspect-fill image thumbnail cards", OLD_IMAGE_CELL, NEW_IMAGE_CELL),
    ("detach logo into standalone icon tile with glass gap", OLD_TILE_STYLE, NEW_TILE_STYLE),
    ("fit preview width to compact board", OLD_PREVIEW_FRAME, NEW_PREVIEW_FRAME),
    ("fit link button width to compact board", OLD_LINK_FRAME, NEW_LINK_FRAME),
    ("fit metadata width to compact board", OLD_META_FRAME, NEW_META_FRAME),
    ("fit pin indicator to compact board", OLD_PIN_FRAME, NEW_PIN_FRAME),
]
