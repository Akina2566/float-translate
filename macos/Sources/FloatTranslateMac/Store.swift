import AppKit
import Security

struct AppSettings: Codable, Equatable {
    var endpoint: String
    var model: String
    var visionModel: String
    var followUpReasoning: String
    var prompt: String
    var capturePrompt: String?
    var selectionShortcut: String
    var captureShortcut: String
    var sourceLanguage: String
    var targetLanguage: String
    var keepHistory: Bool
    var startAtLogin: Bool

    static let defaultEndpoint = "http://laptop-kr6a8cum.tail09bcbf.ts.net:18765/v1"
    static let defaultModel = "workbuddy/deepseek-v4.1-flash"

    /// Layout rules sent with every screenshot translation; editable in the settings.
    static let defaultCapturePrompt = """
    Mirror the original layout exactly: follow the reading order (top to bottom, left to right), \
    and produce exactly one output line for every line of text in the screenshot, in the same order. \
    Never merge two original lines into one, never split one original line into several, \
    and keep a blank line only where the screenshot has one. \
    Keep short labels with their values on the same line. \
    Do not reorder, summarise, or add commentary. Skip regions without legible text. \
    If nothing is legible, say that no legible text was found.
    """

    static let targetLanguages = ["简体中文", "繁体中文", "English", "日本語"]
    static let sourceLanguages = ["自动", "中文", "英文", "日文"]

    static let reasoningOptions: [(label: String, value: String)] = [
        ("跟随网关（默认）", ""),
        ("低（low）", "low"),
        ("中（medium）", "medium"),
        ("高（high）", "high"),
        ("最高（max）", "max")
    ]

    init() {
        endpoint = AppSettings.defaultEndpoint
        model = AppSettings.defaultModel
        visionModel = AppSettings.defaultModel
        followUpReasoning = ""
        prompt = ""
        capturePrompt = nil
        selectionShortcut = "⌥Q"
        captureShortcut = "⌥W"
        sourceLanguage = "自动"
        targetLanguage = "简体中文"
        keepHistory = true
        startAtLogin = false
    }

    var isConfigured: Bool {
        !model.trimmed.isEmpty && !endpoint.trimmed.isEmpty
    }

    func validate() throws {
        _ = try APIClient.buildEndpoint(endpoint)
        guard !model.trimmed.isEmpty else { throw AppError.message("请填写文字模型 ID。") }
        guard model.count <= 200, visionModel.count <= 200 else { throw AppError.message("模型 ID 太长，请检查输入。") }
        let selection = try Hotkey.parse(selectionShortcut)
        let capture = try Hotkey.parse(captureShortcut)
        guard selection != capture else { throw AppError.message("两个快捷键不能相同。") }
    }
}

struct HistoryEntry: Codable, Equatable {
    var source: String
    var translation: String
    var target: String
    var model: String
    var time: Date
}

struct ChatTurn {
    var question: String
    var answer: String
}

enum PermissionKind {
    case accessibility
    case screenRecording
}

enum AppError: LocalizedError {
    case message(String)
    case permission(PermissionKind)
    case cancelled

    var errorDescription: String? {
        switch self {
        case .message(let text): return text
        case .permission(.accessibility):
            return "浮译需要权限才能读取选中的文字。\n请在「系统设置 › 隐私与安全性」中允许浮译（辅助功能，部分系统显示为「设备控制和数据访问」），然后重试。"
        case .permission(.screenRecording):
            return "浮译需要屏幕录制权限才能框选翻译。\n请在「系统设置 › 隐私与安全性 › 屏幕录制」中打开浮译，然后重试。"
        case .cancelled: return "已取消"
        }
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

/// Keychain storage for the API key. The key never reaches settings.json or the logs.
enum Keychain {
    private static let service = "com.akina.floattranslatemac"
    private static let account = "api-key"

    static func read() -> String {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data,
              let value = String(data: data, encoding: .utf8) else { return "" }
        return value
    }

    static func write(_ value: String) -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
        guard !value.isEmpty else { return true }
        var attributes = query
        attributes[kSecValueData as String] = Data(value.utf8)
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        return SecItemAdd(attributes as CFDictionary, nil) == errSecSuccess
    }
}

final class Store {
    let directory: URL
    private(set) var settings: AppSettings
    private(set) var history: [HistoryEntry] = []
    private(set) var warning: String = ""

    private let settingsURL: URL
    private let historyURL: URL

    init(directory: URL? = nil) {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        self.directory = directory ?? base.appendingPathComponent("FloatTranslateMac", isDirectory: true)
        settingsURL = self.directory.appendingPathComponent("settings.json")
        historyURL = self.directory.appendingPathComponent("history.json")

        if let data = try? Data(contentsOf: settingsURL),
           let decoded = try? JSONDecoder().decode(AppSettings.self, from: data) {
            settings = decoded
        } else {
            settings = AppSettings()
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let data = try? Data(contentsOf: historyURL),
           let decoded = try? decoder.decode([HistoryEntry].self, from: data) {
            history = Array(decoded.prefix(100))
        }
    }

    func save(_ next: AppSettings) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(next)
        try data.write(to: settingsURL, options: .atomic)
        settings = next
    }

    func remember(_ entry: HistoryEntry) throws {
        guard settings.keepHistory else { return }
        history.insert(entry, at: 0)
        if history.count > 100 { history.removeLast(history.count - 100) }
        try writeHistory()
    }

    func clearHistory() throws {
        history.removeAll()
        try writeHistory()
    }

    private func writeHistory() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        try encoder.encode(history).write(to: historyURL, options: .atomic)
    }
}
