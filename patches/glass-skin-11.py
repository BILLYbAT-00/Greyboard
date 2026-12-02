NAME = "glass-skin-11"

OLD_TILE_FN = '''private func greyboardStyleTileCell(_ cell: NSTableCellView, isPinned: Bool) {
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

NEW_TILE_FN = '''private func greyboardStyleTileCell(_ cell: NSTableCellView, isPinned: Bool) {
    let backId = NSUserInterfaceItemIdentifier("GreyboardTileBack")
    for sub in cell.subviews where sub.identifier == backId {
        sub.removeFromSuperview()
    }

    let backView = NSView(frame: .zero)
    backView.identifier = backId
    backView.translatesAutoresizingMaskIntoConstraints = false
    backView.wantsLayer = true
    backView.layer?.cornerRadius = 10
    backView.layer?.backgroundColor = NSColor(calibratedWhite: 0.0, alpha: 1.0).cgColor
    backView.layer?.borderWidth = 1.0
    backView.layer?.borderColor = (
        isPinned
        ? NSColor.white.withAlphaComponent(0.32)
        : NSColor.white.withAlphaComponent(0.15)
    ).cgColor
    backView.layer?.shadowColor = NSColor.black.cgColor
    backView.layer?.shadowOpacity = 1.0
    backView.layer?.shadowRadius = 10
    backView.layer?.shadowOffset = CGSize(width: 0, height: -3)

    if let firstSub = cell.subviews.first {
        cell.addSubview(backView, positioned: .below, relativeTo: firstSub)
    } else {
        cell.addSubview(backView)
    }

    NSLayoutConstraint.activate([
        backView.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 2),
        backView.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -2),
        backView.topAnchor.constraint(equalTo: cell.topAnchor, constant: 2),
        backView.bottomAnchor.constraint(equalTo: cell.bottomAnchor, constant: -2)
    ])
}'''

EDITS = [
    ("pitch-black Auto Layout tile backing view", OLD_TILE_FN, NEW_TILE_FN),
]
