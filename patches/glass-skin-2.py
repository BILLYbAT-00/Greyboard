NAME = "glass-skin-2"

OLD_FROST_BLOCK = '''        background.appearance = NSAppearance(named: .darkAqua)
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

NEW_FROST_BLOCK = '''        background.appearance = NSAppearance(named: .darkAqua)
        background.material = .popover
        background.blendingMode = .behindWindow
        background.state = .active
        background.alphaValue = 1.0
        background.wantsLayer = true
        background.layer?.cornerRadius = 16
        background.layer?.masksToBounds = true

        let glassTint = NSView(frame: NSRect(x: 0, y: 0, width: width, height: height))
        glassTint.wantsLayer = true
        glassTint.layer?.backgroundColor = NSColor(calibratedRed: 0.06, green: 0.07, blue: 0.10, alpha: 0.24).cgColor

        surfaceHost.addSubview(background)
        surfaceHost.addSubview(glassTint)

        if #available(macOS 26.0, *) {
            let nativeGlass = NSGlassEffectView(frame: NSRect(x: 0, y: 0, width: width, height: height))
            nativeGlass.style = .regular
            nativeGlass.cornerRadius = 16
            nativeGlass.tintColor = NSColor.black.withAlphaComponent(0.20)
            nativeGlass.contentView = glassTint
            surfaceHost.addSubview(nativeGlass)
        }

        // Place latch inside the top edge so masksToBounds never clips its arch
        let topLatch = greyboardMakeGlassLatch(frame: NSRect(x: (width - 132) / 2, y: height - 36, width: 132, height: 36))
        surfaceHost.addSubview(topLatch)

        window.contentView = surfaceHost'''

OLD_TITLE_ADD = '''        title.font =
            NSFont.systemFont(
                ofSize: 15,
                weight: .semibold
            )

        background.addSubview(title)'''

NEW_TITLE_ADD = '''        title.font =
            NSFont.systemFont(
                ofSize: 15,
                weight: .semibold
            )
        title.isHidden = true'''

EDITS = [
    ("richer frost alpha and unclipped latch placement", OLD_FROST_BLOCK, NEW_FROST_BLOCK),
    ("hide Clipboard title label", OLD_TITLE_ADD, NEW_TITLE_ADD),
]
