import AppKit
import ApplicationServices

@MainActor
final class SpokenFlowApp: NSObject, NSApplicationDelegate, NSWindowDelegate, NSTextFieldDelegate, NSMenuDelegate {
    private let monitor = Monitor()
    private let defaults = UserDefaults.standard
    private let recall = RecallShortcut()
    private let shortcutChoice = NSPopUpButton()
    private let sizeChoice = NSPopUpButton()
    private var statusItem: NSStatusItem?
    private let recallButton = NSButton(title: "找回悬浮球", target: nil, action: nil)
    private let shortcutWarning = NSTextField(labelWithString: "")
    private let service = NSTextField(string: "https://api.deepseek.com")
    private let model = NSTextField(string: "deepseek-flash")
    private let key = NSSecureTextField(string: "")
    private let first = NSPopUpButton()
    private let second = NSPopUpButton()
    private let delay = NSTextField(string: "800")
    private let typing = NSButton(checkboxWithTitle: "输入翻译", target: nil, action: nil)
    private let selection = NSButton(checkboxWithTitle: "划词双向翻译", target: nil, action: nil)
    private let trigger = NSSegmentedControl(labels: ["自动翻译", "点击翻译"], trackingMode: .selectOne, target: nil, action: nil)
    private var triggerMode: TranslationTrigger { trigger.selectedSegment == 1 ? .manual : .automatic }
    private let status = NSTextField(wrappingLabelWithString: "已暂停。")
    private let input = NSTextView()
    private let output = NSTextView()
    private var window: NSWindow?
    private var manualTask: Task<Void, Never>?
    private var practiceSession: TranslationSession?
    private var savedKey: (endpoint: URL, value: String)?
    private var lastService = ""
    private var hasUnsavedSettings = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        configureMenu()
        configureSettings()
        buildWindow()
        monitor.updateStatus = { [weak self] message in self?.status.stringValue = message }
        configureFloatingControls()
        showWindow()
        loadSavedKey()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showWindow()
        return true
    }

    private func configureMenu() {
        let menu = NSMenu()
        let app = NSMenuItem()
        let actions = NSMenu()
        actions.addItem(withTitle: "显示设置", action: #selector(showWindow), keyEquivalent: ",").target = self
        actions.addItem(withTitle: "暂停翻译", action: #selector(pause), keyEquivalent: "").target = self
        actions.addItem(.separator())
        actions.addItem(withTitle: "退出 SpokenFlow", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        app.submenu = actions
        menu.addItem(app)
        let edit = NSMenuItem()
        let editing = NSMenu(title: "编辑")
        editing.addItem(withTitle: "撤销", action: Selector(("undo:")), keyEquivalent: "z")
        editing.addItem(withTitle: "剪切", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editing.addItem(withTitle: "复制", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editing.addItem(withTitle: "粘贴", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editing.addItem(withTitle: "全选", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        edit.submenu = editing
        menu.addItem(edit)
        NSApp.mainMenu = menu
    }

    func applicationWillTerminate(_ notification: Notification) {
        recall.stop()
        if let statusItem { NSStatusBar.system.removeStatusItem(statusItem) }
    }

    private func configureFloatingControls() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let icon = NSImage(systemSymbolName: "character.bubble.fill", accessibilityDescription: "SpokenFlow")
        icon?.isTemplate = true
        item.button?.image = icon
        item.button?.toolTip = "SpokenFlow · 翻译与悬浮窗"
        item.button?.setAccessibilityLabel("SpokenFlow")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item
        monitor.panel.onTrigger = { [weak self] in self?.changeMode($0) }
        monitor.panel.onResume = { [weak self] in self?.resume() }
        monitor.panel.menuProvider = { [weak self] in
            let menu = NSMenu()
            self?.menuNeedsUpdate(menu)
            return menu
        }
        monitor.configureFloatingWindow(trigger: triggerMode, languages: "\(first.title) ↔ \(second.title)")
        recall.onRecall = { [weak self] in self?.recallBubble() }
        if !recall.start() { showShortcutWarning(true) }
        menuNeedsUpdate(menu)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func add(_ title: String, _ selector: Selector, _ symbol: String? = nil, selected: Bool = false) {
            let item = menu.addItem(withTitle: title, action: selector, keyEquivalent: "")
            item.target = self
            if let symbol { item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) }
            if selected { item.state = .on }
        }
        add("显示翻译窗口", #selector(showTranslationWindow), "macwindow")
        add("找回悬浮球" + (recall.activeTitle.map { "    " + $0 } ?? ""), #selector(recallBubble), "scope")
        add("重置悬浮窗位置", #selector(resetPosition), "arrow.counterclockwise")
        menu.addItem(.separator())
        add("自动翻译", #selector(useAutomatic), selected: triggerMode == .automatic)
        add("点击翻译", #selector(useManual), selected: triggerMode == .manual)
        if monitor.isPaused { add("恢复翻译", #selector(resume), "play") }
        else { add("暂停翻译", #selector(pause), "pause") }
        menu.addItem(.separator())
        add("偏好设置…", #selector(showWindow), "gearshape")
        add("退出 SpokenFlow", #selector(quit), "power")
    }

    @objc private func showTranslationWindow() { monitor.showTranslationWindow() }
    @objc private func recallBubble() { monitor.recallBubble() }
    @objc private func resetPosition() { monitor.resetPosition() }
    @objc private func useAutomatic() { changeMode(.automatic) }
    @objc private func useManual() { changeMode(.manual) }
    @objc private func quit() { NSApp.terminate(nil) }

    @objc private func resume() {
        guard !hasUnsavedSettings else {
            status.stringValue = "设置已更改。请先确认服务地址并点击「保存并开启」。"
            showWindow()
            return
        }
        enable()
        if monitor.isPaused { showWindow() }
    }

    private func changeMode(_ mode: TranslationTrigger) {
        trigger.selectedSegment = mode == .manual ? 1 : 0
        triggerChanged()
    }

    private func showShortcutWarning(_ visible: Bool) {
        shortcutWarning.isHidden = !visible
        recallButton.isHidden = visible
    }

    @objc private func shortcutChanged() {
        if recall.select(shortcutChoice.indexOfSelectedItem) {
            showShortcutWarning(false)
        } else {
            shortcutChoice.selectItem(at: recall.selectedIndex)
            showShortcutWarning(true)
        }
    }

    @objc private func sizeChanged() {
        let index = sizeChoice.indexOfSelectedItem
        if TranslationPanel.diameters.indices.contains(index) {
            monitor.panel.setDiameter(TranslationPanel.diameters[index])
        }
    }

    private func configureSettings() {
        for field in [service, model, key, delay] { field.delegate = self }
        key.placeholderString = "本机模型服务可留空"
        service.stringValue = defaults.string(forKey: "service") ?? service.stringValue
        model.stringValue = defaults.string(forKey: "model") ?? model.stringValue
        if !defaults.bool(forKey: "updatedTypingDelay") {
            if defaults.string(forKey: "delay") == "350" {
                defaults.set(delay.stringValue, forKey: "delay")
            }
            defaults.set(true, forKey: "updatedTypingDelay")
        }
        delay.stringValue = defaults.string(forKey: "delay") ?? delay.stringValue
        first.addItems(withTitles: Language.all.map(\.label))
        second.addItems(withTitles: Language.all.map(\.label))
        first.selectItem(at: min(max(defaults.integer(forKey: "first"), 0), Language.all.count - 1))
        let savedSecond = defaults.object(forKey: "second") as? Int ?? 1
        second.selectItem(at: min(max(savedSecond, 0), Language.all.count - 1))
        typing.state = (defaults.object(forKey: "typing") as? Bool ?? true) ? .on : .off
        selection.state = (defaults.object(forKey: "selection") as? Bool ?? true) ? .on : .off
        trigger.selectedSegment = defaults.bool(forKey: "manualTranslation") ? 1 : 0
        trigger.target = self
        trigger.action = #selector(triggerChanged)
        trigger.setAccessibilityLabel("翻译方式")
        trigger.setToolTip("停笔或选中文字后自动翻译", forSegment: 0)
        trigger.setToolTip("仅在点击悬浮窗的「翻译」后发送文字", forSegment: 1)
        delay.isEnabled = triggerMode == .automatic
        for control in [first, second, typing, selection] {
            control.target = self
            control.action = #selector(settingsChanged)
        }
        shortcutChoice.addItems(withTitles: recall.options)
        shortcutChoice.selectItem(at: recall.selectedIndex)
        shortcutChoice.target = self
        shortcutChoice.action = #selector(shortcutChanged)
        shortcutChoice.setAccessibilityLabel("找回悬浮球快捷键")
        recallButton.target = self
        recallButton.action = #selector(recallBubble)
        recallButton.toolTip = "移到当前屏幕右侧，收起期间不自动翻译"
        shortcutWarning.stringValue = "按键冲突，请换键"
        shortcutWarning.isHidden = true
        shortcutWarning.textColor = .systemOrange
        shortcutWarning.font = .systemFont(ofSize: 12)
        let sizes = TranslationPanel.diameters
        sizeChoice.addItems(withTitles: sizes.map { "\($0) pt" })
        sizeChoice.selectItem(at: sizes.firstIndex(of: monitor.panel.diameter) ?? 1)
        sizeChoice.target = self
        sizeChoice.action = #selector(sizeChanged)
        sizeChoice.setAccessibilityLabel("悬浮球大小")
        lastService = service.stringValue
    }

    private func loadSavedKey() {
        guard let endpoint = try? Endpoint(lastService) else { return }
        Task { [weak self] in
            let result = await Task.detached(priority: .userInitiated) {
                Result { try Keychain.load(for: endpoint) }
            }.value
            guard let self, self.key.stringValue.isEmpty,
                  (try? Endpoint(self.service.stringValue))?.url == endpoint.url else { return }
            switch result {
            case .success(let value):
                self.savedKey = (endpoint.url, value)
                self.key.stringValue = value
            case .failure(let error):
                self.status.stringValue = error.localizedDescription
            }
        }
    }

    private func buildWindow() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 624, height: 616),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
        window.title = "SpokenFlow"
        window.minSize = NSSize(width: 590, height: 628)
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        self.window = window

        let mode = NSStackView(views: [trigger, typing, selection])
        mode.spacing = 20
        let pair = NSStackView(views: [first, NSTextField(labelWithString: "↔"), second])
        let floating = NSStackView(views: [sizeChoice, NSTextField(labelWithString: "找回快捷键"), shortcutChoice, recallButton, shortcutWarning])
        floating.spacing = 10
        let grid = NSGridView(views: [
            [NSTextField(labelWithString: "服务地址"), service],
            [NSTextField(labelWithString: "模型"), model],
            [NSTextField(labelWithString: "API Key"), key],
            [NSTextField(labelWithString: "互译语言"), pair],
            [NSTextField(labelWithString: "停笔等待（毫秒）"), delay],
            [NSTextField(labelWithString: "悬浮球大小"), floating]
        ])
        grid.columnSpacing = 12
        grid.rowSpacing = 8
        grid.column(at: 0).width = 126
        grid.column(at: 1).xPlacement = .fill
        delay.widthAnchor.constraint(greaterThanOrEqualToConstant: 120).isActive = true

        let actions = NSStackView(views: [
            button("检测兼容性", #selector(inspect)),
            button("测试 API", #selector(testAPI)),
            button("保存并开启", #selector(enable)),
            button("暂停", #selector(pause))
        ])
        let shortcuts = NSTextField(wrappingLabelWithString: "快捷键 ⌥⌘E 替换 · ⌥⌘Z 恢复 · ⌥⌘R 当前输入 · ⌥⌘S 当前选区")
        shortcuts.textColor = .secondaryLabelColor
        let title = NSTextField(labelWithString: "练习")
        title.font = .boldSystemFont(ofSize: 15)
        input.string = "我们晚点再聊。"
        output.isEditable = false
        let inputScroll = textBox(input, label: "练习原文")
        let outputScroll = textBox(output, label: "练习译文")
        let root = NSStackView(views: [
            grid, mode, actions, status, shortcuts, title, inputScroll,
            button("翻译练习文本", #selector(translatePractice)), outputScroll
        ])
        root.orientation = .vertical
        root.alignment = .leading
        root.spacing = 9
        root.edgeInsets = NSEdgeInsets(top: 18, left: 20, bottom: 18, right: 20)
        window.contentView = root
        for view in [grid, status, shortcuts, inputScroll, outputScroll] {
            view.widthAnchor.constraint(equalTo: root.widthAnchor, constant: -40).isActive = true
        }
        inputScroll.heightAnchor.constraint(greaterThanOrEqualToConstant: 60).isActive = true
        outputScroll.heightAnchor.constraint(greaterThanOrEqualToConstant: 82).isActive = true
        window.initialFirstResponder = input
    }

    private func textBox(_ view: NSTextView, label: String) -> NSScrollView {
        view.font = .systemFont(ofSize: 14)
        view.textContainerInset = NSSize(width: 6, height: 6)
        view.autoresizingMask = [.width]
        view.textContainer?.widthTracksTextView = true
        view.isVerticallyResizable = true
        view.isRichText = false
        view.setAccessibilityLabel(label)
        let scroll = NSScrollView()
        scroll.borderType = .bezelBorder
        scroll.hasVerticalScroller = true
        scroll.documentView = view
        return scroll
    }

    private func button(_ label: String, _ action: Selector) -> NSButton {
        NSButton(title: label, target: self, action: action)
    }

    @objc private func showWindow() {
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func controlTextDidChange(_ notification: Notification) {
        if service.stringValue != lastService {
            let oldEndpoint = try? Endpoint(lastService)
            let newEndpoint = try? Endpoint(service.stringValue)
            if newEndpoint == nil || oldEndpoint?.url != newEndpoint?.url { key.stringValue = "" }
            lastService = service.stringValue
        }
        settingsChanged()
    }

    @objc private func settingsChanged() {
        hasUnsavedSettings = true
        pause()
        monitor.configureFloatingWindow(trigger: triggerMode, languages: "\(first.title) ↔ \(second.title)")
        practiceSession = nil
        status.stringValue = "设置已更改。保存并开启后生效。"
    }

    @objc private func triggerChanged() {
        defaults.set(triggerMode == .manual, forKey: "manualTranslation")
        delay.isEnabled = triggerMode == .automatic
        monitor.setTrigger(triggerMode)
    }

    private func setup() throws -> Credentials {
        let endpoint = try Endpoint(service.stringValue)
        let name = model.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let secret = key.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw SpokenFlowError("请填写模型名称。") }
        guard endpoint.isLocal || !secret.isEmpty else { throw SpokenFlowError("请填写该服务的 API Key。") }
        guard secret.rangeOfCharacter(from: .newlines) == nil else { throw SpokenFlowError("API Key 不能包含换行。") }
        let a = first.indexOfSelectedItem
        let b = second.indexOfSelectedItem
        guard a >= 0, b >= 0, a != b else { throw SpokenFlowError("请选择两种不同的语言。") }
        return Credentials(endpoint: endpoint, model: name, key: secret, first: Language.all[a], second: Language.all[b])
    }

    private func accessibilityGranted() -> Bool {
        if AXIsProcessTrusted() { return true }
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        if AXIsProcessTrustedWithOptions(options) { return true }
        status.stringValue = "请在「隐私与安全 → 设备控制和数据访问」允许 SpokenFlow，然后再点「保存并开启」。若仍无效，请移除旧条目再添加当前应用。"
        return false
    }

    @objc private func enable() {
        pause()
        do {
            let credentials = try setup()
            var delayText = delay.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if !(150...3_000).contains(Int(delayText) ?? 0) {
                guard triggerMode == .manual else { throw SpokenFlowError("停笔等待需要在 150–3000 毫秒之间。") }
                delayText = "800"
                delay.stringValue = delayText
            }
            guard typing.state == .on || selection.state == .on else {
                throw SpokenFlowError("请选择至少一种跨应用翻译方式。")
            }
            if savedKey?.endpoint != credentials.endpoint.url || savedKey?.value != credentials.key {
                try Keychain.save(credentials.key, for: credentials.endpoint)
                savedKey = (credentials.endpoint.url, credentials.key)
            }
            defaults.set(service.stringValue, forKey: "service")
            defaults.set(credentials.model, forKey: "model")
            defaults.set(delayText, forKey: "delay")
            defaults.set(first.indexOfSelectedItem, forKey: "first")
            defaults.set(second.indexOfSelectedItem, forKey: "second")
            defaults.set(typing.state == .on, forKey: "typing")
            defaults.set(selection.state == .on, forKey: "selection")
            hasUnsavedSettings = false
            guard accessibilityGranted() else { return }
            monitor.start(.init(credentials: credentials, delay: (Double(delayText) ?? 800) / 1_000,
                                typing: typing.state == .on, selection: selection.state == .on, trigger: triggerMode))
        } catch {
            status.stringValue = error.localizedDescription
        }
    }

    @objc private func inspect() {
        pause()
        if accessibilityGranted() { monitor.inspect() }
    }

    @objc private func pause() {
        manualTask?.cancel()
        manualTask = nil
        monitor.pause()
    }

    @objc private func testAPI() {
        runManual(sample: true)
    }

    @objc private func translatePractice() {
        runManual(sample: false)
    }

    private func runManual(sample: Bool) {
        manualTask?.cancel()
        do {
            let credentials = try setup()
            let range = input.selectedRange()
            let practiceText = input.string as NSString
            let hasSelection = !sample && range.location != NSNotFound && range.length > 0
                && NSMaxRange(range) <= practiceText.length
            let text = hasSelection ? practiceText.substring(with: range) : input.string
            let source = sample ? credentials.first.sample : text
            guard canTranslate(source) else { throw SpokenFlowError("请输入含文字的内容，最多 6000 个 UTF-16 单元。") }
            let session = sample ? TranslationSession(credentials) : practiceSession ?? TranslationSession(credentials)
            if !sample { practiceSession = session }
            output.string = "正在翻译…"
            manualTask = Task { [weak self] in
                do {
                    let text = try await session.translate(source, asDraft: !sample && !hasSelection) { partial in
                        guard !Task.isCancelled else { return }
                        self?.output.string = partial
                    }
                    try Task.checkCancellation()
                    self?.output.string = text
                } catch {
                    guard !Task.isCancelled else { return }
                    self?.output.string = error.localizedDescription
                }
            }
        } catch {
            output.string = error.localizedDescription
        }
    }
}

if CommandLine.arguments.contains("--self-test") {
    do {
        try selfTest()
        print("SpokenFlow self-test passed.")
    } catch {
        FileHandle.standardError.write(Data("SpokenFlow self-test failed: \(error)\n".utf8))
        exit(1)
    }
} else if CommandLine.arguments.count == 3, CommandLine.arguments[1] == "--test-loopback" {
    Task { @MainActor in
        do {
            let endpoint = try Endpoint(CommandLine.arguments[2])
            guard endpoint.isLocal else { throw SpokenFlowError("测试只支持本机回环服务。") }
            let settings = Credentials(endpoint: endpoint, model: "mock", key: "",
                                       first: Language.all[0], second: Language.all[1])
            let text = try await TranslationSession(settings).translate(settings.first.sample, asDraft: false) { partial in
                print("Partial: \(partial)")
            }
            print("Complete: \(text)")
            exit(0)
        } catch {
            FileHandle.standardError.write(Data("Loopback test failed: \(error.localizedDescription)\n".utf8))
            exit(1)
        }
    }
    dispatchMain()
} else {
    MainActor.assumeIsolated {
        let app = NSApplication.shared
        let delegate = SpokenFlowApp()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        app.run()
    }
}
