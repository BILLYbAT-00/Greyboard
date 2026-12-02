NAME = "glass-skin-14"

OLD_TILE_FN = '''private func greyboardStyleTileCell(_ cell: NSTableCellView, isPinned: Bool) {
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
}'''

NEW_TILE_FN = '''private final class GreyboardGradientTileView: NSView {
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
            NSColor(calibratedRed: 0.12, green: 0.13, blue: 0.16, alpha: 0.86).cgColor,
            NSColor(calibratedRed: 0.055, green: 0.06, blue: 0.08, alpha: 0.92).cgColor
        ]
        gradientLayer.startPoint = CGPoint(x: 0.0, y: 1.0)
        gradientLayer.endPoint = CGPoint(x: 1.0, y: 0.0)
        gradientLayer.borderWidth = 0.75
        layer?.addSublayer(gradientLayer)
    }

    required init?(coder: NSCoder) { fatalError() }

    func configure(isPinned: Bool) {
        gradientLayer.borderColor = (
            isPinned
            ? NSColor.white.withAlphaComponent(0.34)
            : NSColor.white.withAlphaComponent(0.16)
        ).cgColor
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gradientLayer.frame = bounds
        CATransaction.commit()
    }
}

private func greyboardStyleTileCell(_ cell: NSTableCellView, isPinned: Bool) {
    let backId = NSUserInterfaceItemIdentifier("GreyboardTileBack")
    for sub in cell.subviews where sub.identifier == backId {
        sub.removeFromSuperview()
    }

    let backView = GreyboardGradientTileView(frame: .zero)
    backView.identifier = backId
    backView.translatesAutoresizingMaskIntoConstraints = false
    backView.configure(isPinned: isPinned)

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

    for sub in cell.subviews {
        if let field = sub as? NSTextField {
            field.alphaValue = 1.0
            if field.alignment == .center {
                field.wantsLayer = true
                field.layer?.cornerRadius = 8
                field.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.10).cgColor
                field.layer?.borderWidth = 0.5
                field.layer?.borderColor = NSColor.white.withAlphaComponent(0.18).cgColor
                field.textColor = .white
            } else if field.font?.pointSize ?? 12 >= 11 {
                field.textColor = NSColor.white
            } else {
                field.textColor = NSColor(calibratedWhite: 0.82, alpha: 1.0)
            }
        } else if let btn = sub as? NSButton {
            btn.alphaValue = 1.0
        }
    }
}'''

EDITS = [
    ("smoked obsidian gradient tiles with crisp left icon well and solid text", OLD_TILE_FN, NEW_TILE_FN),
]
