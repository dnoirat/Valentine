import AppKit

enum ValentineFloatingHandlePalette {
    struct Colors {
        let fill: NSColor
        let border: NSColor
        let icon: NSColor
        let glassTint: NSColor?
    }

    static func colors(
        accent: NSColor,
        isHovered: Bool,
        isActive: Bool
    ) -> Colors {
        let isHighlighted = isHovered || isActive
        let surface = ValentinePalette.dynamicNSColor(
            light: NSColor(srgbRed: 236.0 / 255.0, green: 227.0 / 255.0, blue: 204.0 / 255.0, alpha: 0.96),
            dark: NSColor(srgbRed: 24.0 / 255.0, green: 73.0 / 255.0, blue: 86.0 / 255.0, alpha: 0.96)
        )
        let onAccent = ValentinePalette.backgroundNS
        if isHighlighted {
            return Colors(fill: accent, border: accent, icon: onAccent, glassTint: accent)
        } else {
            return Colors(fill: surface, border: accent.withAlphaComponent(0.45), icon: accent, glassTint: surface)
        }
    }
}

final class ValentineTableCellHandleView: NSView {
    static let handleSize: CGFloat = 20

    var cellContext: ActiveTableCellContext?
    var onWillOpenMenu: ((ActiveTableCellContext) -> Void)?
    var onRequestMutation: ((TableStructureMutation) -> Void)?
    var onCopyMarkdown: ((ActiveTableCellContext) -> Void)?
    var onExportMarkdown: ((ActiveTableCellContext) -> Void)?
    private(set) var isMenuOpen = false

    private var trackingArea: NSTrackingArea?
    private var isHovered = false
    private var isPressed = false
    private let button = NSButton()
    private var glassEffectView: NSView?

    convenience init() {
        self.init(frame: NSRect(x: 0, y: 0, width: Self.handleSize, height: Self.handleSize))
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupView()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupView()
    }

    private func setupView() {
        wantsLayer = true
        isHidden = true
        toolTip = "Options de ligne, colonne et alignement"

        let cornerRadius = Self.handleSize / 2

        if #available(macOS 26.0, *) {
            let glassView = NSGlassEffectView(frame: bounds)
            glassView.autoresizingMask = [.width, .height]
            glassView.cornerRadius = cornerRadius
            glassView.style = .regular
            addSubview(glassView)
            glassEffectView = glassView
        } else {
            let visualEffect = NSVisualEffectView(frame: bounds)
            visualEffect.autoresizingMask = [.width, .height]
            visualEffect.material = .popover
            visualEffect.blendingMode = .withinWindow
            visualEffect.state = .active
            visualEffect.wantsLayer = true
            visualEffect.layer?.cornerRadius = cornerRadius
            visualEffect.layer?.masksToBounds = true
            addSubview(visualEffect)
        }

        layer?.cornerRadius = cornerRadius
        layer?.borderWidth = 0.5
        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowOpacity = 0.12
        layer?.shadowRadius = 2.5
        layer?.shadowOffset = CGSize(width: 0, height: -1)

        button.frame = bounds
        button.autoresizingMask = [.width, .height]
        button.isBordered = false
        button.bezelStyle = .circular
        button.title = ""
        button.imagePosition = .imageOnly
        button.focusRingType = .none

        let symbolConfig = NSImage.SymbolConfiguration(pointSize: 10, weight: .bold)
        button.image = NSImage(
            systemSymbolName: "ellipsis",
            accessibilityDescription: "Options de cellule"
        )?.withSymbolConfiguration(symbolConfig)
        button.contentTintColor = .labelColor
        button.target = self
        button.action = #selector(handleButtonClicked(_:))
        addSubview(button)

        updateAppearance()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateAppearance()
    }

    func updateAppearance() {
        let settings = ValentineTypographySettings.shared
        let colors = ValentineFloatingHandlePalette.colors(
            accent: settings.snapshot.accentColor,
            isHovered: isHovered,
            isActive: isPressed || isMenuOpen
        )

        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = colors.fill.cgColor
            layer?.borderColor = colors.border.cgColor
            button.contentTintColor = colors.icon
            if #available(macOS 26.0, *), let glass = glassEffectView as? NSGlassEffectView {
                glass.tintColor = colors.glassTint
            }
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea {
            removeTrackingArea(trackingArea)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .cursorUpdate, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(bounds, cursor: .arrow)
    }

    override func cursorUpdate(with event: NSEvent) {
        NSCursor.arrow.set()
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        updateAppearance()
        NSCursor.arrow.set()
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        updateAppearance()
    }

    @objc private func handleButtonClicked(_ sender: NSButton) {
        guard let context = cellContext else { return }
        onWillOpenMenu?(context)

        let menu = buildCellMenu(for: context)
        isMenuOpen = true
        isPressed = true
        updateAppearance()

        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: bounds.height + 4), in: self)

        isMenuOpen = false
        isPressed = false
        updateAppearance()
    }

    private func buildCellMenu(for context: ActiveTableCellContext) -> NSMenu {
        let menu = NSMenu(title: "Tableau")
        menu.autoenablesItems = false

        menu.addItem(makeMenuItem(
            title: "Aligner à gauche",
            systemImage: "text.alignleft",
            isChecked: context.alignment == .left,
            action: #selector(handleAlignLeft)
        ))
        menu.addItem(makeMenuItem(
            title: "Centrer",
            systemImage: "text.aligncenter",
            isChecked: context.alignment == .center,
            action: #selector(handleAlignCenter)
        ))
        menu.addItem(makeMenuItem(
            title: "Aligner à droite",
            systemImage: "text.alignright",
            isChecked: context.alignment == .right,
            action: #selector(handleAlignRight)
        ))

        menu.addItem(.separator())

        menu.addItem(makeMenuItem(
            title: "Ajouter une ligne au-dessus",
            systemImage: "arrow.up.to.line",
            action: #selector(handleInsertRowAbove)
        ))
        menu.addItem(makeMenuItem(
            title: "Ajouter une ligne en dessous",
            systemImage: "arrow.down.to.line",
            action: #selector(handleInsertRowBelow)
        ))
        menu.addItem(makeMenuItem(
            title: "Supprimer la ligne",
            systemImage: "trash",
            isEnabled: !context.isHeader,
            action: #selector(handleDeleteRow)
        ))

        menu.addItem(.separator())

        menu.addItem(makeMenuItem(
            title: "Ajouter une colonne à gauche",
            systemImage: "arrow.left.to.line",
            action: #selector(handleInsertColumnLeft)
        ))
        menu.addItem(makeMenuItem(
            title: "Ajouter une colonne à droite",
            systemImage: "arrow.right.to.line",
            action: #selector(handleInsertColumnRight)
        ))
        menu.addItem(makeMenuItem(
            title: "Supprimer la colonne",
            systemImage: "trash",
            isEnabled: context.columnCount > 2,
            action: #selector(handleDeleteColumn)
        ))

        menu.addItem(.separator())

        menu.addItem(makeMenuItem(
            title: "Copier en Markdown",
            systemImage: "doc.on.doc",
            action: #selector(handleCopyMarkdown)
        ))
        menu.addItem(makeMenuItem(
            title: "Exporter le tableau…",
            systemImage: "square.and.arrow.up",
            action: #selector(handleExportMarkdown)
        ))

        menu.addItem(.separator())

        menu.addItem(makeMenuItem(
            title: "Supprimer le tableau",
            systemImage: "trash",
            action: #selector(handleDeleteTable)
        ))

        return menu
    }

    private func makeMenuItem(
        title: String,
        systemImage: String,
        isChecked: Bool = false,
        isEnabled: Bool = true,
        action: Selector
    ) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.isEnabled = isEnabled
        item.state = isChecked ? .on : .off
        if let image = NSImage(systemSymbolName: systemImage, accessibilityDescription: title) {
            item.image = image
        }
        return item
    }

    @objc private func handleAlignLeft() { onRequestMutation?(.setColumnAlignment(.left)) }
    @objc private func handleAlignCenter() { onRequestMutation?(.setColumnAlignment(.center)) }
    @objc private func handleAlignRight() { onRequestMutation?(.setColumnAlignment(.right)) }
    @objc private func handleInsertRowAbove() { onRequestMutation?(.insertRowAbove) }
    @objc private func handleInsertRowBelow() { onRequestMutation?(.insertRowBelow) }
    @objc private func handleDeleteRow() { onRequestMutation?(.deleteRow) }
    @objc private func handleInsertColumnLeft() { onRequestMutation?(.insertColumnLeft) }
    @objc private func handleInsertColumnRight() { onRequestMutation?(.insertColumnRight) }
    @objc private func handleDeleteColumn() { onRequestMutation?(.deleteColumn) }
    @objc private func handleCopyMarkdown() {
        guard let context = cellContext else { return }
        onCopyMarkdown?(context)
    }
    @objc private func handleExportMarkdown() {
        guard let context = cellContext else { return }
        onExportMarkdown?(context)
    }
    @objc private func handleDeleteTable() {
        onRequestMutation?(.deleteTable)
    }
}
