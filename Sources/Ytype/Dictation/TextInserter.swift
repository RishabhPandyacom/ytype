import AppKit

/// Inserts text into the frontmost app by briefly borrowing the clipboard
/// and synthesizing Cmd+V, then restoring whatever was on the clipboard.
final class TextInserter {
    /// Called when insertion can't be performed (accessibility missing);
    /// the text is left on the clipboard so the user can paste manually.
    var onInsertBlocked: (() -> Void)?

    func insert(_ text: String) {
        let pasteboard = NSPasteboard.general
        let saved: [NSPasteboardItem] = (pasteboard.pasteboardItems ?? []).map { item in
            let copy = NSPasteboardItem()
            for type in item.types {
                if let data = item.data(forType: type) {
                    copy.setData(data, forType: type)
                }
            }
            return copy
        }

        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)

        guard AXIsProcessTrusted() else {
            // Can't synthesize Cmd+V without Accessibility. Leave the text on
            // the clipboard so a manual ⌘V still gets the dictation.
            DebugLog.log("insert blocked — Accessibility not granted; text left on clipboard")
            onInsertBlocked?()
            return
        }

        // Small settle delay so the user's own modifier keys (the Right ⌥
        // that stopped the recording) are fully released before our Cmd+V.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            self?.postCmdV()
            DebugLog.log("inserted \(text.count) chars via Cmd+V")
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            let pb = NSPasteboard.general
            // Only restore if nothing else claimed the clipboard since our paste.
            guard pb.string(forType: .string) == text else { return }
            pb.clearContents()
            if !saved.isEmpty {
                pb.writeObjects(saved)
            }
        }
    }

    private func postCmdV() {
        guard let source = CGEventSource(stateID: .combinedSessionState) else { return }
        let vKey: CGKeyCode = 9
        let down = CGEvent(keyboardEventSource: source, virtualKey: vKey, keyDown: true)
        down?.flags = .maskCommand
        let up = CGEvent(keyboardEventSource: source, virtualKey: vKey, keyDown: false)
        up?.flags = .maskCommand
        down?.post(tap: .cghidEventTap)
        usleep(15_000)
        up?.post(tap: .cghidEventTap)
    }
}
