NAME = "glass-skin-18"

OLD_TILE_CLASS = r'''private final class GreyboardGradientTileView: NSView {
    private let gradientLayer = CAGradientLayer()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 10
        layer?.masksToBounds = false
        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowOpacity = 0.55
        layer?.shadowRadius = 7
        layer?.shadowOffset = CGSize(width: 0, height: -2)

        gradientLayer.cornerRadius = 10
        gradientLayer.masksToBounds = true
        gradientLayer.colors = [
            NSColor(calibratedWhite: 0.13, alpha: 0.88).cgColor,
            NSColor(calibratedWhite: 0.05, alpha: 0.94).cgColor
        ]
        gradientLayer.startPoint = CGPoint(x: 0.0, y: 1.0)
        gradientLayer.endPoint = CGPoint(x: 1.0, y: 0.0)
        gradientLayer.borderWidth = 0.75
        layer?.addSublayer(gradientLayer)
    }'''

NEW_TILE_CLASS = r'''private final class GreyboardHandDragView: NSView {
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
}

private final class GreyboardGradientTileView: NSView {
    private let gradientLayer = CAGradientLayer()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 10
        layer?.masksToBounds = false
        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowOpacity = 0.16
        layer?.shadowRadius = 2.5
        layer?.shadowOffset = CGSize(width: 0, height: -1)

        gradientLayer.cornerRadius = 10
        gradientLayer.masksToBounds = true
        gradientLayer.colors = [
            NSColor(calibratedWhite: 0.09, alpha: 0.90).cgColor,
            NSColor(calibratedWhite: 0.065, alpha: 0.94).cgColor
        ]
        gradientLayer.startPoint = CGPoint(x: 0.0, y: 1.0)
        gradientLayer.endPoint = CGPoint(x: 1.0, y: 0.0)
        gradientLayer.borderWidth = 0.5
        layer?.addSublayer(gradientLayer)
    }'''

OLD_HOST = r'''        background.isHidden = true
        surfaceHost.layer?.backgroundColor = NSColor(calibratedWhite: 1.0, alpha: 0.08).cgColor
        surfaceHost.addSubview(background)
        window.backgroundColor = NSColor.white.withAlphaComponent(0.0001)
        greyboardApplyWindowFrostBlur(window, radius: 30)'''

NEW_HOST = r'''        background.isHidden = true
        surfaceHost.layer?.backgroundColor = NSColor(calibratedWhite: 1.0, alpha: 0.08).cgColor
        surfaceHost.addSubview(background)
        let handDragSurface = GreyboardHandDragView(frame: surfaceHost.bounds)
        handDragSurface.autoresizingMask = [.width, .height]
        surfaceHost.addSubview(handDragSurface)
        window.isMovableByWindowBackground = true
        window.backgroundColor = NSColor.white.withAlphaComponent(0.0001)
        greyboardApplyWindowFrostBlur(window, radius: 30)'''

OLD_LATCH = r'''        // Tucked top latch with minimal space above it
        let topLatch = greyboardMakeGlassLatch(frame: NSRect(x: (width - 132) / 2, y: height - 30, width: 132, height: 36))
        topLatch.layer?.sublayerTransform = CATransform3DMakeScale(0.88, 0.88, 1.0)'''

NEW_LATCH = r'''        // Squeezed top latch flush at the top edge
        let topLatch = greyboardMakeGlassLatch(frame: NSRect(x: (width - 132) / 2, y: height - 28, width: 132, height: 36))
        topLatch.layer?.sublayerTransform = CATransform3DMakeScale(0.84, 0.84, 1.0)'''

OLD_SEARCH_Y = r'''                        x: 14,
                        y: height - 62,
                        width: width - 28,
                        height: 28'''

NEW_SEARCH_Y = r'''                        x: 14,
                        y: height - 54,
                        width: width - 28,
                        height: 27'''

OLD_TABS_AND_SCROLL = r'''        recent.frame =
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

NEW_TABS_AND_SCROLL = r'''        recent.frame =
            NSRect(
                x: 14,
                y: height - 82,
                width: 72,
                height: 23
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
                y: height - 82,
                width: 72,
                height: 23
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
                y: height - 82,
                width: 68,
                height: 23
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
                        height: height - 94
                    )
            )'''

OLD_IMAGE_HELPER = r'''            func makeSquareImageCard(itemImage: NSImage, targetRow: Int) -> NSView {
                let item = self.filteredEntries[targetRow]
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
                ).cgColor'''

NEW_IMAGE_HELPER = r'''            func makeSquareImageCard(itemImage: NSImage, targetRow: Int, orderText: String) -> NSView {
                let item = self.filteredEntries[targetRow]
                let card = GreyboardImageCardView(frame: .zero)
                card.translatesAutoresizingMaskIntoConstraints = false
                card.wantsLayer = true
                card.layer?.cornerRadius = 11
                card.layer?.masksToBounds = true
                card.layer?.borderWidth = 0.75
                card.layer?.borderColor = (
                    item.history.pinned
                    ? NSColor.white.withAlphaComponent(0.36)
                    : NSColor.white.withAlphaComponent(0.18)
                ).cgColor'''

OLD_IMAGE_RETURN = r'''                return card
            }

            let leftCard = makeSquareImageCard(itemImage: image, targetRow: row)
            cell.addSubview(leftCard)

            if row + 1 < filteredEntries.count, let partnerImage = filteredEntries[row + 1].image {
                let rightCard = makeSquareImageCard(itemImage: partnerImage, targetRow: row + 1)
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
            }'''

NEW_IMAGE_RETURN = r'''                card.configureLift(orderText: orderText, isPinned: item.history.pinned)
                return card
            }

            let runStart = (greyboardImageRunOffset(at: row) ?? 0) + 1
            let hasPartner = (row + 1 < filteredEntries.count && filteredEntries[row + 1].image != nil)
            let leftOrder = hasPartner ? "\(runStart) →" : "#\(runStart)"
            let leftCard = makeSquareImageCard(itemImage: image, targetRow: row, orderText: leftOrder)
            cell.addSubview(leftCard)

            if hasPartner, let partnerImage = filteredEntries[row + 1].image {
                let rightOrder = "\(runStart + 1)"
                let rightCard = makeSquareImageCard(itemImage: partnerImage, targetRow: row + 1, orderText: rightOrder)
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
                    leftCard.centerXAnchor.constraint(equalTo: cell.centerXAnchor),
                    leftCard.topAnchor.constraint(equalTo: cell.topAnchor, constant: 4),
                    leftCard.bottomAnchor.constraint(equalTo: cell.bottomAnchor, constant: -4),
                    leftCard.widthAnchor.constraint(equalTo: cell.widthAnchor, multiplier: 0.74)
                ])
            }'''

EDITS = [
    ("flatten tile 3D effect and add hand-drag and hover-lift image card views", OLD_TILE_CLASS, NEW_TILE_CLASS),
    ("enable open/closed hand cursor and smooth window drag on board", OLD_HOST, NEW_HOST),
    ("squeeze latch closer to top edge", OLD_LATCH, NEW_LATCH),
    ("pull search bar tighter under latch", OLD_SEARCH_Y, NEW_SEARCH_Y),
    ("tighten tabs and expand scroll height", OLD_TABS_AND_SCROLL, NEW_TABS_AND_SCROLL),
    ("use hover-lift image card view with stack order badge", OLD_IMAGE_HELPER, NEW_IMAGE_HELPER),
    ("size solo image tile to 74 percent width centered and wire stack order badges", OLD_IMAGE_RETURN, NEW_IMAGE_RETURN),
]
