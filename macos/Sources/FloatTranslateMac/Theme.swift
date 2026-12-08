import AppKit

enum Theme {
    /// Deep ink in light mode, soft paper in dark mode — matches the app icon.
    static let brand = NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(calibratedRed: 0.90, green: 0.91, blue: 0.93, alpha: 1)
            : NSColor(calibratedRed: 0.12, green: 0.14, blue: 0.17, alpha: 1)
    }
    static let cornerRadius: CGFloat = 14

    static var primaryText: NSColor { .labelColor }
    static var secondaryText: NSColor { .secondaryLabelColor }
    static var tertiaryText: NSColor { .tertiaryLabelColor }

    static func makeGlass(material: NSVisualEffectView.Material = .popover) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = .behindWindow
        view.state = .active
        view.wantsLayer = true
        return view
    }

    static func round(_ view: NSView, radius: CGFloat = Theme.cornerRadius) {
        view.wantsLayer = true
        view.layer?.cornerRadius = radius
        view.layer?.masksToBounds = true
    }

    static func label(_ text: String, size: CGFloat, weight: NSFont.Weight = .regular, color: NSColor = .labelColor) -> NSTextField {
        let field = NSTextField(labelWithString: text)
        field.font = .systemFont(ofSize: size, weight: weight)
        field.textColor = color
        field.lineBreakMode = .byTruncatingTail
        field.translatesAutoresizingMaskIntoConstraints = false
        return field
    }

    static func wrappingLabel(_ text: String, size: CGFloat, color: NSColor = .secondaryLabelColor) -> NSTextField {
        let field = NSTextField(wrappingLabelWithString: text)
        field.font = .systemFont(ofSize: size)
        field.textColor = color
        field.isSelectable = false
        field.translatesAutoresizingMaskIntoConstraints = false
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return field
    }

    static func textField(placeholder: String) -> NSTextField {
        let field = NSTextField()
        field.placeholderString = placeholder
        field.font = .systemFont(ofSize: 13)
        field.bezelStyle = .roundedBezel
        field.translatesAutoresizingMaskIntoConstraints = false
        field.heightAnchor.constraint(equalToConstant: 30).isActive = true
        return field
    }

    static func secureField(placeholder: String) -> NSSecureTextField {
        let field = NSSecureTextField()
        field.placeholderString = placeholder
        field.font = .systemFont(ofSize: 13)
        field.bezelStyle = .roundedBezel
        field.translatesAutoresizingMaskIntoConstraints = false
        field.heightAnchor.constraint(equalToConstant: 30).isActive = true
        return field
    }

    static func popUp(items: [String]) -> NSPopUpButton {
        let button = NSPopUpButton(frame: .zero, pullsDown: false)
        button.addItems(withTitles: items)
        button.font = .systemFont(ofSize: 13)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.heightAnchor.constraint(equalToConstant: 30).isActive = true
        return button
    }

    static func checkbox(_ title: String) -> NSButton {
        let button = NSButton(checkboxWithTitle: title, target: nil, action: nil)
        button.font = .systemFont(ofSize: 13)
        button.translatesAutoresizingMaskIntoConstraints = false
        return button
    }

    /// Borderless text button tinted with the brand colour.
    static func textButton(_ title: String, target: AnyObject? = nil, action: Selector? = nil) -> NSButton {
        let button = makeButton(title: title, target: target, action: action)
        button.isBordered = false
        button.font = .systemFont(ofSize: 12, weight: .medium)
        button.contentTintColor = Theme.brand
        button.translatesAutoresizingMaskIntoConstraints = false
        button.heightAnchor.constraint(equalToConstant: 26).isActive = true
        return button
    }

    /// Filled brand button used for primary actions.
    static func primaryButton(_ title: String, target: AnyObject? = nil, action: Selector? = nil) -> NSButton {
        let button = FilledButton(title: title, target: target, action: action)
        button.isBordered = false
        button.contentTintColor = .white
        button.font = .systemFont(ofSize: 12, weight: .semibold)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.heightAnchor.constraint(equalToConstant: 30).isActive = true
        button.widthAnchor.constraint(greaterThanOrEqualToConstant: 62).isActive = true
        return button
    }

    static func secondaryButton(_ title: String, target: AnyObject? = nil, action: Selector? = nil) -> NSButton {
        let button = makeButton(title: title, target: target, action: action)
        button.bezelStyle = .rounded
        button.font = .systemFont(ofSize: 12, weight: .medium)
        button.controlSize = .regular
        button.translatesAutoresizingMaskIntoConstraints = false
        button.heightAnchor.constraint(equalToConstant: 30).isActive = true
        return button
    }

    static func iconButton(_ symbol: String, accessibility: String, target: AnyObject? = nil, action: Selector? = nil) -> NSButton {
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: accessibility)
        let button = NSButton(frame: .zero)
        button.image = image
        button.target = target
        button.action = action
        button.isBordered = false
        button.image?.isTemplate = true
        button.contentTintColor = .secondaryLabelColor
        button.translatesAutoresizingMaskIntoConstraints = false
        button.widthAnchor.constraint(equalToConstant: 26).isActive = true
        button.heightAnchor.constraint(equalToConstant: 26).isActive = true
        button.setButtonType(.momentaryChange)
        return button
    }

    private static func makeButton(title: String, target: AnyObject?, action: Selector?) -> NSButton {
        let button = NSButton(frame: .zero)
        button.title = title
        button.target = target
        button.action = action
        return button
    }

    static func card() -> NSView {
        let view = NSView()
        view.translatesAutoresizingMaskIntoConstraints = false
        view.wantsLayer = true
        view.layer?.cornerRadius = 12
        view.layer?.masksToBounds = true
        return view
    }

    static func applyCardAppearance(_ view: NSView) {
        view.layer?.backgroundColor = NSColor.textBackgroundColor.withAlphaComponent(0.55).cgColor
        view.layer?.borderWidth = 1
        view.layer?.borderColor = NSColor.separatorColor.withAlphaComponent(0.35).cgColor
    }
}

/// Solid brand button: the fill is drawn by the layer so it looks the same on every
/// macOS release, where `bezelColor` is ignored for rounded bezels.
final class FilledButton: NSButton {
    var fillColor: NSColor = Theme.brand { didSet { applyFill() } }

    override var isEnabled: Bool { didSet { applyFill() } }
    override var isHighlighted: Bool { didSet { applyFill() } }

    override func updateLayer() {
        super.updateLayer()
        applyFill()
    }

    private func applyFill() {
        wantsLayer = true
        layer?.cornerRadius = 7
        layer?.masksToBounds = true
        let color = isEnabled ? fillColor : fillColor.withAlphaComponent(0.4)
        layer?.backgroundColor = isHighlighted && isEnabled ? fillColor.withAlphaComponent(0.82).cgColor
            : color.cgColor
        let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        contentTintColor = isDark ? NSColor(calibratedWhite: 0.10, alpha: 1) : .white
    }
}

/// Adapts layer colours when the system appearance changes.
final class AppearanceAwareView: NSView {
    var apply: ((AppearanceAwareView) -> Void)? {
        didSet { apply?(self) }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        apply?(self)
    }

    override func updateLayer() {
        super.updateLayer()
        apply?(self)
    }
}

/// Lets the window be dragged by its title area without stealing clicks from controls.
final class DragHeaderView: NSView {
    private var grabOffset: NSPoint?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        guard let window else { return }
        let mouse = NSEvent.mouseLocation
        grabOffset = NSPoint(x: mouse.x - window.frame.minX, y: mouse.y - window.frame.minY)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let window, let grabOffset else { return }
        let mouse = NSEvent.mouseLocation
        window.setFrameOrigin(NSPoint(x: mouse.x - grabOffset.x, y: mouse.y - grabOffset.y))
    }

    override func mouseUp(with event: NSEvent) {
        grabOffset = nil
    }
}

/// Vertical document view that lays out top-down inside a scroll view.
final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

/// Multi-line rounded input used for the translation preference field.
final class MultilineTextView: NSView {
    private let scrollView = NSScrollView()
    let textView = NSTextView()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.borderType = .bezelBorder
        scrollView.drawsBackground = true
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        textView.font = .systemFont(ofSize: 13)
        textView.isRichText = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.textContainerInset = NSSize(width: 4, height: 6)
        textView.isVerticallyResizable = true
        textView.autoresizingMask = [.width]
        scrollView.documentView = textView
        addSubview(scrollView)
        NSLayoutConstraint.activate([
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    var string: String {
        get { textView.string }
        set { textView.string = newValue }
    }
}
