NAME = "glass-skin-20"

OLD_LATCH = r'''        // Squeezed top latch flush at the top edge
        let topLatch = greyboardMakeGlassLatch(frame: NSRect(x: (width - 132) / 2, y: height - 28, width: 132, height: 36))
        topLatch.layer?.sublayerTransform = CATransform3DMakeScale(0.84, 0.84, 1.0)'''

NEW_LATCH = r'''        // Pulled-down top latch so the full arch stays completely unclipped
        let topLatch = greyboardMakeGlassLatch(frame: NSRect(x: (width - 132) / 2, y: height - 38, width: 132, height: 36))
        topLatch.layer?.sublayerTransform = CATransform3DMakeScale(0.86, 0.86, 1.0)'''

OLD_SEARCH_Y = r'''                        x: 14,
                        y: height - 54,
                        width: width - 28,
                        height: 27'''

NEW_SEARCH_Y = r'''                        x: 14,
                        y: height - 66,
                        width: width - 28,
                        height: 27'''

OLD_TABS_AND_SCROLL = r'''        recent.frame =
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

NEW_TABS_AND_SCROLL = r'''        recent.frame =
            NSRect(
                x: 14,
                y: height - 94,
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
                y: height - 94,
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
                y: height - 94,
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
                        height: height - 106
                    )
            )'''

OLD_ICON_TILE = r'''        // Detached standalone carbon-glass tile for the logo/icon or Finder thumbnail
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

NEW_ICON_TILE = r'''        // Render Finder thumbnails/icons freely at 46x46 without a restricting box;
        // keep the detached carbon-glass tile for non-Finder SF Symbols.
        let finderThumbId = NSUserInterfaceItemIdentifier("GreyboardFinderThumb")
        if let finderImg = (cell.subviews.first(where: { $0.identifier == finderThumbId }) as? NSImageView)?.image {
            let iv = NSImageView(frame: NSRect(x: 2, y: 7, width: 46, height: 46))
            iv.identifier = iconId
            iv.image = finderImg
            iv.imageScaling = .scaleProportionallyUpOrDown
            iv.wantsLayer = true
            iv.layer?.cornerRadius = 7
            iv.layer?.masksToBounds = true
            cell.addSubview(iv)
        } else {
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

EDITS = [
    ("pull top latch down so the arch is completely unclipped", OLD_LATCH, NEW_LATCH),
    ("align search bar cleanly below unclipped latch", OLD_SEARCH_Y, NEW_SEARCH_Y),
    ("align tabs and scroll area below search bar", OLD_TABS_AND_SCROLL, NEW_TABS_AND_SCROLL),
    ("render Finder icons/thumbnails larger and without a restricting dark box", OLD_ICON_TILE, NEW_ICON_TILE),
]
