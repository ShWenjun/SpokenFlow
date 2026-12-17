import AppKit

@MainActor
enum PanelPlacement {
    enum Kind: String, CaseIterable {
        case expanded = "translationPanelOrigin"
        case bubble = "translationBubbleOrigin"
    }

    static func expanded(size: NSSize, near anchor: NSPoint? = nil) -> NSRect {
        desktop.restore(.expanded, size: size, near: anchor)
    }

    static func bubble(size: NSSize, near anchor: NSPoint? = nil) -> NSRect {
        desktop.restore(.bubble, size: size, near: anchor)
    }

    static func snapBubble(_ frame: NSRect) -> NSRect {
        desktop.constrain(frame, kind: .bubble)
    }

    static func constrain(_ frame: NSRect) -> NSRect {
        desktop.constrain(frame, kind: .expanded)
    }

    static func recall(size: NSSize) -> NSRect {
        desktop.recall(size: size)
    }

    static func rememberExpanded(_ frame: NSRect) { desktop.remember(frame, kind: .expanded) }
    static func rememberBubble(_ frame: NSRect) { desktop.remember(frame, kind: .bubble) }
    static func reset() { desktop.reset() }

    private static var desktop: Desktop {
        let displays = NSScreen.screens.compactMap { screen -> Display? in
            let visible = screen.visibleFrame
            guard !visible.isEmpty else { return nil }
            return Display(id: displayID(for: screen), frame: screen.frame, visible: visible)
        }
        return Desktop(displays: displays, mouse: NSEvent.mouseLocation, defaults: .standard)
    }

    private static func displayID(for screen: NSScreen) -> String {
        guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
            return screen.localizedName
        }
        // The numeric display ID may change when a monitor is reconnected.
        guard let uuid = CGDisplayCreateUUIDFromDisplayID(number.uint32Value)?.takeRetainedValue() else {
            return number.stringValue
        }
        return CFUUIDCreateString(nil, uuid) as String
    }

    struct Display {
        let id: String
        let frame: NSRect
        let visible: NSRect

        func fit(_ requested: NSRect, kind: Kind) -> NSRect {
            let width = min(requested.width, visible.width)
            let height = min(requested.height, visible.height)
            let x = min(max(requested.minX, visible.minX), visible.maxX - width)
            let y = min(max(requested.minY, visible.minY), visible.maxY - height)
            guard kind == .bubble else { return NSRect(x: x, y: y, width: width, height: height) }
            let dx = min(8, (visible.width - width) / 2)
            let dy = min(8, (visible.height - height) / 2)
            let left = requested.midX < visible.midX
            return NSRect(x: left ? visible.minX + dx : visible.maxX - dx - width,
                          y: min(max(y, visible.minY + dy), visible.maxY - dy - height),
                          width: width, height: height)
        }

        func rightCenter(size: NSSize) -> NSRect {
            let margin = min(8, max(0, (visible.width - size.width) / 2))
            return fit(NSRect(x: visible.maxX - size.width - margin, y: visible.midY - size.height / 2,
                              width: size.width, height: size.height), kind: .expanded)
        }
    }

    // Keep the full screen bounds for hit testing and the visible bounds for placement.
    // A pointer over the menu bar or Dock must still identify the correct display.
    struct Desktop {
        let displays: [Display]
        let mouse: NSPoint
        let defaults: UserDefaults

        private func display(at point: NSPoint) -> Display? {
            displays.first { $0.frame.contains(point) }
        }

        private func display(for frame: NSRect) -> Display? {
            if let screen = display(at: NSPoint(x: frame.midX, y: frame.midY)) { return screen }
            var largest: CGFloat = 0
            var best: Display?
            for screen in displays {
                let overlap = screen.frame.intersection(frame)
                let area = overlap.width * overlap.height
                if area > largest {
                    largest = area
                    best = screen
                }
            }
            return best
        }

        func recall(size: NSSize) -> NSRect {
            (display(at: mouse) ?? displays.first)?.rightCenter(size: size) ?? NSRect(origin: .zero, size: size)
        }

        func constrain(_ frame: NSRect, kind: Kind) -> NSRect {
            guard let screen = display(for: frame) else {
                return displays.first?.rightCenter(size: frame.size) ?? frame
            }
            return screen.fit(frame, kind: kind)
        }

        func remember(_ frame: NSRect, kind: Kind) {
            guard let screen = display(for: frame), !frame.isEmpty else { return }
            let fitted = screen.fit(frame, kind: kind)
            defaults.set(["display": screen.id, "visible": NSStringFromRect(screen.visible),
                          "frame": NSStringFromRect(fitted)], forKey: kind.rawValue)
        }

        func reset() {
            for kind in Kind.allCases { defaults.removeObject(forKey: kind.rawValue) }
        }

        func restore(_ kind: Kind, size: NSSize, near anchor: NSPoint?) -> NSRect {
            guard let primary = displays.first else { return NSRect(origin: .zero, size: size) }
            if let saved = defaults.dictionary(forKey: kind.rawValue) as? [String: String],
               let screenID = saved["display"], let oldBounds = saved["visible"].map(NSRectFromString),
               let old = saved["frame"].map(NSRectFromString), !oldBounds.isEmpty, !old.isEmpty {
                guard let screen = displays.first(where: { $0.id == screenID }) else {
                    return primary.rightCenter(size: size)
                }
                // Preserve the relative position when a monitor moves or changes resolution.
                var origin = old.origin
                if oldBounds != screen.visible || (kind == .bubble && size != old.size) {
                    let x = (old.midX - oldBounds.minX) / oldBounds.width
                    let y = (old.midY - oldBounds.minY) / oldBounds.height
                    origin = NSPoint(x: screen.visible.minX + x * screen.visible.width - size.width / 2,
                                     y: screen.visible.minY + y * screen.visible.height - size.height / 2)
                }
                return screen.fit(NSRect(origin: origin, size: size), kind: kind)
            }
            // Older versions stored one unqualified point for the translation window.
            if kind == .expanded, let value = defaults.string(forKey: kind.rawValue) {
                return constrain(NSRect(origin: NSPointFromString(value), size: size), kind: kind)
            }
            let point = anchor.flatMap { display(at: $0) == nil ? nil : $0 } ?? mouse
            let screen = display(at: point) ?? primary
            if kind == .bubble && anchor == nil { return screen.rightCenter(size: size) }
            let origin = kind == .bubble
                ? NSPoint(x: point.x - size.width / 2, y: point.y - size.height / 2)
                : NSPoint(x: point.x + 12, y: point.y - size.height - 12)
            return screen.fit(NSRect(origin: origin, size: size), kind: kind)
        }
    }
}
