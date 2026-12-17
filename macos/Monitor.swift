import AppKit
import Carbon
import OSLog

enum TranslationTrigger {
    case automatic, manual
}

@MainActor
final class Monitor: NSObject {
    private static let selectionDiagnostics = Logger(subsystem: appID, category: "selection")
    struct Configuration {
        let credentials: Credentials
        let delay: TimeInterval
        let typing: Bool
        let selection: Bool
        var trigger: TranslationTrigger
    }

    private struct Result {
        let focus: Focus
        let source: String
        let translated: String
    }

    private enum Mode {
        case paused
        case inspection
        case active(Configuration)
    }

    private enum Kind { case typing, selection }
    let panel = TranslationPanel()
    private var timer: Timer?
    private var mode = Mode.paused
    private var translations: TranslationSession?
    private var focus: Focus?
    private var baselineText: String?
    private var baselineSelection: String?
    private var pending: (time: TimeInterval, source: String, kind: Kind)?
    private var awaitingClick: (source: String, kind: Kind)?
    private var request: Task<Void, Never>?
    private var result: Result?
    private var undo: Result?
    private var showing: Kind?
    private(set) var collapsed = UserDefaults.standard.bool(forKey: "translationPanelCollapsed") {
        didSet { UserDefaults.standard.set(collapsed, forKey: "translationPanelCollapsed") }
    }
    private var lastTranslation: String?
    private var explicitlyShown = false
    private var trigger: TranslationTrigger = .automatic
    private var languages = ""
    var isPaused: Bool {
        if case .paused = mode { return true }
        return false
    }
    private var mouseWasDown = false
    private var lastInspection: String?
    private var selectionMonitor: Any?
    private var selectionDrag = false
    private var captureTask: Task<Void, Never>?
    private var capturedSelection: (focus: Focus, text: String, copied: Bool)?
    private var hotkeys: [EventHotKeyRef] = []
    private var eventHandler: EventHandlerRef?
    var updateStatus: ((String) -> Void)?

    override init() {
        super.init()
        panel.onCollapse = { [weak self] in self?.collapse(recall: false) }
        panel.onExpand = { [weak self] in self?.showTranslationWindow() }
        panel.onDismiss = { [weak self] in
            guard let self else { return }
            self.explicitlyShown = false
            self.clearCapture()
            self.clear()
        }
        panel.onTranslate = { [weak self] in self?.translateOnClick() }
    }

    func configureFloatingWindow(trigger: TranslationTrigger, languages: String) {
        self.trigger = trigger
        self.languages = languages
        refreshControls()
        if collapsed { panel.showBubble() }
    }

    private func refreshControls() {
        panel.configure(trigger: trigger, paused: isPaused, languages: languages)
    }

    func start(_ config: Configuration) {
        let restoreWindow = collapsed || explicitlyShown
        pause()
        mode = .active(config)
        trigger = config.trigger
        languages = "\(config.credentials.first.label) ↔ \(config.credentials.second.label)"
        refreshControls()
        translations = TranslationSession(config.credentials)
        registerHotkeys()
        if restoreWindow {
            showIdle()
            showTranslationWindow()
        } else {
            reportMode()
            beginPolling(watchSelection: config.selection)
        }
    }

    func setTrigger(_ trigger: TranslationTrigger) {
        self.trigger = trigger
        refreshControls()
        guard case .active(var config) = mode, config.trigger != trigger else { return }
        let visible = panel.isVisible
        config.trigger = trigger
        mode = .active(config)
        resetSource()
        reportMode()
        if visible { showIdle() }
    }

    private func reportMode() {
        let text: String
        if collapsed {
            text = "已收起，停止读取和自动翻译。单击悬浮球可继续。"
        } else {
            text = trigger == .manual ? "点击翻译已开启。点击悬浮窗的「翻译」才会发送原文。" : "自动翻译已开启。"
        }
        updateStatus?(text + (hotkeys.count < 4 ? "部分全局快捷键无法注册。" : ""))
    }

    func inspect() {
        pause()
        collapsed = false
        panel.hideBubble()
        mode = .inspection
        refreshControls()
        registerHotkeys(selectionOnly: true)
        updateStatus?("检测中。切换到目标应用输入或选中文字，即可查看可读取的字数。")
        beginPolling(watchSelection: true)
    }

    func pause() {
        mode = .paused
        translations = nil
        lastTranslation = nil
        stopPolling()
        for hotkey in hotkeys { UnregisterEventHotKey(hotkey) }
        hotkeys.removeAll()
        if let eventHandler { RemoveEventHandler(eventHandler) }
        eventHandler = nil
        refreshControls()
        resetSource()
        if collapsed { panel.showBubble() }
        updateStatus?("已暂停。")
    }

    private func stopPolling() {
        timer?.invalidate()
        timer = nil
        if let selectionMonitor { NSEvent.removeMonitor(selectionMonitor) }
        selectionMonitor = nil
    }

    private func resetSource() {
        clearCapture()
        selectionDrag = false
        mouseWasDown = false
        lastInspection = nil
        focus = nil
        baselineText = nil
        baselineSelection = nil
        undo = nil
        clear()
    }

    private func beginPolling(watchSelection: Bool) {
        guard !collapsed, timer == nil else { return }
        Focus.configureMessagingTimeout()
        if watchSelection {
            selectionMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]) {
                [weak self] event in
                MainActor.assumeIsolated { self?.selectionEvent(event) }
            }
        }
        // Read an initial baseline even if the user still has the mouse button down.
        readFocus(baselineOnly: true)
        let timer = Timer(timeInterval: 0.18, target: self, selector: #selector(poll), userInfo: nil, repeats: true)
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    @objc private func poll() { readFocus(baselineOnly: false) }

    private func readFocus(baselineOnly: Bool) {
        guard !collapsed, !isPaused else { return }
        let mouseDown = !baselineOnly && NSEvent.pressedMouseButtons & 1 != 0
        let selecting = mouseDown || mouseWasDown
        mouseWasDown = mouseDown
        guard let live = Focus.current() else {
            if focus != nil {
                clear()
                clearCapture()
            }
            if case .inspection = mode, let name = NSWorkspace.shared.frontmostApplication?.localizedName,
               NSWorkspace.shared.frontmostApplication?.processIdentifier != getpid() {
                reportInspection("\(name) · 无可读取的焦点")
            }
            focus = nil
            return
        }
        if let capturedSelection, !capturedSelection.focus.matches(live) { clearCapture() }
        switch mode {
        case .paused:
            return
        case .inspection:
            focus = live
            let count = live.text.map { "输入 \($0.utf16.count) 字符" } ?? "输入不可读"
            let selectionCount = (selection(in: live) ?? live.excelCells)?.utf16.count
            let selected = selectionCount.map { "选区 \($0) 字符" } ?? "选区不可读"
            let report = "\(live.applicationName) · \(count) · \(selected)"
            if live.documentApp != nil, report != lastInspection {
                Self.selectionDiagnostics.notice("Document selection count: \(selectionCount ?? 0, privacy: .public)")
            }
            reportInspection(report)
            panel.show(report, caption: "兼容性检测", near: nil)
        case .active(let config):
            observe(live, config: config, selecting: selecting, mouseDown: mouseDown)
        }
    }

    private func observe(_ live: Focus, config: Configuration, selecting: Bool, mouseDown: Bool) {
        let selectionDelay: TimeInterval = 0.30
        let text = config.typing ? live.text : nil
        let selection = config.selection ? selection(in: live) : nil
        guard let previous = focus, previous.matches(live) else {
            clear()
            focus = live
            // Capture a baseline on focus so existing drafts are sent only after editing or retrying.
            baselineText = text
            baselineSelection = selection
            if selecting, let selection, canTranslate(selection) {
                queue(selection, kind: .selection, delay: selectionDelay)
            }
            return
        }
        let textChanged = !same(text, baselineText)
        let selectionChanged = !same(selection, baselineSelection)
        baselineText = text
        baselineSelection = selection
        if selectionChanged, let selection, canTranslate(selection) {
            queue(selection, kind: .selection, delay: selectionDelay)
        } else if textChanged, selection == nil, let text, canTranslate(text) {
            queue(text, kind: .typing, delay: config.delay)
        } else if textChanged || (selectionChanged && (showing == .selection || selection != nil)) {
            clear()
        }
        if let pending, ProcessInfo.processInfo.systemUptime >= pending.time, !mouseDown {
            self.pending = nil
            let current = pending.kind == .typing ? text : selection
            guard let current, identical(current, pending.source) else {
                clear()
                return
            }
            switch config.trigger {
            case .automatic:
                translate(pending.source, kind: pending.kind, focus: live)
            case .manual:
                awaitingClick = (pending.source, pending.kind)
                let caption = pending.kind == .typing ? "当前输入" : "当前选区"
                panel.show(pending.source, caption: caption, near: live.point, awaitingClick: true)
            }
        }
    }

    private func reportInspection(_ report: String) {
        guard report != lastInspection else { return }
        lastInspection = report
        updateStatus?(report)
    }

    private func selection(in live: Focus) -> String? {
        if let text = live.selection { return text }
        guard let capture = capturedSelection, capture.focus.matches(live) else { return nil }
        if capture.copied { return capture.text }
        guard let cells = live.excelCells, identical(cells, capture.text) else {
            clearCapture()
            return nil
        }
        return cells
    }

    private func clearCapture() {
        captureTask?.cancel()
        captureTask = nil
        capturedSelection = nil
    }

    private func selectionEvent(_ event: NSEvent) {
        guard !collapsed, !isPaused else { return }
        guard let app = DocumentApp(NSWorkspace.shared.frontmostApplication) else {
            selectionDrag = false
            return
        }
        switch event.type {
        case .leftMouseDown:
            selectionDrag = false
            clearCapture()
            if showing == .selection { clear() }
        case .leftMouseDragged:
            selectionDrag = true
        case .leftMouseUp:
            let selected = selectionDrag || event.clickCount > 1
            selectionDrag = false
            if selected || app == .excel { captureSelection(allowCopy: selected) }
        default:
            break
        }
    }

    private func captureSelection(allowCopy: Bool = true) {
        guard !collapsed, !isPaused, captureTask == nil, let target = Focus.current(), target.documentApp != nil else { return }
        captureTask = Task {
            defer { if !Task.isCancelled { captureTask = nil } }
            try? await Task.sleep(nanoseconds: 100_000_000)
            guard !Task.isCancelled, let live = Focus.current(), live.matches(target) else { return }
            let text: String
            if let selected = live.selection {
                text = selected
            } else if let cells = live.excelCells {
                capturedSelection = (live, cells, false)
                text = cells
            } else {
                guard allowCopy, let copied = await SelectionClipboard.readSelection(in: live), !copied.isEmpty,
                      !Task.isCancelled, let current = Focus.current(), current.matches(live) else { return }
                capturedSelection = (current, copied, true)
                text = copied
            }
            if case .active(let config) = mode, canTranslate(text), !collapsed {
                if showing == .selection, focus?.matches(live) == true, same(baselineSelection, text) { return }
                focus = live
                baselineText = config.typing ? live.text : nil
                baselineSelection = text
                queue(text, kind: .selection, delay: 0.15)
            }
            poll()
        }
    }

    private func same(_ first: String?, _ second: String?) -> Bool {
        guard let first, let second else { return first == nil && second == nil }
        return identical(first, second)
    }

    private func queue(_ source: String, kind: Kind, delay: TimeInterval) {
        guard case .active(let config) = mode else { return }
        let keepPanel = showing == .typing && kind == .typing
        request?.cancel()
        request = nil
        result = nil
        awaitingClick = nil
        if keepPanel || (explicitlyShown && panel.isVisible) {
            panel.invalidateCopy()
        } else {
            panel.hide()
        }
        showing = kind
        let wait = config.trigger == .manual ? 0 : delay
        pending = (time: ProcessInfo.processInfo.systemUptime + wait, source: source, kind: kind)
    }

    private func translateOnClick() {
        guard case .active(let config) = mode, config.trigger == .manual, !collapsed,
              let item = awaitingClick, let focus, let live = Focus.current(), focus.matches(live),
              item.kind != .typing || !config.selection || live.selection == nil,
              let current = item.kind == .typing ? live.text : selection(in: live),
              identical(current, item.source) else {
            clear()
            return
        }
        awaitingClick = nil
        if item.kind == .selection, capturedSelection?.copied == true, live.selection == nil {
            // Office may change the selection via keyboard without exposing it through AX.
            // Only submit if Copy still returns the source shown on the panel.
            panel.invalidateCopy()
            request = Task {
                let verified = await SelectionClipboard.readSelection(in: live)
                guard !Task.isCancelled else { return }
                guard let verified, identical(verified, item.source),
                      let current = Focus.current(), current.matches(live) else {
                    clearCapture()
                    clear()
                    return
                }
                translate(item.source, kind: item.kind, focus: current)
            }
            return
        }
        translate(item.source, kind: item.kind, focus: live)
    }

    private func translate(_ source: String, kind: Kind, focus: Focus) {
        guard let translations else { return }
        request?.cancel()
        let anchor = focus.point
        let label = kind == .typing ? "输入翻译" : "划词翻译"
        panel.show("正在翻译…", caption: label, near: anchor)
        request = Task {
            do {
                let output = try await translations.translate(source, asDraft: kind == .typing) { partial in
                    guard !Task.isCancelled else { return }
                    self.panel.show(partial, caption: label, near: anchor)
                }
                try Task.checkCancellation()
                guard let live = Focus.current(), live.matches(focus),
                      let current = kind == .typing ? live.text : selection(in: live),
                      identical(current, source) else {
                    clear()
                    return
                }
                if kind == .typing && !identical(source, output) {
                    result = Result(focus: focus, source: source, translated: output)
                }
                lastTranslation = output
                panel.show(output, caption: label, near: anchor, copyable: true)
            } catch {
                guard !Task.isCancelled else { return }
                panel.show(error.localizedDescription, caption: label, near: anchor)
            }
        }
    }

    private func clear() {
        request?.cancel()
        request = nil
        pending = nil
        awaitingClick = nil
        result = nil
        showing = nil
        if explicitlyShown && !collapsed { showIdle() }
        else { panel.hide() }
    }

    private func showIdle() {
        switch mode {
        case .paused:
            panel.show("翻译已暂停。点击下方按钮即可开启。", caption: "已暂停", near: nil)
        case .inspection:
            panel.show("切换到目标应用，输入或选中文字。", caption: "兼容性检测", near: nil)
        case .active:
            if let lastTranslation {
                panel.show(lastTranslation, caption: "上次译文", near: nil, copyable: true)
            } else {
                let hint = trigger == .manual ? "输入或选中文字后，点击「翻译」。" : "输入或选中文字后，译文会显示在这里。"
                panel.show(hint, caption: "等待文字", near: nil)
            }
        }
    }

    private func collapse(recall: Bool) {
        // Keep the two surfaces independent. No selection hooks or polling while tucked away.
        stopPolling()
        collapsed = true
        explicitlyShown = false
        panel.showBubble(recall: recall)
        resetSource()
        if case .active = mode { reportMode() }
        if case .inspection = mode { updateStatus?("检测已收起。单击悬浮球可继续。") }
    }

    func recallBubble() { collapse(recall: true) }

    func showTranslationWindow() {
        let wasCollapsed = collapsed
        collapsed = false
        panel.hideBubble()
        explicitlyShown = true
        if !panel.isVisible { showIdle() }
        panel.bringForward()
        if wasCollapsed {
            // Re-establish the baseline without queueing the current document as new input.
            focus = nil
            mouseWasDown = false
        }
        switch mode {
        case .active(let config):
            reportMode()
            beginPolling(watchSelection: config.selection)
        case .inspection:
            beginPolling(watchSelection: true)
        case .paused:
            break
        }
    }

    func resetPosition() {
        if !collapsed && !panel.isVisible { showTranslationWindow() }
        panel.resetPosition()
    }

    private func retry(selection: Bool) {
        guard case .active(let config) = mode, !collapsed,
              selection ? config.selection : config.typing,
              let live = Focus.current() else { return }
        let source = selection ? live.selection : live.text
        guard let source, canTranslate(source) else {
            if selection, live.documentApp != nil {
                clearCapture()
                captureSelection()
            }
            return
        }
        focus = live
        baselineText = config.typing ? live.text : nil
        baselineSelection = config.selection ? self.selection(in: live) : nil
        queue(source, kind: selection ? .selection : .typing, delay: 0)
        poll()
    }

    private func edit(restore: Bool) {
        guard case .active = mode, !collapsed, let action = restore ? undo : result else { return }
        let expected = restore ? action.translated : action.source
        let replacement = restore ? action.source : action.translated
        guard action.focus.replace(expected, with: replacement) else {
            NSSound.beep()
            return
        }
        baselineText = replacement
        baselineSelection = action.focus.selection
        undo = restore ? nil : action
        clear()
    }

    private func registerHotkeys(selectionOnly: Bool = false) {
        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            var id = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                           EventParamType(typeEventHotKeyID), nil,
                                           MemoryLayout<EventHotKeyID>.size, nil, &id)
            guard status == noErr, id.signature == 0x5370466c else { return OSStatus(eventNotHandledErr) }
            let monitor = Unmanaged<Monitor>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { monitor.hotkey(id.id) }
            return noErr
        }, 1, &event, Unmanaged.passUnretained(self).toOpaque(), &eventHandler)
        guard status == noErr else { return }
        let keys = [kVK_ANSI_E, kVK_ANSI_Z, kVK_ANSI_R, kVK_ANSI_S]
        for (index, code) in keys.enumerated() {
            if selectionOnly && code != kVK_ANSI_S { continue }
            let id = EventHotKeyID(signature: 0x5370466c, id: UInt32(index))
            var ref: EventHotKeyRef?
            if RegisterEventHotKey(UInt32(code), UInt32(cmdKey | optionKey), id,
                                   GetApplicationEventTarget(), 0, &ref) == noErr, let ref {
                hotkeys.append(ref)
            }
        }
    }

    private func hotkey(_ id: UInt32) {
        guard !collapsed else { return }
        if case .inspection = mode, id == 3 {
            clearCapture()
            captureSelection()
            return
        }
        switch id {
        case 0: edit(restore: false)
        case 1: edit(restore: true)
        case 2: retry(selection: false)
        case 3: retry(selection: true)
        default: break
        }
    }
}
