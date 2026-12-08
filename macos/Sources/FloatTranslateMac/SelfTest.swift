import AppKit

/// Runs the request paths against the configured gateway and writes a report.
/// The API key is read from the Keychain and never written to the report.
@MainActor
enum SelfTest {
    static func run(reportPath: String) async {
        var lines: [String] = []
        func log(_ text: String) {
            lines.append(text)
            print(text)
        }

        let store = Store()
        let settings = store.settings
        let api = APIClient()

        log("== 配置 ==")
        log("接口地址：\(settings.endpoint)")
        log("文字模型：\(settings.model)")
        log("视觉模型：\(settings.visionModel)")
        log("语言：\(settings.sourceLanguage) → \(settings.targetLanguage)")
        log("快捷键：\(settings.selectionShortcut) / \(settings.captureShortcut)")
        let key = Keychain.read()
        log("钥匙串密钥：\(key.isEmpty ? "未设置" : "已设置（长度 \(key.count)）")")
        log("权限：辅助功能 \(Permissions.accessibilityGranted ? "已授予" : "未授予")，屏幕录制 \(Permissions.screenRecordingGranted ? "已授予" : "未授予")")

        log("== 端点规则 ==")
        for candidate in [settings.endpoint, "https://api.openai.com/v1", "http://example.com/v1",
                          "http://100.90.178.125:18765/v1", "http://192.168.1.5:8080/v1",
                          "https://api.openai.com/v1/chat/completions"] {
            do {
                log("\(candidate) → \(try APIClient.buildEndpoint(candidate).absoluteString)")
            } catch {
                log("\(candidate) → 拒绝：\((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)")
            }
        }

        log("== 快捷键注册 ==")
        let manager = HotKeyManager()
        manager.install()
        do {
            try manager.apply(selection: try Hotkey.parse(settings.selectionShortcut),
                              capture: try Hotkey.parse(settings.captureShortcut))
            log("注册成功：\(settings.selectionShortcut) / \(settings.captureShortcut)")
        } catch {
            log("注册失败：\((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)")
        }
        manager.unregisterAll()

        log("== 错误密钥 ==")
        do {
            _ = try await api.testConnection(settings: settings, apiKey: "invalid-self-test-key")
            log("未返回错误（不符合预期）")
        } catch {
            log((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
        }

        guard !key.isEmpty else {
            log("== 未设置密钥，跳过在线请求 ==")
            finish(lines, path: reportPath)
            return
        }

        log("== 测试连接 ==")
        do {
            log("模型返回：\(try await api.testConnection(settings: settings, apiKey: key))")
        } catch {
            log("失败：\((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)")
        }

        let source = "Good design is as little design as possible."
        log("== 划词翻译 ==")
        var translation = ""
        do {
            translation = try await api.translate(settings: settings, apiKey: key, text: source, image: nil)
            log("原文：\(source)")
            log("译文：\(translation)")
        } catch {
            log("失败：\((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)")
        }

        log("== 连续两轮追问 ==")
        if !translation.isEmpty {
            do {
                let first = try await api.ask(settings: settings, apiKey: key, original: source,
                                              translation: translation, image: nil, turns: [],
                                              question: "这里为什么用 as little ... as possible？")
                log("第一轮：\(first)")
                let second = try await api.ask(settings: settings, apiKey: key, original: source,
                                               translation: translation, image: nil,
                                               turns: [ChatTurn(question: "这里为什么用 as little ... as possible？", answer: first)],
                                               question: "那有没有更口语的说法？")
                log("第二轮：\(second)")
            } catch {
                log("失败：\((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)")
            }
        }

        log("== 截图翻译与带图追问 ==")
        let image = sampleImage()
        do {
            let result = try await api.translate(settings: settings, apiKey: key, text: "", image: image)
            log("截图译文：\(result)")
            let answer = try await api.ask(settings: settings, apiKey: key, original: "",
                                           translation: result, image: image, turns: [],
                                           question: "图片里的原文是什么？")
            log("带图追问：\(answer)")
        } catch {
            log("失败：\((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)")
        }

        finish(lines, path: reportPath)
    }

    private static func finish(_ lines: [String], path: String) {
        let text = lines.joined(separator: "\n")
        try? text.write(toFile: path, atomically: true, encoding: .utf8)
        print("报告已写入：\(path)")
    }

    private static func sampleImage() -> Data {
        let size = NSSize(width: 460, height: 120)
        let image = NSImage(size: size)
        image.lockFocus()
        NSColor.white.setFill()
        NSRect(origin: .zero, size: size).fill()
        let text = "The quick brown fox jumps over the lazy dog."
        text.draw(in: NSRect(x: 20, y: 45, width: 420, height: 40),
                  withAttributes: [.font: NSFont.systemFont(ofSize: 20), .foregroundColor: NSColor.black])
        image.unlockFocus()
        guard let tiff = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff),
              let png = bitmap.representation(using: .png, properties: [:]) else { return Data() }
        return png
    }
}
