import AppKit
import ApplicationServices
import Carbon

enum DocumentApp: String {
    case preview = "com.apple.preview"
    case word = "com.microsoft.word"
    case excel = "com.microsoft.excel"
    case powerPoint = "com.microsoft.powerpoint"

    init?(_ app: NSRunningApplication?) {
        self.init(bundleID: app?.bundleIdentifier)
    }

    init?(bundleID: String?) {
        guard let bundleID else { return nil }
        self.init(rawValue: bundleID.lowercased())
    }
}

struct Focus {
    let element: AXUIElement
    let role: String
    let editable: Bool
    let applicationName: String
    private let documentWindow: AXUIElement?
    let documentApp: DocumentApp?
    let pid: pid_t

    static func configureMessagingTimeout() {
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 0.12)
    }

    static func current() -> Focus? {
        guard AXIsProcessTrusted(), !IsSecureEventInputEnabled(),
              let app = NSWorkspace.shared.frontmostApplication, app.processIdentifier != getpid(),
              app.bundleIdentifier != "com.apple.loginwindow" else {
            return nil
        }
        return focusedElement(of: app)
    }

    private static func focusedElement(of app: NSRunningApplication) -> Focus? {
        let application = AXUIElementCreateApplication(app.processIdentifier)
        let document = DocumentApp(app)
        let window = document != nil ? elementAttribute(application, kAXFocusedWindowAttribute)
            ?? elementAttribute(application, kAXMainWindowAttribute)
            ?? application : nil
        var focused = elementAttribute(application, kAXFocusedUIElementAttribute)
        if document != nil, focused == nil,
           let systemFocus = elementAttribute(AXUIElementCreateSystemWide(), kAXFocusedUIElementAttribute) {
            var pid: pid_t = 0
            if AXUIElementGetPid(systemFocus, &pid) == .success, pid == app.processIdentifier {
                focused = systemFocus
            }
        }
        guard let element = focused ?? window, !isProtected(element) else { return nil }
        let role = attribute(element, kAXRoleAttribute) as? String ?? kAXUnknownRole
        // Word pages and Excel cell editors can be AXEnabled=false even with readable
        // selections. Allow these document objects for selection only, never replacement.
        let enabled = attribute(element, kAXEnabledAttribute) as? Bool != false
        guard enabled || document == .preview || (document != nil &&
            [kAXTextAreaRole, kAXLayoutAreaRole, kAXCellRole, kAXGroupRole].contains(role)) else { return nil }
        let textRole = [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole].contains(role)
        // An Office document can advertise a writable text area whose value is the entire document.
        let officeArea = document != nil && document != .preview && role == kAXTextAreaRole
        let editable = enabled && textRole && !officeArea && (isSettable(element, kAXValueAttribute) ||
            ((document != .preview || role != kAXTextAreaRole) && isSettable(element, kAXSelectedTextAttribute)))
        let useDocument = document != nil && (!editable || document != .preview)
        return Focus(element: element, role: role, editable: editable,
                     applicationName: app.localizedName ?? role, documentWindow: editable ? nil : window,
                     documentApp: useDocument ? document : nil, pid: app.processIdentifier)
    }

    func matches(_ other: Focus) -> Bool {
        guard pid == other.pid, documentApp == other.documentApp, editable == other.editable else { return false }
        if let documentWindow, let otherWindow = other.documentWindow {
            return CFEqual(documentWindow, otherWindow)
        }
        return CFEqual(element, other.element)
    }

    var text: String? {
        guard editable else { return nil }
        return Self.attribute(element, kAXValueAttribute) as? String
    }

    var selection: String? {
        if documentApp == .preview, let documentWindow {
            return Self.previewSelection(focused: element, window: documentWindow)
        }
        var candidate = element
        for _ in 0..<5 {
            if let text = Self.selectedText(in: candidate, stopOnEmpty: documentApp == nil) {
                return text.isEmpty ? nil : text
            }
            guard !editable, let parent = Self.elementAttribute(candidate, kAXParentAttribute),
                  !CFEqual(candidate, parent) else { break }
            candidate = parent
        }
        if documentApp == .word && [kAXSplitGroupRole, kAXScrollAreaRole, kAXLayoutAreaRole, kAXGroupRole].contains(role) {
            return Self.wordSelection(in: element)
        }
        return nil
    }

    private static func isProtected(_ element: AXUIElement) -> Bool {
        attribute(element, kAXSubroleAttribute) as? String == kAXSecureTextFieldSubrole ||
            attribute(element, "AXProtectedContent") as? Bool == true
    }

    private static func children(_ element: AXUIElement, limit: Int) -> [AXUIElement] {
        var raw: CFArray?
        guard AXUIElementCopyAttributeValues(element, kAXChildrenAttribute as CFString, 0, limit, &raw) == .success
        else { return [] }
        return raw as? [AXUIElement] ?? []
    }

    // After switching back to Word the pane, rather than the page, may have focus.
    private static func wordSelection(in pane: AXUIElement) -> String? {
        var queue = [pane]
        let containers = [kAXSplitGroupRole, kAXGroupRole, kAXScrollAreaRole, kAXLayoutAreaRole]
        for _ in 0..<18 {
            guard !queue.isEmpty else { break }
            let node = queue.removeFirst()
            guard let role = attribute(node, kAXRoleAttribute) as? String else { continue }
            if role == kAXTextAreaRole, !isProtected(node), let selected = selectedText(in: node) {
                return selected
            }
            if containers.contains(role) {
                queue.append(contentsOf: children(node, limit: 6))
            }
        }
        return nil
    }

    private static func cellText(_ cell: AXUIElement) -> String? {
        guard attribute(cell, kAXRoleAttribute) as? String == kAXCellRole, !isProtected(cell) else { return nil }
        if let value = string(attribute(cell, kAXValueAttribute)) { return value }
        // Excel 16.115 exposes the value on the group inside the selected AXCell.
        for node in children(cell, limit: 4) {
            guard let role = attribute(node, kAXRoleAttribute) as? String,
                  [kAXGroupRole, kAXTextAreaRole, kAXStaticTextRole].contains(role), !isProtected(node) else { continue }
            if let value = string(attribute(node, kAXValueAttribute)) { return value }
        }
        return nil
    }

    // Only query the grid after a selection gesture or an explicit request. Moving between
    // cells with the arrow keys should not send the contents of each visited cell.
    var excelCells: String? {
        guard documentApp == .excel else { return nil }
        var candidate = element
        let key = kAXSelectedCellsAttribute as CFString
        for _ in 0..<5 {
            var count = 0
            if AXUIElementGetAttributeValueCount(candidate, key, &count) == .success, count > 0 {
                var raw: CFArray?
                guard count <= 64,
                      AXUIElementCopyAttributeValues(candidate, key, 0, count, &raw) == .success,
                      let cells = raw as? [AXUIElement], cells.count == count else { return nil }
                var output = ""
                var previousRow: CFIndex?
                for (index, cell) in cells.enumerated() {
                    guard let text = Self.cellText(cell) else { return nil }
                    if count > 1 {
                        var row = CFRange()
                        guard let range = Self.attribute(cell, kAXRowIndexRangeAttribute),
                              CFGetTypeID(range) == AXValueGetTypeID(),
                              AXValueGetValue(range as! AXValue, .cfRange, &row) else { return nil }
                        if index > 0 { output += previousRow == row.location ? "\t" : "\n" }
                        previousRow = row.location
                    }
                    output += text
                    guard output.utf16.count <= sourceLimit else { return nil }
                }
                return output.isEmpty ? nil : output
            }
            guard let parent = Self.elementAttribute(candidate, kAXParentAttribute),
                  !CFEqual(candidate, parent) else { break }
            candidate = parent
        }
        return nil
    }

    private static func previewSelection(focused: AXUIElement, window: AXUIElement) -> String? {
        // Preview's PDF view can expose the selection on a descendant of the window.
        let containers: Set<String> = [kAXApplicationRole, kAXWindowRole, kAXSplitGroupRole, kAXScrollAreaRole, kAXLayoutAreaRole,
                                       kAXLayoutItemRole, kAXGroupRole, "AXPage", "AXDocument", kAXUnknownRole]
        var queue = [focused, window]
        var visited = Set<AXUIElement>()
        for _ in 0..<24 {
            guard !queue.isEmpty else { break }
            let candidate = queue.removeFirst()
            guard visited.insert(candidate).inserted,
                  let role = attribute(candidate, kAXRoleAttribute) as? String,
                  containers.contains(role) || [kAXStaticTextRole, kAXTextAreaRole].contains(role) else { continue }
            if let selected = selectedText(in: candidate) { return selected }
            guard containers.contains(role) else { continue }
            for attribute in [kAXVisibleChildrenAttribute, kAXChildrenAttribute] {
                var children: CFArray?
                if AXUIElementCopyAttributeValues(candidate, attribute as CFString, 0, 12, &children) == .success,
                   let items = children as? [AXUIElement], !items.isEmpty {
                    queue.append(contentsOf: items)
                    break
                }
            }
        }
        return nil
    }

    private static func selectedText(in element: AXUIElement, stopOnEmpty: Bool = false) -> String? {
        if let text = string(attribute(element, kAXSelectedTextAttribute)), stopOnEmpty || !text.isEmpty { return text }
        for name in [kAXSelectedTextRangeAttribute, "AXSelectedTextMarkerRange"] {
            guard let range = attribute(element, name) else { continue }
            let isMarker = name == "AXSelectedTextMarkerRange"
            if !isMarker {
                var value = CFRange()
                guard CFGetTypeID(range) == AXValueGetTypeID(),
                      AXValueGetValue(range as! AXValue, .cfRange, &value) else { continue }
                if value.length <= 0 {
                    if stopOnEmpty { return "" }
                    continue
                }
            }
            let lookup = isMarker ? "AXStringForTextMarkerRange" : kAXStringForRangeParameterizedAttribute
            if let text = parameterized(element, lookup, range), !text.isEmpty { return text }
            if !isMarker, let text = parameterized(element, kAXAttributedStringForRangeParameterizedAttribute, range),
               !text.isEmpty { return text }
        }
        return nil
    }

    private static func string(_ value: CFTypeRef?) -> String? {
        (value as? String) ?? (value as? NSAttributedString)?.string
    }

    var point: NSPoint? {
        guard let rawRange = Self.attribute(element, kAXSelectedTextRangeAttribute),
              CFGetTypeID(rawRange) == AXValueGetTypeID(),
              let screen = NSScreen.screens.first else { return nil }
        var caret = CFRange()
        guard AXValueGetValue(rawRange as! AXValue, .cfRange, &caret) else { return nil }
        caret.length = 0
        guard let parameter = AXValueCreate(.cfRange, &caret) else { return nil }
        var rawBounds: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(element, kAXBoundsForRangeParameterizedAttribute as CFString,
                                                         parameter, &rawBounds) == .success,
              let rawBounds, CFGetTypeID(rawBounds) == AXValueGetTypeID() else { return nil }
        var bounds = CGRect.zero
        guard AXValueGetValue(rawBounds as! AXValue, .cgRect, &bounds),
              !bounds.isNull, !bounds.isInfinite, bounds.origin.x.isFinite, bounds.origin.y.isFinite,
              bounds != .zero else { return nil }
        return NSPoint(x: bounds.minX, y: screen.frame.maxY - bounds.maxY)
    }

    func replace(_ expected: String, with newText: String) -> Bool {
        guard let live = Self.current(), matches(live), let value = live.text, identical(value, expected),
              Self.isSettable(live.element, kAXSelectedTextRangeAttribute),
              Self.isSettable(live.element, kAXSelectedTextAttribute),
              let originalRange = Self.attribute(live.element, kAXSelectedTextRangeAttribute) else { return false }
        var fullRange = CFRange(location: 0, length: expected.utf16.count)
        guard let range = AXValueCreate(.cfRange, &fullRange),
              AXUIElementSetAttributeValue(live.element, kAXSelectedTextRangeAttribute as CFString, range) == .success else {
            return false
        }
        guard let target = Self.current(), live.matches(target) else { return false }
        guard let selected = target.selection, identical(selected, expected),
              let whole = target.text, identical(whole, expected),
              AXUIElementSetAttributeValue(target.element, kAXSelectedTextAttribute as CFString, newText as CFString) == .success else {
            AXUIElementSetAttributeValue(live.element, kAXSelectedTextRangeAttribute as CFString, originalRange)
            return false
        }
        if let updated = target.text, identical(updated, newText) {
            var caretRange = CFRange(location: newText.utf16.count, length: 0)
            if let caret = AXValueCreate(.cfRange, &caretRange) {
                AXUIElementSetAttributeValue(target.element, kAXSelectedTextRangeAttribute as CFString, caret)
            }
            return true
        }
        return false
    }

    private static func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &result) == .success else { return nil }
        return result
    }

    private static func elementAttribute(_ element: AXUIElement, _ name: String) -> AXUIElement? {
        guard let value = attribute(element, name), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    private static func parameterized(_ element: AXUIElement, _ name: String, _ parameter: CFTypeRef) -> String? {
        var result: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(element, name as CFString, parameter, &result) == .success else {
            return nil
        }
        return string(result)
    }

    private static func isSettable(_ element: AXUIElement, _ name: String) -> Bool {
        var settable = DarwinBoolean(false)
        return AXUIElementIsAttributeSettable(element, name as CFString, &settable) == .success && settable.boolValue
    }
}
