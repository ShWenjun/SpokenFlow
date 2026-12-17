import AppKit

func selfTest() throws {
    func check(_ condition: Bool, _ description: String) throws {
        if !condition { throw SpokenFlowError(description) }
    }

    for (base, normalized) in [
        ("https://api.deepseek.com/", "https://api.deepseek.com/chat/completions"),
        ("https://example.test/v1/chat/completions", "https://example.test/v1/chat/completions"),
        ("http://127.0.0.1:1234/v1/", "http://127.0.0.1:1234/v1/chat/completions"),
        ("http://[::1]:1234/v1", "http://[::1]:1234/v1/chat/completions")
    ] {
        try check(try Endpoint(base).url.absoluteString == normalized, "Endpoint normalization")
    }
    for invalid in ["http://example.test", "https://user:pass@host", "https://host?key=secret",
                    "https://host#fragment", "file:///tmp/test", "http://127.0.0.1.example.test"] {
        try check((try? Endpoint(invalid)) == nil, "Unsafe endpoint was accepted")
    }
    try check(Language.all.count == 7, "Language list")
    try check(canTranslate("晚点聊") && !canTranslate(" 123 ") &&
              !canTranslate(String(repeating: "a", count: 6_001)), "Input filters")
    try check(!identical("é", "e\u{301}"), "Verified replacement compares original UTF-16 units")
    try check(DocumentApp(bundleID: "com.microsoft.Word") == .word &&
              DocumentApp(bundleID: "com.microsoft.Excel") == .excel &&
              DocumentApp(bundleID: "com.microsoft.Powerpoint") == .powerPoint &&
              DocumentApp(bundleID: "com.apple.Preview") == .preview &&
              DocumentApp(bundleID: "com.microsoft.Word.other") == nil &&
              DocumentApp(bundleID: nil) == nil, "Document selection allowlist")
    try MainActor.assumeIsolated {
        let suite = "\(appID).test.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suite) else { throw SpokenFlowError("Test defaults") }
        defer { defaults.removePersistentDomain(forName: suite) }
        let primary = PanelPlacement.Display(id: "main", frame: NSRect(x: 0, y: 0, width: 1440, height: 900),
                                             visible: NSRect(x: 0, y: 60, width: 1440, height: 810))
        let external = PanelPlacement.Display(id: "second", frame: NSRect(x: -1920, y: 0, width: 1920, height: 1080),
                                              visible: NSRect(x: -1850, y: 0, width: 1850, height: 1050))
        let desktop = PanelPlacement.Desktop(displays: [primary, external], mouse: NSPoint(x: -200, y: 1070),
                                              defaults: defaults)
        let ball = NSSize(width: 40, height: 40)
        let expanded = NSSize(width: 410, height: 186)
        let original = NSPoint(x: 420, y: 265)
        defaults.set(NSStringFromPoint(original), forKey: "translationPanelOrigin")
        try check(desktop.restore(.expanded, size: expanded, near: nil).origin == original, "Legacy position")
        let dragged = NSRect(x: -1880, y: 1040, width: 40, height: 40)
        let snapped = desktop.constrain(dragged, kind: .bubble)
        try check(snapped.minX == external.visible.minX + 8 && snapped.maxY == external.visible.maxY - 8,
                  "Keep the bubble clear of the Dock and menu bar")
        desktop.remember(snapped, kind: .bubble)
        desktop.remember(NSRect(origin: original, size: expanded), kind: .expanded)
        try check(desktop.restore(.bubble, size: ball, near: original) == snapped, "Separate bubble position")
        try check(desktop.recall(size: ball) == external.rightCenter(size: ball), "Recall to pointer display")
        let detached = PanelPlacement.Desktop(displays: [primary], mouse: .zero, defaults: defaults)
        try check(detached.restore(.bubble, size: ball, near: nil) == primary.rightCenter(size: ball),
                  "Recover after unplugging a monitor")
        try check(detached.restore(.expanded, size: expanded, near: nil).origin == original, "Keep expanded position")
        desktop.reset()
        try check(desktop.restore(.bubble, size: ball, near: nil) == desktop.recall(size: ball), "Reset placement")

        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        for (type, bytes, text) in [
            (NSPasteboard.PasteboardType.string, Data("Word".utf8), "Word"),
            (.init("public.tab-separated-values-text"), Data("one\ttwo\nthree\tfour".utf8), "one\ttwo\nthree\tfour"),
            (.init("public.utf16-external-plain-text"), "选中的文字".data(using: .utf16)!, "选中的文字"),
            (.rtf, Data(#"{\rtf1\ansi Slide text}"#.utf8), "Slide text")
        ] {
            board.clearContents()
            try check(board.setData(bytes, forType: type) && SelectionClipboard.selectedText(from: board) == text,
                      "Selection format \(type.rawValue)")
        }
    }

    let config = Credentials(endpoint: try Endpoint("http://localhost:1234"), model: "mock", key: "",
                             first: Language.all[0], second: Language.all[1])
    try check(TranslationDirection.detect("我们晚点再聊。", using: config) == .forward, "Chinese selection direction")
    try check(TranslationDirection.detect("We can talk later today.", using: config) == .reverse, "English selection direction")
    let original = DraftPlan.input("第一句。第二句。\n\n  第三句")
    try check(original.passages == ["第一句。", "第二句。", "第三句"], "Sentence segmentation")
    let examples = zip(original.passages, ["First.", "Second.", "Third."])
    let replacements = Dictionary(uniqueKeysWithValues: examples.map { (Data($0.0.utf8), $0.1) })
    try check(original.render(replacements, target: config.second) == "First. Second.\n\n  Third.",
              "Keep line breaks and separate English sentences")
    let abbreviation = DraftPlan.input("Dr. Smith went home. It was late.")
    try check(abbreviation.passages == ["Dr. Smith went home.", "It was late."], "Keep titles with their sentences")
    try check(try TranslationSession.decodeBatch("[\"first\",\"second\"]", count: 2) == ["first", "second"],
              "Batch translation decoded in order")
    try check((try? TranslationSession.decodeBatch("[\"partial\"]", count: 2)) == nil,
              "Reject a batch with missing translations")

    var stream = TranslationStream()
    let content = #"data: {"choices":[{"delta":{"content":"See you later."}}]}"#
    let stop = #"data: {"choices":[{"finish_reason":"stop"}]}"#
    let truncated = #"data: {"choices":[{"finish_reason":"length"}]}"#
    let providerError = #"data: {"error":{"message":"mock failure"}}"#
    try check(try stream.read(content), "Streaming content")
    try check((try? stream.result()) == nil, "Partial result was accepted")
    _ = try stream.read(stop)
    try check((try? stream.result()) == nil, "Missing completion sentinel was accepted")
    _ = try stream.read("data: [DONE]")
    try check(try stream.result() == "See you later.", "Completed result")
    for invalid in [truncated, providerError] {
        var failed = TranslationStream()
        try check((try? failed.read(invalid)) == nil, "Failed stream was accepted")
    }
}
