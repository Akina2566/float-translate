import AppKit

@MainActor
final class MainWindowController: NSObject, NSWindowDelegate {
    private let store: Store
    private let api: APIClient
    private var onSave: ((AppSettings, String) throws -> Void)?

    let window: NSWindow
    private let root = Theme.makeGlass(material: .windowBackground)
    private let sidebar = Theme.makeGlass(material: .sidebar)

    private let settingsPage = NSView()
    private let historyPage = NSView()
    private var settingsButton: NSButton!
    private var historyButton: NSButton!
    private let sidebarStatus = Theme.label("", size: 11, color: .secondaryLabelColor)
    private let statusDot = NSView()

    // Settings fields
    private let endpointField = Theme.textField(placeholder: "https://api.openai.com/v1")
    private let apiKeyField = Theme.secureField(placeholder: "留空表示免鉴权")
    private let apiKeyVisibleField = Theme.textField(placeholder: "留空表示免鉴权")
    private let revealKeyCheckbox = Theme.checkbox("显示密钥")
    private let modelField = Theme.textField(placeholder: "模型 ID")
    private let visionModelField = Theme.textField(placeholder: "留空时使用文字模型")
    private let reasoningPopUp = Theme.popUp(items: AppSettings.reasoningOptions.map(\.label))
    private let promptView = MultilineTextView()
    private let capturePromptView = MultilineTextView()
    private let targetPopUp = Theme.popUp(items: AppSettings.targetLanguages)
    private let sourcePopUp = Theme.popUp(items: AppSettings.sourceLanguages)
    private let selectionRecorder = HotkeyRecorderView()
    private let captureRecorder = HotkeyRecorderView()
    private let keepHistoryCheckbox = Theme.checkbox("保存最近 100 条翻译记录（不保存截图）")
    private let startAtLoginCheckbox = Theme.checkbox("登录时自动启动")
    private let statusLabel = Theme.wrappingLabel("", size: 12)
    private let testButton = Theme.secondaryButton("测试连接", target: nil, action: nil)
    private let saveButton = Theme.primaryButton("保存并应用", target: nil, action: nil)

    private let historyStack = NSStackView()
    private let historyHeaderStatus = Theme.label("", size: 12, color: .secondaryLabelColor)

    private var testTask: Task<Void, Never>?

    init(store: Store, api: APIClient, onSave: ((AppSettings, String) throws -> Void)?) {
        self.store = store
        self.api = api
        self.onSave = onSave
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1040, height: 720),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                          backing: .buffered, defer: false)
        super.init()
        build()
        loadSettings()
        refreshStatus()
    }

    // MARK: - Build

    private func build() {
        window.title = "浮译"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.backgroundColor = .clear
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.contentView = root
        window.center()
        window.setFrameAutosaveName("FloatTranslateMain")

        // A clear, non-opaque window has no system corner mask, so the glass has to be
        // rounded here or it fills the four window corners.
        root.wantsLayer = true
        root.layer?.cornerRadius = 10
        root.layer?.masksToBounds = true

        root.translatesAutoresizingMaskIntoConstraints = true
        sidebar.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(sidebar)
        root.addSubview(settingsPage)
        root.addSubview(historyPage)
        settingsPage.translatesAutoresizingMaskIntoConstraints = false
        historyPage.translatesAutoresizingMaskIntoConstraints = false

        NSLayoutConstraint.activate([
            sidebar.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            sidebar.topAnchor.constraint(equalTo: root.topAnchor),
            sidebar.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            sidebar.widthAnchor.constraint(equalToConstant: 212),

            settingsPage.leadingAnchor.constraint(equalTo: sidebar.trailingAnchor),
            settingsPage.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            settingsPage.topAnchor.constraint(equalTo: root.topAnchor),
            settingsPage.bottomAnchor.constraint(equalTo: root.bottomAnchor),

            historyPage.leadingAnchor.constraint(equalTo: sidebar.trailingAnchor),
            historyPage.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            historyPage.topAnchor.constraint(equalTo: root.topAnchor),
            historyPage.bottomAnchor.constraint(equalTo: root.bottomAnchor)
        ])

        buildSidebar()
        buildSettingsPage()
        buildHistoryPage()
        show(page: .settings)
    }

    private func buildSidebar() {
        let badge = AppearanceAwareView()
        badge.translatesAutoresizingMaskIntoConstraints = false
        badge.wantsLayer = true
        badge.layer?.cornerRadius = 12
        badge.apply = { view in
            view.layer?.backgroundColor = Theme.brand.cgColor
        }
        let glyph = Theme.label("译", size: 22, weight: .semibold, color: .textBackgroundColor)
        glyph.alignment = .center
        badge.addSubview(glyph)
        NSLayoutConstraint.activate([
            badge.widthAnchor.constraint(equalToConstant: 44),
            badge.heightAnchor.constraint(equalToConstant: 44),
            glyph.centerXAnchor.constraint(equalTo: badge.centerXAnchor),
            glyph.centerYAnchor.constraint(equalTo: badge.centerYAnchor)
        ])

        let title = Theme.label("浮译", size: 22, weight: .bold)
        let subtitle = Theme.label("FLOAT TRANSLATE", size: 9, weight: .medium, color: .secondaryLabelColor)

        settingsButton = navButton(title: "设置", symbol: "gearshape", action: #selector(showSettingsPage))
        historyButton = navButton(title: "历史记录", symbol: "clock.arrow.circlepath", action: #selector(showHistoryPage))

        statusDot.translatesAutoresizingMaskIntoConstraints = false
        statusDot.wantsLayer = true
        statusDot.layer?.cornerRadius = 4
        NSLayoutConstraint.activate([
            statusDot.widthAnchor.constraint(equalToConstant: 8),
            statusDot.heightAnchor.constraint(equalToConstant: 8)
        ])
        let statusRow = NSStackView(views: [statusDot, sidebarStatus])
        statusRow.orientation = .horizontal
        statusRow.alignment = .centerY
        statusRow.spacing = 6
        statusRow.translatesAutoresizingMaskIntoConstraints = false

        let column = NSStackView(views: [badge, title, subtitle])
        column.orientation = .vertical
        column.alignment = .leading
        column.spacing = 4
        column.translatesAutoresizingMaskIntoConstraints = false
        column.setCustomSpacing(12, after: badge)

        let spacer = NSView()
        spacer.translatesAutoresizingMaskIntoConstraints = false
        spacer.setContentHuggingPriority(.defaultLow, for: .vertical)

        let stack = NSStackView(views: [column, settingsButton, historyButton, spacer, statusRow])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.setCustomSpacing(26, after: column)
        sidebar.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: sidebar.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: sidebar.trailingAnchor, constant: -16),
            stack.topAnchor.constraint(equalTo: sidebar.topAnchor, constant: 40),
            stack.bottomAnchor.constraint(equalTo: sidebar.bottomAnchor, constant: -20),
            settingsButton.widthAnchor.constraint(equalTo: stack.widthAnchor),
            historyButton.widthAnchor.constraint(equalTo: stack.widthAnchor)
        ])
    }

    private func navButton(title: String, symbol: String, action: Selector) -> NSButton {
        let button = NSButton(title: title, target: self, action: action)
        button.isBordered = false
        button.font = .systemFont(ofSize: 13, weight: .medium)
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
        button.image?.isTemplate = true
        button.imagePosition = .imageLeading
        button.alignment = .left
        button.translatesAutoresizingMaskIntoConstraints = false
        button.wantsLayer = true
        button.layer?.cornerRadius = 8
        button.heightAnchor.constraint(equalToConstant: 34).isActive = true
        return button
    }

    private func buildSettingsPage() {
        let scroll = NSScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        scroll.borderType = .noBorder

        let document = FlippedView()
        document.translatesAutoresizingMaskIntoConstraints = false
        scroll.documentView = document
        NSLayoutConstraint.activate([
            document.leadingAnchor.constraint(equalTo: scroll.contentView.leadingAnchor),
            document.trailingAnchor.constraint(equalTo: scroll.contentView.trailingAnchor),
            document.topAnchor.constraint(equalTo: scroll.contentView.topAnchor)
        ])

        let heading = Theme.label("按你的习惯来。", size: 28, weight: .bold)
        let subheading = Theme.label("连接大模型，设置顺手的快捷键。", size: 13, color: .secondaryLabelColor)

        let stack = NSStackView(views: [heading, subheading])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.setCustomSpacing(22, after: subheading)

        let cards = [apiCard(), languageCard(), shortcutCard(), usageCard()]
        for (index, card) in cards.enumerated() {
            stack.addArrangedSubview(card)
            card.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
            if index < cards.count - 1 {
                stack.setCustomSpacing(16, after: card)
            }
        }

        document.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: document.leadingAnchor, constant: 32),
            stack.trailingAnchor.constraint(equalTo: document.trailingAnchor, constant: -32),
            stack.topAnchor.constraint(equalTo: document.topAnchor, constant: 36),
            stack.bottomAnchor.constraint(equalTo: document.bottomAnchor, constant: -24)
        ])

        let footer = NSView()
        footer.translatesAutoresizingMaskIntoConstraints = false
        let separator = NSBox()
        separator.boxType = .separator
        separator.translatesAutoresizingMaskIntoConstraints = false
        footer.addSubview(separator)

        testButton.target = self
        testButton.action = #selector(testConnection)
        saveButton.target = self
        saveButton.action = #selector(saveSettings)

        let buttons = NSStackView(views: [testButton, saveButton])
        buttons.orientation = .horizontal
        buttons.alignment = .centerY
        buttons.spacing = 10
        buttons.translatesAutoresizingMaskIntoConstraints = false
        footer.addSubview(statusLabel)
        footer.addSubview(buttons)

        settingsPage.addSubview(scroll)
        settingsPage.addSubview(footer)
        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: settingsPage.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: settingsPage.trailingAnchor),
            scroll.topAnchor.constraint(equalTo: settingsPage.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: footer.topAnchor),

            footer.leadingAnchor.constraint(equalTo: settingsPage.leadingAnchor),
            footer.trailingAnchor.constraint(equalTo: settingsPage.trailingAnchor),
            footer.bottomAnchor.constraint(equalTo: settingsPage.bottomAnchor),
            footer.heightAnchor.constraint(equalToConstant: 62),

            separator.leadingAnchor.constraint(equalTo: footer.leadingAnchor),
            separator.trailingAnchor.constraint(equalTo: footer.trailingAnchor),
            separator.topAnchor.constraint(equalTo: footer.topAnchor),

            statusLabel.leadingAnchor.constraint(equalTo: footer.leadingAnchor, constant: 32),
            statusLabel.centerYAnchor.constraint(equalTo: footer.centerYAnchor),
            statusLabel.trailingAnchor.constraint(lessThanOrEqualTo: buttons.leadingAnchor, constant: -16),

            buttons.trailingAnchor.constraint(equalTo: footer.trailingAnchor, constant: -32),
            buttons.centerYAnchor.constraint(equalTo: footer.centerYAnchor)
        ])
    }

    private func card(title: String, subtitle: String?, content: [NSView]) -> NSView {
        let container = Theme.card()
        Theme.applyCardAppearance(container)

        let titleLabel = Theme.label(title, size: 15, weight: .semibold)
        let stack = NSStackView(views: [titleLabel])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        if let subtitle {
            let subtitleLabel = Theme.label(subtitle, size: 12, color: .secondaryLabelColor)
            stack.addArrangedSubview(subtitleLabel)
            stack.setCustomSpacing(16, after: subtitleLabel)
        } else {
            stack.setCustomSpacing(16, after: titleLabel)
        }
        for view in content {
            stack.addArrangedSubview(view)
        }
        container.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 22),
            stack.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -22),
            stack.topAnchor.constraint(equalTo: container.topAnchor, constant: 20),
            stack.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -20)
        ])
        return container
    }

    private func fieldBlock(_ title: String, _ field: NSView, hint: String? = nil, fill: Bool = true) -> NSStackView {
        let stack = NSStackView(views: [Theme.label(title, size: 12, weight: .medium)])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.addArrangedSubview(field)
        if fill {
            field.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
        if let hint {
            let hintLabel = Theme.wrappingLabel(hint, size: 11, color: .tertiaryLabelColor)
            stack.addArrangedSubview(hintLabel)
            hintLabel.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
        return stack
    }

    private func apiCard() -> NSView {
        apiKeyVisibleField.isHidden = true
        revealKeyCheckbox.target = self
        revealKeyCheckbox.action = #selector(toggleKeyVisibility)

        let keyRow = NSStackView(views: [apiKeyField, apiKeyVisibleField, revealKeyCheckbox])
        keyRow.orientation = .horizontal
        keyRow.alignment = .centerY
        keyRow.spacing = 10
        keyRow.translatesAutoresizingMaskIntoConstraints = false
        apiKeyField.setContentHuggingPriority(.defaultLow, for: .horizontal)
        apiKeyVisibleField.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let endpoint = fieldBlock("API 地址", endpointField,
                                  hint: "例如 https://api.openai.com/v1，也可填写完整的 /chat/completions 地址。")
        let key = fieldBlock("API Key", keyRow,
                             hint: "使用 macOS 钥匙串加密保存，不写入配置文件；本机免鉴权服务可留空。")
        let models = NSStackView(views: [
            fieldBlock("文字模型", modelField, hint: "填写服务商提供的模型 ID。"),
            fieldBlock("视觉模型（用于框选翻译）", visionModelField, hint: "留空时使用文字模型；必须支持图片输入。")
        ])
        models.orientation = .vertical
        models.alignment = .leading
        models.spacing = 14
        models.translatesAutoresizingMaskIntoConstraints = false
        for block in models.arrangedSubviews {
            block.widthAnchor.constraint(equalTo: models.widthAnchor).isActive = true
        }

        let reasoning = fieldBlock("追问思考强度", reasoningPopUp,
                                   hint: "只影响追问；跟随网关时由服务端决定。服务商不支持所选档位时会返回错误。",
                                   fill: false)
        promptView.heightAnchor.constraint(equalToConstant: 64).isActive = true
        let prompt = fieldBlock("翻译偏好（可选）", promptView,
                                hint: "例如：保留技术术语，表达自然简洁，不添加解释。")
        capturePromptView.heightAnchor.constraint(equalToConstant: 96).isActive = true
        let capturePrompt = fieldBlock("截图排版要求", capturePromptView,
                                       hint: "框选翻译时随图片一起发给模型的要求。留空则使用默认的逐行对齐规则。")

        let views: [NSView] = [endpoint, key, models, reasoning, prompt, capturePrompt]
        let container = card(title: "大模型 API", subtitle: "支持 OpenAI 兼容的 Chat Completions 接口。", content: views)
        for view in views {
            view.widthAnchor.constraint(equalTo: container.widthAnchor, constant: -44).isActive = true
        }
        return container
    }

    private func languageCard() -> NSView {
        let target = fieldBlock("目标语言", targetPopUp, fill: false)
        let source = fieldBlock("源语言", sourcePopUp, fill: false)
        let row = NSStackView(views: [target, source])
        row.orientation = .horizontal
        row.alignment = .top
        row.spacing = 16
        row.translatesAutoresizingMaskIntoConstraints = false
        row.distribution = .fillEqually
        let container = card(title: "翻译语言", subtitle: nil, content: [row])
        row.widthAnchor.constraint(equalTo: container.widthAnchor, constant: -44).isActive = true
        return container
    }

    private func shortcutCard() -> NSView {
        selectionRecorder.hotkey = try? Hotkey.parse(store.settings.selectionShortcut)
        captureRecorder.hotkey = try? Hotkey.parse(store.settings.captureShortcut)
        selectionRecorder.onFocusChange = { [weak self] focused in self?.hotkeyRecording(focused) }
        captureRecorder.onFocusChange = { [weak self] focused in self?.hotkeyRecording(focused) }

        let reset = Theme.textButton("恢复默认快捷键", target: self, action: #selector(resetShortcuts))
        let selection = fieldBlock("选中文字翻译", selectionRecorder, fill: false)
        let capture = fieldBlock("框选截图翻译", captureRecorder, fill: false)
        let row = NSStackView(views: [selection, capture])
        row.orientation = .horizontal
        row.alignment = .top
        row.spacing = 16
        row.translatesAutoresizingMaskIntoConstraints = false
        row.distribution = .fillEqually

        let container = card(title: "全局快捷键",
                             subtitle: "点击输入框后，直接按下新的组合键。至少包含 ⌃、⌥ 或 ⌘。",
                             content: [row, reset])
        row.widthAnchor.constraint(equalTo: container.widthAnchor, constant: -44).isActive = true
        return container
    }

    private func usageCard() -> NSView {
        let hint = Theme.wrappingLabel("关闭主窗口后继续在菜单栏运行。退出请右键点击菜单栏图标。\n划词翻译适用于支持复制的程序；受保护内容可尝试框选。截图与文字仅发送至你填写的 API 服务。",
                                       size: 11, color: .tertiaryLabelColor)
        let container = card(title: "日常使用", subtitle: nil, content: [keepHistoryCheckbox, startAtLoginCheckbox, hint])
        hint.widthAnchor.constraint(equalTo: container.widthAnchor, constant: -44).isActive = true
        return container
    }

    private func buildHistoryPage() {
        let scroll = NSScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        scroll.borderType = .noBorder

        let document = FlippedView()
        document.translatesAutoresizingMaskIntoConstraints = false
        scroll.documentView = document
        NSLayoutConstraint.activate([
            document.leadingAnchor.constraint(equalTo: scroll.contentView.leadingAnchor),
            document.trailingAnchor.constraint(equalTo: scroll.contentView.trailingAnchor),
            document.topAnchor.constraint(equalTo: scroll.contentView.topAnchor)
        ])

        let heading = Theme.label("最近翻译", size: 28, weight: .bold)
        let subheading = Theme.label("保存在这台电脑上，随时回看。", size: 13, color: .secondaryLabelColor)
        let clear = Theme.secondaryButton("清空记录", target: self, action: #selector(clearHistory))
        let headingColumn = NSStackView(views: [heading, subheading])
        headingColumn.orientation = .vertical
        headingColumn.alignment = .leading
        headingColumn.spacing = 6
        headingColumn.translatesAutoresizingMaskIntoConstraints = false
        let spacer = NSView()
        spacer.translatesAutoresizingMaskIntoConstraints = false
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let headerRow = NSStackView(views: [headingColumn, spacer, clear])
        headerRow.orientation = .horizontal
        headerRow.alignment = .centerY
        headerRow.translatesAutoresizingMaskIntoConstraints = false

        historyStack.orientation = .vertical
        historyStack.alignment = .leading
        historyStack.spacing = 12
        historyStack.translatesAutoresizingMaskIntoConstraints = false

        document.addSubview(headerRow)
        document.addSubview(historyStack)
        NSLayoutConstraint.activate([
            headerRow.leadingAnchor.constraint(equalTo: document.leadingAnchor, constant: 32),
            headerRow.trailingAnchor.constraint(equalTo: document.trailingAnchor, constant: -32),
            headerRow.topAnchor.constraint(equalTo: document.topAnchor, constant: 36),

            historyStack.leadingAnchor.constraint(equalTo: document.leadingAnchor, constant: 32),
            historyStack.trailingAnchor.constraint(equalTo: document.trailingAnchor, constant: -32),
            historyStack.topAnchor.constraint(equalTo: headerRow.bottomAnchor, constant: 22),
            historyStack.bottomAnchor.constraint(equalTo: document.bottomAnchor, constant: -24)
        ])

        historyPage.addSubview(scroll)
        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: historyPage.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: historyPage.trailingAnchor),
            scroll.topAnchor.constraint(equalTo: historyPage.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: historyPage.bottomAnchor)
        ])
    }

    // MARK: - Pages

    enum Page { case settings, history }

    func show(page: Page) {
        settingsPage.isHidden = page != .settings
        historyPage.isHidden = page != .history
        settingsButton.layer?.backgroundColor = page == .settings ? Theme.brand.withAlphaComponent(0.16).cgColor : NSColor.clear.cgColor
        historyButton.layer?.backgroundColor = page == .history ? Theme.brand.withAlphaComponent(0.16).cgColor : NSColor.clear.cgColor
        settingsButton.contentTintColor = page == .settings ? Theme.brand : .labelColor
        historyButton.contentTintColor = page == .history ? Theme.brand : .labelColor
        if page == .history { renderHistory() }
    }

    @objc private func showSettingsPage() { show(page: .settings) }
    @objc private func showHistoryPage() { show(page: .history) }

    func present(page: Page) {
        show(page: page)
        window.makeKeyAndOrderFront(nil)
        if #available(macOS 14.0, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    // MARK: - Settings data

    private func loadSettings() {
        let settings = store.settings
        endpointField.stringValue = settings.endpoint
        apiKeyField.stringValue = Keychain.read()
        modelField.stringValue = settings.model
        visionModelField.stringValue = settings.visionModel
        promptView.string = settings.prompt
        capturePromptView.string = settings.capturePrompt ?? AppSettings.defaultCapturePrompt
        keepHistoryCheckbox.state = settings.keepHistory ? .on : .off
        startAtLoginCheckbox.state = settings.startAtLogin ? .on : .off
        if let index = AppSettings.reasoningOptions.firstIndex(where: { $0.value == settings.followUpReasoning }) {
            reasoningPopUp.selectItem(at: index)
        }
        targetPopUp.selectItem(withTitle: settings.targetLanguage)
        if targetPopUp.indexOfSelectedItem < 0 { targetPopUp.selectItem(at: 0) }
        sourcePopUp.selectItem(withTitle: settings.sourceLanguage)
        if sourcePopUp.indexOfSelectedItem < 0 { sourcePopUp.selectItem(at: 0) }
        statusLabel.stringValue = "修改后点击保存并应用。"
    }

    private func readEditor() throws -> (AppSettings, String) {
        var next = store.settings
        next.endpoint = endpointField.stringValue.trimmed
        next.model = modelField.stringValue.trimmed
        next.visionModel = visionModelField.stringValue.trimmed
        next.prompt = promptView.string.trimmed
        next.capturePrompt = capturePromptView.string.trimmed
        next.keepHistory = keepHistoryCheckbox.state == .on
        next.startAtLogin = startAtLoginCheckbox.state == .on
        let reasoningIndex = max(0, reasoningPopUp.indexOfSelectedItem)
        next.followUpReasoning = AppSettings.reasoningOptions[reasoningIndex].value
        next.targetLanguage = targetPopUp.titleOfSelectedItem ?? AppSettings.targetLanguages[0]
        next.sourceLanguage = sourcePopUp.titleOfSelectedItem ?? AppSettings.sourceLanguages[0]
        next.selectionShortcut = selectionRecorder.hotkey?.display ?? ""
        next.captureShortcut = captureRecorder.hotkey?.display ?? ""
        let key = (revealKeyCheckbox.state == .on ? apiKeyVisibleField.stringValue : apiKeyField.stringValue).trimmed
        guard !key.contains("\n"), !key.contains("\r") else {
            throw AppError.message("API Key 中不能包含换行，请重新粘贴密钥。")
        }
        try next.validate()
        return (next, key)
    }

    private func refreshStatus() {
        let configured = store.settings.isConfigured
        sidebarStatus.stringValue = configured ? "API 已配置" : "尚未配置 API"
        statusDot.layer?.backgroundColor = (configured
            ? NSColor(calibratedRed: 0.19, green: 0.71, blue: 0.46, alpha: 1)
            : NSColor.tertiaryLabelColor).cgColor
    }

    @objc private func toggleKeyVisibility() {
        let reveal = revealKeyCheckbox.state == .on
        if reveal {
            apiKeyVisibleField.stringValue = apiKeyField.stringValue
        } else {
            apiKeyField.stringValue = apiKeyVisibleField.stringValue
        }
        apiKeyField.isHidden = reveal
        apiKeyVisibleField.isHidden = !reveal
    }

    @objc private func resetShortcuts() {
        selectionRecorder.hotkey = try? Hotkey.parse("⌥Q")
        captureRecorder.hotkey = try? Hotkey.parse("⌥W")
    }

    private func hotkeyRecording(_ focused: Bool) {
        statusLabel.stringValue = focused ? "按下新的组合键；Tab 移到下一个输入框。" : "修改后点击保存并应用。"
        onRecordingStateChange?(focused)
    }

    var onRecordingStateChange: ((Bool) -> Void)?

    @objc private func saveSettings() {
        do {
            let (next, key) = try readEditor()
            try onSave?(next, key)
            loadSettings()
            refreshStatus()
            statusLabel.stringValue = "已保存，新的快捷键与设置立即生效。"
        } catch {
            statusLabel.stringValue = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    @objc private func testConnection() {
        testTask?.cancel()
        testButton.isEnabled = false
        statusLabel.stringValue = "正在测试连接（会发出一次小额模型请求）…"
        var settings = store.settings
        var key = ""
        do {
            (settings, key) = try readEditor()
        } catch {
            testButton.isEnabled = true
            statusLabel.stringValue = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            return
        }
        testTask = Task { [weak self] in
            guard let self else { return }
            do {
                let reply = try await api.testConnection(settings: settings, apiKey: key)
                guard !Task.isCancelled else { return }
                let preview = reply.count > 80 ? String(reply.prefix(80)) : reply
                statusLabel.stringValue = "连接成功 · 模型返回：\(preview)"
            } catch AppError.cancelled {
                statusLabel.stringValue = "测试已取消"
            } catch {
                statusLabel.stringValue = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            }
            testButton.isEnabled = true
        }
    }

    // MARK: - History

    private func renderHistory() {
        historyStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        if store.history.isEmpty {
            let empty = Theme.wrappingLabel("还没有翻译记录。\n完成一次划词或剪贴板翻译后，就可以在这里回看。", size: 15, color: .tertiaryLabelColor)
            historyStack.addArrangedSubview(empty)
            return
        }
        let formatter = DateFormatter()
        formatter.dateFormat = "MM-dd HH:mm"
        for entry in store.history {
            let card = historyCard(entry, formatter: formatter)
            historyStack.addArrangedSubview(card)
            card.widthAnchor.constraint(equalTo: historyStack.widthAnchor).isActive = true
        }
    }

    private func historyCard(_ entry: HistoryEntry, formatter: DateFormatter) -> NSView {
        let meta = Theme.label("\(formatter.string(from: entry.time))  ·  \(entry.target)  ·  \(entry.model)",
                               size: 11, color: .tertiaryLabelColor)
        let source = Theme.wrappingLabel(entry.source, size: 13, color: .secondaryLabelColor)
        source.maximumNumberOfLines = 2
        source.lineBreakMode = .byTruncatingTail
        let translation = Theme.wrappingLabel(entry.translation, size: 15, color: .labelColor)
        translation.isSelectable = true

        let copy = Theme.secondaryButton("复制译文", target: self, action: #selector(copyHistoryEntry(_:)))
        copy.tag = historyStack.arrangedSubviews.count
        let reuse = Theme.textButton("重新翻译", target: self, action: #selector(reuseHistoryEntry(_:)))
        reuse.tag = copy.tag
        let buttons = NSStackView(views: [copy, reuse])
        buttons.orientation = .horizontal
        buttons.alignment = .centerY
        buttons.spacing = 8
        buttons.translatesAutoresizingMaskIntoConstraints = false

        let container = Theme.card()
        Theme.applyCardAppearance(container)
        let stack = NSStackView(views: [meta, source, translation, buttons])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 22),
            stack.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -22),
            stack.topAnchor.constraint(equalTo: container.topAnchor, constant: 20),
            stack.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -20)
        ])
        source.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        translation.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        return container
    }
    @objc private func copyHistoryEntry(_ sender: NSButton) {
        guard sender.tag < store.history.count else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(store.history[sender.tag].translation, forType: .string)
        sender.title = "已复制"
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { sender.title = "复制译文" }
    }

    var onRetranslate: ((String) -> Void)?

    @objc private func reuseHistoryEntry(_ sender: NSButton) {
        guard sender.tag < store.history.count else { return }
        window.orderOut(nil)
        onRetranslate?(store.history[sender.tag].source)
    }

    @objc private func clearHistory() {
        guard !store.history.isEmpty else { return }
        let alert = NSAlert()
        alert.messageText = "清空记录"
        alert.informativeText = "清空这台电脑上保存的所有翻译记录？"
        alert.addButton(withTitle: "清空")
        alert.addButton(withTitle: "取消")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        do {
            try store.clearHistory()
            renderHistory()
        } catch {
            let failure = NSAlert()
            failure.messageText = "记录无法清空"
            failure.informativeText = error.localizedDescription
            failure.runModal()
        }
    }

    func windowWillClose(_ notification: Notification) {
        testTask?.cancel()
        onRecordingStateChange?(false)
    }
}
