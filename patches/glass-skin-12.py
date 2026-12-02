NAME = "glass-skin-12"

OLD_TILE_FN = """    NSLayoutConstraint.activate([
        backView.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 2),
        backView.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -2),
        backView.topAnchor.constraint(equalTo: cell.topAnchor, constant: 2),
        backView.bottomAnchor.constraint(equalTo: cell.bottomAnchor, constant: -2)
    ])
}"""

NEW_TILE_FN = """    NSLayoutConstraint.activate([
        backView.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 2),
        backView.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -2),
        backView.topAnchor.constraint(equalTo: cell.topAnchor, constant: 2),
        backView.bottomAnchor.constraint(equalTo: cell.bottomAnchor, constant: -2)
    ])

    for sub in cell.subviews {
        if let field = sub as? NSTextField {
            field.alphaValue = 1.0
            field.textColor = (field.font?.pointSize ?? 12 >= 11)
                ? NSColor.white
                : NSColor(calibratedWhite: 0.85, alpha: 1.0)
        } else if let btn = sub as? NSButton {
            btn.alphaValue = 1.0
        }
    }
}"""

EDITS = [
    ("move searchField off 0.72 alpha background", "background.addSubview(searchField)", "surfaceHost.addSubview(searchField)"),
    ("move recent button off 0.72 alpha background", "background.addSubview(recent)", "surfaceHost.addSubview(recent)"),
    ("move pinned button off 0.72 alpha background", "background.addSubview(pinned)", "surfaceHost.addSubview(pinned)"),
    ("move clear button off 0.72 alpha background", "background.addSubview(clear)", "surfaceHost.addSubview(clear)"),
    ("move scroll/tableView off 0.72 alpha background", 'background.addSubview(scroll)', 'surfaceHost.addSubview(scroll)'),
    ("force solid opaque text inside tiles", OLD_TILE_FN, NEW_TILE_FN),
]
