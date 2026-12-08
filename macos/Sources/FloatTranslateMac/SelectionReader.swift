import AppKit
import ApplicationServices
import Carbon.HIToolbox

enum Permissions {
    static var accessibilityGranted: Bool { AXIsProcessTrusted() }

    static func requestAccessibility() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    static var screenRecordingGranted: Bool { CGPreflightScreenCaptureAccess() }

    static func requestScreenRecording() {
        _ = CGRequestScreenCaptureAccess()
    }

    static func openAccessibilitySettings() {
        open("x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
    }

    static func openScreenRecordingSettings() {
        open("x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")
    }

    static func openSettings(_ kind: PermissionKind) {
        switch kind {
        case .accessibility: openAccessibilitySettings()
        case .screenRecording: openScreenRecordingSettings()
        }
    }

    private static func open(_ string: String) {
        guard let url = URL(string: string) else { return }
        NSWorkspace.shared.open(url)
    }
}

private struct PasteboardSnapshot {
    var items: [[NSPasteboard.PasteboardType: Data]] = []
    var hasData = false
}

enum SelectionReader {
    private static var promptedAccessibility = false

    static func read() async throws -> String {
        for _ in 0..<50 {
            if !modifiersDown() { break }
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        guard !modifiersDown() else { throw AppError.message("请松开快捷键后重试。") }

        let pasteboard = NSPasteboard.general
        let snapshot = takeSnapshot()
        let before = pasteboard.changeCount
        guard sendCopy() else {
            throw AppError.message("无法读取选区。请确认目标程序没有以更高权限运行，或使用框选截图翻译。")
        }

        var text: String?
        var copied = before
        for _ in 0..<40 {
            try? await Task.sleep(nanoseconds: 25_000_000)
            copied = pasteboard.changeCount
            if copied == before { continue }
            text = pasteboard.string(forType: .string)
            break
        }
        // Only restore when nobody else replaced the clipboard in the meantime.
        if copied != before, pasteboard.changeCount == copied {
            restore(snapshot)
        }

        guard let text, !text.trimmed.isEmpty else {
            // The copy is attempted first: some systems grant the capability through a
            // permission that AXIsProcessTrusted() does not report.
            if !Permissions.accessibilityGranted {
                if !promptedAccessibility {
                    promptedAccessibility = true
                    Permissions.requestAccessibility()
                }
                throw AppError.permission(.accessibility)
            }
            throw AppError.message("没有读到选中文字。请先选中可复制的文本；图片、受保护内容或高权限窗口可尝试框选截图。")
        }
        return text
    }

    private static func modifiersDown() -> Bool {
        let keys: [CGKeyCode] = [CGKeyCode(kVK_Option), CGKeyCode(kVK_Command), CGKeyCode(kVK_Control), CGKeyCode(kVK_Shift)]
        return keys.contains { CGEventSource.keyState(.combinedSessionState, key: $0) }
    }

    private static func sendCopy() -> Bool {
        let source = CGEventSource(stateID: .combinedSessionState)
        guard let down = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_C), keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_C), keyDown: false) else {
            return false
        }
        down.flags = .maskCommand
        up.flags = .maskCommand
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
        return true
    }

    private static func takeSnapshot() -> PasteboardSnapshot {
        var snapshot = PasteboardSnapshot()
        for item in NSPasteboard.general.pasteboardItems ?? [] {
            var map: [NSPasteboard.PasteboardType: Data] = [:]
            for type in item.types {
                if let data = item.data(forType: type) { map[type] = data }
            }
            if !map.isEmpty {
                snapshot.items.append(map)
                snapshot.hasData = true
            }
        }
        return snapshot
    }

    private static func restore(_ snapshot: PasteboardSnapshot) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        guard snapshot.hasData else { return }
        for map in snapshot.items {
            let item = NSPasteboardItem()
            for (type, data) in map { item.setData(data, forType: type) }
            pasteboard.writeObjects([item])
        }
    }
}

enum ScreenCapturer {
    private static var promptedScreenRecording = false

    /// The capture lives in memory only: the temporary file is removed before this returns.
    static func capture() async throws -> Data {
        guard Permissions.screenRecordingGranted else {
            if !promptedScreenRecording {
                promptedScreenRecording = true
                Permissions.requestScreenRecording()
            }
            throw AppError.permission(.screenRecording)
        }

        let folder = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("floattranslate-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        let file = folder.appendingPathComponent("capture.png")
        defer { try? FileManager.default.removeItem(at: folder) }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        process.arguments = ["-i", "-x", file.path]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        let status = await withCheckedContinuation { (continuation: CheckedContinuation<Int32, Never>) in
            process.terminationHandler = { process in
                continuation.resume(returning: process.terminationStatus)
            }
            do {
                try process.run()
            } catch {
                process.terminationHandler = nil
                continuation.resume(returning: -1)
            }
        }

        guard status == 0, let data = try? Data(contentsOf: file), !data.isEmpty else {
            throw AppError.cancelled
        }
        return data
    }
}
