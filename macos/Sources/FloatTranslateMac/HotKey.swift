import AppKit
import Carbon.HIToolbox

struct Hotkey: Equatable {
    var keyCode: UInt32
    var carbonModifiers: UInt32
    var display: String

    static let modifierOrder: [(symbol: String, flag: NSEvent.ModifierFlags, carbon: UInt32)] = [
        ("⌃", .control, UInt32(controlKey)),
        ("⌥", .option, UInt32(optionKey)),
        ("⇧", .shift, UInt32(shiftKey)),
        ("⌘", .command, UInt32(cmdKey))
    ]

    static let keyNames: [String: UInt32] = [
        "A": 0, "S": 1, "D": 2, "F": 3, "H": 4, "G": 5, "Z": 6, "X": 7, "C": 8, "V": 9,
        "B": 11, "Q": 12, "W": 13, "E": 14, "R": 15, "Y": 16, "T": 17,
        "1": 18, "2": 19, "3": 20, "4": 21, "6": 22, "5": 23, "=": 24, "9": 25, "7": 26,
        "-": 27, "8": 28, "0": 29, "]": 30, "O": 31, "U": 32, "[": 33, "I": 34, "P": 35,
        "L": 37, "J": 38, "'": 39, "K": 40, ";": 41, "\\": 42, ",": 43, "/": 44, "N": 45,
        "M": 46, ".": 47, "`": 50,
        "Space": 49, "Return": 36, "Tab": 48, "Delete": 51,
        "F1": 122, "F2": 120, "F3": 99, "F4": 118, "F5": 96, "F6": 97,
        "F7": 98, "F8": 100, "F9": 101, "F10": 109, "F11": 103, "F12": 111,
        "←": 123, "→": 124, "↓": 125, "↑": 126
    ]

    static let codesByName: [UInt32: String] = {
        var map: [UInt32: String] = [:]
        for (name, code) in keyNames where map[code] == nil { map[code] = name }
        return map
    }()

    static func parse(_ value: String) throws -> Hotkey {
        let text = value.trimmed
        guard !text.isEmpty else { throw AppError.message("快捷键格式无效，请重新按下组合键。") }
        var flags: NSEvent.ModifierFlags = []
        var carbon: UInt32 = 0
        var keyText = ""
        for character in text {
            if let modifier = modifierOrder.first(where: { $0.symbol == String(character) }) {
                flags.insert(modifier.flag)
                carbon |= modifier.carbon
            } else {
                keyText.append(character)
            }
        }
        guard let keyCode = keyNames[keyText] else {
            throw AppError.message("快捷键包含不支持的按键。")
        }
        guard flags.contains(.control) || flags.contains(.option) || flags.contains(.command) else {
            throw AppError.message("快捷键需要包含 ⌃、⌥ 或 ⌘，以及一个普通按键。")
        }
        return Hotkey(keyCode: keyCode, carbonModifiers: carbon, display: display(flags: flags, keyCode: keyCode))
    }

    static func display(flags: NSEvent.ModifierFlags, keyCode: UInt32) -> String {
        var text = ""
        for modifier in modifierOrder where flags.contains(modifier.flag) { text += modifier.symbol }
        text += codesByName[keyCode] ?? "?"
        return text
    }

    static func from(event: NSEvent) -> Hotkey? {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        guard flags.contains(.control) || flags.contains(.option) || flags.contains(.command) else { return nil }
        guard codesByName[UInt32(event.keyCode)] != nil else { return nil }
        var carbon: UInt32 = 0
        for modifier in modifierOrder where flags.contains(modifier.flag) { carbon |= modifier.carbon }
        return Hotkey(keyCode: UInt32(event.keyCode), carbonModifiers: carbon,
                      display: display(flags: flags, keyCode: UInt32(event.keyCode)))
    }
}

final class HotKeyManager {
    static let selectionID: UInt32 = 4101
    static let captureID: UInt32 = 4102
    private static let signature: OSType = 0x46544D43 // 'FTMC'

    private var refs: [UInt32: EventHotKeyRef] = [:]
    private var handlers: [UInt32: () -> Void] = [:]
    private var current: [UInt32: Hotkey] = [:]
    private var eventHandler: EventHandlerRef?
    private var suspended = false

    func install() {
        guard eventHandler == nil else { return }
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let callback: EventHandlerUPP = { _, event, userData in
            guard let event, let userData else { return OSStatus(eventNotHandledErr) }
            var identifier = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                           EventParamType(typeEventHotKeyID), nil,
                                           MemoryLayout<EventHotKeyID>.size, nil, &identifier)
            guard status == noErr else { return status }
            let manager = Unmanaged<HotKeyManager>.fromOpaque(userData).takeUnretainedValue()
            manager.fire(identifier.id)
            return noErr
        }
        InstallEventHandler(GetApplicationEventTarget(), callback, 1, &eventType,
                            Unmanaged.passUnretained(self).toOpaque(), &eventHandler)
    }

    func setHandler(id: UInt32, action: @escaping () -> Void) {
        handlers[id] = action
    }

    private func fire(_ id: UInt32) {
        handlers[id]?()
    }

    @discardableResult
    private func register(id: UInt32, _ hotkey: Hotkey) -> Bool {
        unregister(id: id)
        var reference: EventHotKeyRef?
        let identifier = EventHotKeyID(signature: HotKeyManager.signature, id: id)
        let status = RegisterEventHotKey(hotkey.keyCode, hotkey.carbonModifiers, identifier,
                                         GetApplicationEventTarget(), 0, &reference)
        guard status == noErr, let reference else { return false }
        refs[id] = reference
        current[id] = hotkey
        return true
    }

    private func unregister(id: UInt32) {
        if let reference = refs.removeValue(forKey: id) {
            UnregisterEventHotKey(reference)
        }
    }

    /// Registers both shortcuts; on conflict the previous pair is restored.
    func apply(selection: Hotkey, capture: Hotkey) throws {
        guard selection != capture else { throw AppError.message("两个快捷键不能相同。") }
        let previous = current
        unregister(id: HotKeyManager.selectionID)
        unregister(id: HotKeyManager.captureID)
        current.removeAll()

        var conflict: Hotkey?
        if !register(id: HotKeyManager.selectionID, selection) {
            conflict = selection
        } else if !register(id: HotKeyManager.captureID, capture) {
            conflict = capture
        }

        if let conflict {
            unregister(id: HotKeyManager.selectionID)
            unregister(id: HotKeyManager.captureID)
            var restored = true
            for (id, hotkey) in previous {
                restored = register(id: id, hotkey) && restored
            }
            current = restored ? previous : current
            throw AppError.message("快捷键 \(conflict.display) 已被系统或其他软件占用，请换一个组合。"
                                   + (restored ? "" : "旧快捷键也无法恢复，请重新设置。"))
        }
        suspended = false
    }

    /// Frees the shortcuts while the recorder field has keyboard focus.
    func suspend() {
        guard !suspended else { return }
        suspended = true
        unregister(id: HotKeyManager.selectionID)
        unregister(id: HotKeyManager.captureID)
    }

    func resume() {
        guard suspended else { return }
        suspended = false
        for (id, hotkey) in current {
            _ = register(id: id, hotkey)
        }
    }

    func unregisterAll() {
        unregister(id: HotKeyManager.selectionID)
        unregister(id: HotKeyManager.captureID)
    }
}

/// Click, press a combination, done. Requires ⌃/⌥/⌘ plus one ordinary key.
final class HotkeyRecorderView: NSView {
    private let label = NSTextField(labelWithString: "")
    private let hint = NSTextField(labelWithString: "")

    var hotkey: Hotkey? { didSet { refresh() } }
    var onRecorded: ((Hotkey) -> Void)?
    var onFocusChange: ((Bool) -> Void)?

    private var recording = false {
        didSet { refresh() }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.borderWidth = 1

        label.font = .systemFont(ofSize: 13, weight: .medium)
        label.alignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)

        hint.font = .systemFont(ofSize: 11)
        hint.textColor = .tertiaryLabelColor
        hint.alignment = .center
        hint.translatesAutoresizingMaskIntoConstraints = false
        addSubview(hint)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 32),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            hint.centerYAnchor.constraint(equalTo: centerYAnchor),
            hint.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            hint.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10)
        ])
        refresh()
    }

    required init?(coder: NSCoder) { fatalError() }

    override var acceptsFirstResponder: Bool { true }

    override func becomeFirstResponder() -> Bool {
        recording = true
        onFocusChange?(true)
        return super.becomeFirstResponder()
    }

    override func resignFirstResponder() -> Bool {
        recording = false
        onFocusChange?(false)
        return super.resignFirstResponder()
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 48 { // Tab keeps moving focus
            super.keyDown(with: event)
            return
        }
        guard let hotkey = Hotkey.from(event: event) else {
            NSSound.beep()
            return
        }
        self.hotkey = hotkey
        onRecorded?(hotkey)
    }

    override func updateLayer() {
        super.updateLayer()
        applyColors()
    }

    private func refresh() {
        label.stringValue = hotkey?.display ?? "未设置"
        hint.stringValue = recording ? "按下组合键" : ""
        label.isHidden = recording && hotkey == nil
        hint.isHidden = !recording || hotkey != nil
        applyColors()
    }

    private func applyColors() {
        layer?.backgroundColor = (recording
            ? NSColor.controlAccentColor.withAlphaComponent(0.12)
            : NSColor.textBackgroundColor.withAlphaComponent(0.6)).cgColor
        layer?.borderColor = (recording
            ? NSColor.controlAccentColor.withAlphaComponent(0.8)
            : NSColor.separatorColor.withAlphaComponent(0.6)).cgColor
    }
}
