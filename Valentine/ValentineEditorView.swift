import SwiftUI
import AppKit

struct FocusedTextViewKey: FocusedValueKey {
    typealias Value = NSTextView
}

extension FocusedValues {
    var textView: NSTextView? {
        get { self[FocusedTextViewKey.self] }
        set { self[FocusedTextViewKey.self] = newValue }
    }
}

final class ValentineTextView: NSTextView {
    var maxColumnWidth: CGFloat = ValentineTypographySnapshot.default.maxColumnWidth {
        didSet {
            if abs(oldValue - maxColumnWidth) > 0.5 {
                needsLayout = true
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
    private let defaultVerticalInset: CGFloat = 40

    override func layout() {
        updateCenteredColumnInset()
        super.layout()
        updateNativeInsertionIndicatorVisibility()
    }

    func updateCenteredColumnInset() {
        let availableWidth = bounds.width
        guard availableWidth > 0 else { return }

        let targetInsetX: CGFloat
        if availableWidth > maxColumnWidth + (minimumHorizontalInset * 2) {
            targetInsetX = floor((availableWidth - maxColumnWidth) / 2)
        } else {
            targetInsetX = minimumHorizontalInset
        }

        let targetInsetY: CGFloat
        if isTypewriterScrollingEnabled, let clipView = enclosingScrollView?.contentView {
            let visibleHeight = clipView.bounds.height
            let fontLineHeight = (typingAttributes[.font] as? NSFont).map { ceil($0.ascender - $0.descender) } ?? 24
            targetInsetY = max(defaultVerticalInset, floor((visibleHeight - fontLineHeight) / 2))
        } else {
            targetInsetY = defaultVerticalInset
        }

        if abs(textContainerInset.width - targetInsetX) > 0.5 || abs(textContainerInset.height - targetInsetY) > 1.0 {
            textContainerInset = NSSize(width: targetInsetX, height: targetInsetY)
            needsDisplay = true
        }
    }

    func centerCurrentLineIfNeeded(animated: Bool = false) {
        guard isTypewriterScrollingEnabled,
              let scrollView = enclosingScrollView,
              let layoutManager = layoutManager,
              let textContainer = textContainer else {
            return
        }

        let clipView = scrollView.contentView
        let visibleHeight = clipView.bounds.height
        guard visibleHeight > 0 else { return }

        layoutManager.ensureLayout(for: textContainer)

        let selectedLocation = selectedRange().location
        let storageLength = textStorage?.length ?? 0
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

        let minScrollY = -clipView.contentInsets.top
        let maxScrollY = max(minScrollY, bounds.height - visibleHeight)
        let targetY = min(max(lineMidY - (visibleHeight / 2), minScrollY), maxScrollY)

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
        let hideNativeCaret = TableRenderer.isLocationInsideTable(selectedRange().location, in: self)
        for subview in subviews where String(describing: type(of: subview)).contains("InsertionIndicator") {
            subview.isHidden = hideNativeCaret
        }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        guard let menu = super.menu(for: event) else { return nil }

        menu.allowsContextMenuPlugIns = false

        let blockedActions: Set<Selector> = [
            // Police
            #selector(NSFontManager.orderFrontFontPanel(_:)),
            #selector(NSFontManager.addFontTrait(_:)),
            #selector(NSFontManager.modifyFont(_:)),

            // Substitutions
            #selector(NSTextView.orderFrontSubstitutionsPanel(_:)),
            #selector(NSTextView.toggleSmartInsertDelete(_:)),
            #selector(NSTextView.toggleAutomaticQuoteSubstitution(_:)),
            #selector(NSTextView.toggleAutomaticDashSubstitution(_:)),
            #selector(NSTextView.toggleAutomaticLinkDetection(_:)),
            #selector(NSTextView.toggleAutomaticDataDetection(_:)),
            #selector(NSTextView.toggleAutomaticTextReplacement(_:)),

            // Transformations
            #selector(NSResponder.uppercaseWord(_:)),
            #selector(NSResponder.lowercaseWord(_:)),
            #selector(NSResponder.capitalizeWord(_:)),

            // Services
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

struct ValentineEditorView: NSViewRepresentable {
    @Binding var text: String
    @Binding var isModified: Bool
    var fileURL: URL? = nil
    @ObservedObject var typography = ValentineTypographySettings.shared
    @FocusedValue(\.textView) private var focusedTextView

    func makeCoordinator() -> Coordinator {
        Coordinator(self, typography: typography.snapshot, fileURL: fileURL)
    }

    private func makeDefaultParagraphStyle(for snapshot: ValentineTypographySnapshot) -> NSMutableParagraphStyle {
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineSpacing = snapshot.lineSpacing
        paragraphStyle.firstLineHeadIndent = snapshot.firstLineIndentPoints
        paragraphStyle.lineBreakMode = .byWordWrapping
        return paragraphStyle
    }

    private func scheduleWindowAppearanceUpdate(_ snapshot: ValentineTypographySnapshot, for textView: NSTextView) {
        DispatchQueue.main.async { [weak textView] in
            guard let window = textView?.window else { return }
            if window.appearance?.name != snapshot.appearance?.name {
                window.appearance = snapshot.appearance
            }
            if window.backgroundColor != snapshot.backgroundColor {
                window.backgroundColor = snapshot.backgroundColor
            }
            if !window.titlebarAppearsTransparent {
                window.titlebarAppearsTransparent = true
            }
            if window.titlebarSeparatorStyle != .none {
                window.titlebarSeparatorStyle = .none
            }
            if let rootVC = window.contentViewController {
                enableFullHeightSidebars(in: rootVC)
            }
        }
    }

    private func enableFullHeightSidebars(in viewController: NSViewController) {
        if let splitVC = viewController as? NSSplitViewController {
            for item in splitVC.splitViewItems where !item.allowsFullHeightLayout {
                item.allowsFullHeightLayout = true
            }
        }
        for child in viewController.children {
            enableFullHeightSidebars(in: child)
        }
    }

    private func applyTypography(
        _ snapshot: ValentineTypographySnapshot,
        to textView: ValentineTextView,
        in scrollView: NSScrollView
    ) {
        let paragraphStyle = makeDefaultParagraphStyle(for: snapshot)
        textView.maxColumnWidth = snapshot.maxColumnWidth
        textView.editorBackgroundColor = snapshot.backgroundColor
        textView.defaultParagraphStyle = paragraphStyle

        scrollView.appearance = snapshot.appearance
        scrollView.drawsBackground = true
        scrollView.backgroundColor = snapshot.backgroundColor

        var typing = textView.typingAttributes
        typing[.paragraphStyle] = paragraphStyle
        typing[.font] = snapshot.fontFamily.makeFont(size: snapshot.fontSize, weight: .regular)
        typing[.foregroundColor] = snapshot.textColor
        textView.typingAttributes = typing

        textView.isTypewriterScrollingEnabled = snapshot.isTypewriterScrollingEnabled

        if let storage = textView.textStorage, storage.length > 0 {
            storage.edited(.editedAttributes, range: NSRange(location: 0, length: storage.length), changeInLength: 0)
        }
        textView.needsLayout = true
        textView.needsDisplay = true
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSTextView.scrollableTextView()
        scrollView.borderType = .noBorder

        let defaultTextView = scrollView.documentView as? NSTextView
        let existingContainer = defaultTextView?.textContainer

        let textView = ValentineTextView(
            frame: defaultTextView?.frame ?? NSRect(x: 0, y: 0, width: 600, height: 450),
            textContainer: existingContainer
        )
        scrollView.documentView = textView

        let olivettiRed = NSColor(calibratedRed: 0.85, green: 0.18, blue: 0.16, alpha: 1.0)
        let currentTypography = typography.snapshot
        context.coordinator.isFrenchQuotesEnabled = currentTypography.isFrenchQuotesEnabled
        context.coordinator.isTypographicApostropheEnabled = currentTypography.isTypographicApostropheEnabled

        textView.delegate = context.coordinator
        textView.isRichText = false
        textView.usesFontPanel = false
        textView.allowsUndo = true
        textView.usesFindBar = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false

        textView.isHorizontallyResizable = false
        textView.isVerticallyResizable = true
        textView.autoresizingMask = [.width]
        textView.maxSize = NSSize(
            width: CGFloat.greatestFiniteMagnitude,
            height: CGFloat.greatestFiniteMagnitude
        )

        if let container = textView.textContainer {
            container.widthTracksTextView = true
            container.heightTracksTextView = false
            container.lineBreakMode = .byWordWrapping
        }

        textView.textContainerInset = NSSize(width: 48, height: 40)
        textView.insertionPointColor = olivettiRed
        textView.drawsBackground = false
        textView.backgroundColor = .clear
        textView.linkTextAttributes = [
            .foregroundColor: olivettiRed,
            .underlineStyle: NSUnderlineStyle.single.rawValue,
            .cursor: NSCursor.pointingHand
        ]

        applyTypography(currentTypography, to: textView, in: scrollView)

        textView.string = text
        if let storage = textView.textStorage {
            context.coordinator.highlighter.highlight(storage, selectedRange: textView.selectedRange())
        }
        textView.needsDisplay = true

        DispatchQueue.main.async {
            context.coordinator.attach(textView: textView)
            self.scheduleWindowAppearanceUpdate(currentTypography, for: textView)
            textView.window?.makeFirstResponder(textView)
            textView.updateCenteredColumnInset()
            textView.centerCurrentLineIfNeeded(animated: false)
        }

        return scrollView
    }

    func updateNSView(_ nsView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.updateFileURL(fileURL)
        guard let textView = nsView.documentView as? ValentineTextView else { return }

        let currentTypography = typography.snapshot
        context.coordinator.isFrenchQuotesEnabled = currentTypography.isFrenchQuotesEnabled
        context.coordinator.isTypographicApostropheEnabled = currentTypography.isTypographicApostropheEnabled

        let typographyChanged = context.coordinator.highlighter.updateTypography(currentTypography)
        if typographyChanged {
            if let storage = textView.textStorage {
                context.coordinator.highlighter.highlight(storage, selectedRange: textView.selectedRange())
            }
            applyTypography(currentTypography, to: textView, in: nsView)
            scheduleWindowAppearanceUpdate(currentTypography, for: textView)
        }

        if textView.string != text {
            let currentSelection = textView.selectedRange()
            textView.string = text
            let safeLocation = min(currentSelection.location, (textView.string as NSString).length)
            let safeRange = NSRange(location: safeLocation, length: 0)
            textView.setSelectedRange(safeRange)
            if let storage = textView.textStorage {
                context.coordinator.highlighter.highlight(storage, selectedRange: safeRange)
            }
            textView.centerCurrentLineIfNeeded(animated: false)
            textView.needsDisplay = true
        }
    }

    class Coordinator: NSObject, NSTextViewDelegate {
        var parent: ValentineEditorView
        let highlighter: MarkdownHighlighter
        weak var activeTextView: NSTextView?
        var fileURL: URL?
        var isFrenchQuotesEnabled: Bool
        var isTypographicApostropheEnabled: Bool

        private var autosaveTimer: Timer?
        private var selectionNotificationWorkItem: DispatchWorkItem?
        private var resignObserver: NSObjectProtocol?
        private var navigationObserver: NSObjectProtocol?
        private var documentEditedObservation: NSKeyValueObservation?
        private let autosaveDelay: TimeInterval = 1.5
        private var isApplyingTypographicSubstitution = false

        init(_ parent: ValentineEditorView, typography: ValentineTypographySnapshot, fileURL: URL?) {
            self.parent = parent
            self.highlighter = MarkdownHighlighter(typography: typography)
            self.fileURL = fileURL
            self.isFrenchQuotesEnabled = typography.isFrenchQuotesEnabled
            self.isTypographicApostropheEnabled = typography.isTypographicApostropheEnabled
            super.init()

            resignObserver = NotificationCenter.default.addObserver(
                forName: NSApplication.willResignActiveNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.flushPendingAutosave()
            }

            navigationObserver = NotificationCenter.default.addObserver(
                forName: .valentineNavigateToRange,
                object: nil,
                queue: .main
            ) { [weak self] notification in
                guard let self,
                      let textView = self.activeTextView,
                      let window = textView.window,
                      window.isKeyWindow || window.isMainWindow,
                      let rangeValue = notification.object as? NSValue else {
                    return
                }

                let targetRange = rangeValue.rangeValue
                let maxLen = (textView.string as NSString).length
                let safeLocation = min(max(0, targetRange.location), maxLen)
                let caretRange = NSRange(location: safeLocation, length: 0)

                window.makeFirstResponder(textView)
                textView.setSelectedRange(caretRange)

                if let valentineTextView = textView as? ValentineTextView {
                    valentineTextView.updateNativeInsertionIndicatorVisibility()
                    if valentineTextView.isTypewriterScrollingEnabled {
                        valentineTextView.centerCurrentLineIfNeeded(animated: true)
                    } else {
                        let visibleLength = min(targetRange.length, maxLen - safeLocation)
                        valentineTextView.scrollRangeToVisible(NSRange(location: safeLocation, length: visibleLength))
                    }
                } else {
                    textView.scrollRangeToVisible(caretRange)
                }

                textView.needsDisplay = true
            }
        }

        deinit {
            autosaveTimer?.invalidate()
            selectionNotificationWorkItem?.cancel()
            documentEditedObservation?.invalidate()
            if let resignObserver {
                NotificationCenter.default.removeObserver(resignObserver)
            }
            if let navigationObserver {
                NotificationCenter.default.removeObserver(navigationObserver)
            }
        }

        func attach(textView: NSTextView) {
            activeTextView = textView
            observeDocumentIfNeeded(for: textView)
        }

        func updateFileURL(_ newURL: URL?) {
            let previousURL = fileURL
            fileURL = newURL
            if previousURL == nil, newURL != nil, autosaveTimer == nil {
                setModified(false)
            }
            if let textView = activeTextView {
                observeDocumentIfNeeded(for: textView)
            }
        }

        private func observeDocumentIfNeeded(for textView: NSTextView) {
            guard documentEditedObservation == nil,
                  let document = textView.window?.windowController?.document as? NSDocument else {
                return
            }

            documentEditedObservation = document.observe(\.isDocumentEdited, options: [.initial, .new]) { [weak self] doc, _ in
                DispatchQueue.main.async {
                    guard let self else { return }
                    let hasURL = self.fileURL != nil || doc.fileURL != nil
                    let modified = !hasURL || doc.isDocumentEdited || self.autosaveTimer != nil
                    self.setModified(modified)
                }
            }
        }

        private func setModified(_ value: Bool) {
            if parent.isModified != value {
                parent.isModified = value
            }
        }

        // MARK: - Substitutions typographiques

        func textView(_ textView: NSTextView, shouldChangeTextIn affectedCharRange: NSRange, replacementString: String?) -> Bool {
            guard !isApplyingTypographicSubstitution,
                  let replacementString,
                  let textStorage = textView.textStorage else {
                return true
            }

            // 1. Points de suspension automatiques (... -> …)
            if replacementString == ".", affectedCharRange.location >= 2 {
                let fullText = textStorage.string
                let nsText = fullText as NSString

                if nsText.character(at: affectedCharRange.location - 1) == 46,
                   nsText.character(at: affectedCharRange.location - 2) == 46,
                   !isLocationInsideCode(affectedCharRange.location, in: fullText, nsText: nsText) {
                    let targetRange = NSRange(
                        location: affectedCharRange.location - 2,
                        length: affectedCharRange.length + 2
                    )
                    applyTypographicReplacement("…", to: targetRange, in: textView, textStorage: textStorage)
                    return false
                }
            }

            // 2. Tiret cadratin automatique (-- + Espace -> — ), y compris en début de ligne
            if replacementString == " ", affectedCharRange.location >= 2 {
                let fullText = textStorage.string
                let nsText = fullText as NSString
                let loc = affectedCharRange.location

                let hasExactlyTwoHyphens = nsText.character(at: loc - 1) == 45
                    && nsText.character(at: loc - 2) == 45
                    && (loc < 3 || nsText.character(at: loc - 3) != 45)

                if hasExactlyTwoHyphens,
                   !isLocationInsideCode(loc, in: fullText, nsText: nsText),
                   !isTableLine(at: loc, in: nsText) {
                    let targetRange = NSRange(
                        location: loc - 2,
                        length: affectedCharRange.length + 2
                    )
                    applyTypographicReplacement("— ", to: targetRange, in: textView, textStorage: textStorage)
                    return false
                }
            }

            // 3. Apostrophe typographique (' -> ’)
            if isTypographicApostropheEnabled && replacementString == "'" {
                let fullText = textStorage.string
                let nsText = fullText as NSString

                if isLocationInsideCode(affectedCharRange.location, in: fullText, nsText: nsText) {
                    return true
                }

                applyTypographicReplacement("’", to: affectedCharRange, in: textView, textStorage: textStorage)
                return false
            }

            // 4. Guillemets français (" -> « … »)
            if isFrenchQuotesEnabled && replacementString == "\"" {
                let fullText = textStorage.string
                let nsText = fullText as NSString

                if isLocationInsideCode(affectedCharRange.location, in: fullText, nsText: nsText) {
                    return true
                }

                let nbsp = "\u{00A0}"
                var targetRange = affectedCharRange
                let replacement: String

                if hasUnclosedFrenchQuote(before: affectedCharRange.location, in: nsText) {
                    if affectedCharRange.location > 0 {
                        let prevChar = nsText.character(at: affectedCharRange.location - 1)
                        if prevChar == 32 || prevChar == 160 {
                            if affectedCharRange.location >= 2 && nsText.character(at: affectedCharRange.location - 2) == 171 { // '«'
                                replacement = "»"
                            } else {
                                targetRange = NSRange(location: affectedCharRange.location - 1, length: affectedCharRange.length + 1)
                                replacement = "\(nbsp)»"
                            }
                        } else {
                            replacement = "\(nbsp)»"
                        }
                    } else {
                        replacement = "\(nbsp)»"
                    }
                } else {
                    replacement = "«\(nbsp)"
                }

                applyTypographicReplacement(replacement, to: targetRange, in: textView, textStorage: textStorage)
                return false
            }

            return true
        }

        private func applyTypographicReplacement(
            _ replacement: String,
            to targetRange: NSRange,
            in textView: NSTextView,
            textStorage: NSTextStorage
        ) {
            isApplyingTypographicSubstitution = true
            defer { isApplyingTypographicSubstitution = false }

            if textView.shouldChangeText(in: targetRange, replacementString: replacement) {
                textStorage.replaceCharacters(in: targetRange, with: replacement)
                textView.didChangeText()
                let newCaret = targetRange.location + (replacement as NSString).length
                textView.setSelectedRange(NSRange(location: newCaret, length: 0))
            }
        }

        private func hasUnclosedFrenchQuote(before location: Int, in nsText: NSString) -> Bool {
            guard nsText.length > 0, location > 0 else { return false }
            let safeLoc = min(location, nsText.length)
            let paragraphRange = nsText.paragraphRange(for: NSRange(location: safeLoc, length: 0))
            let prefixLength = max(0, safeLoc - paragraphRange.location)
            guard prefixLength > 0 else { return false }

            var openCount = 0
            var closeCount = 0
            for idx in paragraphRange.location..<(paragraphRange.location + prefixLength) {
                let ch = nsText.character(at: idx)
                if ch == 171 { // '«'
                    openCount += 1
                } else if ch == 187 { // '»'
                    closeCount += 1
                }
            }
            return openCount > closeCount
        }

        private func isLocationInsideCode(_ location: Int, in fullText: String, nsText: NSString) -> Bool {
            let codeBlocks = CodeBlockRenderer.findCodeBlockRanges(in: fullText)
            if codeBlocks.contains(where: { location >= $0.location && location <= NSMaxRange($0) }) {
                return true
            }

            guard nsText.length > 0 else { return false }
            let safeLoc = min(max(0, location), nsText.length)
            let lineRange = nsText.lineRange(for: NSRange(location: safeLoc, length: 0))
            let prefixLen = max(0, safeLoc - lineRange.location)
            guard prefixLen > 0 else { return false }

            let linePrefix = nsText.substring(with: NSRange(location: lineRange.location, length: prefixLen))
            let backtickCount = linePrefix.filter { $0 == "`" }.count
            return backtickCount % 2 == 1
        }

        private func isTableLine(at location: Int, in nsText: NSString) -> Bool {
            guard nsText.length > 0 else { return false }
            let safeLoc = min(max(0, location), nsText.length)
            let lineRange = nsText.lineRange(for: NSRange(location: safeLoc, length: 0))
            let prefixLen = max(0, safeLoc - lineRange.location)
            let linePrefix = nsText.substring(with: NSRange(location: lineRange.location, length: prefixLen))
            return linePrefix.trimmingCharacters(in: .whitespaces).hasPrefix("|")
        }

        // MARK: - Cycle d'édition et sauvegarde automatique

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            observeDocumentIfNeeded(for: textView)
            parent.text = textView.string
            setModified(true)

            let selection = textView.selectedRange()
            if let storage = textView.textStorage {
                let edited = storage.editedRange.location != NSNotFound ? storage.editedRange : selection
                highlighter.highlight(storage, selectedRange: selection, editedRange: edited)
            }
            if let valentineTextView = textView as? ValentineTextView {
                valentineTextView.updateNativeInsertionIndicatorVisibility()
                valentineTextView.centerCurrentLineIfNeeded(animated: false)
            }
            textView.needsDisplay = true

            postSelectionChangeThrottled(location: selection.location)
            scheduleAutosave(for: textView)
        }

        private func postSelectionChangeThrottled(location: Int) {
            selectionNotificationWorkItem?.cancel()
            let workItem = DispatchWorkItem {
                NotificationCenter.default.post(
                    name: .valentineEditorSelectionDidChange,
                    object: location
                )
            }
            selectionNotificationWorkItem = workItem
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08, execute: workItem)
        }

        private func scheduleAutosave(for textView: NSTextView) {
            autosaveTimer?.invalidate()
            let document = textView.window?.windowController?.document as? NSDocument
            guard fileURL != nil || document?.fileURL != nil else { return }

            autosaveTimer = Timer.scheduledTimer(withTimeInterval: autosaveDelay, repeats: false) { [weak self] _ in
                self?.performAutosave()
            }
        }

        private func flushPendingAutosave() {
            guard autosaveTimer != nil else { return }
            autosaveTimer?.invalidate()
            autosaveTimer = nil
            performAutosave()
        }

        private func performAutosave() {
            autosaveTimer = nil
            guard let document = activeTextView?.window?.windowController?.document as? NSDocument,
                  document.fileURL != nil else {
                return
            }
            if document.isDocumentEdited {
                document.save(nil)
            }
            setModified(false)
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView,
                  let storage = textView.textStorage else { return }

            let selection = textView.selectedRange()
            highlighter.highlight(storage, selectedRange: selection, editedRange: selection)

            if let valentineTextView = textView as? ValentineTextView {
                valentineTextView.updateNativeInsertionIndicatorVisibility()
                valentineTextView.centerCurrentLineIfNeeded(animated: false)
            }
            textView.needsDisplay = true

            postSelectionChangeThrottled(location: selection.location)
        }

        func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
            if let url = link as? URL {
                NSWorkspace.shared.open(url)
                return true
            }
            if let urlString = link as? String, let url = URL(string: urlString) {
                NSWorkspace.shared.open(url)
                return true
            }
            return false
        }
    }
}
