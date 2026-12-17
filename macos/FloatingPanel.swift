import AppKit

private final class PanelButton: NSButton {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private final class ModeSwitch: NSSegmentedControl {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private final class PanelHeader: NSStackView {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
}

private final class BubbleButton: NSButton {
    var menuProvider: (() -> NSMenu?)?
    var dotColor: NSColor = .systemGray { didSet { needsDisplay = true } }
    private var dragStart: (point: NSPoint, origin: NSPoint)?
    private var moved = false
    private var hover: NSTrackingArea?
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let circle = NSBezierPath(ovalIn: bounds.insetBy(dx: 1, dy: 1))
        NSGraphicsContext.saveGraphicsState()
        circle.addClip()
        NSGradient(starting: .systemBlue, ending: .systemTeal)?.draw(in: bounds, angle: -45)
        // The Dock icon includes transparent padding around the square artwork.
        let inset = -bounds.width * 0.046
        NSApp.applicationIconImage?.draw(in: bounds.insetBy(dx: inset, dy: inset))
        NSGraphicsContext.restoreGraphicsState()
        NSColor.white.withAlphaComponent(0.68).setStroke()
        circle.lineWidth = 1
        circle.stroke()

        let d = bounds.width * 0.26
        let dot = NSBezierPath(ovalIn: NSRect(x: bounds.width - d - 2, y: 2, width: d, height: d))
        dotColor.setFill()
        dot.fill()
        NSColor.white.setStroke()
        dot.lineWidth = 1.6
        dot.stroke()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hover { removeTrackingArea(hover) }
        let area = NSTrackingArea(rect: .zero, options: [.activeAlways, .inVisibleRect, .mouseEnteredAndExited],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        hover = area
    }

    func updateOpacity() {
        guard let window else { return }
        window.alphaValue = window.frame.contains(NSEvent.mouseLocation) ? 1 : 0.65
    }

    override func mouseEntered(with event: NSEvent) { window?.alphaValue = 1 }
    override func mouseExited(with event: NSEvent) { if dragStart == nil { window?.alphaValue = 0.65 } }

    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control) { rightMouseDown(with: event); return }
        guard let window else { return }
        dragStart = (NSEvent.mouseLocation, window.frame.origin)
        moved = false
        window.alphaValue = 1
    }

    override func mouseDragged(with event: NSEvent) {
        guard let dragStart else { return }
        let point = NSEvent.mouseLocation
        let dx = point.x - dragStart.point.x, dy = point.y - dragStart.point.y
        guard moved || hypot(dx, dy) >= 4 else { return }
        moved = true
        window?.setFrameOrigin(NSPoint(x: dragStart.origin.x + dx, y: dragStart.origin.y + dy))
    }

    override func mouseUp(with event: NSEvent) {
        guard let window, dragStart != nil else { return }
        dragStart = nil
        if moved {
            window.setFrame(PanelPlacement.snapBubble(window.frame), display: true)
            PanelPlacement.rememberBubble(window.frame)
            updateOpacity()
        } else {
            sendAction(action, to: target)
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        guard let menu = menuProvider?() else { return }
        NSMenu.popUpContextMenu(menu, with: event, for: self)
        updateOpacity()
    }
}

@MainActor
final class TranslationPanel: NSObject, NSWindowDelegate {
    static let diameters = [32, 40, 48, 56]
    static let defaultSize = NSSize(width: 410, height: 186)
    private let defaults = UserDefaults.standard
    private let panel = NSPanel(contentRect: NSRect(origin: .zero, size: defaultSize),
                                styleMask: [.borderless, .resizable, .nonactivatingPanel],
                                backing: .buffered, defer: false)
    private let bubble = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 40, height: 40),
                                 styleMask: [.borderless, .nonactivatingPanel],
                                 backing: .buffered, defer: false)
    private let ball = BubbleButton()
    private let caption = NSTextField(labelWithString: "")
    private let pair = NSTextField(labelWithString: "")
    private let body = NSTextView()
    private let translate = PanelButton(title: "翻译", target: nil, action: nil)
    private let copy = PanelButton(title: "复制", target: nil, action: nil)
    private let trigger = ModeSwitch(labels: ["自动", "手动"], trackingMode: .selectOne, target: nil, action: nil)
    private var repositioning = false
    private var paused = true
    var onCollapse: (() -> Void)?
    var onDismiss: (() -> Void)?
    var onTranslate: (() -> Void)?
    var onExpand: (() -> Void)?
    var onTrigger: ((TranslationTrigger) -> Void)?
    var onResume: (() -> Void)?
    var menuProvider: (() -> NSMenu?)? {
        get { ball.menuProvider }
        set { ball.menuProvider = newValue }
    }
    var isVisible: Bool { panel.isVisible }
    var diameter: Int {
        let value = defaults.integer(forKey: "translationBubbleDiameter")
        return Self.diameters.contains(value) ? value : 40
    }
    private var bubbleSize: NSSize { NSSize(width: diameter, height: diameter) }

    override init() {
        super.init()
        for window in [panel, bubble] {
            window.isReleasedWhenClosed = false
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = true
            window.isFloatingPanel = true
            window.becomesKeyOnlyIfNeeded = true
            window.hidesOnDeactivate = false
            window.animationBehavior = .none
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]
            window.isRestorable = false
        }
        bubble.title = "SpokenFlow 悬浮球"
        bubble.level = .statusBar
        bubble.isMovable = false
        ball.title = ""
        ball.isBordered = false
        ball.target = self
        ball.action = #selector(expand)
        bubble.contentView = ball

        panel.title = "SpokenFlow 翻译"
        panel.level = .floating
        panel.minSize = NSSize(width: 356, height: 144)
        panel.isMovableByWindowBackground = true
        buildContent()
        if let size = defaults.string(forKey: "translationPanelSize").map(NSSizeFromString),
           size.width >= panel.minSize.width, size.height >= panel.minSize.height {
            panel.setContentSize(size)
        }
        panel.delegate = self
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    private func headerButton(_ symbol: String, _ title: String, _ handler: Selector) -> NSButton {
        let button = PanelButton(title: title, target: self, action: handler)
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
        button.imagePosition = .imageOnly
        button.isBordered = false
        button.contentTintColor = .secondaryLabelColor
        button.toolTip = title
        button.setAccessibilityLabel(title)
        button.widthAnchor.constraint(equalToConstant: 25).isActive = true
        button.heightAnchor.constraint(equalToConstant: 25).isActive = true
        return button
    }

    private func buildContent() {
        let glass = NSVisualEffectView(frame: panel.contentView!.bounds)
        glass.blendingMode = .behindWindow
        glass.material = .popover
        glass.state = .active
        glass.wantsLayer = true
        glass.layer?.cornerRadius = 16
        glass.layer?.cornerCurve = .continuous
        glass.layer?.masksToBounds = true
        glass.layer?.borderWidth = 0.6
        glass.layer?.borderColor = NSColor.white.withAlphaComponent(0.35).cgColor
        panel.contentView = glass

        let icon = NSImageView(image: NSApp.applicationIconImage)
        icon.imageScaling = .scaleProportionallyUpOrDown
        let brand = NSTextField(labelWithString: "SpokenFlow")
        brand.font = .systemFont(ofSize: 14, weight: .semibold)
        brand.textColor = .systemBlue
        brand.setContentHuggingPriority(.defaultLow, for: .horizontal)
        trigger.controlSize = .small
        trigger.target = self
        trigger.action = #selector(changeTrigger)
        trigger.setAccessibilityLabel("翻译方式")
        trigger.setToolTip("停笔或划词后自动翻译", forSegment: 0)
        trigger.setToolTip("点击「翻译」才会发送原文", forSegment: 1)
        let header = PanelHeader(views: [icon, brand, trigger,
            headerButton("minus", "收起为悬浮球", #selector(minimize)),
            headerButton("xmark", "关闭本次结果", #selector(dismiss))])
        header.distribution = .fill
        header.spacing = 6
        header.setCustomSpacing(12, after: trigger)
        header.toolTip = "拖动标题栏可移动窗口"
        let rule = NSBox()
        rule.boxType = .separator

        body.font = .systemFont(ofSize: 16)
        body.isEditable = false
        body.isRichText = false
        body.isHorizontallyResizable = false
        body.isVerticallyResizable = true
        body.drawsBackground = false
        body.autoresizingMask = [.width]
        body.textContainer?.widthTracksTextView = true
        body.textContainer?.lineFragmentPadding = 0
        body.setAccessibilityLabel("翻译内容")
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.documentView = body
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder
        for label in [caption, pair] {
            label.font = .systemFont(ofSize: 12)
            label.textColor = .secondaryLabelColor
            label.lineBreakMode = .byTruncatingTail
        }
        caption.setContentHuggingPriority(.defaultLow, for: .horizontal)
        caption.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        translate.target = self
        translate.action = #selector(translateText)
        translate.bezelColor = .systemBlue
        translate.contentTintColor = .systemBlue
        copy.target = self
        copy.action = #selector(copyText)
        let footer = NSStackView(views: [pair, caption, translate, copy])
        footer.distribution = .fill
        footer.spacing = 10
        for row in [header, rule, scroll, footer] {
            row.translatesAutoresizingMaskIntoConstraints = false
            glass.addSubview(row)
            NSLayoutConstraint.activate([
                row.leadingAnchor.constraint(equalTo: glass.leadingAnchor, constant: 15),
                row.trailingAnchor.constraint(equalTo: glass.trailingAnchor, constant: -15)
            ])
        }
        NSLayoutConstraint.activate([
            icon.widthAnchor.constraint(equalToConstant: 24), icon.heightAnchor.constraint(equalToConstant: 24),
            header.topAnchor.constraint(equalTo: glass.topAnchor, constant: 10),
            rule.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 9),
            scroll.topAnchor.constraint(equalTo: rule.bottomAnchor, constant: 12),
            scroll.bottomAnchor.constraint(equalTo: footer.topAnchor, constant: -10),
            footer.bottomAnchor.constraint(equalTo: glass.bottomAnchor, constant: -12)
        ])
    }

    func configure(trigger mode: TranslationTrigger, paused: Bool, languages: String) {
        self.paused = paused
        trigger.selectedSegment = mode == .manual ? 1 : 0
        pair.stringValue = languages
        ball.dotColor = paused ? .systemGray : mode == .manual ? .systemBlue : .systemGreen
        let state = paused ? "已暂停" : mode == .manual ? "点击翻译" : "自动翻译"
        ball.setAccessibilityLabel("SpokenFlow 悬浮球，\(state)，点击展开")
        ball.toolTip = "SpokenFlow · \(state)\n单击展开，拖动贴边，右键打开菜单\n收起期间不会自动翻译"
    }

    func show(_ text: String, caption label: String, near point: NSPoint?, copyable: Bool = false, awaitingClick: Bool = false) {
        body.string = text
        body.scrollRangeToVisible(NSRange(location: 0, length: 0))
        caption.stringValue = label
        translate.title = paused ? "开启翻译" : "翻译"
        translate.isEnabled = paused || awaitingClick
        copy.isEnabled = copyable
        if !panel.isVisible { placeExpanded(PanelPlacement.expanded(size: panel.frame.size, near: point)) }
    }

    func invalidateCopy() {
        translate.isEnabled = false
        copy.isEnabled = false
        caption.stringValue = "等待更新"
    }

    private func placeExpanded(_ frame: NSRect) {
        repositioning = true
        panel.setFrame(frame, display: true)
        panel.orderFrontRegardless()
        repositioning = false
        saveExpanded()
    }

    private func saveExpanded() {
        guard panel.isVisible, !repositioning else { return }
        PanelPlacement.rememberExpanded(panel.frame)
        defaults.set(NSStringFromSize(panel.frame.size), forKey: "translationPanelSize")
    }

    func windowDidMove(_ notification: Notification) { saveExpanded() }
    func windowDidEndLiveResize(_ notification: Notification) { saveExpanded() }

    func hide() {
        saveExpanded()
        panel.orderOut(nil)
        body.string = ""
    }

    func showBubble(recall: Bool = false) {
        let center = panel.isVisible ? NSPoint(x: panel.frame.midX, y: panel.frame.midY) : nil
        hide()
        let frame = recall ? PanelPlacement.recall(size: bubbleSize) : PanelPlacement.bubble(size: bubbleSize, near: center)
        bubble.setFrame(frame, display: true)
        bubble.orderFrontRegardless()
        ball.updateOpacity()
        PanelPlacement.rememberBubble(bubble.frame)
    }

    func hideBubble() { bubble.orderOut(nil) }

    func bringForward() {
        // Explicitly opening the window should not strand it on another connected display.
        let current = PanelPlacement.constrain(panel.frame)
        let pointer = NSEvent.mouseLocation
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(pointer) }),
           !screen.visibleFrame.contains(NSPoint(x: current.midX, y: current.midY)) {
            placeExpanded(PanelPlacement.recall(size: current.size))
        } else {
            placeExpanded(current)
        }
    }

    func setDiameter(_ size: Int) {
        guard Self.diameters.contains(size) else { return }
        defaults.set(size, forKey: "translationBubbleDiameter")
        if bubble.isVisible { showBubble() }
    }

    func resetPosition() {
        PanelPlacement.reset()
        let frame = PanelPlacement.recall(size: Self.defaultSize)
        panel.setFrame(frame, display: panel.isVisible)
        defaults.set(NSStringFromSize(frame.size), forKey: "translationPanelSize")
        PanelPlacement.rememberExpanded(frame)
        if bubble.isVisible { showBubble(recall: true) }
        else { placeExpanded(frame) }
    }

    @objc private func screensChanged() {
        if bubble.isVisible { showBubble() }
        if panel.isVisible { placeExpanded(PanelPlacement.expanded(size: panel.frame.size)) }
    }

    @objc private func copyText() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(body.string, forType: .string)
    }

    @objc private func translateText() {
        if paused { onResume?() } else { onTranslate?() }
    }
    @objc private func expand() { onExpand?() }
    @objc private func minimize() { onCollapse?() }
    @objc private func dismiss() { onDismiss?() }
    @objc private func changeTrigger() { onTrigger?(trigger.selectedSegment == 1 ? .manual : .automatic) }
}
