import AppKit

/// Borderless panel that never activates the owning app on its own.
final class PopupPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class PopupController: NSObject, NSWindowDelegate {
    // MARK: - Model
    private let settings: AppSettings
    private let apiKey: String
    private let original: String
    private var image: Data?
    private let api: APIClient
    private let store: Store
    private let onOpenSettings: () -> Void
    var onClosed: () -> Void = {}

    private var translateTask: Task<Void, Never>?
    private var askTask: Task<Void, Never>?
    private var turns: [ChatTurn] = []
    private var turnMetrics: [TurnMetric] = []
    private var turnViews: [NSView] = []
    private var originalExpanded = false
    private var askVisible = false
    private var asking = false
    private var closed = false
    private var noticeMode = false
    private var noticeAction: (() -> Void)?
    private var pinned = true
    private var keyMonitor: Any?
    private var globalMonitor: Any?
    private var previousApp: NSRunningApplication?

    private struct TurnMetric {
        let question: String
        let answer: String
        let containerWidth: NSLayoutConstraint
        let bubbleWidth: NSLayoutConstraint
        let bubbleHeight: NSLayoutConstraint
        let answerHeight: NSLayoutConstraint
    }

    // MARK: - Views
    private let panel = PopupPanel(contentRect: NSRect(x: 0, y: 0, width: 420, height: 220),
                                   styleMask: [.borderless, .nonactivatingPanel],
                                   backing: .buffered, defer: false)
    private let root = NSView()
    private let glass = Theme.makeGlass(material: .popover)
    private let stack = NSStackView()
    private let header = DragHeaderView()
    private let subtitleLabel = Theme.label("划词翻译", size: 10, color: .secondaryLabelColor)
    private let pinButton = Theme.iconButton("pin.fill", accessibility: "置顶")
    private let closeButton = Theme.iconButton("xmark", accessibility: "关闭")

    private let outputPair = PopupController.makeTextView(font: NSFont.systemFont(ofSize: 16))
    private var outputScroll: NSScrollView { outputPair.scrollView }
    private var outputText: NSTextView { outputPair.textView }
    private var outputHeightConstraint: NSLayoutConstraint!

    private let originalBox = NSView()
    private let originalPair = PopupController.makeTextView(font: NSFont.systemFont(ofSize: 12))
    private var originalScroll: NSScrollView { originalPair.scrollView }
    private var originalText: NSTextView { originalPair.textView }
    private var originalHeightConstraint: NSLayoutConstraint!

    private let askBox = NSStackView()
    private let askScroll = NSScrollView()
    private let askDocument = NSView()
    private let askTurns = NSStackView()
    private var askHeightConstraint: NSLayoutConstraint!
    private let askInput = NSTextField()
    private let askSendButton = Theme.primaryButton("发送")
    private let askErrorLabel = Theme.wrappingLabel("", size: 12, color: NSColor(calibratedRed: 0.72, green: 0.29, blue: 0.22, alpha: 1))
    private var askErrorWidthConstraint: NSLayoutConstraint!
    private var askErrorHeightConstraint: NSLayoutConstraint!

    private let progress = NSProgressIndicator()
    private let statusLabel = Theme.label("正在翻译…", size: 11, color: .secondaryLabelColor)
    private let showOriginalButton = Theme.textButton("原文 ⌄")
    private let askToggleButton = Theme.textButton("追问")
    private let settingsButton = Theme.textButton("设置")
    private let permissionButton = Theme.textButton("打开授权设置")
    private let retryButton = Theme.textButton("重试")
    private let copyButton = Theme.primaryButton("复制译文")

    private let horizontalInset: CGFloat = 18
    private let verticalInset: CGFloat = 16
    private let outputFont = NSFont.systemFont(ofSize: 16)
    private let errorFont = NSFont.systemFont(ofSize: 13)
    private let smallFont = NSFont.systemFont(ofSize: 12)
    private let questionFont = NSFont.systemFont(ofSize: 12.5)
    private let answerFont = NSFont.systemFont(ofSize: 13.5)

    // MARK: - Init

    init(settings: AppSettings, apiKey: String, text: String, image: Data?, api: APIClient, store: Store,
         onOpenSettings: @escaping () -> Void) {
        self.settings = settings
        self.apiKey = apiKey
        self.original = text
        self.image = image
        self.api = api
        self.store = store
        self.onOpenSettings = onOpenSettings
        super.init()
        build()
    }

    var isClosed: Bool { closed }
    var contentView: NSView { root }

    private static func makeTextView(font: NSFont) -> (scrollView: NSScrollView, textView: NSTextView) {
        let scroll = NSTextView.scrollableTextView()
        let text: NSTextView
        if let existing = scroll.documentView as? NSTextView {
            text = existing
        } else {
            text = NSTextView()
            scroll.documentView = text
        }
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.hasHorizontalScroller = false
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        text.isEditable = false
        text.isSelectable = true
        text.drawsBackground = false
        text.font = font
        text.textColor = .labelColor
        text.isRichText = false
        text.textContainerInset = NSSize(width: 0, height: 2)
        text.linkTextAttributes = [:]
        return (scroll, text)
    }

    // MARK: - Build

    private func build() {
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.isMovableByWindowBackground = false
        panel.delegate = self
        panel.contentView = root
        // The container clips the glass layer, which does not honour its own corner mask.
        Theme.round(root)
        // The area outside the rounded layer stays transparent so the desktop shows through.
        panel.backgroundColor = .clear

        glass.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(glass)
        NSLayoutConstraint.activate([
            glass.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            glass.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            glass.topAnchor.constraint(equalTo: root.topAnchor),
            glass.bottomAnchor.constraint(equalTo: root.bottomAnchor)
        ])

        root.translatesAutoresizingMaskIntoConstraints = true
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.setHuggingPriority(.required, for: .vertical)
        root.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: horizontalInset),
            stack.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -horizontalInset),
            stack.topAnchor.constraint(equalTo: root.topAnchor, constant: verticalInset),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: root.bottomAnchor, constant: -verticalInset)
        ])

        buildHeader()
        buildOutput()
        buildOriginal()
        buildAsk()
        buildFooter()

        let footer = footerStack()
        stack.addArrangedSubview(header)
        stack.addArrangedSubview(outputScroll)
        stack.addArrangedSubview(originalBox)
        stack.addArrangedSubview(askBox)
        stack.addArrangedSubview(progress)
        stack.addArrangedSubview(statusLabel)
        stack.addArrangedSubview(footer)
        NSLayoutConstraint.activate([
            outputScroll.widthAnchor.constraint(equalTo: stack.widthAnchor),
            originalBox.widthAnchor.constraint(equalTo: stack.widthAnchor),
            askBox.widthAnchor.constraint(equalTo: stack.widthAnchor),
            progress.widthAnchor.constraint(equalTo: stack.widthAnchor),
            footer.widthAnchor.constraint(equalTo: stack.widthAnchor),
            statusLabel.widthAnchor.constraint(lessThanOrEqualTo: stack.widthAnchor)
        ])

        originalBox.isHidden = true
        askBox.isHidden = true
        showOriginalButton.isHidden = image != nil
        askToggleButton.isHidden = true
        permissionButton.isHidden = true
        retryButton.isHidden = true
        copyButton.isEnabled = false
        progress.isHidden = true
        stack.setCustomSpacing(6, after: progress)
        stack.setCustomSpacing(8, after: statusLabel)
        stack.setCustomSpacing(12, after: header)
        stack.setCustomSpacing(10, after: askBox)

        pinButton.target = self
        pinButton.action = #selector(togglePin)
        closeButton.target = self
        closeButton.action = #selector(closePanel)
        copyButton.target = self
        copyButton.action = #selector(copyTranslation)
        retryButton.target = self
        retryButton.action = #selector(retry)
        showOriginalButton.target = self
        showOriginalButton.action = #selector(toggleOriginal)
        askToggleButton.target = self
        askToggleButton.action = #selector(toggleAsk)
        settingsButton.target = self
        settingsButton.action = #selector(openSettings)
        permissionButton.target = self
        permissionButton.action = #selector(openPermissionSettings)
        askSendButton.target = self
        askSendButton.action = #selector(sendQuestion)
        askInput.target = self
        askInput.action = #selector(sendQuestion)

        updatePinAppearance()
    }

    private func buildHeader() {
        header.translatesAutoresizingMaskIntoConstraints = false
        header.heightAnchor.constraint(equalToConstant: 30).isActive = true

        let badge = AppearanceAwareView()
        badge.translatesAutoresizingMaskIntoConstraints = false
        badge.wantsLayer = true
        badge.layer?.cornerRadius = 8
        badge.apply = { view in
            view.layer?.backgroundColor = Theme.brand.cgColor
        }
        let glyph = Theme.label("译", size: 14, weight: .semibold, color: .textBackgroundColor)
        glyph.alignment = .center
        badge.addSubview(glyph)
        NSLayoutConstraint.activate([
            badge.widthAnchor.constraint(equalToConstant: 26),
            badge.heightAnchor.constraint(equalToConstant: 26),
            glyph.centerXAnchor.constraint(equalTo: badge.centerXAnchor),
            glyph.centerYAnchor.constraint(equalTo: badge.centerYAnchor)
        ])

        let title = Theme.label("浮译", size: 12, weight: .semibold)
        subtitleLabel.stringValue = image == nil ? "划词翻译" : "截图翻译"
        let names = NSStackView(views: [title, subtitleLabel])
        names.orientation = .vertical
        names.alignment = .leading
        names.spacing = 1
        names.translatesAutoresizingMaskIntoConstraints = false

        let brand = NSStackView(views: [badge, names])
        brand.orientation = .horizontal
        brand.alignment = .centerY
        brand.spacing = 9
        brand.translatesAutoresizingMaskIntoConstraints = false

        let spacer = NSView()
        spacer.translatesAutoresizingMaskIntoConstraints = false
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let row = NSStackView(views: [brand, spacer, pinButton, closeButton])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 4
        row.translatesAutoresizingMaskIntoConstraints = false
        header.addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: header.leadingAnchor),
            row.trailingAnchor.constraint(equalTo: header.trailingAnchor),
            row.topAnchor.constraint(equalTo: header.topAnchor),
            row.bottomAnchor.constraint(equalTo: header.bottomAnchor)
        ])
    }

    private func buildOutput() {
        outputHeightConstraint = outputScroll.heightAnchor.constraint(equalToConstant: 60)
        outputHeightConstraint.isActive = true
    }

    private func buildOriginal() {
        originalBox.translatesAutoresizingMaskIntoConstraints = false
        originalBox.wantsLayer = true
        originalBox.layer?.cornerRadius = 10
        originalBox.layer?.backgroundColor = Theme.brand.withAlphaComponent(0.07).cgColor
        originalText.textColor = .secondaryLabelColor
        originalText.string = original
        originalBox.addSubview(originalScroll)
        originalHeightConstraint = originalScroll.heightAnchor.constraint(equalToConstant: 40)
        NSLayoutConstraint.activate([
            originalScroll.leadingAnchor.constraint(equalTo: originalBox.leadingAnchor, constant: 10),
            originalScroll.trailingAnchor.constraint(equalTo: originalBox.trailingAnchor, constant: -10),
            originalScroll.topAnchor.constraint(equalTo: originalBox.topAnchor, constant: 8),
            originalScroll.bottomAnchor.constraint(equalTo: originalBox.bottomAnchor, constant: -8),
            originalHeightConstraint
        ])
    }

    private func buildAsk() {
        askBox.orientation = .vertical
        askBox.alignment = .leading
        askBox.spacing = 8
        askBox.translatesAutoresizingMaskIntoConstraints = false

        askScroll.translatesAutoresizingMaskIntoConstraints = false
        askScroll.hasVerticalScroller = true
        askScroll.autohidesScrollers = true
        askScroll.hasHorizontalScroller = false
        askScroll.drawsBackground = false
        askScroll.borderType = .noBorder
        askScroll.documentView = askDocument
        askDocument.translatesAutoresizingMaskIntoConstraints = false
        askDocument.addSubview(askTurns)
        askTurns.orientation = .vertical
        askTurns.alignment = .leading
        askTurns.spacing = 12
        askTurns.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            askTurns.leadingAnchor.constraint(equalTo: askDocument.leadingAnchor),
            askTurns.trailingAnchor.constraint(equalTo: askDocument.trailingAnchor),
            askTurns.topAnchor.constraint(equalTo: askDocument.topAnchor),
            askTurns.bottomAnchor.constraint(equalTo: askDocument.bottomAnchor)
        ])
        askHeightConstraint = askScroll.heightAnchor.constraint(equalToConstant: 0)
        askHeightConstraint.isActive = true
        askScroll.isHidden = true

        askInput.placeholderString = "追问这句话的含义、语法或用词…"
        askInput.font = .systemFont(ofSize: 13)
        askInput.bezelStyle = .roundedBezel
        askInput.translatesAutoresizingMaskIntoConstraints = false
        askInput.heightAnchor.constraint(equalToConstant: 32).isActive = true

        let row = NSStackView(views: [askInput, askSendButton])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 8
        row.translatesAutoresizingMaskIntoConstraints = false

        askErrorLabel.isHidden = true
        askErrorWidthConstraint = askErrorLabel.widthAnchor.constraint(equalToConstant: 300)
        askErrorHeightConstraint = askErrorLabel.heightAnchor.constraint(equalToConstant: 16)
        NSLayoutConstraint.activate([askErrorWidthConstraint, askErrorHeightConstraint])

        askBox.addArrangedSubview(askScroll)
        askBox.addArrangedSubview(row)
        askBox.addArrangedSubview(askErrorLabel)
        NSLayoutConstraint.activate([
            askScroll.widthAnchor.constraint(equalTo: askBox.widthAnchor),
            row.widthAnchor.constraint(equalTo: askBox.widthAnchor)
        ])
    }

    private func buildFooter() {
        progress.style = .bar
        progress.controlSize = .small
        progress.isIndeterminate = true
        progress.isDisplayedWhenStopped = false
        progress.translatesAutoresizingMaskIntoConstraints = false
        progress.heightAnchor.constraint(equalToConstant: 3).isActive = true

        statusLabel.maximumNumberOfLines = 1
        statusLabel.lineBreakMode = .byTruncatingTail
    }

    private func footerStack() -> NSStackView {
        let spacer = NSView()
        spacer.translatesAutoresizingMaskIntoConstraints = false
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let row = NSStackView(views: [showOriginalButton, askToggleButton, settingsButton, permissionButton,
                                      spacer, retryButton, copyButton])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 12
        row.translatesAutoresizingMaskIntoConstraints = false
        return row
    }

    // MARK: - Show / close

    func show() {
        previousApp = NSWorkspace.shared.frontmostApplication
        applyFrame(width: panel.frame.width, height: panel.frame.height, near: NSEvent.mouseLocation)
        fitContent()
        panel.orderFrontRegardless()
        installMonitors()
    }

    /// Preview only: fills the popup with a sample result without calling the API.
    func previewResult(_ result: String) {
        outputText.string = result
        copyButton.isEnabled = true
        askToggleButton.isHidden = false
        progress.isHidden = true
        statusLabel.stringValue = "界面预览 · 示例译文"
        fitContent()
    }

    func previewFollowUp(question: String, answer: String) {
        askToggleButton.isHidden = false
        askVisible = true
        askBox.isHidden = false
        askToggleButton.title = "收起"
        addTurnView(question: question, answer: answer)
        askScroll.isHidden = false
        fitContent()
    }

    func showNotice(_ message: String, action: (() -> Void)? = nil) {
        noticeMode = true
        noticeAction = action
        permissionButton.isHidden = action == nil
        originalBox.isHidden = true
        showOriginalButton.isHidden = true
        askToggleButton.isHidden = true
        askBox.isHidden = true
        copyButton.isHidden = true
        retryButton.isHidden = true
        progress.isHidden = true
        outputText.font = errorFont
        outputText.string = message
        statusLabel.stringValue = "需要处理"
        fitContent()
        show()
    }

    @objc private func openPermissionSettings() {
        let action = noticeAction
        close()
        action?()
    }

    func close() {
        guard !closed else { return }
        closed = true
        translateTask?.cancel()
        askTask?.cancel()
        removeMonitors()
        panel.orderOut(nil)
        panel.delegate = nil
        image = nil
        onClosed()
        if let previousApp, !NSApp.isActive {
            previousApp.activate(options: [])
        }
    }

    @objc private func closePanel() { close() }

    func windowWillClose(_ notification: Notification) { close() }

    // MARK: - Translate

    func translate() {
        guard !closed else { return }
        translateTask?.cancel()
        resetConversation()
        copyButton.isEnabled = false
        retryButton.isHidden = true
        progress.isHidden = false
        progress.startAnimation(nil)
        outputText.string = ""
        outputText.font = outputFont
        statusLabel.stringValue = "正在翻译为\(settings.targetLanguage)…"
        fitContent()

        let started = Date()
        let text = original
        let image = self.image
        translateTask = Task { [weak self] in
            guard let self else { return }
            do {
                let result = try await api.translate(settings: settings, apiKey: apiKey, text: text, image: image)
                guard !closed, !Task.isCancelled else { return }
                outputText.string = result
                copyButton.isEnabled = true
                askToggleButton.isHidden = false
                progress.isHidden = true
                let seconds = String(format: "%.1f", Date().timeIntervalSince(started))
                statusLabel.stringValue = "\(settings.targetLanguage) · \(seconds) 秒"
                if image == nil {
                    try? store.remember(HistoryEntry(source: text, translation: result,
                                                      target: settings.targetLanguage,
                                                      model: settings.model,
                                                      time: Date()))
                }
                fitContent()
            } catch AppError.cancelled {
                guard !closed else { return }
                progress.isHidden = true
                statusLabel.stringValue = "翻译已取消"
                fitContent()
            } catch {
                guard !closed, !Task.isCancelled else { return }
                progress.isHidden = true
                statusLabel.stringValue = "翻译未完成"
                outputText.font = errorFont
                outputText.string = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                retryButton.isHidden = false
                fitContent()
            }
        }
    }

    @objc private func retry() { translate() }

    @objc private func copyTranslation() {
        let text = outputText.string
        guard !text.isEmpty else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        statusLabel.stringValue = "已复制"
    }

    @objc private func togglePin() {
        pinned.toggle()
        panel.level = pinned ? .floating : .normal
        updatePinAppearance()
    }

    private func updatePinAppearance() {
        pinButton.contentTintColor = pinned ? Theme.brand : .tertiaryLabelColor
        pinButton.toolTip = pinned ? "取消置顶" : "置顶"
    }

    @objc private func toggleOriginal() {
        originalExpanded.toggle()
        originalBox.isHidden = !originalExpanded
        showOriginalButton.title = originalExpanded ? "原文 ⌃" : "原文 ⌄"
        fitContent()
    }

    @objc private func openSettings() {
        close()
        onOpenSettings()
    }

    // MARK: - Follow-up

    @objc private func toggleAsk() {
        askVisible.toggle()
        askBox.isHidden = !askVisible
        askToggleButton.title = askVisible ? "收起" : "追问"
        fitContent()
        if askVisible {
            panel.makeKeyAndOrderFront(nil)
            panel.makeFirstResponder(askInput)
        }
    }

    private func collapseAsk() {
        guard askVisible else { return }
        askVisible = false
        askBox.isHidden = true
        askToggleButton.title = "追问"
        fitContent()
    }

    @objc private func sendQuestion() {
        guard !asking, !closed else { return }
        let question = askInput.stringValue.trimmed
        guard !question.isEmpty else {
            panel.makeFirstResponder(askInput)
            return
        }
        guard question.count <= 2000 else {
            showAskError("问题太长，请精简到 2000 字以内。")
            return
        }
        asking = true
        askInput.isEnabled = false
        askSendButton.isEnabled = false
        askSendButton.title = "思考中…"
        hideAskError()

        let history = turns
        let translation = outputText.string
        let image = self.image
        askTask = Task { [weak self] in
            guard let self else { return }
            do {
                let answer = try await api.ask(settings: settings, apiKey: apiKey, original: original,
                                               translation: translation, image: image,
                                               turns: history, question: question)
                guard !closed, !Task.isCancelled else { return }
                turns.append(ChatTurn(question: question, answer: answer))
                if turns.count > 30 { turns.removeFirst() }
                addTurnView(question: question, answer: answer)
                askScroll.isHidden = false
                askInput.stringValue = ""
                fitContent()
                scrollAskToEnd()
            } catch AppError.cancelled {
                guard !closed else { return }
                showAskError("追问已取消。")
                askInput.stringValue = question
            } catch {
                guard !closed, !Task.isCancelled else { return }
                showAskError((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
                askInput.stringValue = question
            }
            asking = false
            guard !closed else { return }
            askInput.isEnabled = true
            askSendButton.isEnabled = true
            askSendButton.title = "发送"
            if askVisible { panel.makeFirstResponder(askInput) }
            fitContent()
        }
    }

    private func addTurnView(question: String, answer: String) {
        let container = NSStackView()
        container.orientation = .vertical
        container.alignment = .leading
        container.spacing = 6
        container.translatesAutoresizingMaskIntoConstraints = false
        let containerWidth = container.widthAnchor.constraint(equalToConstant: 380)

        let bubble = NSView()
        bubble.translatesAutoresizingMaskIntoConstraints = false
        bubble.wantsLayer = true
        bubble.layer?.cornerRadius = 8
        bubble.layer?.backgroundColor = Theme.brand.withAlphaComponent(0.10).cgColor
        let questionLabel = Theme.wrappingLabel(question, size: 12.5, color: .labelColor)
        questionLabel.isSelectable = true
        bubble.addSubview(questionLabel)
        let bubbleWidth = bubble.widthAnchor.constraint(equalToConstant: 200)
        let bubbleHeight = bubble.heightAnchor.constraint(equalToConstant: 30)
        NSLayoutConstraint.activate([
            questionLabel.leadingAnchor.constraint(equalTo: bubble.leadingAnchor, constant: 10),
            questionLabel.trailingAnchor.constraint(equalTo: bubble.trailingAnchor, constant: -10),
            questionLabel.topAnchor.constraint(equalTo: bubble.topAnchor, constant: 6),
            questionLabel.bottomAnchor.constraint(equalTo: bubble.bottomAnchor, constant: -6),
            bubbleWidth,
            bubbleHeight
        ])
        container.addArrangedSubview(bubble)
        let bubbleTrailing = bubble.trailingAnchor.constraint(equalTo: container.trailingAnchor)
        bubbleTrailing.priority = .defaultHigh
        bubbleTrailing.isActive = true

        let answerLabel = Theme.wrappingLabel(answer, size: 13.5, color: .labelColor)
        answerLabel.isSelectable = true
        container.addArrangedSubview(answerLabel)
        let answerHeight = answerLabel.heightAnchor.constraint(equalToConstant: 40)
        let answerWidth = answerLabel.widthAnchor.constraint(equalTo: container.widthAnchor, constant: -2)
        NSLayoutConstraint.activate([answerHeight, answerWidth])

        NSLayoutConstraint.activate([containerWidth])
        askTurns.addArrangedSubview(container)
        turnViews.append(container)
        turnMetrics.append(TurnMetric(question: question, answer: answer,
                                      containerWidth: containerWidth,
                                      bubbleWidth: bubbleWidth,
                                      bubbleHeight: bubbleHeight,
                                      answerHeight: answerHeight))
    }

    private func updateTurnMetrics(width: CGFloat) {
        for metric in turnMetrics {
            metric.containerWidth.constant = width
            let natural = PopupController.singleLineWidth(metric.question, font: questionFont) + 20
            let bubbleWidth = min(max(60, natural), max(60, width * 0.8))
            metric.bubbleWidth.constant = bubbleWidth
            metric.bubbleHeight.constant = PopupController.measure(metric.question, font: questionFont, width: bubbleWidth - 20) + 12
            metric.answerHeight.constant = PopupController.measure(metric.answer, font: answerFont, width: width - 2) + 4
        }
        if !askErrorLabel.isHidden {
            askErrorWidthConstraint.constant = width
            askErrorHeightConstraint.constant = PopupController.measure(askErrorLabel.stringValue, font: smallFont, width: width) + 2
        }
    }

    private func scrollAskToEnd() {
        DispatchQueue.main.async { [weak self] in
            guard let self, !closed else { return }
            let target = max(0, askDocument.frame.height - askScroll.contentSize.height)
            askScroll.contentView.scroll(to: NSPoint(x: 0, y: target))
            askScroll.reflectScrolledClipView(askScroll.contentView)
        }
    }

    private func resetConversation() {
        turns.removeAll()
        turnViews.forEach { $0.removeFromSuperview() }
        turnViews.removeAll()
        turnMetrics.removeAll()
        askScroll.isHidden = true
        askHeightConstraint.constant = 0
        askBox.isHidden = true
        askVisible = false
        askToggleButton.title = "追问"
        askToggleButton.isHidden = true
        hideAskError()
        askInput.stringValue = ""
    }

    private func showAskError(_ message: String) {
        askErrorLabel.stringValue = message
        askErrorLabel.isHidden = false
        fitContent()
    }

    private func hideAskError() {
        askErrorLabel.stringValue = ""
        askErrorLabel.isHidden = true
    }

    // MARK: - Monitors

    private func installMonitors() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, !closed else { return event }
            guard event.keyCode == 53 else { return event }
            handleEscape()
            return nil
        }
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, !closed, event.keyCode == 53, !panel.isKeyWindow else { return }
            handleEscape()
        }
    }

    private func removeMonitors() {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        keyMonitor = nil
        globalMonitor = nil
    }

    private func handleEscape() {
        if askVisible, let editor = askInput.currentEditor(), panel.firstResponder === editor {
            collapseAsk()
            return
        }
        close()
    }

    // MARK: - Layout

    private func visibleText() -> String {
        if !outputText.string.isEmpty { return outputText.string }
        return image == nil ? original : ""
    }

    func fitContent() {
        guard !closed else { return }
        let available = currentScreen()?.visibleFrame.size ?? NSSize(width: 1280, height: 800)
        let maxWidth = max(340, available.width - 32)
        let maxHeight = min(460, max(240, available.height - 32))

        var width = max(PopupController.preferredWidth(original), PopupController.preferredWidth(visibleText()))
        if image != nil { width = max(440, width) }
        width = min(width, maxWidth)
        panel.setContentSize(NSSize(width: width, height: panel.frame.height))

        let contentWidth = width - horizontalInset * 2
        let textWidth = contentWidth - 6
        updateTurnMetrics(width: contentWidth)

        let font = outputText.font ?? outputFont
        outputHeightConstraint.constant = max(26, PopupController.measure(visibleText(), font: font, width: textWidth) + 8)

        if originalExpanded {
            let originalHeight = PopupController.measure(original, font: smallFont, width: textWidth - 24)
            originalHeightConstraint.constant = min(110, max(24, originalHeight + 6))
        }

        if askVisible {
            askTurns.layoutSubtreeIfNeeded()
            let turnsHeight = turnViews.isEmpty ? 0 : askTurns.fittingSize.height
            askDocument.frame = NSRect(x: 0, y: 0, width: contentWidth, height: max(1, turnsHeight))
            askHeightConstraint.constant = min(240, turnsHeight)
            askScroll.isHidden = turnViews.isEmpty
        }

        stack.layoutSubtreeIfNeeded()
        var height = stack.fittingSize.height + verticalInset * 2

        if height > maxHeight {
            var excess = height - maxHeight
            let reduce = min(excess, max(0, outputHeightConstraint.constant - 64))
            outputHeightConstraint.constant -= reduce
            excess -= reduce
            if excess > 0, askVisible {
                let askReduce = min(excess, max(0, askHeightConstraint.constant - 48))
                askHeightConstraint.constant -= askReduce
            }
            stack.layoutSubtreeIfNeeded()
            height = min(maxHeight, stack.fittingSize.height + verticalInset * 2)
        }
        height = max(170, height)
        applyFrame(width: width, height: height, near: nil)
    }

    private func currentScreen() -> NSScreen? {
        let point = panel.isVisible ? NSPoint(x: panel.frame.midX, y: panel.frame.midY) : NSEvent.mouseLocation
        return NSScreen.screens.first { $0.frame.contains(point) } ?? NSScreen.main
    }

    private func applyFrame(width: CGFloat, height: CGFloat, near mouse: NSPoint?) {
        let visible = currentScreen()?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        var x = mouse?.x ?? panel.frame.minX
        var top = mouse?.y ?? panel.frame.maxY
        if let mouse {
            x = mouse.x + 18
            top = mouse.y - 20
            if x + width > visible.maxX { x = mouse.x - 18 - width }
            if top - height < visible.minY { top = mouse.y + 20 }
        }
        x = min(max(x, visible.minX), max(visible.minX, visible.maxX - width))
        top = min(max(top, visible.minY + height), visible.maxY)
        panel.setFrame(NSRect(x: x, y: top - height, width: width, height: height), display: true)
    }

    static func preferredWidth(_ text: String) -> CGFloat {
        var units: Double = 0
        for character in text {
            if character == "\n" { units += 16 }
            else if character.asciiValue != nil { units += 0.55 }
            else { units += 1 }
        }
        return units <= 30 ? 420 : units <= 100 ? 520 : units <= 260 ? 620 : 740
    }

    static func measure(_ text: String, font: NSFont, width: CGFloat) -> CGFloat {
        guard !text.isEmpty, width > 1 else { return 0 }
        let attributed = NSAttributedString(string: text, attributes: [.font: font])
        let rect = attributed.boundingRect(with: NSSize(width: width, height: .greatestFiniteMagnitude),
                                           options: [.usesLineFragmentOrigin, .usesFontLeading])
        return ceil(rect.height)
    }

    static func singleLineWidth(_ text: String, font: NSFont) -> CGFloat {
        let attributed = NSAttributedString(string: text, attributes: [.font: font])
        return ceil(attributed.size().width)
    }
}
