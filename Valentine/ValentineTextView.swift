import AppKit

final class ValentineTextView: NSTextView {
    var maxColumnWidth: CGFloat = ValentineTypographySnapshot.default.maxColumnWidth {
        didSet {
            if abs(oldValue - maxColumnWidth) > 0.5 {
                updateCenteredColumnInset()
                needsDisplay = true
            }
        }
    }

    var editorBackgroundColor: NSColor = ValentineTypographySnapshot.default.backgroundColor {
        didSet {
            needsDisplay = true
        }
    }

    var isTypewriterScrollingEnabled: Bool = false {
        didSet {
            guard oldValue != isTypewriterScrollingEnabled else { return }
            updateCenteredColumnInset()
            if isTypewriterScrollingEnabled {
                DispatchQueue.main.async { [weak self] in
                    self?.centerCurrentLineIfNeeded(animated: true)
                }
            }
        }
    }

    private let minimumHorizontalInset: CGFloat = 32
    private let defaultVerticalInset: CGFloat = 28
    private var columnOriginX: CGFloat = 48
    private var cachedDefaultSelectedTextAttributes: [NSAttributedString.Key: Any]?

    override var textContainerOrigin: NSPoint {
        NSPoint(x: columnOriginX, y: textContainerInset.height)
    }

    override func layout() {
        updateCenteredColumnInset()
        super.layout()
        updateNativeInsertionIndicatorVisibility()
    }

    func updateCenteredColumnInset() {
        let availableWidth = bounds.width
        guard availableWidth > 0 else { return }

        let targetColumnWidth: CGFloat
        let targetOriginX: CGFloat

        if availableWidth > maxColumnWidth + (minimumHorizontalInset * 2) {
            targetColumnWidth = maxColumnWidth
            targetOriginX = floor((availableWidth - maxColumnWidth) / 2)
        } else {
            targetColumnWidth = max(120, availableWidth - (minimumHorizontalInset * 2))
            targetOriginX = minimumHorizontalInset
        }

        let targetInsetY: CGFloat
        if isTypewriterScrollingEnabled, let clipView = enclosingScrollView?.contentView {
            let unobscuredHeight = max(0, clipView.bounds.height - clipView.contentInsets.top - clipView.contentInsets.bottom)
            let fontLineHeight = (typingAttributes[.font] as? NSFont).map { ceil($0.ascender - $0.descender) } ?? 24
            targetInsetY = max(defaultVerticalInset, floor((unobscuredHeight - fontLineHeight) / 2))
        } else {
            targetInsetY = defaultVerticalInset
        }

        // Ne modifie le NSTextContainer que si la largeur utile de la colonne change réellement
        if let container = textContainer, abs(container.size.width - targetColumnWidth) > 0.5 {
            container.size = NSSize(width: targetColumnWidth, height: CGFloat.greatestFiniteMagnitude)
        }

        // Simple translation horizontale sans invalider le NSLayoutManager
        if abs(columnOriginX - targetOriginX) > 0.5 {
            columnOriginX = targetOriginX
            needsDisplay = true
        }

        if abs(textContainerInset.height - targetInsetY) > 1.0 {
            textContainerInset = NSSize(width: 0, height: targetInsetY)
        }
    }

    func centerCurrentLineIfNeeded(animated: Bool = false) {
        guard isTypewriterScrollingEnabled,
              let scrollView = enclosingScrollView,
              let layoutManager = layoutManager,
              textContainer != nil else {
            return
        }

        let clipView = scrollView.contentView
        let visibleHeight = clipView.bounds.height
        guard visibleHeight > 0 else { return }

        let storageLength = textStorage?.length ?? 0
        let selectedLocation = selectedRange().location
        if storageLength > 0 {
            let targetChar = min(selectedLocation, storageLength - 1)
            layoutManager.ensureLayout(forCharacterRange: NSRange(location: targetChar, length: 0))
        }

        let originY = textContainerOrigin.y
        let lineMidY: CGFloat

        if storageLength == 0 {
            let extraRect = layoutManager.extraLineFragmentRect
            lineMidY = (extraRect.height > 0 ? extraRect.midY : 12) + originY
        } else if selectedLocation >= storageLength {
            let nsString = (textStorage?.string ?? "") as NSString
            let endsWithNewline = nsString.length > 0 && (nsString.character(at: nsString.length - 1) == 10 || nsString.character(at: nsString.length - 1) == 13)
            if endsWithNewline && layoutManager.extraLineFragmentRect.height > 0 {
                lineMidY = layoutManager.extraLineFragmentRect.midY + originY
            } else {
                let lastGlyph = max(0, layoutManager.numberOfGlyphs - 1)
                let lineRect = layoutManager.lineFragmentRect(forGlyphAt: lastGlyph, effectiveRange: nil, withoutAdditionalLayout: true)
                lineMidY = lineRect.midY + originY
            }
        } else {
            let glyphIndex = layoutManager.glyphIndexForCharacter(at: selectedLocation)
            let safeGlyph = min(glyphIndex, max(0, layoutManager.numberOfGlyphs - 1))
            let lineRect = layoutManager.lineFragmentRect(forGlyphAt: safeGlyph, effectiveRange: nil, withoutAdditionalLayout: true)
            lineMidY = lineRect.midY + originY
        }

        let topInset = clipView.contentInsets.top
        let bottomInset = clipView.contentInsets.bottom
        let minScrollY = -topInset
        let maxScrollY = max(minScrollY, bounds.height - visibleHeight + bottomInset)
        let visualCenterHeight = visibleHeight + topInset - bottomInset
        let targetY = min(max(lineMidY - (visualCenterHeight / 2), minScrollY), maxScrollY)

        guard abs(clipView.bounds.origin.y - targetY) > 0.5 else { return }

        let targetOrigin = NSPoint(x: clipView.bounds.origin.x, y: round(targetY))
        if animated {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.14
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                clipView.animator().setBoundsOrigin(targetOrigin)
            }
            scrollView.reflectScrolledClipView(clipView)
        } else {
            clipView.setBoundsOrigin(targetOrigin)
            scrollView.reflectScrolledClipView(clipView)
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        editorBackgroundColor.setFill()
        dirtyRect.fill()

        CodeBlockRenderer.drawBackgrounds(in: self, dirtyRect: dirtyRect)
        BlockquoteRenderer.drawBars(in: self, dirtyRect: dirtyRect)
        HorizontalRuleRenderer.drawRules(in: self, dirtyRect: dirtyRect)
        TableRenderer.drawTables(in: self, dirtyRect: dirtyRect)

        super.draw(dirtyRect)
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if event.clickCount == 1,
           let targetLocation = TableRenderer.insertionLocation(forClickAt: point, in: self) {
            window?.makeFirstResponder(self)
            setSelectedRange(NSRange(location: targetLocation, length: 0))
            updateNativeInsertionIndicatorVisibility()
            centerCurrentLineIfNeeded(animated: true)
            needsDisplay = true
            return
        }
        if event.clickCount == 2,
           let wordRange = TableRenderer.selectionRange(forDoubleClickAt: point, in: self) {
            window?.makeFirstResponder(self)
            setSelectedRange(wordRange)
            updateNativeInsertionIndicatorVisibility()
            needsDisplay = true
            return
        }
        super.mouseDown(with: event)
    }

    override func insertTab(_ sender: Any?) {
        if TableRenderer.handleNavigation(.nextCell, in: self) {
            updateNativeInsertionIndicatorVisibility()
            centerCurrentLineIfNeeded(animated: false)
            return
        }
        super.insertTab(sender)
    }

    override func insertBacktab(_ sender: Any?) {
        if TableRenderer.handleNavigation(.previousCell, in: self) {
            updateNativeInsertionIndicatorVisibility()
            centerCurrentLineIfNeeded(animated: false)
            return
        }
        super.insertBacktab(sender)
    }

    override func insertNewline(_ sender: Any?) {
        if TableRenderer.handleNavigation(.newRowOrExit, in: self) {
            updateNativeInsertionIndicatorVisibility()
            centerCurrentLineIfNeeded(animated: false)
            return
        }
        super.insertNewline(sender)
    }

    override func drawInsertionPoint(in rect: NSRect, color: NSColor, turnedOn flag: Bool) {
        if TableRenderer.isLocationInsideTable(selectedRange().location, in: self) {
            return
        }
        super.drawInsertionPoint(in: rect, color: color, turnedOn: flag)
    }

    func updateNativeInsertionIndicatorVisibility() {
        let isInTable = TableRenderer.isLocationInsideTable(selectedRange().location, in: self)
        for subview in subviews where String(describing: type(of: subview)).contains("InsertionIndicator") {
            subview.isHidden = isInTable
        }

        if isInTable {
            if cachedDefaultSelectedTextAttributes == nil {
                cachedDefaultSelectedTextAttributes = selectedTextAttributes
            }
            if (selectedTextAttributes[.backgroundColor] as? NSColor) != .clear {
                selectedTextAttributes = [.backgroundColor: NSColor.clear]
            }
        } else if let defaults = cachedDefaultSelectedTextAttributes {
            selectedTextAttributes = defaults
            cachedDefaultSelectedTextAttributes = nil
        }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        guard let menu = super.menu(for: event) else { return nil }

        menu.allowsContextMenuPlugIns = false

        let blockedActions: Set<Selector> = [
            #selector(NSFontManager.orderFrontFontPanel(_:)),
            #selector(NSFontManager.addFontTrait(_:)),
            #selector(NSFontManager.modifyFont(_:)),
            #selector(NSTextView.orderFrontSubstitutionsPanel(_:)),
            #selector(NSTextView.toggleSmartInsertDelete(_:)),
            #selector(NSTextView.toggleAutomaticQuoteSubstitution(_:)),
            #selector(NSTextView.toggleAutomaticDashSubstitution(_:)),
            #selector(NSTextView.toggleAutomaticLinkDetection(_:)),
            #selector(NSTextView.toggleAutomaticDataDetection(_:)),
            #selector(NSTextView.toggleAutomaticTextReplacement(_:)),
            #selector(NSResponder.uppercaseWord(_:)),
            #selector(NSResponder.lowercaseWord(_:)),
            #selector(NSResponder.capitalizeWord(_:)),
            #selector(NSMenu.submenuAction(_:))
        ]

        menu.items.removeAll { item in
            if let action = item.action, blockedActions.contains(action) {
                return true
            }
            if let submenu = item.submenu {
                return submenu.items.contains { subItem in
                    guard let subAction = subItem.action else { return false }
                    return blockedActions.contains(subAction)
                }
            }
            return false
        }

        var index = 0
        while index < menu.items.count {
            let isCurrentSeparator = menu.items[index].isSeparatorItem
            let isPrevSeparator = index > 0 && menu.items[index - 1].isSeparatorItem
            if isCurrentSeparator && (index == 0 || isPrevSeparator) {
                menu.removeItem(at: index)
            } else {
                index += 1
            }
        }
        while menu.items.last?.isSeparatorItem == true {
            menu.removeItem(at: menu.items.count - 1)
        }

        return menu
    }
}
