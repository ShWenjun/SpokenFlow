import AppKit
import Carbon
import CoreGraphics

@MainActor
enum SelectionClipboard {
    private static let backupLimit = 8 * 1_024 * 1_024
    private static var copying = false

    static func readSelection(in focus: Focus) async -> String? {
        guard !copying, focus.documentApp != nil,
              let live = Focus.current(), live.matches(focus),
              let pressed = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_ANSI_C), keyDown: true),
              let released = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_ANSI_C), keyDown: false) else { return nil }
        copying = true
        defer { copying = false }

        let pid = focus.pid
        let board = NSPasteboard.general
        if #available(macOS 15.4, *), board.accessBehavior == .alwaysDeny { return nil }
        let originalCount = board.changeCount
        guard let original = snapshot(board), board.changeCount == originalCount,
              !Task.isCancelled, let current = Focus.current(), current.matches(focus) else { return nil }

        pressed.flags = .maskCommand
        released.flags = .maskCommand
        pressed.postToPid(pid)
        released.postToPid(pid)

        for _ in 0..<22 {
            // Let the target process Copy and finish restoration even if the translation is cancelled.
            await withCheckedContinuation { continuation in
                DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(18)) {
                    continuation.resume()
                }
            }
            let count = board.changeCount
            if count == originalCount { continue }
            guard count == originalCount + 1, NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else {
                return nil
            }
            let selected = selectedText(from: board)
            guard board.changeCount == count else { return nil }
            let cleared = board.clearContents()
            if !original.isEmpty, board.changeCount == cleared { board.writeObjects(original) }
            return Task.isCancelled ? nil : selected
        }
        return nil
    }

    static func selectedText(from board: NSPasteboard) -> String? {
        if let text = board.string(forType: .string), !text.isEmpty { return text }
        // Excel can publish just TSV. Other Office editors may only expose UTF-16 or rich text.
        for type in ["public.utf16-external-plain-text", "public.utf16-plain-text", "public.tab-separated-values-text"] {
            guard let data = board.data(forType: .init(type)), data.count <= backupLimit else { continue }
            let encoding: String.Encoding = type.contains("utf16") ? .utf16 : .utf8
            if let text = String(data: data, encoding: encoding), !text.isEmpty { return text }
        }
        guard let data = board.data(forType: .rtf), data.count <= backupLimit else { return nil }
        return NSAttributedString(rtf: data, documentAttributes: nil)?.string
    }

    private static func snapshot(_ board: NSPasteboard) -> [NSPasteboardItem]? {
        guard let items = board.pasteboardItems else { return nil }
        var remaining = backupLimit
        var backup: [NSPasteboardItem] = []
        for original in items {
            let copy = NSPasteboardItem()
            guard !original.types.isEmpty else { return nil }
            for type in original.types {
                let identifier = type.rawValue.lowercased()
                guard !identifier.contains("promis"), !identifier.contains("concealed"), type != .fileURL,
                      let data = original.data(forType: type),
                      data.count <= remaining, copy.setData(data, forType: type) else { return nil }
                remaining -= data.count
            }
            backup.append(copy)
        }
        return backup
    }
}
