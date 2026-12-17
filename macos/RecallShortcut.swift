import Carbon
import Foundation

/// The window must remain reachable even while Monitor's translation hotkeys are off.
@MainActor
final class RecallShortcut {
    private static let preference = "recallShortcutLetter"
    private static let signature: OSType = 0x53465263 // SFRc
    // E, R, S and Z belong to Monitor. Store the letter so menu ordering can change.
    private static let keys: [(letter: String, code: Int)] = [
        ("A", kVK_ANSI_A), ("B", kVK_ANSI_B), ("C", kVK_ANSI_C), ("D", kVK_ANSI_D),
        ("F", kVK_ANSI_F), ("G", kVK_ANSI_G), ("H", kVK_ANSI_H), ("I", kVK_ANSI_I),
        ("J", kVK_ANSI_J), ("K", kVK_ANSI_K), ("L", kVK_ANSI_L), ("M", kVK_ANSI_M),
        ("N", kVK_ANSI_N), ("O", kVK_ANSI_O), ("P", kVK_ANSI_P), ("Q", kVK_ANSI_Q),
        ("T", kVK_ANSI_T), ("U", kVK_ANSI_U), ("V", kVK_ANSI_V), ("W", kVK_ANSI_W),
        ("X", kVK_ANSI_X), ("Y", kVK_ANSI_Y)
    ]

    var onRecall: (() -> Void)?
    let options = keys.map { "⌥⌘" + $0.letter } + ["关闭"]
    private(set) var selectedIndex: Int
    var activeTitle: String? { hotkey == nil ? nil : options[selectedIndex] }
    private var hotkey: EventHotKeyRef?
    private var handler: EventHandlerRef?

    init() {
        selectedIndex = Self.savedIndex()
    }

    private static func savedIndex() -> Int {
        let saved = UserDefaults.standard.string(forKey: preference)
        if saved == "off" { return keys.count }
        return keys.firstIndex { $0.letter == saved } ?? keys.firstIndex { $0.letter == "B" }!
    }

    func start() -> Bool {
        let index = Self.savedIndex()
        if hotkey == nil { selectedIndex = index }
        return activate(index)
    }

    @discardableResult
    func select(_ index: Int) -> Bool {
        guard activate(index) else { return false }
        let value = index == Self.keys.count ? "off" : Self.keys[index].letter
        UserDefaults.standard.set(value, forKey: Self.preference)
        return true
    }

    private func activate(_ index: Int) -> Bool {
        guard options.indices.contains(index) else { return false }
        if index == Self.keys.count {
            stop()
            selectedIndex = index
            return true
        }
        if hotkey != nil, index == selectedIndex { return true }

        // Claim the replacement before releasing the working shortcut.
        let id = EventHotKeyID(signature: Self.signature, id: UInt32(index))
        var replacement: EventHotKeyRef?
        guard RegisterEventHotKey(UInt32(Self.keys[index].code), UInt32(cmdKey | optionKey), id,
                                  GetApplicationEventTarget(), 0, &replacement) == noErr,
              let replacement else { return false }
        guard handler != nil || installHandler() else {
            UnregisterEventHotKey(replacement)
            return false
        }
        if let hotkey { UnregisterEventHotKey(hotkey) }
        hotkey = replacement
        selectedIndex = index
        return true
    }

    private func installHandler() -> Bool {
        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        return InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            var id = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                           EventParamType(typeEventHotKeyID), nil,
                                           MemoryLayout<EventHotKeyID>.size, nil, &id)
            guard status == noErr else { return status }
            return MainActor.assumeIsolated {
                let shortcut = Unmanaged<RecallShortcut>.fromOpaque(context).takeUnretainedValue()
                guard id.signature == RecallShortcut.signature, shortcut.hotkey != nil,
                      id.id == UInt32(shortcut.selectedIndex) else { return OSStatus(eventNotHandledErr) }
                shortcut.onRecall?()
                return noErr
            }
        }, 1, &event, Unmanaged.passUnretained(self).toOpaque(), &handler) == noErr
    }

    func stop() {
        if let hotkey { UnregisterEventHotKey(hotkey) }
        if let handler { RemoveEventHandler(handler) }
        hotkey = nil
        handler = nil
    }

    deinit {
        if let hotkey { UnregisterEventHotKey(hotkey) }
        if let handler { RemoveEventHandler(handler) }
    }
}
