NAME = "glass-skin-15"

OLD_TILE_FN = '''private final class GreyboardGradientTileView: NSView {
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
            NSColor(calibratedWhite: 0.13, alpha: 0.88).cgColor,
            NSColor(calibratedWhite: 0.05, alpha: 0.94).cgColor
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
            : NSColor.white.withAlphaComponent(0.15)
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

private func greyboardSymbolName(for hint: String) -> String {
    let s = hint.lowercased()
    if s.contains("html") || s.contains("xml") { return "chevron.left.forwardslash.chevron.right" }
    if s.contains("code") || s.contains("json") || s.contains("swift") || s.contains("python") || s.contains("shell") || s.contains("</>") { return "curlybraces" }
    if s.contains("url") || s.contains("link") || s.contains("http") || s.contains("↗") { return "link" }
    if s.contains("image") || s.contains("png") || s.contains("jpg") || s.contains("photo") { return "photo" }
    if s.contains("pdf") { return "doc.richtext" }
    if s.contains("doc") || s.contains("word") || s.contains("rtf") { return "doc.text" }
    if s.contains("xls") || s.contains("csv") || s.contains("sheet") { return "tablecells" }
    if s.contains("mail") || s.contains("email") { return "envelope" }
    if s.contains("file") || s.contains("folder") { return "folder" }
    if s.contains("text") || s.contains("markdown") || s == "t" { return "text.alignleft" }
    return "doc.on.clipboard"
}

private func greyboardStyleTileCell(_ cell: NSTableCellView, isPinned: Bool) {
    let backId = NSUserInterfaceItemIdentifier("GreyboardTileBack")
    let iconId = NSUserInterfaceItemIdentifier("GreyboardTileIcon")
    for sub in cell.subviews where sub.identifier == backId || sub.identifier == iconId {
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

    var symbolField: NSTextField?
    var typeHints: [String] = []
    var hasLinkButton = false

    for sub in cell.subviews {
        if let field = sub as? NSTextField {
            field.alphaValue = 1.0
            if field.alignment == .center {
                symbolField = field
                typeHints.append(field.stringValue)
            } else if field.font?.pointSize ?? 12 >= 11 {
                field.textColor = NSColor.white
            } else {
                field.textColor = NSColor(calibratedWhite: 0.78, alpha: 1.0)
                if field.stringValue != "●" {
                    typeHints.append(field.stringValue)
                }
            }
        } else if let btn = sub as? NSButton {
            btn.alphaValue = 1.0
            hasLinkButton = true
        }
    }

    if let sym = symbolField {
        sym.isHidden = true
        if hasLinkButton { typeHints.insert("url", at: 0) }
        let symbolName = greyboardSymbolName(for: typeHints.joined(separator: " "))

        let iconBox = NSView(frame: NSRect(x: 12, y: 13, width: 38, height: 38))
        iconBox.identifier = iconId
        iconBox.wantsLayer = true
        iconBox.layer?.cornerRadius = 9
        iconBox.layer?.backgroundColor = NSColor(calibratedWhite: 1.0, alpha: 0.08).cgColor
        iconBox.layer?.borderWidth = 0.5
        iconBox.layer?.borderColor = NSColor(calibratedWhite: 1.0, alpha: 0.16).cgColor

        let cfg = NSImage.SymbolConfiguration(pointSize: 15, weight: .medium)
        let img = (NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)
            ?? NSImage(systemSymbolName: "doc.on.clipboard", accessibilityDescription: nil))?
            .withSymbolConfiguration(cfg)

        let iv = NSImageView(frame: NSRect(x: 8, y: 8, width: 22, height: 22))
        iv.image = img
        iv.imageScaling = .scaleProportionallyDown
        iv.contentTintColor = .white
        iconBox.addSubview(iv)

        cell.addSubview(iconBox)
    }
}'''

EDITS = [
    ("neutral carbon gradient tiles and minimal solid-white SF Symbol icons", OLD_TILE_FN, NEW_TILE_FN),
]
