import AppKit
import ServiceManagement

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let store = Store()
    private let api = APIClient()
    private let hotKeys = HotKeyManager()
    private var statusItem: NSStatusItem?
    private var mainWindow: MainWindowController?
    private var popup: PopupController?
    private var selecting = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildStatusItem()
        hotKeys.install()
        hotKeys.setHandler(id: HotKeyManager.selectionID) { [weak self] in
            Task { @MainActor in self?.globalTranslate(capture: false) }
        }
        hotKeys.setHandler(id: HotKeyManager.captureID) { [weak self] in
            Task { @MainActor in self?.globalTranslate(capture: true) }
        }
        applyHotKeys()

        let controller = MainWindowController(store: store, api: api) { [weak self] next, key in
            try self?.applySettings(next, apiKey: key)
        }
        controller.onRecordingStateChange = { [weak self] focused in
            guard let self else { return }
            if focused { hotKeys.suspend() } else { hotKeys.resume() }
        }
        controller.onRetranslate = { [weak self] text in
            self?.translate(text: text)
        }
        mainWindow = controller

        if !store.settings.isConfigured || CommandLine.arguments.contains("--settings") {
            controller.present(page: .settings)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotKeys.unregisterAll()
        popup?.close()
    }

    // MARK: - Status item

    private func buildStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let image = NSImage(systemSymbolName: "character.bubble", accessibilityDescription: "浮译") {
            image.isTemplate = true
            item.button?.image = image
        } else {
            item.button?.title = "译"
        }
        item.button?.toolTip = "浮译 · 划词与框选翻译"

        let menu = NSMenu()
        menu.addItem(menuItem("打开设置", #selector(openSettings), ","))
        menu.addItem(menuItem("翻译剪贴板", #selector(translateClipboard), ""))
        menu.addItem(menuItem("历史记录", #selector(openHistory), ""))
        menu.addItem(.separator())
        menu.addItem(menuItem("退出浮译", #selector(quit), "q"))
        item.menu = menu
        statusItem = item
    }

    private func menuItem(_ title: String, _ action: Selector, _ key: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    @objc private func openSettings() { mainWindow?.present(page: .settings) }
    @objc private func openHistory() { mainWindow?.present(page: .history) }
    @objc private func quit() { NSApp.terminate(nil) }

    // MARK: - Hotkeys & settings

    private func applyHotKeys() {
        do {
            try hotKeys.apply(selection: try Hotkey.parse(store.settings.selectionShortcut),
                              capture: try Hotkey.parse(store.settings.captureShortcut))
        } catch {
            let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            showNotice(message + " 点击设置进行调整。")
        }
    }

    private func applySettings(_ next: AppSettings, apiKey: String) throws {
        let old = store.settings
        let selection = try Hotkey.parse(next.selectionShortcut)
        let capture = try Hotkey.parse(next.captureShortcut)
        var hotkeysApplied = false
        var startupApplied = false
        do {
            try hotKeys.apply(selection: selection, capture: capture)
            hotkeysApplied = true
            if next.startAtLogin != old.startAtLogin {
                try setStartAtLogin(next.startAtLogin)
                startupApplied = true
            }
            guard Keychain.write(apiKey) else {
                throw AppError.message("API Key 无法写入钥匙串，请检查钥匙串访问权限。")
            }
            try store.save(next)
        } catch {
            if hotkeysApplied,
               let oldSelection = try? Hotkey.parse(old.selectionShortcut),
               let oldCapture = try? Hotkey.parse(old.captureShortcut) {
                try? hotKeys.apply(selection: oldSelection, capture: oldCapture)
            }
            if startupApplied {
                try? setStartAtLogin(old.startAtLogin)
            }
            throw error
        }
    }

    private func setStartAtLogin(_ enabled: Bool) throws {
        guard #available(macOS 13.0, *) else {
            throw AppError.message("开机自启需要 macOS 13 及以上。")
        }
        if enabled {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
    }

    // MARK: - Translation entry points

    @objc private func translateClipboard() {
        let text = NSPasteboard.general.string(forType: .string)?.trimmed ?? ""
        translate(text: text)
    }

    private func translate(text: String) {
        guard store.settings.isConfigured else {
            showNotice("请先连接你的大模型 API。点击下方设置，填写 API 地址、密钥和模型后保存。")
            return
        }
        guard !text.isEmpty else {
            showNotice("剪贴板里没有可翻译的文字。")
            return
        }
        guard text.count <= 60000 else {
            showNotice("文字超过 60,000 字，请分段翻译。")
            return
        }
        openPopup(text: text, image: nil)
    }

    private func globalTranslate(capture: Bool) {
        guard !selecting else { return }
        guard store.settings.isConfigured else {
            showNotice("请先连接你的大模型 API。点击下方设置，填写 API 地址、密钥和模型后保存。")
            return
        }
        selecting = true
        Task { [weak self] in
            guard let self else { return }
            defer { selecting = false }
            if capture {
                let mainVisible = mainWindow?.window.isVisible ?? false
                mainWindow?.window.orderOut(nil)
                popup?.close()
                try? await Task.sleep(nanoseconds: 180_000_000)
                do {
                    let image = try await ScreenCapturer.capture()
                    openPopup(text: "", image: image)
                } catch AppError.cancelled {
                    // Esc during selection: stay quiet.
                } catch {
                    let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                    let action: (() -> Void)? = Permissions.screenRecordingGranted
                        ? nil : { Permissions.openScreenRecordingSettings() }
                    showNotice(message, action: action)
                }
                if mainVisible { mainWindow?.present(page: .settings) }
            } else {
                do {
                    let text = try await SelectionReader.read()
                    guard text.count <= 60000 else {
                        throw AppError.message("选中文字超过 60,000 字，请缩小选区。")
                    }
                    openPopup(text: text, image: nil)
                } catch {
                    let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                    let action: (() -> Void)? = Permissions.accessibilityGranted
                        ? nil : { Permissions.openAccessibilitySettings() }
                    showNotice(message, action: action)
                }
            }
        }
    }

    private func openPopup(text: String, image: Data?) {
        popup?.close()
        let controller = PopupController(settings: store.settings, apiKey: Keychain.read(), text: text,
                                         image: image, api: api, store: store,
                                         onOpenSettings: { [weak self] in self?.openSettings() })
        controller.onClosed = { [weak self, weak controller] in
            guard let self, let controller, self.popup === controller else { return }
            self.popup = nil
        }
        popup = controller
        controller.show()
        controller.translate()
    }

    private func showNotice(_ message: String, action: (() -> Void)? = nil) {
        popup?.close()
        let controller = PopupController(settings: store.settings, apiKey: "", text: "", image: nil,
                                         api: api, store: store,
                                         onOpenSettings: { [weak self] in self?.openSettings() })
        controller.onClosed = { [weak self, weak controller] in
            guard let self, let controller, self.popup === controller else { return }
            self.popup = nil
        }
        popup = controller
        controller.showNotice(message, action: action)
    }
}
