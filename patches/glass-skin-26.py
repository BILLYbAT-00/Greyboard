NAME = "glass-skin-26"

OLD_PASTE_SELECTED = r'''    @objc private func greyboardPasteSelectedItems() {
        let rows = tableView.selectedRowIndexes.sorted().filter { $0 >= 0 && $0 < filteredEntries.count }
        guard !rows.isEmpty else { return }
        if rows.count == 1 {
            restore(filteredEntries[rows[0]].history)
            pasteIntoPreviousApplication()
            return
        }
        for (i, r) in rows.enumerated() {
            let entry = filteredEntries[r]
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.22) { [weak self] in
                guard let self = self else { return }
                self.restore(entry.history)
                self.pasteIntoPreviousApplication()
            }
        }
    }'''

NEW_PASTE_SELECTED = r'''    @objc private func greyboardPasteSelectedItems() {
        let rows = tableView.selectedRowIndexes.sorted().filter { $0 >= 0 && $0 < filteredEntries.count }
        guard !rows.isEmpty else { return }
        let itemsToPaste = rows.map { filteredEntries[$0].history }
        tableView.deselectAll(nil)

        if itemsToPaste.count == 1 {
            restore(itemsToPaste[0])
            pasteIntoPreviousApplication()
            return
        }
        for (i, historyItem) in itemsToPaste.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.22) { [weak self] in
                guard let self = self else { return }
                self.restore(historyItem)
                self.pasteIntoPreviousApplication()
            }
        }
    }'''

OLD_HIDE_FN = r'''    func hideClipboardPopover() {
        if greyboardIsStayActive() && !greyboardAllowForceHide {
            return
        }
        window?.orderOut(nil)
    }'''

NEW_HIDE_FN = r'''    func hideClipboardPopover() {
        if greyboardIsStayActive() && !greyboardAllowForceHide {
            return
        }
        tableView.deselectAll(nil)
        window?.orderOut(nil)
    }'''

OLD_CLEAR_ALL = r'''    func clearAll() {
        guard !entries.isEmpty else {
            return
        }

        let removed =
            entries

        let count =
            removed.count

        // Move all current history into Bin.
        binEntries(
            removed.map {
                $0.history
            }
        )

        entries.removeAll()
        filteredEntries.removeAll()

        tableView.deselectAll(nil)
        tableView.reloadData()

        saveHistory()

        print(
            "[Greyboard] CLEAR ALL — \(count) item(s) moved to Bin."
        )
    }'''

NEW_CLEAR_ALL = r'''    func clearAll() {
        guard !entries.isEmpty else {
            return
        }

        let removed =
            entries

        let count =
            removed.count

        // Mark all current screenshots in screenshotFolder as cleared so scanScreenshots() won't re-import them.
        let fm = FileManager.default
        if let files = try? fm.contentsOfDirectory(
            at: screenshotFolder,
            includingPropertiesForKeys: [.isRegularFileKey, .creationDateKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) {
            for url in files where url.pathExtension.lowercased() == "png" {
                guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .creationDateKey, .contentModificationDateKey]),
                      values.isRegularFile == true,
                      let creationDate = values.creationDate,
                      let data = try? Data(contentsOf: url) else {
                    continue
                }
                let modDate = values.contentModificationDate ?? creationDate
                let key = screenshotKey(url: url, data: data, creationDate: creationDate, modificationDate: modDate)
                clearedScreenshotKeys.insert(key)
            }
            saveClearedScreenshotKeys()
        }

        // Move all current history into Bin.
        binEntries(
            removed.map {
                $0.history
            }
        )

        entries.removeAll()
        filteredEntries.removeAll()

        tableView.deselectAll(nil)
        tableView.reloadData()

        saveHistory()

        print(
            "[Greyboard] CLEAR ALL — \(count) item(s) moved to Bin."
        )
    }'''

EDITS = [
    ("deselect rows immediately when pasting selected items", OLD_PASTE_SELECTED, NEW_PASTE_SELECTED),
    ("deselect rows when hiding clipboard popover", OLD_HIDE_FN, NEW_HIDE_FN),
    ("record cleared screenshot keys in clearAll so watcher does not re-import them", OLD_CLEAR_ALL, NEW_CLEAR_ALL),
]
