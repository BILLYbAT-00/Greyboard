NAME = "glass-skin-9"

OLD_TILE_FN = '''private func greyboardStyleTileCell(_ cell: NSTableCellView, isPinned: Bool) {
    cell.wantsLayer = true
    cell.layer?.cornerRadius = 10
    cell.layer?.borderWidth = 1.0
    cell.layer?.backgroundColor = NSColor(calibratedRed: 0.06, green: 0.07, blue: 0.10, alpha: 0.78).cgColor
    cell.layer?.borderColor = (
        isPinned
        ? NSColor.white.withAlphaComponent(0.32)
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
                field.textColor = NSColor.white.withAlphaComponent(0.96)
            } else {
                field.textColor = NSColor.white.withAlphaComponent(0.72)
            }
        }
    }
}

private func greyboardStyleGlassButton(_ button: NSButton) {
    button.isBordered = false
    button.wantsLayer = true
    button.layer?.cornerRadius = 7
    button.layer?.borderWidth = 0.75
    button.layer?.backgroundColor = NSColor(calibratedRed: 0.06, green: 0.07, blue: 0.10, alpha: 0.68).cgColor
    button.layer?.borderColor = NSColor.white.withAlphaComponent(0.18).cgColor
    button.contentTintColor = .white
}'''

NEW_TILE_FN = '''private func greyboardStyleTileCell(_ cell: NSTableCellView, isPinned: Bool) {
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
}

private func greyboardStyleGlassButton(_ button: NSButton) {
    button.isBordered = false
    button.wantsLayer = true
    button.layer?.cornerRadius = 7
    button.layer?.borderWidth = 0.75
    button.layer?.backgroundColor = NSColor(calibratedWhite: 0.07, alpha: 0.85).cgColor
    button.layer?.borderColor = NSColor.white.withAlphaComponent(0.18).cgColor
    button.contentTintColor = .white
}'''

OLD_SEARCH_ADD = '''        searchField.delegate = self
        searchField.wantsLayer = true
        searchField.layer?.cornerRadius = 8
        searchField.layer?.backgroundColor = NSColor(calibratedRed: 0.06, green: 0.07, blue: 0.10, alpha: 0.68).cgColor
        searchField.layer?.borderWidth = 0.75
        searchField.layer?.borderColor = NSColor.white.withAlphaComponent(0.18).cgColor'''

NEW_SEARCH_ADD = '''        searchField.delegate = self
        searchField.wantsLayer = true
        searchField.layer?.cornerRadius = 8
        searchField.layer?.backgroundColor = NSColor(calibratedWhite: 0.07, alpha: 0.85).cgColor
        searchField.layer?.borderWidth = 0.75
        searchField.layer?.borderColor = NSColor.white.withAlphaComponent(0.18).cgColor'''

EDITS = [
    ("neutral dark charcoal tiles and buttons with higher text legibility", OLD_TILE_FN, NEW_TILE_FN),
    ("neutral dark search bar backing", OLD_SEARCH_ADD, NEW_SEARCH_ADD),
]
