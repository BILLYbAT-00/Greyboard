NAME = "glass-skin-5"

OLD_TILE_FN = '''private func greyboardStyleTileCell(_ cell: NSTableCellView, isPinned: Bool) {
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

NEW_TILE_FN = '''private func greyboardStyleTileCell(_ cell: NSTableCellView, isPinned: Bool) {
    cell.wantsLayer = true
    cell.layer?.cornerRadius = 10
    cell.layer?.borderWidth = 0.5
    cell.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.14).cgColor
    cell.layer?.borderColor = (
        isPinned
        ? NSColor.white.withAlphaComponent(0.22)
        : NSColor.white.withAlphaComponent(0.10)
    ).cgColor
}

private func greyboardStyleGlassButton(_ button: NSButton) {
    button.isBordered = false
    button.wantsLayer = true
    button.layer?.cornerRadius = 7
    button.layer?.borderWidth = 0.5
    button.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.16).cgColor
    button.layer?.borderColor = NSColor.white.withAlphaComponent(0.12).cgColor
}'''

OLD_GLASS_BLOCK = '''        background.appearance = NSAppearance(named: .darkAqua)
        background.material = .underWindowBackground
        background.blendingMode = .behindWindow
        background.state = .active
        background.alphaValue = 1.0
        background.wantsLayer = true
        background.layer?.cornerRadius = 16
        background.layer?.masksToBounds = true

        let glassTint = NSView(frame: NSRect(x: 0, y: 0, width: width, height: height))
        glassTint.wantsLayer = true
        glassTint.layer?.backgroundColor = NSColor.clear.cgColor'''

NEW_GLASS_BLOCK = '''        background.appearance = NSAppearance(named: .darkAqua)
        background.material = .hudWindow
        background.blendingMode = .behindWindow
        background.state = .active
        background.alphaValue = 0.72
        background.wantsLayer = true
        background.layer?.cornerRadius = 16
        background.layer?.masksToBounds = true

        let glassTint = NSView(frame: NSRect(x: 0, y: 0, width: width, height: height))
        glassTint.wantsLayer = true
        glassTint.layer?.backgroundColor = NSColor(calibratedRed: 0.05, green: 0.06, blue: 0.08, alpha: 0.16).cgColor'''

EDITS = [
    ("match 0.14 tile backing and light glass button pill", OLD_TILE_FN, NEW_TILE_FN),
    ("match hudWindow 0.72 blur and 0.16 dark glass tint", OLD_GLASS_BLOCK, NEW_GLASS_BLOCK),
]
