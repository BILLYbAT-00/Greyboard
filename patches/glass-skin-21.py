NAME = "glass-skin-21"

OLD_CARD_CLASS = r'''private final class GreyboardImageCardView: NSView {
    let orderPill = NSView(frame: .zero)
    private var isPinnedCard = false
    var targetRow: Int = -1
    var onSelect: ((Int, NSEvent) -> Void)?
    var onDoubleClick: ((Int) -> Void)?

    func configureLift(orderText: String, isPinned: Bool) {
        self.isPinnedCard = isPinned'''

NEW_CARD_CLASS = r'''private final class GreyboardCleanRowView: NSTableRowView {
    override func drawSelection(in dirtyRect: NSRect) {
        // Handled per-card with independent selection states instead of a full-row blue bar
    }

    override var isEmphasized: Bool {
        get { false }
        set {}
    }
}

private final class GreyboardImageCardView: NSView {
    let orderPill = NSView(frame: .zero)
    private var isPinnedCard = false
    private var isSelectedCard = false
    var targetRow: Int = -1
    var onSelect: ((Int, NSEvent) -> Void)?
    var onDoubleClick: ((Int) -> Void)?

    func setSelectedState(_ selected: Bool) {
        self.isSelectedCard = selected
        wantsLayer = true
        layer?.masksToBounds = false
        if selected {
            layer?.borderWidth = 1.5
            layer?.borderColor = NSColor(calibratedWhite: 0.92, alpha: 0.82).cgColor
            layer?.shadowColor = NSColor.white.cgColor
            layer?.shadowOpacity = 0.24
            layer?.shadowRadius = 6
            layer?.shadowOffset = CGSize(width: 0, height: 0)
        } else {
            layer?.borderWidth = 0.75
            layer?.borderColor = (
                isPinnedCard
                ? NSColor.white.withAlphaComponent(0.36)
                : NSColor.white.withAlphaComponent(0.18)
            ).cgColor
            layer?.shadowOpacity = 0.0
        }
    }

    func configureLift(orderText: String, isPinned: Bool) {
        self.isPinnedCard = isPinned'''

OLD_HOVER_EXIT = r'''    override func mouseExited(with event: NSEvent) {
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.14
            orderPill.animator().alphaValue = 0.0
        }
        layer?.borderColor = (
            isPinnedCard
            ? NSColor.white.withAlphaComponent(0.36)
            : NSColor.white.withAlphaComponent(0.18)
        ).cgColor
        layer?.transform = CATransform3DIdentity
    }'''

NEW_HOVER_EXIT = r'''    override func mouseExited(with event: NSEvent) {
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.14
            orderPill.animator().alphaValue = 0.0
        }
        setSelectedState(isSelectedCard)
        layer?.transform = CATransform3DIdentity
    }'''

OLD_SELECT_FN = r'''    private func greyboardHandleSquareSelect(row: Int, event: NSEvent) {
        guard row >= 0, row < filteredEntries.count else { return }
        if event.modifierFlags.contains(.command) {
            if tableView.selectedRowIndexes.contains(row) {
                tableView.deselectRow(row)
            } else {
                tableView.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: true)
            }
        } else if event.modifierFlags.contains(.shift), tableView.selectedRow >= 0 {
            let lo = min(tableView.selectedRow, row)
            let hi = max(tableView.selectedRow, row)
            tableView.selectRowIndexes(IndexSet(integersIn: lo...hi), byExtendingSelection: true)
        } else {
            tableView.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        }
    }'''

NEW_SELECT_FN = r'''    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        return GreyboardCleanRowView()
    }

    private func greyboardHandleSquareSelect(row: Int, event: NSEvent) {
        guard row >= 0, row < filteredEntries.count else { return }
        if event.modifierFlags.contains(.command) {
            if tableView.selectedRowIndexes.contains(row) {
                tableView.deselectRow(row)
            } else {
                tableView.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: true)
            }
        } else if event.modifierFlags.contains(.shift), tableView.selectedRow >= 0 {
            let lo = min(tableView.selectedRow, row)
            let hi = max(tableView.selectedRow, row)
            tableView.selectRowIndexes(IndexSet(integersIn: lo...hi), byExtendingSelection: true)
        } else {
            tableView.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        }
        tableView.reloadData()
    }'''

OLD_CARD_CONFIG = r'''                card.configureLift(orderText: orderText, isPinned: item.history.pinned)
                return card'''

NEW_CARD_CONFIG = r'''                card.configureLift(orderText: orderText, isPinned: item.history.pinned)
                card.setSelectedState(tableView.selectedRowIndexes.contains(targetRow))
                return card'''

EDITS = [
    ("disable default blue row bar and add per-card selection state", OLD_CARD_CLASS, NEW_CARD_CLASS),
    ("preserve selected silver-white border on hover exit", OLD_HOVER_EXIT, NEW_HOVER_EXIT),
    ("use custom clean row view and refresh independent card selection", OLD_SELECT_FN, NEW_SELECT_FN),
    ("apply independent silver-white selection state to each image card", OLD_CARD_CONFIG, NEW_CARD_CONFIG),
]
