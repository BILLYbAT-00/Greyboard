NAME = "glass-skin-4"

OLD_TILE_FN = '''private func greyboardStyleTileCell(_ cell: NSTableCellView, isPinned: Bool) {
    cell.wantsLayer = true
    cell.layer?.cornerRadius = 10
    cell.layer?.borderWidth = 0.5
    cell.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.14).cgColor
    cell.layer?.borderColor = (
        isPinned
        ? NSColor.white.withAlphaComponent(0.22)
        : NSColor.white.withAlphaComponent(0.10)
    ).cgColor
}'''

NEW_TILE_FN = '''private func greyboardStyleTileCell(_ cell: NSTableCellView, isPinned: Bool) {
    cell.wantsLayer = true
    cell.layer?.cornerRadius = 10
    cell.layer?.borderWidth = 0.5
    cell.layer?.backgroundColor = NSColor(calibratedRed: 0.04, green: 0.05, blue: 0.08, alpha: 0.24).cgColor
    cell.layer?.borderColor = (
        isPinned
        ? NSColor.white.withAlphaComponent(0.22)
        : NSColor.white.withAlphaComponent(0.11)
    ).cgColor
}

private func greyboardStyleGlassButton(_ button: NSButton) {
    button.isBordered = false
    button.wantsLayer = true
    button.layer?.cornerRadius = 7
    button.layer?.borderWidth = 0.5
    button.layer?.backgroundColor = NSColor(calibratedRed: 0.04, green: 0.05, blue: 0.08, alpha: 0.26).cgColor
    button.layer?.borderColor = NSColor.white.withAlphaComponent(0.12).cgColor
}'''

OLD_GLASS_BLOCK = '''        background.appearance = NSAppearance(named: .darkAqua)
        background.material = .hudWindow
        background.blendingMode = .behindWindow
        background.state = .active
        background.alphaValue = 0.80
        background.wantsLayer = true
        background.layer?.cornerRadius = 16
        background.layer?.masksToBounds = true

        let glassTint = NSView(frame: NSRect(x: 0, y: 0, width: width, height: height))
        glassTint.wantsLayer = true
        glassTint.layer?.backgroundColor = NSColor(calibratedRed: 0.05, green: 0.06, blue: 0.09, alpha: 0.08).cgColor

        surfaceHost.addSubview(background)
        surfaceHost.addSubview(glassTint)'''

NEW_GLASS_BLOCK = '''        background.appearance = NSAppearance(named: .darkAqua)
        background.material = .underWindowBackground
        background.blendingMode = .behindWindow
        background.state = .active
        background.alphaValue = 1.0
        background.wantsLayer = true
        background.layer?.cornerRadius = 16
        background.layer?.masksToBounds = true

        let glassTint = NSView(frame: NSRect(x: 0, y: 0, width: width, height: height))
        glassTint.wantsLayer = true
        glassTint.layer?.backgroundColor = NSColor.clear.cgColor

        surfaceHost.addSubview(background)
        surfaceHost.addSubview(glassTint)'''

OLD_BUTTONS = '''        background.addSubview(recent)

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

        background.addSubview(pinned)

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

        background.addSubview(clear)'''

NEW_BUTTONS = '''        greyboardStyleGlassButton(recent)
        background.addSubview(recent)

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
        background.addSubview(pinned)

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
        background.addSubview(clear)'''

EDITS = [
    ("darker tile backing and button helper", OLD_TILE_FN, NEW_TILE_FN),
    ("full-strength underWindowBackground frost without grey tint wash", OLD_GLASS_BLOCK, NEW_GLASS_BLOCK),
    ("style Recent, Pinned, and Clear All buttons", OLD_BUTTONS, NEW_BUTTONS),
]
