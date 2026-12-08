import AppKit

/// Renders the real windows off screen so the interface can be inspected without
/// screen recording permission. Preview only: nothing is sent to the API.
@MainActor
enum PreviewRunner {
    static func run(directory: String) {
        let folder = URL(fileURLWithPath: directory, isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let store = Store(directory: folder.appendingPathComponent("preview-data", isDirectory: true))
        try? store.clearHistory()
        try? store.remember(HistoryEntry(source: "The quick brown fox jumps over the lazy dog.",
                                          translation: "敏捷的棕色狐狸跳过了懒狗。",
                                          target: "简体中文", model: AppSettings.defaultModel,
                                          time: Date().addingTimeInterval(-7200)))
        try? store.remember(HistoryEntry(source: "Good design is as little design as possible.",
                                          translation: "好的设计，是尽可能少的设计。",
                                          target: "简体中文", model: AppSettings.defaultModel,
                                          time: Date().addingTimeInterval(-3600)))
        let api = APIClient()

        let short = PopupController(settings: AppSettings(), apiKey: "",
                                    text: "Good design is as little design as possible.",
                                    image: nil, api: api, store: store, onOpenSettings: {})
        short.previewResult("好的设计，是尽可能少的设计。")
        short.previewFollowUp(question: "这里为什么用 as little ... as possible？",
                              answer: "这是一个比较结构，表示“尽可能少”。as little as possible 整体作表语，语气比 the least 更自然，也更符合原句克制的表达。")
        render(short.contentView, name: "preview-popup.png", folder: folder)

        let passage = """
        当语言不再成为障碍，阅读就能回到内容本身。

        一段较长的译文，需要足够的空间容纳完整的观点、段落与细节。窗口会根据文本长度自动调整宽高，让每一行文字保持舒适的阅读距离。

        你可以拖动标题栏，把译文移到顺手的位置；长文本会在窗口内滚动，保留全部译文。

        阅读的节奏由你决定。毛玻璃背景保持轻盈，文字保持清晰，设置窗口继续留在后台。

        无论是几句话、一封邮件，还是一页文章，都能获得与内容相称的阅读空间。
        """
        let long = PopupController(settings: AppSettings(), apiKey: "", text: passage,
                                   image: nil, api: api, store: store, onOpenSettings: {})
        long.previewResult(passage)
        render(long.contentView, name: "preview-popup-long.png", folder: folder)

        let screenshot = PopupController(settings: AppSettings(), apiKey: "", text: "",
                                         image: Data(repeating: 0, count: 8), api: api, store: store,
                                         onOpenSettings: {})
        screenshot.previewResult("截图中的文字已翻译。")
        render(screenshot.contentView, name: "preview-popup-capture.png", folder: folder)

        let main = MainWindowController(store: store, api: api, onSave: nil)
        let mainView = main.window.contentView
        main.show(page: .settings)
        render(mainView, name: "preview-settings.png", folder: folder)
        main.show(page: .history)
        render(mainView, name: "preview-history.png", folder: folder)

        print("预览已生成：\(folder.path)")
    }

    private static var hosts: [NSWindow] = []

    private static func render(_ view: NSView?, name: String, folder: URL) {
        guard let view else { return }
        let size = view.bounds.size
        guard size.width > 1, size.height > 1 else { return }
        let host = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                            styleMask: [.borderless], backing: .buffered, defer: false)
        hosts.append(host)
        host.contentView = view
        host.setContentSize(size)
        host.layoutIfNeeded()
        view.layoutSubtreeIfNeeded()
        guard let representation = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: representation)

        let output = NSImage(size: size)
        output.lockFocus()
        drawBackdrop(in: NSRect(origin: .zero, size: size))
        if let image = NSImage(data: representation.representation(using: .png, properties: [:]) ?? Data()) {
            image.draw(in: NSRect(origin: .zero, size: size))
        }
        output.unlockFocus()
        if let tiff = output.tiffRepresentation,
           let bitmap = NSBitmapImageRep(data: tiff),
           let png = bitmap.representation(using: .png, properties: [:]) {
            try? png.write(to: folder.appendingPathComponent(name))
        }
    }

    /// A soft synthetic backdrop stands in for the desktop blur behind the glass.
    private static func drawBackdrop(in rect: NSRect) {
        NSColor(calibratedRed: 0.89, green: 0.92, blue: 0.97, alpha: 1).setFill()
        rect.fill()
        let colors: [(NSColor, NSPoint, CGFloat)] = [
            (NSColor(calibratedRed: 0.57, green: 0.76, blue: 0.96, alpha: 0.75), NSPoint(x: rect.width * 0.15, y: rect.height * 0.70), rect.width * 0.6),
            (NSColor(calibratedRed: 0.78, green: 0.70, blue: 0.92, alpha: 0.70), NSPoint(x: rect.width * 0.85, y: rect.height * 0.25), rect.width * 0.5),
            (NSColor(calibratedRed: 0.69, green: 0.85, blue: 0.87, alpha: 0.70), NSPoint(x: rect.width * 0.6, y: rect.height * 0.85), rect.width * 0.35)
        ]
        for (color, center, radius) in colors {
            let path = NSBezierPath(ovalIn: NSRect(x: center.x - radius, y: center.y - radius,
                                                   width: radius * 2, height: radius * 2))
            color.setFill()
            path.fill()
        }
    }
}
