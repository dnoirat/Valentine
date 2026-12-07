import AppKit

enum ValentineFloatingHandlePalette {
    struct Colors {
        let fill: NSColor
        let border: NSColor
        let icon: NSColor
        let glassTint: NSColor?
    }

    static func colors(
        preset: ValentineBackgroundPreset,
        accent: NSColor,
        isHovered: Bool,
        isActive: Bool
    ) -> Colors {
        let isHighlighted = isHovered || isActive

        switch preset {
        case .dosBlue:
            let dosNavy = NSColor(calibratedRed: 0.0, green: 0.0, blue: 0.45, alpha: 1.0)
            let dosBg = NSColor(calibratedRed: 0.0, green: 0.0, blue: 0.667, alpha: 1.0)
            let yellowHighlight = NSColor(calibratedRed: 1.0, green: 1.0, blue: 0.333, alpha: 1.0)

            if isActive {
                return Colors(fill: yellowHighlight, border: yellowHighlight, icon: dosBg, glassTint: yellowHighlight)
            } else if isHovered {
                return Colors(fill: accent, border: .white, icon: dosBg, glassTint: accent)
            } else {
                let fill = dosNavy.withAlphaComponent(0.92)
                return Colors(fill: fill, border: accent.withAlphaComponent(0.70), icon: accent, glassTint: fill)
            }

        case .wordStar:
            let wsBar = NSColor(calibratedWhite: 0.12, alpha: 1.0)
            let wsBlack = NSColor(calibratedWhite: 0.0, alpha: 1.0)
            let wsLightGray = NSColor(calibratedWhite: 0.667, alpha: 1.0)

            if isHighlighted {
                let fill = isActive ? accent : NSColor(calibratedWhite: 0.84, alpha: 1.0)
                return Colors(fill: fill, border: accent, icon: wsBlack, glassTint: fill)
            } else {
                let fill = wsBar.withAlphaComponent(0.94)
                return Colors(fill: fill, border: wsLightGray.withAlphaComponent(0.62), icon: wsLightGray, glassTint: fill)
            }

        case .greenPhosphor:
            let crtBar = NSColor(calibratedRed: 0.035, green: 0.085, blue: 0.045, alpha: 1.0)
            let crtBg = NSColor(calibratedRed: 0.020, green: 0.047, blue: 0.024, alpha: 1.0)
            let phosphor = NSColor(calibratedRed: 0.200, green: 1.0, blue: 0.400, alpha: 1.0)

            if isHighlighted {
                let fill = isActive ? accent : phosphor
                return Colors(fill: fill, border: accent, icon: crtBg, glassTint: fill)
            } else {
                let fill = crtBar.withAlphaComponent(0.94)
                return Colors(fill: fill, border: phosphor.withAlphaComponent(0.55), icon: accent, glassTint: fill)
            }

        case .amberTerminal:
            let crtBar = NSColor(calibratedRed: 0.105, green: 0.065, blue: 0.015, alpha: 1.0)
            let crtBg = NSColor(calibratedRed: 0.059, green: 0.035, blue: 0.008, alpha: 1.0)
            let amber = NSColor(calibratedRed: 1.0, green: 0.690, blue: 0.0, alpha: 1.0)

            if isHighlighted {
                let fill = isActive ? accent : amber
                return Colors(fill: fill, border: accent, icon: crtBg, glassTint: fill)
            } else {
                let fill = crtBar.withAlphaComponent(0.94)
                return Colors(fill: fill, border: amber.withAlphaComponent(0.55), icon: accent, glassTint: fill)
            }

        case .macintosh1984:
            if isHighlighted {
                return Colors(fill: .black, border: .black, icon: .white, glassTint: .black)
            } else {
                return Colors(fill: .white, border: NSColor.black.withAlphaComponent(0.55), icon: .black, glassTint: .white)
            }

        case .valentine:
            let ivory = NSColor(calibratedRed: 0.969, green: 0.953, blue: 0.910, alpha: 0.95)
            if isHighlighted {
                return Colors(fill: accent, border: accent, icon: .white, glassTint: accent)
            } else {
                return Colors(fill: ivory, border: accent.withAlphaComponent(0.45), icon: accent, glassTint: ivory)
            }

        case .system:
            if isActive {
                return Colors(
                    fill: accent.withAlphaComponent(0.19),
                    border: accent.withAlphaComponent(0.68),
                    icon: accent,
                    glassTint: nil
                )
            } else if isHovered {
                return Colors(
                    fill: accent.withAlphaComponent(0.12),
                    border: accent.withAlphaComponent(0.48),
                    icon: accent,
                    glassTint: nil
                )
            } else {
                return Colors(
                    fill: NSColor.controlBackgroundColor.withAlphaComponent(0.83),
                    border: NSColor.labelColor.withAlphaComponent(0.22),
                    icon: .labelColor,
                    glassTint: nil
                )
            }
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
            preset: settings.backgroundPreset,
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
