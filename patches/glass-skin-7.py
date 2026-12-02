NAME = "glass-skin-7"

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
    cell.layer?.borderWidth = 0.75
    cell.layer?.backgroundColor = NSColor(calibratedRed: 0.03, green: 0.04, blue: 0.07, alpha: 0.36).cgColor
    cell.layer?.borderColor = (
        isPinned
        ? NSColor.white.withAlphaComponent(0.36)
        : NSColor.white.withAlphaComponent(0.22)
    ).cgColor

    for sub in cell.subviews {
        if let field = sub as? NSTextField, field.alignment == .center {
            field.wantsLayer = true
            field.layer?.cornerRadius = 7
            field.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.14).cgColor
            field.layer?.borderWidth = 0.5
            field.layer?.borderColor = NSColor.white.withAlphaComponent(0.24).cgColor
            field.textColor = .white
        }
    }
}'''

EDITS = [
    ("increase tile tint opacity and crispness without changing board glass", OLD_TILE_FN, NEW_TILE_FN),
]
