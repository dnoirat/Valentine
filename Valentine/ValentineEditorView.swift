import SwiftUI
import AppKit
import Combine

struct FocusedTextViewKey: FocusedValueKey {
    typealias Value = NSTextView
}

extension FocusedValues {
    var textView: NSTextView? {
        get { self[FocusedTextViewKey.self] }
        set { self[FocusedTextViewKey.self] = newValue }
    }
}

struct ValentineSelectionFormats: Equatable {
    var isBold = false
    var isItalic = false
    var isHighlight = false
    var isStrikethrough = false
    var isInlineCode = false
    var isLink = false

    static func detect(in text: NSString, range: NSRange) -> ValentineSelectionFormats {
        guard range.length > 0, range.location >= 0, NSMaxRange(range) <= text.length else {
            return ValentineSelectionFormats()
        }

        let selected = text.substring(with: range)
        let trimmed = selected.trimmingCharacters(in: .whitespacesAndNewlines)

        func hasDelimiter(_ delimiter: String) -> Bool {
            let dLen = (delimiter as NSString).length
            if trimmed.hasPrefix(delimiter) && trimmed.hasSuffix(delimiter) && (trimmed as NSString).length > dLen * 2 {
                return true
            }
            let beforeLoc = range.location - dLen
            let afterLoc = NSMaxRange(range)
            guard beforeLoc >= 0, afterLoc + dLen <= text.length else { return false }
            let before = text.substring(with: NSRange(location: beforeLoc, length: dLen))
            let after = text.substring(with: NSRange(location: afterLoc, length: dLen))
            return before == delimiter && after == delimiter
        }

        let isBold = hasDelimiter("**") || hasDelimiter("__")
        let isHighlight = hasDelimiter("==")
        let isStrikethrough = hasDelimiter("~~")
        let isInlineCode = hasDelimiter("`")

        let isItalic: Bool = {
            if isBold {
                return hasDelimiter("***") || hasDelimiter("___")
            }
            return hasDelimiter("*") || hasDelimiter("_")
        }()

        let isLink = (trimmed.hasPrefix("[") && trimmed.contains("](") && trimmed.hasSuffix(")"))
            || (range.location > 0
                && NSMaxRange(range) + 2 < text.length
                && text.substring(with: NSRange(location: range.location - 1, length: 1)) == "["
                && text.substring(with: NSRange(location: NSMaxRange(range), length: 2)) == "](")

        return ValentineSelectionFormats(
            isBold: isBold,
            isItalic: isItalic,
            isHighlight: isHighlight,
            isStrikethrough: isStrikethrough,
            isInlineCode: isInlineCode,
            isLink: isLink
        )
    }
}

final class ValentineSelectionOverlayState: ObservableObject {
    @Published var isVisible: Bool = false
    @Published var anchorPoint: CGPoint = .zero
    @Published var placeBelowSelection: Bool = false
    @Published var activeFormats = ValentineSelectionFormats()
    @Published var titlebarHeight: CGFloat = 0
    @Published var titlebarGlassOpacity: Double = 0
    weak var textView: NSTextView?

    func hide() {
        if isVisible {
            isVisible = false
        }
    }

    func apply(_ action: MarkdownFormattingAction) {
        guard let textView else { return }
        textView.window?.makeFirstResponder(textView)
        MarkdownFormatter.apply(action, to: textView)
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
    private let defaultVerticalInset: CGFloat = 28
    private var cachedDefaultSelectedTextAttributes: [NSAttributedString.Key: Any]?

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
            let unobscuredHeight = max(0, clipView.bounds.height - clipView.contentInsets.top - clipView.contentInsets.bottom)
            let fontLineHeight = (typingAttributes[.font] as? NSFont).map { ceil($0.ascender - $0.descender) } ?? 24
            targetInsetY = max(defaultVerticalInset, floor((unobscuredHeight - fontLineHeight) / 2))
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

struct ValentineEmptyEditorView: View {
    @ObservedObject private var typography = ValentineTypographySettings.shared

    private let olivettiRed = Color(red: 0.85, green: 0.18, blue: 0.16)

    var body: some View {
        let snapshot = typography.snapshot

        ZStack {
            Color(nsColor: snapshot.backgroundColor)
                .ignoresSafeArea()

            Text("VALENTINE")
                .font(Font(snapshot.fontFamily.makeFont(size: 28, weight: .bold)))
                .tracking(6)
                .foregroundStyle(olivettiRed)
                .accessibilityLabel("Valentine")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(ValentineWindowChromeConfigurator(snapshot: snapshot))
    }
}

private struct ValentineWindowChromeConfigurator: NSViewRepresentable {
    let snapshot: ValentineTypographySnapshot

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        applyWindowAppearance(from: view)
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        applyWindowAppearance(from: nsView)
    }

    private func applyWindowAppearance(from view: NSView) {
        DispatchQueue.main.async { [weak view] in
            guard let window = view?.window else { return }
            if !window.styleMask.contains(.fullSizeContentView) {
                window.styleMask.insert(.fullSizeContentView)
            }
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
}

struct ValentineEditorView: View {
    @Binding var text: String
    @Binding var isModified: Bool
    var fileURL: URL? = nil

    @StateObject private var selectionOverlay = ValentineSelectionOverlayState()

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .topLeading) {
                ValentineEditorRepresentable(
                    text: $text,
                    isModified: $isModified,
                    fileURL: fileURL,
                    selectionOverlay: selectionOverlay
                )

                if selectionOverlay.titlebarHeight > 0 {
                    ValentineTitlebarGlassOverlay(
                        height: selectionOverlay.titlebarHeight,
                        opacity: selectionOverlay.titlebarGlassOpacity
                    )
                    .zIndex(10)
                }

                if selectionOverlay.isVisible {
                    ValentineSelectionFormattingPill(overlay: selectionOverlay)
                        .position(
                            x: clampedPillX(
                                rawX: selectionOverlay.anchorPoint.x,
                                containerWidth: geometry.size.width
                            ),
                            y: clampedPillY(
                                rawY: selectionOverlay.anchorPoint.y,
                                placeBelow: selectionOverlay.placeBelowSelection,
                                containerHeight: geometry.size.height
                            )
                        )
                        .transition(
                            .scale(scale: 0.92, anchor: selectionOverlay.placeBelowSelection ? .top : .bottom)
                                .combined(with: .opacity)
                        )
                        .zIndex(20)
                }
            }
            .animation(.easeInOut(duration: 0.45), value: selectionOverlay.titlebarGlassOpacity)
            .animation(.spring(response: 0.24, dampingFraction: 0.84), value: selectionOverlay.isVisible)
        }
    }

    private func clampedPillX(rawX: CGFloat, containerWidth: CGFloat) -> CGFloat {
        let halfPillWidth: CGFloat = 118
        let minX = halfPillWidth + 16
        let maxX = max(minX, containerWidth - halfPillWidth - 16)
        return min(max(rawX, minX), maxX)
    }

    private func clampedPillY(rawY: CGFloat, placeBelow: Bool, containerHeight: CGFloat) -> CGFloat {
        let offset: CGFloat = 24
        let targetY = placeBelow ? (rawY + offset) : (rawY - offset)
        return min(max(targetY, 56), max(56, containerHeight - 28))
    }
}

private struct ValentineTitlebarGlassOverlay: View {
    let height: CGFloat
    let opacity: Double

    var body: some View {
        GlassEffectContainer {
            VStack(spacing: 0) {
                Rectangle()
                    .fill(.clear)
                    .glassEffect(.regular, in: .rect)

                Rectangle()
                    .fill(Color.primary.opacity(0.08))
                    .frame(height: 0.5)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .opacity(opacity)
        .allowsHitTesting(false)
    }
}

private struct ValentineSelectionFormattingPill: View {
    @ObservedObject var overlay: ValentineSelectionOverlayState

    private let olivettiRed = Color(red: 0.85, green: 0.18, blue: 0.16)

    private struct PillItem: Identifiable {
        let id: String
        let systemImage: String
        let help: String
        let isActive: Bool
        let action: MarkdownFormattingAction
    }

    private var items: [PillItem] {
        let formats = overlay.activeFormats
        return [
            PillItem(id: "bold", systemImage: "bold", help: "Gras (⌘B)", isActive: formats.isBold, action: .bold),
            PillItem(id: "italic", systemImage: "italic", help: "Italique (⌘I)", isActive: formats.isItalic, action: .italic),
            PillItem(id: "highlight", systemImage: "highlighter", help: "Surlignage (⌘⇧H)", isActive: formats.isHighlight, action: .highlight),
            PillItem(id: "strike", systemImage: "strikethrough", help: "Biffé (⌘⇧X)", isActive: formats.isStrikethrough, action: .strikethrough),
            PillItem(id: "code", systemImage: "chevron.left.forwardslash.chevron.right", help: "Code inline (⌘E)", isActive: formats.isInlineCode, action: .inlineCode),
            PillItem(id: "link", systemImage: "link", help: "Lien (⌘K)", isActive: formats.isLink, action: .link)
        ]
    }

    var body: some View {
        HStack(spacing: 2) {
            ForEach(items) { item in
                ValentinePillButton(
                    systemImage: item.systemImage,
                    help: item.help,
                    isActive: item.isActive,
                    accentColor: olivettiRed
                ) {
                    overlay.apply(item.action)
                }
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background {
            GlassEffectContainer(spacing: 4) {
                Capsule()
                    .fill(.clear)
                    .glassEffect(.regular.interactive(), in: .capsule)
            }
            .allowsHitTesting(false)
        }
        .shadow(color: Color.black.opacity(0.08), radius: 10, x: 0, y: 4)
    }
}

private struct ValentinePillButton: View {
    let systemImage: String
    let help: String
    let isActive: Bool
    let accentColor: Color
    let action: () -> Void

    @State private var isHovered = false

    private var iconColor: Color {
        if isActive || isHovered {
            return accentColor
        }
        return .primary
    }

    private var badgeOpacity: Double {
        if isActive {
            return isHovered ? 0.20 : 0.14
        }
        return isHovered ? 0.09 : 0.0
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 12, weight: isActive ? .semibold : .regular))
                .foregroundStyle(iconColor)
                .frame(width: 30, height: 28)
                .background {
                    Circle()
                        .fill(accentColor.opacity(badgeOpacity))
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.14)) {
                isHovered = hovering
            }
        }
        .help(help)
    }
}

private struct ValentineEditorRepresentable: NSViewRepresentable {
    @Binding var text: String
    @Binding var isModified: Bool
    var fileURL: URL? = nil
    @ObservedObject var selectionOverlay: ValentineSelectionOverlayState
    @ObservedObject var typography = ValentineTypographySettings.shared
    @FocusedValue(\.textView) private var focusedTextView

    func makeCoordinator() -> Coordinator {
        Coordinator(
            self,
            typography: typography.snapshot,
            fileURL: fileURL,
            selectionOverlay: selectionOverlay
        )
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
            if !window.styleMask.contains(.fullSizeContentView) {
                window.styleMask.insert(.fullSizeContentView)
            }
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
            if let valentineTextView = textView as? ValentineTextView {
                valentineTextView.updateCenteredColumnInset()
                valentineTextView.centerCurrentLineIfNeeded(animated: false)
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
        scrollView.automaticallyAdjustsContentInsets = true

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
        context.coordinator.isSmartEllipsisEnabled = currentTypography.isSmartEllipsisEnabled
        context.coordinator.isSmartEmDashEnabled = currentTypography.isSmartEmDashEnabled

        textView.delegate = context.coordinator
        if let layoutManager = textView.layoutManager {
            layoutManager.allowsNonContiguousLayout = true
            layoutManager.limitsLayoutForSuspiciousContents = true
        }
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

        textView.textContainerInset = NSSize(width: 48, height: 28)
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
            let visibleCap = NSRange(location: 0, length: min(storage.length, 6_000))
            context.coordinator.highlighter.highlight(
                storage,
                selectedRange: textView.selectedRange(),
                editedRange: visibleCap,
                editorColumnWidth: currentTypography.maxColumnWidth
            )
        }
        textView.needsDisplay = true

        DispatchQueue.main.async {
            context.coordinator.attach(textView: textView)
            self.scheduleWindowAppearanceUpdate(currentTypography, for: textView)
            textView.window?.makeFirstResponder(textView)
            textView.updateCenteredColumnInset()
            textView.centerCurrentLineIfNeeded(animated: false)
            context.coordinator.updateTitlebarGlass(for: textView)
        }

        return scrollView
    }

    func updateNSView(_ nsView: NSScrollView, context: Context) {
        let fileChanged = context.coordinator.fileURL?.standardizedFileURL != fileURL?.standardizedFileURL
        context.coordinator.parent = self
        context.coordinator.updateFileURL(fileURL)
        guard let textView = nsView.documentView as? ValentineTextView else { return }

        let currentTypography = typography.snapshot
        context.coordinator.isFrenchQuotesEnabled = currentTypography.isFrenchQuotesEnabled
        context.coordinator.isTypographicApostropheEnabled = currentTypography.isTypographicApostropheEnabled
        context.coordinator.isSmartEllipsisEnabled = currentTypography.isSmartEllipsisEnabled
        context.coordinator.isSmartEmDashEnabled = currentTypography.isSmartEmDashEnabled

        let typographyChanged = context.coordinator.highlighter.updateTypography(currentTypography)
        let textChanged = textView.string != text

        guard typographyChanged || textChanged else { return }

        context.coordinator.isUpdatingFromSwiftUI = true
        defer { context.coordinator.isUpdatingFromSwiftUI = false }

        if typographyChanged {
            if let storage = textView.textStorage {
                context.coordinator.highlighter.highlight(
                    storage,
                    selectedRange: textView.selectedRange(),
                    editorColumnWidth: currentTypography.maxColumnWidth
                )
            }
            applyTypography(currentTypography, to: textView, in: nsView)
            scheduleWindowAppearanceUpdate(currentTypography, for: textView)
        }

        if textChanged {
            let currentSelection = textView.selectedRange()
            textView.string = text

            let nsLen = (textView.string as NSString).length
            let safeLocation = fileChanged ? 0 : min(currentSelection.location, nsLen)
            let safeRange = NSRange(location: safeLocation, length: 0)
            textView.setSelectedRange(safeRange)

            if let storage = textView.textStorage {
                let visibleCap = NSRange(location: 0, length: min(nsLen, 6_000))
                context.coordinator.highlighter.highlight(
                    storage,
                    selectedRange: safeRange,
                    editedRange: visibleCap,
                    editorColumnWidth: currentTypography.maxColumnWidth
                )
            }

            if fileChanged {
                textView.scrollRangeToVisible(safeRange)
            }
            textView.centerCurrentLineIfNeeded(animated: false)
            textView.needsDisplay = true
        }

        DispatchQueue.main.async { [weak textView] in
            guard let textView else { return }
            context.coordinator.updateTitlebarGlass(for: textView)
            context.coordinator.updateSelectionOverlay(for: textView)
        }
    }

    class Coordinator: NSObject, NSTextViewDelegate {
        var parent: ValentineEditorRepresentable
        let highlighter: MarkdownHighlighter
        let selectionOverlay: ValentineSelectionOverlayState
        weak var activeTextView: NSTextView?
        var fileURL: URL?
        var isFrenchQuotesEnabled: Bool
        var isTypographicApostropheEnabled: Bool
        var isSmartEllipsisEnabled: Bool
        var isSmartEmDashEnabled: Bool
        var isUpdatingFromSwiftUI = false

        private var selectionNotificationWorkItem: DispatchWorkItem?
        private var resignObserver: NSObjectProtocol?
        private var navigationObserver: NSObjectProtocol?
        private var boundsObserver: NSObjectProtocol?
        private var isApplyingTypographicSubstitution = false

        init(
            _ parent: ValentineEditorRepresentable,
            typography: ValentineTypographySnapshot,
            fileURL: URL?,
            selectionOverlay: ValentineSelectionOverlayState
        ) {
            self.parent = parent
            self.highlighter = MarkdownHighlighter(typography: typography)
            self.fileURL = fileURL
            self.selectionOverlay = selectionOverlay
            self.isFrenchQuotesEnabled = typography.isFrenchQuotesEnabled
            self.isTypographicApostropheEnabled = typography.isTypographicApostropheEnabled
            self.isSmartEllipsisEnabled = typography.isSmartEllipsisEnabled
            self.isSmartEmDashEnabled = typography.isSmartEmDashEnabled
            super.init()

            resignObserver = NotificationCenter.default.addObserver(
                forName: NSApplication.willResignActiveNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.selectionOverlay.hide()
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
                self.selectionOverlay.hide()

                if let storage = textView.textStorage {
                    let highlightStart = max(0, safeLocation - 1_500)
                    let highlightEnd = min(storage.length, safeLocation + 1_500)
                    self.highlighter.highlight(
                        storage,
                        selectedRange: caretRange,
                        editedRange: NSRange(location: highlightStart, length: highlightEnd - highlightStart),
                        editorColumnWidth: self.currentColumnWidth(for: textView)
                    )
                }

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

                self.updateTitlebarGlass(for: textView)
                textView.needsDisplay = true
            }
        }

        deinit {
            selectionNotificationWorkItem?.cancel()
            if let resignObserver {
                NotificationCenter.default.removeObserver(resignObserver)
            }
            if let navigationObserver {
                NotificationCenter.default.removeObserver(navigationObserver)
            }
            if let boundsObserver {
                NotificationCenter.default.removeObserver(boundsObserver)
            }
        }

        func attach(textView: NSTextView) {
            activeTextView = textView
            selectionOverlay.textView = textView
            observeScrollBoundsIfNeeded(for: textView)
            updateTitlebarGlass(for: textView)
        }

        private func observeScrollBoundsIfNeeded(for textView: NSTextView) {
            guard boundsObserver == nil, let clipView = textView.enclosingScrollView?.contentView else { return }
            clipView.postsBoundsChangedNotifications = true
            boundsObserver = NotificationCenter.default.addObserver(
                forName: NSView.boundsDidChangeNotification,
                object: clipView,
                queue: .main
            ) { [weak self, weak textView] _ in
                guard let self, let textView else { return }
                self.updateTitlebarGlass(for: textView)
                self.updateSelectionOverlay(for: textView)
                self.highlightVisibleRange(in: textView)
            }
        }

        private func highlightVisibleRange(in textView: NSTextView) {
            guard let layoutManager = textView.layoutManager,
                  let textContainer = textView.textContainer,
                  let storage = textView.textStorage,
                  storage.length > 6_000 else { return }

            let visibleRect = textView.visibleRect
            let glyphRange = layoutManager.glyphRange(forBoundingRectWithoutAdditionalLayout: visibleRect, in: textContainer)
            let charRange = layoutManager.characterRange(forGlyphRange: glyphRange, actualGlyphRange: nil)
            guard charRange.length > 0 else { return }

            let paddedStart = max(0, charRange.location - 500)
            let paddedEnd = min(storage.length, NSMaxRange(charRange) + 500)
            let paddedRange = NSRange(location: paddedStart, length: paddedEnd - paddedStart)

            highlighter.highlight(
                storage,
                selectedRange: textView.selectedRange(),
                editedRange: paddedRange,
                editorColumnWidth: currentColumnWidth(for: textView)
            )
        }

        func updateTitlebarGlass(for textView: NSTextView) {
            guard let clipView = textView.enclosingScrollView?.contentView else { return }
            let topInset = clipView.contentInsets.top
            guard topInset > 0 else { return }

            let firstLineTopY = textView.textContainerOrigin.y - clipView.bounds.origin.y
            let overlap = topInset - firstLineTopY
            let linear = min(1.0, max(0.0, Double(overlap) / 140.0))
            let targetOpacity = linear * linear * (3.0 - 2.0 * linear)

            if abs(selectionOverlay.titlebarHeight - topInset) > 0.5 {
                selectionOverlay.titlebarHeight = topInset
            }
            if abs(selectionOverlay.titlebarGlassOpacity - targetOpacity) > 0.002 || (targetOpacity == 0 && selectionOverlay.titlebarGlassOpacity != 0) {
                selectionOverlay.titlebarGlassOpacity = targetOpacity
            }
        }

        func updateSelectionOverlay(for textView: NSTextView) {
            let selection = textView.selectedRange()
            guard selection.length > 0,
                  let scrollView = textView.enclosingScrollView,
                  let layoutManager = textView.layoutManager,
                  let textContainer = textView.textContainer,
                  let storage = textView.textStorage,
                  NSMaxRange(selection) <= storage.length else {
                selectionOverlay.hide()
                return
            }

            let nsText = storage.string as NSString
            let selectedSubstring = nsText.substring(with: selection)
            if selectedSubstring.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                selectionOverlay.hide()
                return
            }

            if isLocationInsideCode(selection.location, in: storage.string, nsText: nsText) {
                selectionOverlay.hide()
                return
            }

            let boundingInTextView: NSRect
            if let tableSelectionRect = TableRenderer.visualSelectionRect(for: selection, in: textView) {
                boundingInTextView = tableSelectionRect
            } else {
                layoutManager.ensureLayout(forCharacterRange: selection)
                let glyphRange = layoutManager.glyphRange(forCharacterRange: selection, actualCharacterRange: nil)
                guard glyphRange.length > 0 else {
                    selectionOverlay.hide()
                    return
                }

                var boundingInContainer = layoutManager.boundingRect(forGlyphRange: glyphRange, in: textContainer)
                let origin = textView.textContainerOrigin
                boundingInContainer.origin.x += origin.x
                boundingInContainer.origin.y += origin.y
                boundingInTextView = boundingInContainer
            }

            let rectInScrollView = scrollView.convert(boundingInTextView, from: textView)
            let clipView = scrollView.contentView
            let topInset = clipView.contentInsets.top
            let visibleBounds = NSRect(
                x: 0,
                y: topInset,
                width: scrollView.bounds.width,
                height: max(0, scrollView.bounds.height - topInset - clipView.contentInsets.bottom)
            )

            guard rectInScrollView.intersects(visibleBounds) else {
                selectionOverlay.hide()
                return
            }

            let placeBelow = (rectInScrollView.minY - topInset) < 52
            let anchorY = placeBelow ? rectInScrollView.maxY : rectInScrollView.minY
            let anchorPoint = CGPoint(x: round(rectInScrollView.midX), y: round(anchorY))
            let formats = ValentineSelectionFormats.detect(in: nsText, range: selection)

            selectionOverlay.textView = textView
            selectionOverlay.placeBelowSelection = placeBelow
            selectionOverlay.anchorPoint = anchorPoint
            if selectionOverlay.activeFormats != formats {
                selectionOverlay.activeFormats = formats
            }
            if !selectionOverlay.isVisible {
                selectionOverlay.isVisible = true
            }
        }

        func updateFileURL(_ newURL: URL?) {
            let previousURL = fileURL
            fileURL = newURL
            if previousURL?.standardizedFileURL != newURL?.standardizedFileURL {
                setModified(false)
            }
        }

        private func setModified(_ value: Bool) {
            guard parent.isModified != value else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.parent.isModified != value else { return }
                self.parent.isModified = value
            }
        }

        private func currentColumnWidth(for textView: NSTextView) -> CGFloat {
            (textView as? ValentineTextView)?.maxColumnWidth ?? TableRenderer.defaultEditorColumnWidth
        }

        // MARK: - Substitutions typographiques

        func textView(_ textView: NSTextView, shouldChangeTextIn affectedCharRange: NSRange, replacementString: String?) -> Bool {
            guard !isApplyingTypographicSubstitution,
                  let replacementString,
                  let textStorage = textView.textStorage else {
                return true
            }

            if isSmartEllipsisEnabled, replacementString == ".", affectedCharRange.location >= 2 {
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

            if isSmartEmDashEnabled, replacementString == " ", affectedCharRange.location >= 2 {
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

            if isTypographicApostropheEnabled && replacementString == "'" {
                let fullText = textStorage.string
                let nsText = fullText as NSString

                if isLocationInsideCode(affectedCharRange.location, in: fullText, nsText: nsText) {
                    return true
                }

                applyTypographicReplacement("’", to: affectedCharRange, in: textView, textStorage: textStorage)
                return false
            }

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
                            if affectedCharRange.location >= 2 && nsText.character(at: affectedCharRange.location - 2) == 171 {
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
                if ch == 171 {
                    openCount += 1
                } else if ch == 187 {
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

        // MARK: - Cycle d'édition

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            parent.text = textView.string
            setModified(true)

            let selection = textView.selectedRange()
            if let storage = textView.textStorage {
                let edited = storage.editedRange.location != NSNotFound ? storage.editedRange : selection
                highlighter.highlight(
                    storage,
                    selectedRange: selection,
                    editedRange: edited,
                    editorColumnWidth: currentColumnWidth(for: textView)
                )
            }
            if let valentineTextView = textView as? ValentineTextView {
                valentineTextView.updateNativeInsertionIndicatorVisibility()
                valentineTextView.centerCurrentLineIfNeeded(animated: false)
            }
            updateTitlebarGlass(for: textView)
            updateSelectionOverlay(for: textView)
            textView.needsDisplay = true

            postSelectionChangeThrottled(location: selection.location)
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

        func textViewDidChangeSelection(_ notification: Notification) {
            guard !isUpdatingFromSwiftUI,
                  let textView = notification.object as? NSTextView,
                  let storage = textView.textStorage else { return }

            let selection = textView.selectedRange()
            highlighter.highlight(
                storage,
                selectedRange: selection,
                editedRange: selection,
                editorColumnWidth: currentColumnWidth(for: textView)
            )

            if let valentineTextView = textView as? ValentineTextView {
                valentineTextView.updateNativeInsertionIndicatorVisibility()
                valentineTextView.centerCurrentLineIfNeeded(animated: false)
            }
            updateTitlebarGlass(for: textView)
            updateSelectionOverlay(for: textView)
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
