NAME = "glass-skin-10"

OLD_TILE_FN = '''private func greyboardStyleTileCell(_ cell: NSTableCellView, isPinned: Bool) {
    cell.wantsLayer = true
    cell.layer?.cornerRadius = 10
    cell.layer?.borderWidth = 1.0
    cell.layer?.backgroundColor = NSColor(calibratedWhite: 0.06, alpha: 0.90).cgColor
    cell.layer?.borderColor = (
        isPinned
        ? NSColor.white.withAlphaComponent(0.34)
        : NSColor.white.withAlphaComponent(0.18)
    ).cgColor

    for sub in cell.subviews {
        if let field = sub as? NSTextField {
            if field.alignment == .center {
                field.wantsLayer = true
                field.layer?.cornerRadius = 7
                field.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.14).cgColor
                field.layer?.borderWidth = 0.5
                field.layer?.borderColor = NSColor.white.withAlphaComponent(0.22).cgColor
                field.textColor = .white
            } else if field.font?.pointSize ?? 12 >= 11 {
                field.textColor = NSColor.white.withAlphaComponent(0.98)
            } else {
                field.textColor = NSColor.white.withAlphaComponent(0.76)
            }
        }
    }
}'''

NEW_TILE_FN = '''private func greyboardStyleTileCell(_ cell: NSTableCellView, isPinned: Bool) {
    cell.wantsLayer = true
    cell.layer?.cornerRadius = 10
    cell.layer?.borderWidth = 1.0
    cell.layer?.backgroundColor = NSColor.black.cgColor
    cell.layer?.borderColor = (
        isPinned
        ? NSColor.white.withAlphaComponent(0.28)
        : NSColor.white.withAlphaComponent(0.12)
    ).cgColor
    cell.layer?.shadowColor = NSColor.black.cgColor
    cell.layer?.shadowOpacity = 0.95
    cell.layer?.shadowRadius = 8
    cell.layer?.shadowOffset = CGSize(width: 0, height: -2)
}'''

EDITS = [
    ("pitch-black tiles with deep shadow while keeping board tint and text unchanged", OLD_TILE_FN, NEW_TILE_FN),
]
