//
//  HotKeyCenter.swift
//  KeyTick
//
//  System-wide shortcut that opens the popover. Carbon hot keys need no
//  Accessibility permission and never see other keystrokes.
//  AlpWare Studio — © 2026
//

import AppKit
import Carbon.HIToolbox
import KeyTickCore

struct HotKey: Codable, Equatable {
    var keyCode: UInt32
    var carbonModifiers: UInt32

    /// ⌃⌥K
    static let standard = HotKey(keyCode: UInt32(kVK_ANSI_K), carbonModifiers: UInt32(controlKey | optionKey))

    init(keyCode: UInt32, carbonModifiers: UInt32) {
        self.keyCode = keyCode
        self.carbonModifiers = carbonModifiers
    }

    /// Nil unless ⌘, ⌃ or ⌥ is held, so normal typing can never trigger it.
    init?(event: NSEvent) {
        let flags = event.modifierFlags
        guard !flags.isDisjoint(with: [.command, .control, .option]) else { return nil }
        var modifiers = 0
        if flags.contains(.command) { modifiers |= cmdKey }
        if flags.contains(.control) { modifiers |= controlKey }
        if flags.contains(.option) { modifiers |= optionKey }
        if flags.contains(.shift) { modifiers |= shiftKey }
        self.init(keyCode: UInt32(event.keyCode), carbonModifiers: UInt32(modifiers))
    }

    var displayText: String {
        let modifiers = Int(carbonModifiers)
        var text = ""
        if modifiers & controlKey != 0 { text += "⌃" }
        if modifiers & optionKey != 0 { text += "⌥" }
        if modifiers & shiftKey != 0 { text += "⇧" }
        if modifiers & cmdKey != 0 { text += "⌘" }
        return text + keyName
    }

    private var keyName: String {
        let special: [Int: String] = [
            kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_LeftArrow: "←", kVK_RightArrow: "→",
            kVK_UpArrow: "↑", kVK_DownArrow: "↓", kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4",
            kVK_F5: "F5", kVK_F6: "F6", kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10",
            kVK_F11: "F11", kVK_F12: "F12"
        ]
        if let name = special[Int(keyCode)] { return name }

        // Ask the active layout, so the label matches what is printed on the user's keyboard.
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let pointer = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return "?" }
        let data = Unmanaged<CFData>.fromOpaque(pointer).takeUnretainedValue() as Data
        var deadKeys: UInt32 = 0
        var length = 0
        var characters = [UniChar](repeating: 0, count: 4)
        let status = data.withUnsafeBytes { buffer in
            UCKeyTranslate(
                buffer.bindMemory(to: UCKeyboardLayout.self).baseAddress, UInt16(keyCode),
                UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                OptionBits(kUCKeyTranslateNoDeadKeysBit), &deadKeys, characters.count, &length, &characters
            )
        }
        guard status == noErr, length > 0 else { return "?" }
        return String(utf16CodeUnits: characters, count: length).uppercased()
    }
}

@MainActor
final class HotKeyCenter: ObservableObject {
    static let shared = HotKeyCenter()

    @Published private(set) var hotKey: HotKey?
    @Published private(set) var isUnavailable = false

    private static let defaultsKey = "keytick.hotKey"
    private var reference: EventHotKeyRef?
    private var handler: EventHandlerRef?

    private init() {
        // Missing means "never changed"; empty data means the user removed it.
        if let data = UserDefaults.standard.data(forKey: Self.defaultsKey) {
            hotKey = try? JSONDecoder().decode(HotKey.self, from: data)
        } else {
            hotKey = .standard
        }
    }

    func start() {
        guard handler == nil else { return }
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            Task { @MainActor in QuickPanel.shared.toggle() }
            return noErr
        }, 1, &type, nil, &handler)
        register()
    }

    func set(_ newValue: HotKey?) {
        hotKey = newValue
        let data = newValue.flatMap { try? JSONEncoder().encode($0) } ?? Data()
        UserDefaults.standard.set(data, forKey: Self.defaultsKey)
        register()
    }

    /// Paused while recording, so the current shortcut can be pressed again.
    func pause() {
        if let reference { UnregisterEventHotKey(reference) }
        reference = nil
    }

    func register() {
        pause()
        isUnavailable = false
        guard let hotKey else { return }
        let id = EventHotKeyID(signature: OSType(0x4B544943), id: 1) // "KTIC"
        let status = RegisterEventHotKey(
            hotKey.keyCode, hotKey.carbonModifiers, id, GetApplicationEventTarget(), 0, &reference
        )
        isUnavailable = status != noErr
    }
}
