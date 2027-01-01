import AppKit
import Quartz

final class ValentineLockableClipView: NSClipView {
    var lockedOriginY: CGFloat?

    override func constrainBoundsRect(_ proposedBounds: NSRect) -> NSRect {
        var constrained = super.constrainBoundsRect(proposedBounds)
        if let lockedOriginY {
            constrained.origin.y = lockedOriginY
        }
        return constrained
    }
}

final class ValentineTextView: NSTextView, QLPreviewPanelDataSource, QLPreviewPanelDelegate {
    var activeDocumentURL: URL? {
        didSet {
            guard oldValue != activeDocumentURL else { return }
            hoveredImagePath = nil
            activeResizeSession = nil
            hoveredTableCellContext = nil
            hoveredCodeBlockRange = nil
            copiedCodeBlockRange = nil
            copiedCodeBlockResetWorkItem?.cancel()
            copiedCodeBlockResetWorkItem = nil
            if let lockableClip = enclosingScrollView?.contentView as? ValentineLockableClipView {
                lockableClip.lockedOriginY = nil
            }
            updateImageResizeHandles()
            updateTableCellHandle()
            updateCodeBlockToolTips()
            needsDisplay = true
        }
    }
    
    var onRequestImageLayoutRefresh: ((NSRange) -> Void)?
    var onToggleHeadingFold: ((NSPoint) -> Bool)?
    
    var maxColumnWidth: CGFloat = ValentineTypographySnapshot.default.maxColumnWidth {
        didSet {
            if abs(oldValue - maxColumnWidth) > 0.5 {
                updateCenteredColumnInset()
                updateImageResizeHandles()
                updateTableCellHandle()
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

    var isRawModeEnabled: Bool = false {
        didSet {
            guard oldValue != isRawModeEnabled else { return }
            if isRawModeEnabled {
                hoveredImagePath = nil
                hoveredTableCellContext = nil
                hoveredCodeBlockRange = nil
                copiedCodeBlockRange = nil
                copiedCodeBlockResetWorkItem?.cancel()
                copiedCodeBlockResetWorkItem = nil
                tableCellHandleView.isHidden = true
                imageResizeHandles.values.forEach { $0.isHidden = true }
            }
            updateImageResizeHandles()
            updateTableCellHandle()
            updateNativeInsertionIndicatorVisibility()
            updateCodeBlockToolTips()
            needsDisplay = true
        }
    }
    
    private let minimumHorizontalInset: CGFloat = 52
    private let defaultVerticalInset: CGFloat = 28
    private var columnOriginX: CGFloat = 52
    private var cachedDefaultSelectedTextAttributes: [NSAttributedString.Key: Any]?
    var quickLookImageURL: URL?
    
    // Curseur tiret bas (_) clignotant façon DOS
    private var cursorBlinkTimer: Timer?
    private var isUnderlineCursorVisible: Bool = true
    private var lastUnderlineCursorRect: NSRect?
    
    // Icône discrète de copie en marge des blocs de code
    private var hoveredCodeBlockRange: NSRange?
    private var copiedCodeBlockRange: NSRange?
    private var copiedCodeBlockResetWorkItem: DispatchWorkItem?
    
    // Pulsation douce d'une tâche déplacée après tri automatique
    private var pulsedTaskRange: NSRange?
    private var pulsedTaskStartTime: CFTimeInterval = 0
    private var pulsedTaskTimer: Timer?
    private let pulsedTaskDuration: CFTimeInterval = 0.75
    
    func flashMovedTaskGroup(at range: NSRange) {
        pulsedTaskTimer?.invalidate()
        pulsedTaskRange = range
        pulsedTaskStartTime = CACurrentMediaTime()
        needsDisplay = true
        
        let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] t in
            guard let self else {
                t.invalidate()
                return
            }
            let elapsed = CACurrentMediaTime() - self.pulsedTaskStartTime
            if elapsed >= self.pulsedTaskDuration {
                t.invalidate()
                self.pulsedTaskTimer = nil
                self.pulsedTaskRange = nil
            }
            self.needsDisplay = true
        }
        RunLoop.main.add(timer, forMode: .common)
        pulsedTaskTimer = timer
    }
    
    // Surlignage des occurrences de recherche
    private var searchHighlightRanges: [NSRange] = []
    private var activeSearchHighlightRange: NSRange?
    
    func updateSearchHighlights(ranges: [NSRange], activeRange: NSRange?) {
        searchHighlightRanges = ranges
        activeSearchHighlightRange = activeRange
        needsDisplay = true
    }
    
    // Poignée contextuelle de cellule active/survolée dans les tableaux
    private var hoveredTableCellContext: ActiveTableCellContext?
    private var tableMouseDragAnchorLocation: Int?
    private var tableMouseDragFocusLocation: Int?
    private var tableMouseDragLastWindowPoint: NSPoint?
    private var tableMouseDragAutoScrollTimer: Timer?
    
    private lazy var tableCellHandleView: ValentineTableCellHandleView = {
        let view = ValentineTableCellHandleView(
            frame: NSRect(
                x: 0,
                y: 0,
                width: ValentineTableCellHandleView.handleSize,
                height: ValentineTableCellHandleView.handleSize
            )
        )
        view.onWillOpenMenu = { [weak self] context in
            guard let self else { return }
            self.window?.makeFirstResponder(self)
            self.setSelectedRange(NSRange(location: context.insertionLocation, length: 0))
            self.updateNativeInsertionIndicatorVisibility()
            self.needsDisplay = true
        }
        view.onRequestMutation = { [weak self] mutation in
            self?.performTableMutation(mutation)
        }
        view.onCopyMarkdown = { [weak self] context in
            self?.copyTableAsMarkdown(at: context.insertionLocation)
        }
        view.onExportMarkdown = { [weak self] context in
            self?.exportTableAsMarkdownFile(at: context.insertionLocation)
        }
        return view
    }()
    
    // Gestion des poignées Liquid Glass de redimensionnement d'image
    private var imageResizeHandles: [String: ValentineImageResizeHandleView] = [:]
    private var hoveredImagePath: String?
    private var hoverTrackingArea: NSTrackingArea?
    private var activeResizeSession: ActiveImageResizeSession?
    
    private struct ActiveImageResizeSession {
        let baseRendered: ValentineRenderedImage
        let startWindowPoint: NSPoint
        let startSize: CGSize
        let aspectRatio: CGFloat
        let maxAllowedWidth: CGFloat
        var currentSize: CGSize
        let initialBottomContentInset: CGFloat
        let initialImageTopY: CGFloat
        let initialScrollOriginY: CGFloat
    }
    
    override init(frame frameRect: NSRect, textContainer container: NSTextContainer?) {
        super.init(frame: frameRect, textContainer: container)
        configureImageDragAndDrop()
        configureTextBehavior()
    }
    
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        configureImageDragAndDrop()
        configureTextBehavior()
    }
    
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configureImageDragAndDrop()
        configureTextBehavior()
    }
    
    deinit {
        cursorBlinkTimer?.invalidate()
        pulsedTaskTimer?.invalidate()
        tableMouseDragAutoScrollTimer?.invalidate()
        copiedCodeBlockResetWorkItem?.cancel()
    }
    
    private func configureImageDragAndDrop() {
        insertionPointColor = ValentinePalette.olivettiRedNS
        registerForDraggedTypes([
            .fileURL,
            .png,
            .tiff
        ])
    }
    
    private func configureTextBehavior() {
        // Évite que macOS transforme " en guillemets courbes ou --- en tiret cadratin
        // (conflits directs avec handleSmartPairTyping et la syntaxe Markdown)
        isAutomaticQuoteSubstitutionEnabled = false
        isAutomaticDashSubstitutionEnabled = false

        // Désactive les remplacements automatiques (ex. ... -> … ou raccourcis texte système)
        isAutomaticTextReplacementEnabled = false

        // Désactive la détection automatique de liens/données (gérée par le highlighter Markdown)
        isAutomaticDataDetectionEnabled = false
        isAutomaticLinkDetectionEnabled = false

        // Désactive la correction orthographique automatique à la volée
        // (le soulignement rouge et les suggestions du menu contextuel restent disponibles)
        isAutomaticSpellingCorrectionEnabled = false
    }
    
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let scrollView = enclosingScrollView,
              !(scrollView.contentView is ValentineLockableClipView) else {
            updateNativeInsertionIndicatorVisibility()
            resetUnderlineCursorBlink()
            return
        }
        let previousClipView = scrollView.contentView
        let lockableClip = ValentineLockableClipView(frame: previousClipView.frame)
        lockableClip.drawsBackground = previousClipView.drawsBackground
        lockableClip.backgroundColor = previousClipView.backgroundColor
        lockableClip.automaticallyAdjustsContentInsets = previousClipView.automaticallyAdjustsContentInsets
        lockableClip.contentInsets = previousClipView.contentInsets
        scrollView.contentView = lockableClip
        scrollView.documentView = self
        updateNativeInsertionIndicatorVisibility()
        resetUnderlineCursorBlink()
    }
    
    override var textContainerOrigin: NSPoint {
        NSPoint(x: columnOriginX, y: textContainerInset.height)
    }
    
    override func resetCursorRects() {
        super.resetCursorRects()
        for handleView in imageResizeHandles.values where !handleView.isHidden {
            addCursorRect(handleView.frame, cursor: ValentineImageResizeHandleView.grabHoverCursor)
        }
        if tableCellHandleView.superview != nil && !tableCellHandleView.isHidden {
            addCursorRect(tableCellHandleView.frame, cursor: .arrow)
        }
    }
    
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverTrackingArea {
            removeTrackingArea(hoverTrackingArea)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .mouseMoved, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        hoverTrackingArea = area
    }
    
    override func mouseMoved(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let hit = ImageRenderer.renderedImage(at: point, in: self)
        let newHoveredPath = hit?.rawPath
        if newHoveredPath != hoveredImagePath {
            hoveredImagePath = newHoveredPath
            updateImageResizeHandles()
        }
        
        let newHoveredCodeBlock = codeBlockRange(at: point)
        if newHoveredCodeBlock != hoveredCodeBlockRange {
            hoveredCodeBlockRange = newHoveredCodeBlock
            needsDisplay = true
        }
        if let blockRange = newHoveredCodeBlock,
           let iconRect = codeBlockCopyIconRect(for: blockRange),
           iconRect.insetBy(dx: -4, dy: -4).contains(point) {
            NSCursor.pointingHand.set()
            return
        }
        
        if let hoveredHeading = HeadingRenderer.headingBadge(at: point, in: self),
           hoveredHeading.hasFoldableContent {
            NSCursor.pointingHand.set()
            return
        }
        
        if TaskListRenderer.taskItemForCheckboxClick(at: point, in: self) != nil {
            NSCursor.pointingHand.set()
            return
        }
        
        if linkHit(at: point) != nil {
            NSCursor.pointingHand.set()
            return
        }
        
        if TableRenderer.linkURL(at: point, in: self) != nil {
            NSCursor.pointingHand.set()
            return
        }
        
        let isOverHandle = tableCellHandleView.superview != nil
            && !tableCellHandleView.isHidden
            && tableCellHandleView.frame.contains(point)
        
        if !isOverHandle {
            let newHoveredCell = TableRenderer.cellContext(at: point, in: self)
            if newHoveredCell != hoveredTableCellContext {
                hoveredTableCellContext = newHoveredCell
                updateTableCellHandle()
            }
        }
        
        if imageResizeHandles.values.contains(where: { !$0.isHidden && $0.frame.contains(point) }) {
            ValentineImageResizeHandleView.grabHoverCursor.set()
            return
        }
        
        if isOverHandle {
            NSCursor.arrow.set()
            return
        }
        
        super.mouseMoved(with: event)
    }
    
    override func mouseExited(with event: NSEvent) {
        if hoveredImagePath != nil && activeResizeSession == nil {
            hoveredImagePath = nil
            updateImageResizeHandles()
        }
        if hoveredCodeBlockRange != nil {
            hoveredCodeBlockRange = nil
            needsDisplay = true
        }
        if hoveredTableCellContext != nil && !tableCellHandleView.isMenuOpen {
            hoveredTableCellContext = nil
            updateTableCellHandle()
        }
        super.mouseExited(with: event)
    }
    
    override func layout() {
        updateCenteredColumnInset()
        super.layout()
        updateNativeInsertionIndicatorVisibility()
        updateImageResizeHandles()
        updateTableCellHandle()
        updateCodeBlockToolTips()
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
        
        if let container = textContainer, abs(container.size.width - targetColumnWidth) > 0.5 {
            container.size = NSSize(width: targetColumnWidth, height: CGFloat.greatestFiniteMagnitude)
        }
        
        if abs(columnOriginX - targetOriginX) > 0.5 {
            columnOriginX = targetOriginX
            needsDisplay = true
        }
        
        if abs(textContainerInset.height - targetInsetY) > 1.0, activeResizeSession == nil {
            textContainerInset = NSSize(width: 0, height: targetInsetY)
        }
    }
    
    // MARK: - Curseur tiret bas (_) clignotant
    
    private func startUnderlineCursorBlink() {
        cursorBlinkTimer?.invalidate()
        isUnderlineCursorVisible = true
        invalidateCurrentCursorRect()
        
        let timer = Timer(timeInterval: 0.265, repeats: true) { [weak self] _ in
            guard let self else { return }
            guard self.window?.firstResponder === self,
                  self.selectedRange().length == 0 else {
                self.isUnderlineCursorVisible = false
                self.invalidateCurrentCursorRect()
                return
            }
            self.isUnderlineCursorVisible.toggle()
            self.invalidateCurrentCursorRect()
        }
        RunLoop.main.add(timer, forMode: .common)
        cursorBlinkTimer = timer
    }
    
    private func stopUnderlineCursorBlink() {
        cursorBlinkTimer?.invalidate()
        cursorBlinkTimer = nil
        isUnderlineCursorVisible = false
        invalidateCurrentCursorRect()
    }
    
    private func resetUnderlineCursorBlink() {
        if window?.firstResponder === self, selectedRange().length == 0 {
            startUnderlineCursorBlink()
        } else {
            stopUnderlineCursorBlink()
        }
    }
    
    private func invalidateCurrentCursorRect() {
        if let previous = lastUnderlineCursorRect {
            setNeedsDisplay(previous.insetBy(dx: -4, dy: -4))
        }
        if let current = computeUnderlineCursorRect() {
            setNeedsDisplay(current.insetBy(dx: -4, dy: -4))
        }
    }
    
    private func computeUnderlineCursorRect() -> NSRect? {
        guard selectedRange().length == 0,
              let layoutManager = layoutManager,
              let textContainer = textContainer,
              let storage = textStorage else {
            return nil
        }

        let loc = selectedRange().location
        // Ne pas dessiner le curseur tiret bas (_) quand le curseur est dans un tableau
        // (TableRenderer gère déjà son propre curseur de cellule)
        if TableRenderer.isLocationInsideTable(loc, in: self) {
            return nil
        }

        let origin = textContainerOrigin

            let charAttrs: [NSAttributedString.Key: Any]? = (storage.length > 0 && loc < storage.length)
                ? storage.attributes(at: loc, effectiveRange: nil)
                : nil

            let rawFont = (charAttrs?[.font] as? NSFont)
                ?? (typingAttributes[.font] as? NSFont)
                ?? .monospacedSystemFont(ofSize: 14, weight: .regular)

            let probeIndex = storage.length > 0 ? min(max(0, loc > 0 ? loc - 1 : 0), storage.length - 1) : 0
            let headingAttr = storage.length > 0
                ? (storage.attribute(.valentineHeading, at: probeIndex, effectiveRange: nil) as? ValentineRenderedHeading)
                : nil

            let snapshot = ValentineTypographySettings.shared.snapshot
            let font: NSFont
            if rawFont.pointSize < 1.0 {
                if let headingAttr {
                    font = HeadingRenderer.headingFont(for: headingAttr.level, snapshot: snapshot)
                } else {
                    font = snapshot.bodyFont(size: snapshot.fontSize, weight: .regular)
                }
            } else {
                font = rawFont
            }

            let textBaselineOffset = (charAttrs?[.baselineOffset] as? CGFloat)
                ?? (typingAttributes[.baselineOffset] as? CGFloat)
                ?? 0

            func lineBaselineY(forFragment fragRect: NSRect, glyphBaselineY: CGFloat?) -> CGFloat {
                if let glyphBaselineY {
                    return fragRect.minY + glyphBaselineY + origin.y
                }
                let lineHeight = ceil(font.ascender - font.descender + font.leading)
                return fragRect.maxY + origin.y - max(0, lineHeight + font.descender)
            }

            let lineX: CGFloat
            let baselineY: CGFloat
            let charWidth: CGFloat

            if storage.length == 0 {
                let lineRect = layoutManager.extraLineFragmentRect
                baselineY = lineBaselineY(forFragment: lineRect, glyphBaselineY: nil) - textBaselineOffset
                lineX = lineRect.minX + origin.x
                charWidth = max(8, ("0" as NSString).size(withAttributes: [.font: font]).width)
            } else if loc >= storage.length {
                let nsText = storage.string as NSString
                let endsWithNewline = nsText.character(at: storage.length - 1) == 10 || nsText.character(at: storage.length - 1) == 13
                let extra = layoutManager.extraLineFragmentRect

                if endsWithNewline && extra.height > 0 {
                    baselineY = lineBaselineY(forFragment: extra, glyphBaselineY: nil) - textBaselineOffset
                    lineX = extra.minX + origin.x
                } else {
                    let lastGlyphIndex = max(0, layoutManager.numberOfGlyphs - 1)
                    let lastFrag = layoutManager.lineFragmentRect(forGlyphAt: lastGlyphIndex, effectiveRange: nil)
                    let lastGlyphLoc = layoutManager.location(forGlyphAt: lastGlyphIndex)
                    let lastAdvance = layoutManager.boundingRect(
                        forGlyphRange: NSRange(location: lastGlyphIndex, length: 1),
                        in: textContainer
                    ).maxX

                    if headingAttr != nil, rawFont.pointSize < 1.0 {
                        let headingHeight = ceil(font.ascender - font.descender + font.leading)
                        baselineY = lastFrag.minY + origin.y + headingHeight + font.descender
                    } else {
                        baselineY = lineBaselineY(forFragment: lastFrag, glyphBaselineY: lastGlyphLoc.y)
                    }
                    lineX = lastAdvance + origin.x
                }
                charWidth = max(8, ("0" as NSString).size(withAttributes: [.font: font]).width)
            } else {
                let glyphIndex = layoutManager.glyphIndexForCharacter(at: loc)
                let fragRect = layoutManager.lineFragmentRect(forGlyphAt: glyphIndex, effectiveRange: nil)
                let glyphLoc = layoutManager.location(forGlyphAt: glyphIndex)
                let nsText = storage.string as NSString
                let char = nsText.substring(with: NSRange(location: loc, length: 1))

                if headingAttr != nil, rawFont.pointSize < 1.0 {
                    let headingHeight = ceil(font.ascender - font.descender + font.leading)
                    baselineY = fragRect.minY + origin.y + headingHeight + font.descender
                } else if char == "\n" || char == "\r", loc > 0 {
                    let prevGlyphIndex = layoutManager.glyphIndexForCharacter(at: loc - 1)
                    let prevFrag = layoutManager.lineFragmentRect(forGlyphAt: prevGlyphIndex, effectiveRange: nil)
                    if abs(prevFrag.minY - fragRect.minY) < 0.5 {
                        let prevGlyphLoc = layoutManager.location(forGlyphAt: prevGlyphIndex)
                        baselineY = lineBaselineY(forFragment: prevFrag, glyphBaselineY: prevGlyphLoc.y)
                    } else {
                        baselineY = lineBaselineY(forFragment: fragRect, glyphBaselineY: glyphLoc.y)
                    }
                } else {
                    baselineY = lineBaselineY(forFragment: fragRect, glyphBaselineY: glyphLoc.y)
                }

                lineX = fragRect.minX + glyphLoc.x + origin.x

                if char == "\n" || char == "\t" {
                    charWidth = max(8, ("0" as NSString).size(withAttributes: [.font: font]).width)
                } else {
                    charWidth = max(7, (char as NSString).size(withAttributes: [.font: font]).width)
                }
            }

            let thickness: CGFloat = min(3.0, max(2.0, round(font.pointSize * 0.08 * 2.0) / 2.0))
            let gapBelowBaseline: CGFloat = 2.0
            let x = floor(lineX)
            let y = round(baselineY + gapBelowBaseline)

            return NSRect(x: x, y: y, width: ceil(charWidth), height: thickness)
        }

    override func becomeFirstResponder() -> Bool {
        let result = super.becomeFirstResponder()
        if result {
            updateNativeInsertionIndicatorVisibility()
            resetUnderlineCursorBlink()
        }
        return result
    }
    
    override func resignFirstResponder() -> Bool {
        let result = super.resignFirstResponder()
        if result {
            stopUnderlineCursorBlink()
        }
        return result
    }
    
    // MARK: - Poignée contextuelle de cellule de tableau
    
    func updateTableCellHandle() {
        guard !isRawModeEnabled else {
            if !tableCellHandleView.isHidden {
                tableCellHandleView.isHidden = true
                window?.invalidateCursorRects(for: self)
            }
            return
        }
        let activeContext = (window?.firstResponder === self) ? TableRenderer.activeCellContext(in: self) : nil
        guard let context = hoveredTableCellContext ?? activeContext else {
            if !tableCellHandleView.isHidden {
                tableCellHandleView.isHidden = true
                window?.invalidateCursorRects(for: self)
            }
            return
        }
        
        if tableCellHandleView.superview == nil {
            addSubview(tableCellHandleView)
        }
        
        tableCellHandleView.cellContext = context
        
        let handleSize = ValentineTableCellHandleView.handleSize
        let rightMargin: CGFloat = 5
        let targetX = round(max(context.cellRect.minX + 3, context.cellRect.maxX - handleSize - rightMargin))
        let targetY = round(context.cellRect.midY - (handleSize / 2))
        let targetFrame = NSRect(x: targetX, y: targetY, width: handleSize, height: handleSize)
        
        let wasHidden = tableCellHandleView.isHidden
        let frameChanged = tableCellHandleView.frame != targetFrame
        if frameChanged {
            tableCellHandleView.frame = targetFrame
        }
        tableCellHandleView.updateAppearance()
        tableCellHandleView.isHidden = false
        
        if wasHidden || frameChanged {
            window?.invalidateCursorRects(for: self)
        }
    }
    
    private func performTableMutation(_ mutation: TableStructureMutation) {
        window?.makeFirstResponder(self)
        if TableRenderer.applyMutation(mutation, in: self) {
            hoveredTableCellContext = nil
            updateNativeInsertionIndicatorVisibility()
            updateTableCellHandle()
            centerCurrentLineIfNeeded(animated: false)
            needsDisplay = true
        }
    }
    
    private func copyTableAsMarkdown(at location: Int) {
        guard let markdown = TableRenderer.markdownString(forTableAt: location, in: self) else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(markdown, forType: .string)
    }
    
    private func exportTableAsMarkdownFile(at location: Int) {
        guard let markdown = TableRenderer.markdownString(forTableAt: location, in: self) else { return }
        
        let panel = NSSavePanel()
        panel.title = "Exporter le tableau en Markdown"
        panel.prompt = "Exporter"
        panel.canCreateDirectories = true
        panel.allowedContentTypes = [.init(filenameExtension: "md") ?? .plainText]
        
        let baseName = activeDocumentURL?.deletingPathExtension().lastPathComponent ?? "Tableau"
        panel.nameFieldStringValue = "\(baseName) - tableau.md"
        
        let writeFile: (URL) -> Void = { destinationURL in
            try? (markdown + "\n").write(to: destinationURL, atomically: true, encoding: .utf8)
        }
        
        if let window {
            panel.beginSheetModal(for: window) { response in
                if response == .OK, let url = panel.url {
                    writeFile(url)
                }
            }
        } else if panel.runModal() == .OK, let url = panel.url {
            writeFile(url)
        }
    }
    
    // MARK: - Navigation rapide des titres

        func extractQuickHeadings() -> [QuickHeadingItem] {
            guard let storage = textStorage, storage.length > 0 else { return [] }
            let nsText = storage.string as NSString
            let scanned = HeadingRenderer.scanHeadings(in: nsText)

            return scanned.enumerated().map { index, heading in
                let rawLine = nsText.substring(with: heading.lineRange)
                let title = rawLine
                    .replacingOccurrences(of: #"^#{1,6}[ \t]+"#, with: "", options: .regularExpression)
                    .trimmingCharacters(in: .whitespacesAndNewlines)

                return QuickHeadingItem(
                    id: index,
                    level: heading.level,
                    title: title.isEmpty ? "Titre sans nom" : title,
                    lineRange: heading.lineRange
                )
            }
        }

        func jumpToHeading(_ item: QuickHeadingItem) {
            guard let storage = textStorage else { return }
            let safeLoc = min(max(0, item.lineRange.location), storage.length)
            let targetRange = NSRange(location: safeLoc, length: 0)

            // Déplie automatiquement les sections parentes si le titre est masqué
            _ = HeadingRenderer.unfoldSectionsContaining(targetRange, in: self)

            window?.makeFirstResponder(self)
            setSelectedRange(targetRange)
            scrollRangeToVisible(item.lineRange)
            centerCurrentLineIfNeeded(animated: true)
            needsDisplay = true
        }
    
    // MARK: - Poignées Liquid Glass de redimensionnement
    
    func updateImageResizeHandles() {
        guard !isRawModeEnabled else {
            for handleView in imageResizeHandles.values where !handleView.isHidden {
                handleView.isHidden = true
            }
            return
        }
        let layouts = ImageRenderer.visibleImageLayouts(in: self)
        let selection = selectedRange()
        var activeKeys = Set<String>()
        var cursorRectsNeedUpdate = false
        let halfHandle = ImageRenderer.handleSize / 2
        
        for layout in layouts {
            let key = layout.rendered.rawPath
            activeKeys.insert(key)
            
            let handleView: ValentineImageResizeHandleView
            if let existing = imageResizeHandles[key] {
                handleView = existing
            } else {
                let created = ValentineImageResizeHandleView(frame: .zero)
                created.onDragBegan = { [weak self] rendered, windowPoint in
                    self?.beginImageResize(for: rendered, at: windowPoint)
                }
                created.onDragChanged = { [weak self] windowPoint in
                    self?.updateImageResize(at: windowPoint)
                }
                created.onDragEnded = { [weak self] in
                    self?.endImageResize()
                }
                created.onDoubleClickReset = { [weak self] rendered in
                    self?.resetImageSize(for: rendered)
                }
                addSubview(created)
                imageResizeHandles[key] = created
                handleView = created
                cursorRectsNeedUpdate = true
            }
            
            let isResizingThis = activeResizeSession?.baseRendered.rawPath == key
            if !isResizingThis {
                handleView.renderedImage = layout.rendered
            }
            handleView.updateAppearance()
            
            let effectiveHandleRect: NSRect
            if let session = activeResizeSession, session.baseRendered.rawPath == key {
                let cornerX = layout.imageRect.minX + session.currentSize.width
                let cornerY = layout.imageRect.minY + session.currentSize.height
                effectiveHandleRect = NSRect(
                    x: cornerX - halfHandle,
                    y: cornerY - halfHandle,
                    width: ImageRenderer.handleSize,
                    height: ImageRenderer.handleSize
                )
            } else {
                effectiveHandleRect = layout.handleRect
            }
            
            if handleView.frame != effectiveHandleRect {
                handleView.frame = effectiveHandleRect
                cursorRectsNeedUpdate = true
            }
            
            let isSelected = selection.length > 0 && NSIntersectionRange(selection, layout.rendered.lineRange).length > 0
            let isHovered = hoveredImagePath == key || handleView.isPointerInside
            let shouldShow = (activeResizeSession == nil && (isSelected || isHovered)) || isResizingThis
            
            let wasHidden = handleView.isHidden
            handleView.setHandleVisible(shouldShow, animated: !isResizingThis)
            if wasHidden != handleView.isHidden {
                cursorRectsNeedUpdate = true
            }
        }
        
        for (key, handleView) in imageResizeHandles where !activeKeys.contains(key) {
            handleView.removeFromSuperview()
            imageResizeHandles.removeValue(forKey: key)
            cursorRectsNeedUpdate = true
        }
        
        if cursorRectsNeedUpdate {
            window?.invalidateCursorRects(for: self)
        }
    }
    
    private func beginImageResize(for rendered: ValentineRenderedImage, at windowPoint: NSPoint) {
        window?.makeFirstResponder(self)
        setSelectedRange(rendered.lineRange)
        
        let columnWidth = textContainer?.size.width ?? maxColumnWidth
        let maxAllowedWidth = max(ImageRenderer.minDisplayWidth, columnWidth)
        let ratio = rendered.naturalPixelSize.width > 0
            ? (rendered.naturalPixelSize.height / rendered.naturalPixelSize.width)
            : (rendered.imageSize.height / max(1, rendered.imageSize.width))
        
        let latestRendered: ValentineRenderedImage
        if let storage = textStorage,
           rendered.lineRange.location < storage.length,
           let currentAttr = storage.attribute(.valentineImage, at: rendered.lineRange.location, effectiveRange: nil) as? ValentineRenderedImage {
            latestRendered = currentAttr
        } else {
            latestRendered = rendered
        }
        
        let clipView = enclosingScrollView?.contentView
        let initialBottomInset = clipView?.contentInsets.bottom ?? 0
        let initialScrollY = round(clipView?.bounds.origin.y ?? 0)
        let initialTopY = ImageRenderer.imageAndHandleRects(for: latestRendered, in: self)?.imageRect.minY ?? 0
        
        if let lockableClip = clipView as? ValentineLockableClipView {
            lockableClip.lockedOriginY = initialScrollY
        }
        
        activeResizeSession = ActiveImageResizeSession(
            baseRendered: latestRendered,
            startWindowPoint: windowPoint,
            startSize: latestRendered.imageSize,
            aspectRatio: ratio,
            maxAllowedWidth: maxAllowedWidth,
            currentSize: latestRendered.imageSize,
            initialBottomContentInset: initialBottomInset,
            initialImageTopY: initialTopY,
            initialScrollOriginY: initialScrollY
        )
        updateImageResizeHandles()
        needsDisplay = true
    }
    
    private func updateImageResize(at windowPoint: NSPoint) {
        guard var session = activeResizeSession else { return }
        
        let deltaX = windowPoint.x - session.startWindowPoint.x
        let deltaY = session.startWindowPoint.y - windowPoint.y
        let k = max(0.25, session.aspectRatio)
        let projectedDeltaWidth = (deltaX + deltaY * k) / (1.0 + k * k)
        
        let rawTargetWidth = session.startSize.width + projectedDeltaWidth
        let updatedRendered = session.baseRendered.withUpdatedDisplayWidth(
            rawTargetWidth,
            maxAllowedWidth: session.maxAllowedWidth
        )
        let newSize = updatedRendered.imageSize
        guard newSize != session.currentSize else { return }
        
        session.currentSize = newSize
        activeResizeSession = session
        
        let heightDelta = session.startSize.height - newSize.height
        if let clipView = enclosingScrollView?.contentView {
            clipView.contentInsets.bottom = max(0, session.initialBottomContentInset + heightDelta)
        }
        
        ImageRenderer.applyUpdatedImage(updatedRendered, in: self)
        
        if let scrollView = enclosingScrollView {
            scrollView.reflectScrolledClipView(scrollView.contentView)
        }
        
        updateImageResizeHandles()
        needsDisplay = true
    }
    
    private func endImageResize() {
        guard let session = activeResizeSession else { return }
        activeResizeSession = nil
        
        let normalizedPath = ImageRenderer.normalizedStoreKey(for: session.baseRendered.rawPath)
        ValentineImageStore.shared.setCustomDisplayWidth(
            session.currentSize.width,
            for: normalizedPath
        )
        
        let updatedRendered = session.baseRendered.withUpdatedDisplayWidth(
            session.currentSize.width,
            maxAllowedWidth: session.maxAllowedWidth
        )
        ImageRenderer.applyUpdatedImage(updatedRendered, in: self)
        
        if let scrollView = enclosingScrollView {
            let clipView = scrollView.contentView
            if let lockableClip = clipView as? ValentineLockableClipView {
                lockableClip.lockedOriginY = nil
            }
            
            let restoredBottom = session.initialBottomContentInset
            let minScrollY = -clipView.contentInsets.top
            let maxScrollY = max(minScrollY, bounds.height - clipView.bounds.height + restoredBottom)
            let clampedY = min(max(clipView.bounds.origin.y, minScrollY), maxScrollY)
            
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.18
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                clipView.animator().contentInsets.bottom = restoredBottom
                clipView.animator().setBoundsOrigin(NSPoint(x: clipView.bounds.origin.x, y: clampedY))
            }, completionHandler: { [weak self] in
                scrollView.reflectScrolledClipView(clipView)
                self?.updateCenteredColumnInset()
            })
        } else {
            updateCenteredColumnInset()
        }
        
        updateImageResizeHandles()
        window?.invalidateCursorRects(for: self)
        needsDisplay = true
    }
    
    func resetImageSize(for rendered: ValentineRenderedImage) {
        let normalizedPath = ImageRenderer.normalizedStoreKey(for: rendered.rawPath)
        ValentineImageStore.shared.setCustomDisplayWidth(nil, for: normalizedPath)
        
        let columnWidth = textContainer?.size.width ?? maxColumnWidth
        let maxAllowedWidth = max(ImageRenderer.minDisplayWidth, columnWidth)
        let scale = min(
            1.0,
            maxAllowedWidth / max(1, rendered.naturalPixelSize.width),
            ImageRenderer.maxDisplayHeight / max(1, rendered.naturalPixelSize.height)
        )
        let defaultWidth = floor(rendered.naturalPixelSize.width * scale)
        let resetRendered = rendered.withUpdatedDisplayWidth(defaultWidth, maxAllowedWidth: maxAllowedWidth)
        
        ImageRenderer.applyUpdatedImage(resetRendered, in: self)
        onRequestImageLayoutRefresh?(resetRendered.lineRange)
        updateImageResizeHandles()
        window?.invalidateCursorRects(for: self)
        needsDisplay = true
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
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.85
                context.timingFunction = CAMediaTimingFunction(controlPoints: 0.16, 1.0, 0.3, 1.0)
                context.allowsImplicitAnimation = true
                clipView.animator().setBoundsOrigin(targetOrigin)
            }, completionHandler: {
                scrollView.reflectScrolledClipView(clipView)
            })
        } else {
            clipView.setBoundsOrigin(targetOrigin)
            scrollView.reflectScrolledClipView(clipView)
        }
    }
    
    // MARK: - Rendu & événements
    
    override func setSelectedRanges(_ ranges: [NSValue], affinity: NSSelectionAffinity, stillSelecting stillSelectingFlag: Bool) {
        let oldRange = selectedRange()
        var adjustedRanges = ranges

        if !stillSelectingFlag, ranges.count == 1 {
            let proposed = ranges[0].rangeValue
            if proposed.length == 0 {
                let target = clampedLocationSkippingHiddenHeadingMarker(
                    proposed.location,
                    previousLocation: oldRange.location
                )
                if target != proposed.location {
                    adjustedRanges = [NSValue(range: NSRange(location: target, length: 0))]
                }
            }
        }

        // Efface proprement l'ancien tiret bas avant de déplacer le curseur
        if let previous = lastUnderlineCursorRect {
            setNeedsDisplay(previous.insetBy(dx: -4, dy: -4))
            lastUnderlineCursorRect = nil
        }

        super.setSelectedRanges(adjustedRanges, affinity: affinity, stillSelecting: stillSelectingFlag)
        let newRange = selectedRange()
        
        syncHeadingTypingAttributesIfNeeded()
        updateNativeInsertionIndicatorVisibility()
        invalidateCurrentCursorRect()
        resetUnderlineCursorBlink()
        
        let wasInTable = TableRenderer.isLocationInsideTable(oldRange.location, in: self)
        let isInTable = TableRenderer.isLocationInsideTable(newRange.location, in: self)
        let wasInHeading = isLocationOnHeadingLine(oldRange.location)
        let isInHeading = isLocationOnHeadingLine(newRange.location)
        if wasInTable || isInTable || wasInHeading || isInHeading {
            needsDisplay = true
        }
    }

    private func isLocationOnHeadingLine(_ location: Int) -> Bool {
        guard let storage = textStorage, storage.length > 0 else { return false }
        let nsText = storage.string as NSString
        let safeLoc = min(max(0, location), nsText.length)
        let lineRange = nsText.lineRange(for: NSRange(location: safeLoc, length: 0))
        var found = false
        storage.enumerateAttribute(.valentineHeading, in: lineRange, options: []) { value, _, stop in
            if value != nil {
                found = true
                stop.pointee = true
            }
        }
        return found
    }
    
    override func didChangeText() {
        super.didChangeText()
        syncHeadingTypingAttributesIfNeeded()
        resetUnderlineCursorBlink()
        updateCodeBlockToolTips()
    }
    
    func applyOpenedDocument(
        text: String,
        documentURL: URL?,
        highlighter: MarkdownHighlighter
    ) {
        activeDocumentURL = documentURL
        let columnWidth = textContainer?.size.width ?? maxColumnWidth
        
        if let storage = textStorage {
            storage.beginEditing()
            storage.replaceCharacters(in: NSRange(location: 0, length: storage.length), with: text)
            storage.endEditing()
            
            setSelectedRange(NSRange(location: 0, length: 0))
            highlighter.highlight(
                storage,
                editedRange: nil,
                selectedRange: NSRange(location: 0, length: 0),
                editorColumnWidth: columnWidth,
                documentURL: documentURL,
                in: self
            )
        } else {
            string = text
        }
        
        updateCenteredColumnInset()
        updateNativeInsertionIndicatorVisibility()
        updateImageResizeHandles()
        updateTableCellHandle()
        scrollToBeginningOfDocument(nil)
        needsDisplay = true
    }
    
    func syncHeadingTypingAttributesIfNeeded() {
        let snapshot = ValentineTypographySettings.shared.snapshot
        let verticalOffset = round(snapshot.lineSpacing / 2.0)
        
        guard let storage = textStorage, storage.length > 0 else {
            typingAttributes[.baselineOffset] = verticalOffset
            return
        }
        
        let sel = selectedRange()
        guard sel.length == 0 else { return }
        
        let probeIndex = sel.location > 0 ? min(sel.location - 1, storage.length - 1) : 0
        
        if storage.attribute(.valentineTable, at: probeIndex, effectiveRange: nil) != nil {
            typingAttributes[.baselineOffset] = 0
            return
        }
        
        var effectiveHeadingRange = NSRange(location: 0, length: 0)
        if let heading = storage.attribute(.valentineHeading, at: probeIndex, effectiveRange: &effectiveHeadingRange) as? ValentineRenderedHeading {
            var attrs = storage.attributes(at: effectiveHeadingRange.location, effectiveRange: nil)
            attrs[.font] = HeadingRenderer.headingFont(for: heading.level, snapshot: snapshot)
            attrs[.foregroundColor] = ValentinePalette.headingNS(for: heading.level)
            attrs[.baselineOffset] = 0
            attrs.removeValue(forKey: .valentineHeading)
            attrs.removeValue(forKey: .valentineFolded)
            typingAttributes = attrs
            return
        }
        
        if let currentFont = storage.attribute(.font, at: probeIndex, effectiveRange: nil) as? NSFont,
           currentFont.pointSize < 1.0 {
            var attrs = storage.attributes(at: probeIndex, effectiveRange: nil)
            attrs[.font] = snapshot.fontFamily.makeFont(size: snapshot.fontSize, weight: .regular)
            attrs[.foregroundColor] = snapshot.secondaryTextColor
            attrs[.baselineOffset] = verticalOffset
            typingAttributes = attrs
            return
        }
        
        typingAttributes[.baselineOffset] = verticalOffset
    }
    
    override func draw(_ dirtyRect: NSRect) {
        editorBackgroundColor.setFill()
        dirtyRect.fill()
        
        if let cgContext = NSGraphicsContext.current?.cgContext {
            cgContext.setAllowsAntialiasing(true)
            cgContext.setShouldAntialias(true)
            cgContext.setAllowsFontSmoothing(true)
            cgContext.setShouldSmoothFonts(true)
            cgContext.setAllowsFontSubpixelPositioning(true)
            cgContext.setShouldSubpixelPositionFonts(true)
        }
        
        if isRawModeEnabled {
            drawSearchHighlights(in: dirtyRect)
            super.draw(dirtyRect)
            drawUnderlineCursorIfNeeded(in: dirtyRect)
            return
        }

        CodeBlockRenderer.drawBackgrounds(in: self, dirtyRect: dirtyRect)
        BlockquoteRenderer.drawBars(in: self, dirtyRect: dirtyRect)
        HorizontalRuleRenderer.drawRules(in: self, dirtyRect: dirtyRect)
        HeadingRenderer.drawBadges(in: self, dirtyRect: dirtyRect)
        TableRenderer.drawTables(in: self, dirtyRect: dirtyRect)

        let resizeOverride: (rawPath: String, size: CGSize)? = activeResizeSession.map {
            (rawPath: $0.baseRendered.rawPath, size: $0.currentSize)
        }
        ImageRenderer.drawImages(in: self, dirtyRect: dirtyRect, activeResizeOverride: resizeOverride)

        drawMovedTaskHighlight(in: dirtyRect)
        drawSearchHighlights(in: dirtyRect)
        super.draw(dirtyRect)
        drawBulletMarkers(in: dirtyRect)
        drawLinkIcons(in: dirtyRect)
        drawCodeBlockCopyIcon(in: dirtyRect)
        TaskListRenderer.drawCheckboxes(in: self, dirtyRect: dirtyRect)

        HeadingRenderer.drawRevealOverlays(in: self, dirtyRect: dirtyRect)
        drawUnderlineCursorIfNeeded(in: dirtyRect)
    }
    
    private func drawUnderlineCursorIfNeeded(in dirtyRect: NSRect) {
        guard isUnderlineCursorVisible,
              window?.firstResponder === self,
              selectedRange().length == 0,
              let cursorRect = computeUnderlineCursorRect() else {
            if let previous = lastUnderlineCursorRect {
                setNeedsDisplay(previous.insetBy(dx: -4, dy: -4))
                lastUnderlineCursorRect = nil
            }
            return
        }
        
        if let previous = lastUnderlineCursorRect, previous != cursorRect {
            setNeedsDisplay(previous.insetBy(dx: -4, dy: -4))
        }
        lastUnderlineCursorRect = cursorRect
        
        if cursorRect.insetBy(dx: -1, dy: -1).intersects(dirtyRect) {
            insertionPointColor.setFill()
            cursorRect.fill()
        }
    }
    
    override func drawInsertionPoint(in rect: NSRect, color: NSColor, turnedOn flag: Bool) {
        // Volontairement vide : le dessin du tiret bas (_) est entièrement géré par drawUnderlineCursorIfNeeded(in:)
    }
    
    private func drawMovedTaskHighlight(in dirtyRect: NSRect) {
        guard let range = pulsedTaskRange,
              let storage = textStorage,
              let layoutManager,
              let textContainer,
              range.location >= 0,
              NSMaxRange(range) <= storage.length else {
            return
        }
        
        let elapsed = CACurrentMediaTime() - pulsedTaskStartTime
        let progress = min(max(elapsed / pulsedTaskDuration, 0), 1)
        let envelope = sin(progress * .pi) * (1.0 - progress * 0.35)
        
        let glyphRange = layoutManager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
        guard glyphRange.length > 0 else { return }
        
        let boundingRect = layoutManager.boundingRect(forGlyphRange: glyphRange, in: textContainer)
        let origin = textContainerOrigin
        let highlightRect = boundingRect
            .offsetBy(dx: origin.x, dy: origin.y)
            .insetBy(dx: -8, dy: -2)
        
        guard highlightRect.intersects(dirtyRect) else { return }
        
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        
        let path = NSBezierPath(roundedRect: highlightRect, xRadius: 6, yRadius: 6)
        ValentinePalette.olivettiRedNS.withAlphaComponent(0.24 * envelope).setFill()
        path.fill()
        
        ValentinePalette.olivettiRedNS.withAlphaComponent(0.55 * envelope).setStroke()
        path.lineWidth = 1.25
        path.stroke()
    }
    
    override func clicked(onLink link: Any, at charIndex: Int) {
        window?.makeFirstResponder(self)
        
        if NSApp.currentEvent?.modifierFlags.contains(.command) == true {
            if let url = link as? URL {
                NSWorkspace.shared.open(url)
            } else if let str = link as? String, let url = URL(string: str) {
                NSWorkspace.shared.open(url)
            }
            return
        }
        
        MarkdownFormatter.editLink(at: charIndex, in: self)
    }
    
    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        
        tableMouseDragAutoScrollTimer?.invalidate()
        tableMouseDragAutoScrollTimer = nil
        tableMouseDragAnchorLocation = nil
        tableMouseDragFocusLocation = nil
        tableMouseDragLastWindowPoint = nil
        TableRenderer.activeDragFocusLocation = nil
        
        if event.clickCount == 1,
           let blockRange = hoveredCodeBlockRange ?? codeBlockRange(at: point),
           let iconRect = codeBlockCopyIconRect(for: blockRange),
           iconRect.insetBy(dx: -4, dy: -4).contains(point) {
            window?.makeFirstResponder(self)
            copyCodeBlock(at: blockRange)
            return
        }
        
        if let url = TableRenderer.linkURL(at: point, in: self) {
            window?.makeFirstResponder(self)
            if event.modifierFlags.contains(.command) {
                NSWorkspace.shared.open(url)
            } else if let targetLocation = TableRenderer.insertionLocation(forClickAt: point, in: self) {
                setSelectedRange(NSRange(location: targetLocation, length: 0))
                updateNativeInsertionIndicatorVisibility()
                updateTableCellHandle()
                needsDisplay = true
                MarkdownFormatter.editLink(at: targetLocation, in: self)
            }
            return
        }
        
        if event.clickCount == 1,
           let hit = linkHit(at: point) {
            window?.makeFirstResponder(self)
            if hit.isIcon || event.modifierFlags.contains(.command) {
                NSWorkspace.shared.open(hit.link.url)
            } else {
                MarkdownFormatter.editLink(at: hit.link.labelRange.location, in: self)
            }
            return
        }
        
        if event.clickCount == 1,
           let onToggleHeadingFold,
           onToggleHeadingFold(point) {
            window?.makeFirstResponder(self)
            return
        }
        
        if let hitImage = ImageRenderer.renderedImage(at: point, in: self) {
            window?.makeFirstResponder(self)
            setSelectedRange(hitImage.lineRange)
            updateNativeInsertionIndicatorVisibility()
            updateImageResizeHandles()
            updateTableCellHandle()
            needsDisplay = true
            if event.clickCount == 2 {
                openQuickLook(for: hitImage.resolvedURL)
            }
            return
        }
        
        if event.clickCount == 1,
           let clickedTask = TaskListRenderer.taskItemForCheckboxClick(at: point, in: self) {
            window?.makeFirstResponder(self)
            TaskListRenderer.toggleTaskItem(clickedTask, in: self)
            return
        }
        
        if event.clickCount >= 3,
           let clickLoc = TableRenderer.insertionLocation(forClickAt: point, in: self) {
            window?.makeFirstResponder(self)
            setSelectedRange(NSRange(location: clickLoc, length: 0))
            if let cellRange = TableRenderer.activeCellContentRange(in: self) {
                setSelectedRange(cellRange)
                updateNativeInsertionIndicatorVisibility()
                updateTableCellHandle()
                needsDisplay = true
            }
            return
        }
        
        if event.clickCount == 1,
           let targetLocation = TableRenderer.insertionLocation(forClickAt: point, in: self) {
            window?.makeFirstResponder(self)
            tableMouseDragAnchorLocation = targetLocation
            tableMouseDragFocusLocation = targetLocation
            tableMouseDragLastWindowPoint = event.locationInWindow
            setSelectedRange(NSRange(location: targetLocation, length: 0))
            updateNativeInsertionIndicatorVisibility()
            updateTableCellHandle()
            centerCurrentLineIfNeeded(animated: true)
            needsDisplay = true
            return
        }
        
        if event.clickCount == 2,
           let wordRange = TableRenderer.selectionRange(forDoubleClickAt: point, in: self) {
            window?.makeFirstResponder(self)
            setSelectedRange(wordRange)
            updateNativeInsertionIndicatorVisibility()
            updateTableCellHandle()
            needsDisplay = true
            return
        }
        
        super.mouseDown(with: event)
    }
    
    override func mouseDragged(with event: NSEvent) {
        if tableMouseDragAnchorLocation != nil {
            tableMouseDragLastWindowPoint = event.locationInWindow
            updateTableCellMouseDragSelection()
            if tableMouseDragAutoScrollTimer == nil {
                let timer = Timer(timeInterval: 1.0 / 16.0, repeats: true) { [weak self] _ in
                    self?.updateTableCellMouseDragSelection()
                }
                RunLoop.main.add(timer, forMode: .common)
                tableMouseDragAutoScrollTimer = timer
            }
            return
        }
        super.mouseDragged(with: event)
    }
    
    override func mouseUp(with event: NSEvent) {
        if tableMouseDragAnchorLocation != nil {
            tableMouseDragAutoScrollTimer?.invalidate()
            tableMouseDragAutoScrollTimer = nil
            tableMouseDragAnchorLocation = nil
            tableMouseDragFocusLocation = nil
            tableMouseDragLastWindowPoint = nil
            TableRenderer.activeDragFocusLocation = nil
            updateNativeInsertionIndicatorVisibility()
            updateTableCellHandle()
            needsDisplay = true
            return
        }
        super.mouseUp(with: event)
    }
    
    private func updateTableCellMouseDragSelection() {
        guard let anchorLocation = tableMouseDragAnchorLocation,
              let windowPoint = tableMouseDragLastWindowPoint else {
            return
        }
        let point = convert(windowPoint, from: nil)
        if let result = TableRenderer.selectionRange(
            forMouseDragFrom: anchorLocation,
            currentFocusLocation: tableMouseDragFocusLocation,
            to: point,
            in: self
        ) {
            tableMouseDragFocusLocation = result.focusLocation
            setSelectedRange(result.range)
            updateNativeInsertionIndicatorVisibility()
            needsDisplay = true
        }
    }
    
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 49,
           selectedRange().length > 0,
           let selectedImage = ImageRenderer.selectedRenderedImage(in: self),
           selectedRange() == selectedImage.lineRange {
            openQuickLook(for: selectedImage.resolvedURL)
            return
        }
        
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        
        if flags == [.option, .numericPad, .function] || flags == [.option, .function] || flags == [.option] {
            if event.keyCode == 126 {
                if moveSelectedLines(direction: .up) {
                    return
                }
            } else if event.keyCode == 125 {
                if moveSelectedLines(direction: .down) {
                    return
                }
            }
        }
        
        if flags.contains(.command),
           !flags.contains(.option),
           !flags.contains(.control),
           event.charactersIgnoringModifiers == "/" || event.characters == "/" {
            if toggleMarkdownComment() {
                return
            }
        }
        
        if flags.subtracting([.shift, .option, .capsLock]).isEmpty,
           let typed = event.characters,
           typed.count == 1,
           handleSmartPairTyping(typed) {
            return
        }
        
        super.keyDown(with: event)
    }
    
    override func moveLeft(_ sender: Any?) {
        if TableRenderer.handleHorizontalArrow(direction: -1, extendSelection: false, in: self) { return }
        super.moveLeft(sender)
    }
    
    override func moveRight(_ sender: Any?) {
        if TableRenderer.handleHorizontalArrow(direction: 1, extendSelection: false, in: self) { return }
        super.moveRight(sender)
    }
    
    override func moveLeftAndModifySelection(_ sender: Any?) {
        if TableRenderer.handleHorizontalArrow(direction: -1, extendSelection: true, in: self) { return }
        super.moveLeftAndModifySelection(sender)
    }
    
    override func moveRightAndModifySelection(_ sender: Any?) {
        if TableRenderer.handleHorizontalArrow(direction: 1, extendSelection: true, in: self) { return }
        super.moveRightAndModifySelection(sender)
    }
    
    override func doCommand(by selector: Selector) {
        if TableRenderer.handleCellNavigationKey(selector, in: self) {
            updateNativeInsertionIndicatorVisibility()
            updateTableCellHandle()
            return
        }
        super.doCommand(by: selector)
    }
    
    override func selectAll(_ sender: Any?) {
        if TableRenderer.handleCellNavigationKey(#selector(NSText.selectAll(_:)), in: self) {
            updateNativeInsertionIndicatorVisibility()
            updateTableCellHandle()
            return
        }
        super.selectAll(sender)
    }
    
    override func copy(_ sender: Any?) {
        let sel = selectedRange()
        guard sel.length > 0, let storage = textStorage else {
            super.copy(sender)
            return
        }
        
        let effectiveRange = HeadingRenderer.expandedSelectionRange(for: sel, in: self)
        let nsText = storage.string as NSString
        guard effectiveRange.location >= 0, NSMaxRange(effectiveRange) <= nsText.length else {
            super.copy(sender)
            return
        }
        
        let markdownBlock = nsText.substring(with: effectiveRange)
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(markdownBlock, forType: .string)
    }
    
    override func cut(_ sender: Any?) {
        let sel = selectedRange()
        guard sel.length > 0, let storage = textStorage else {
            super.cut(sender)
            return
        }
        
        let effectiveRange = HeadingRenderer.expandedSelectionRange(for: sel, in: self)
        let nsText = storage.string as NSString
        guard effectiveRange.location >= 0, NSMaxRange(effectiveRange) <= nsText.length else {
            super.cut(sender)
            return
        }
        
        let markdownBlock = nsText.substring(with: effectiveRange)
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(markdownBlock, forType: .string)
        
        if shouldChangeText(in: effectiveRange, replacementString: "") {
            HeadingRenderer.adjustCollapsedOffsets(in: self, editedRange: effectiveRange, changeInLength: -effectiveRange.length)
            storage.replaceCharacters(in: effectiveRange, with: "")
            didChangeText()
        }
    }
    
    override func deleteBackward(_ sender: Any?) {
            let sel = selectedRange()
            if sel.length > 0 {
                let effectiveRange = HeadingRenderer.expandedSelectionRange(for: sel, in: self)
                if effectiveRange != sel, let storage = textStorage {
                    if shouldChangeText(in: effectiveRange, replacementString: "") {
                        HeadingRenderer.adjustCollapsedOffsets(in: self, editedRange: effectiveRange, changeInLength: -effectiveRange.length)
                        storage.replaceCharacters(in: effectiveRange, with: "")
                        didChangeText()
                    }
                    return
                }
            } else if removeHeadingMarkerIfAtStart(cursorLocation: sel.location)
                        || outdentBulletLineIfAtStart(cursorLocation: sel.location) {
                return
            }
            super.deleteBackward(sender)
        }

        private func removeHeadingMarkerIfAtStart(cursorLocation: Int) -> Bool {
            guard cursorLocation > 0,
                  let storage = textStorage,
                  storage.length > 0 else {
                return false
            }

            let probeLoc = min(cursorLocation - 1, storage.length - 1)
            guard let heading = storage.attribute(.valentineHeading, at: probeLoc, effectiveRange: nil) as? ValentineRenderedHeading else {
                return false
            }

            let markerRange = heading.markerRange
            guard cursorLocation == NSMaxRange(markerRange),
                  NSMaxRange(markerRange) <= storage.length else {
                return false
            }

            if shouldChangeText(in: markerRange, replacementString: "") {
                HeadingRenderer.adjustCollapsedOffsets(in: self, editedRange: markerRange, changeInLength: -markerRange.length)
                storage.replaceCharacters(in: markerRange, with: "")
                didChangeText()
                setSelectedRange(NSRange(location: markerRange.location, length: 0))
                return true
            }
            return false
        }

    private func outdentBulletLineIfAtStart(cursorLocation: Int) -> Bool {
        guard let storage = textStorage else { return false }
        let nsText = storage.string as NSString
        guard cursorLocation <= nsText.length else { return false }

        let lineRange = nsText.lineRange(for: NSRange(location: cursorLocation, length: 0))
        let lineText = nsText.substring(with: lineRange)

        let pattern = #"^((?:[ \t]*(?:>[ \t]*)+)?)([ \t]+)([-*+][ \t]+)"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: lineText, range: NSRange(location: 0, length: (lineText as NSString).length)) else {
            return false
        }

        let prefixEnd = lineRange.location + NSMaxRange(match.range(at: 3))
        let indentRangeLocal = match.range(at: 2)
        guard indentRangeLocal.length > 0, cursorLocation <= prefixEnd else {
            return false
        }

        let indentAbsStart = lineRange.location + indentRangeLocal.location
        let lastIndentChar = nsText.character(at: indentAbsStart + indentRangeLocal.length - 1)
        let charsToRemove = (lastIndentChar == 9) ? 1 : min(2, indentRangeLocal.length)
        let removeRange = NSRange(location: indentAbsStart + indentRangeLocal.length - charsToRemove, length: charsToRemove)

        if shouldChangeText(in: removeRange, replacementString: "") {
            storage.replaceCharacters(in: removeRange, with: "")
            setSelectedRange(NSRange(location: max(lineRange.location, cursorLocation - charsToRemove), length: 0))
            didChangeText()
            return true
        }
        return false
    }
    
    override func deleteForward(_ sender: Any?) {
        let sel = selectedRange()
        if sel.length > 0 {
            let effectiveRange = HeadingRenderer.expandedSelectionRange(for: sel, in: self)
            if effectiveRange != sel, let storage = textStorage {
                if shouldChangeText(in: effectiveRange, replacementString: "") {
                    HeadingRenderer.adjustCollapsedOffsets(in: self, editedRange: effectiveRange, changeInLength: -effectiveRange.length)
                    storage.replaceCharacters(in: effectiveRange, with: "")
                    didChangeText()
                }
                return
            }
        }
        super.deleteForward(sender)
    }
    
    private static let taskListContinuationRegex = try! NSRegularExpression(
        pattern: #"^([ \t]*(?:>[ \t]*)*)([ \t]*)([-*+])[ \t]+\[([ xX])\][ \t]+(.*)$"#
    )
    
    override func insertNewline(_ sender: Any?) {
        if TableRenderer.handleNavigation(.newRowOrExit, in: self) {
            hoveredTableCellContext = nil
            updateNativeInsertionIndicatorVisibility()
            updateTableCellHandle()
            centerCurrentLineIfNeeded(animated: false)
            return
        }
        super.insertNewline(sender)
    }
    
    private func handleTaskListNewline() -> Bool {
        let sel = selectedRange()
        guard sel.length == 0 else { return false }
        
        let nsText = string as NSString
        guard sel.location <= nsText.length else { return false }
        
        let fullLineRange = nsText.lineRange(for: NSRange(location: sel.location, length: 0))
        var contentLineLength = fullLineRange.length
        while contentLineLength > 0 {
            let ch = nsText.character(at: fullLineRange.location + contentLineLength - 1)
            if ch == 10 || ch == 13 {
                contentLineLength -= 1
            } else {
                break
            }
        }
        let contentLineRange = NSRange(location: fullLineRange.location, length: contentLineLength)
        let lineText = nsText.substring(with: contentLineRange)
        
        guard let match = Self.taskListContinuationRegex.firstMatch(
            in: lineText,
            range: NSRange(location: 0, length: (lineText as NSString).length)
        ) else {
            return false
        }
        
        let nsLine = lineText as NSString
        let quotePrefix = nsLine.substring(with: match.range(at: 1))
        let indent = nsLine.substring(with: match.range(at: 2))
        let bullet = nsLine.substring(with: match.range(at: 3))
        let taskBody = nsLine.substring(with: match.range(at: 5))
        let prefixLength = match.range(at: 5).location
        
        guard sel.location >= contentLineRange.location + prefixLength else {
            return false
        }
        
        if taskBody.trimmingCharacters(in: .whitespaces).isEmpty {
            if shouldChangeText(in: contentLineRange, replacementString: quotePrefix) {
                replaceCharacters(in: contentLineRange, with: quotePrefix)
                didChangeText()
            }
            return true
        }
        
        let continuation = "\n\(quotePrefix)\(indent)\(bullet) [ ] "
        if shouldChangeText(in: sel, replacementString: continuation) {
            replaceCharacters(in: sel, with: continuation)
            didChangeText()
        }
        return true
    }
    
    func updateNativeInsertionIndicatorVisibility() {
        let isInTable = TableRenderer.isLocationInsideTable(selectedRange().location, in: self)
        for subview in subviews where String(describing: type(of: subview)).contains("InsertionIndicator") {
            subview.isHidden = true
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
        
        updateTableCellHandle()
    }

    private func drawBulletMarkers(in dirtyRect: NSRect) {
            guard let storage = textStorage,
                  let layoutManager,
                  let textContainer,
                  storage.length > 0 else {
                return
            }

            let origin = textContainerOrigin

            let visibleGlyphRange = layoutManager.glyphRange(
                forBoundingRectWithoutAdditionalLayout: dirtyRect.offsetBy(dx: -origin.x, dy: -origin.y),
                in: textContainer
            )
            let visibleCharRange = layoutManager.characterRange(forGlyphRange: visibleGlyphRange, actualGlyphRange: nil)
            guard visibleCharRange.length > 0 else { return }

            NSGraphicsContext.saveGraphicsState()
            defer { NSGraphicsContext.restoreGraphicsState() }

            storage.enumerateAttribute(.valentineBulletLevel, in: visibleCharRange, options: []) { value, charRange, _ in
                guard let level = value as? Int else { return }
                let glyphRange = layoutManager.glyphRange(forCharacterRange: charRange, actualCharacterRange: nil)
                guard glyphRange.length > 0 else { return }

                let rect = layoutManager.boundingRect(forGlyphRange: glyphRange, in: textContainer)
                let centerX = origin.x + rect.midX
                let centerY = origin.y + rect.midY
                let size: CGFloat = 5.0
                let markerRect = NSRect(
                    x: centerX - (size / 2.0),
                    y: centerY - (size / 2.0),
                    width: size,
                    height: size
                )
                guard markerRect.insetBy(dx: -3, dy: -3).intersects(dirtyRect) else { return }

                // Rouge Olivetti pour le niveau 1, puis orange, jaune, vert, cyan, bleu Selenized
                let bulletColor = ValentinePalette.headingNS(for: min(level + 1, 6))

                switch level {
                case 0:
                    bulletColor.setFill()
                    NSBezierPath(ovalIn: markerRect).fill()
                case 1:
                    bulletColor.setFill()
                    NSBezierPath(rect: markerRect).fill()
                case 2:
                    bulletColor.setStroke()
                    let circle = NSBezierPath(ovalIn: markerRect)
                    circle.lineWidth = 1.1
                    circle.stroke()
                default:
                    bulletColor.setStroke()
                    let dash = NSBezierPath()
                    dash.lineWidth = 1.3
                    dash.move(to: NSPoint(x: centerX - 3.5, y: centerY))
                    dash.line(to: NSPoint(x: centerX + 3.5, y: centerY))
                    dash.stroke()
                }
            }
        }
    
    private func drawSearchHighlights(in dirtyRect: NSRect) {
        guard !searchHighlightRanges.isEmpty,
              let layoutManager,
              let textContainer,
              let storage = textStorage else {
            return
        }
        
        let totalLength = storage.length
        guard totalLength > 0 else { return }
        
        let accent = ValentineTypographySettings.shared.snapshot.accentColor
        let passiveFill = accent.withAlphaComponent(0.18)
        let activeFill = accent.withAlphaComponent(0.38)
        let activeBorder = accent.withAlphaComponent(0.85)
        let origin = textContainerOrigin
        
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        
        for range in searchHighlightRanges {
            guard range.location >= 0, NSMaxRange(range) <= totalLength else { continue }
            let glyphRange = layoutManager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            guard glyphRange.length > 0 else { return }
            
            let isActive = (range == activeSearchHighlightRange)
            layoutManager.enumerateEnclosingRects(
                forGlyphRange: glyphRange,
                withinSelectedGlyphRange: NSRange(location: NSNotFound, length: 0),
                in: textContainer
            ) { rect, _ in
                var drawRect = rect.offsetBy(dx: origin.x, dy: origin.y).insetBy(dx: -1.5, dy: -0.5)
                drawRect = NSIntegralRect(drawRect)
                guard drawRect.intersects(dirtyRect) else { return }
                
                let path = NSBezierPath(roundedRect: drawRect, xRadius: 3.5, yRadius: 3.5)
                (isActive ? activeFill : passiveFill).setFill()
                path.fill()
                
                if isActive {
                    activeBorder.setStroke()
                    path.lineWidth = 1.0
                    path.stroke()
                }
            }
        }
    }

    // MARK: - Copie discrète des blocs de code

    private func codeBlockRange(at point: NSPoint) -> NSRange? {
        guard !isRawModeEnabled,
              let storage = textStorage,
              let layoutManager,
              let textContainer,
              storage.length > 0 else {
            return nil
        }

        let origin = textContainerOrigin
        var found: NSRange?

        storage.enumerateAttribute(.valentineCodeBlock, in: NSRange(location: 0, length: storage.length), options: []) { value, range, stop in
            guard (value as? Bool) == true else { return }
            let glyphRange = layoutManager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            guard glyphRange.length > 0 else { return }

            let blockRect = layoutManager.boundingRect(forGlyphRange: glyphRange, in: textContainer)
                .offsetBy(dx: origin.x, dy: origin.y)
            let hitRect = blockRect.insetBy(dx: -8, dy: -4).union(codeBlockCopyIconRect(for: range) ?? .zero)
            if hitRect.contains(point) {
                found = range
                stop.pointee = true
            }
        }
        return found
    }

    private func codeBlockCopyIconRect(for blockRange: NSRange) -> NSRect? {
        guard let layoutManager, let textContainer else { return nil }
        let glyphRange = layoutManager.glyphRange(forCharacterRange: blockRange, actualCharacterRange: nil)
        guard glyphRange.length > 0 else { return nil }

        let blockRect = layoutManager.boundingRect(forGlyphRange: glyphRange, in: textContainer)
        let origin = textContainerOrigin
        let iconSize: CGFloat = 15.0
        let columnMaxX = origin.x + textContainer.size.width

        return NSRect(
            x: columnMaxX - iconSize - 8.0,
            y: origin.y + blockRect.minY + 6.0,
            width: iconSize,
            height: iconSize
        )
    }

    private func codeBlockCopyContent(for blockRange: NSRange) -> String {
        guard let storage = textStorage,
              blockRange.location >= 0,
              NSMaxRange(blockRange) <= storage.length else {
            return ""
        }

        let nsText = storage.string as NSString
        let rawBlock = nsText.substring(with: blockRange)
        var lines = rawBlock.components(separatedBy: "\n")

        if let first = lines.first?.trimmingCharacters(in: .whitespaces),
           first.hasPrefix("```") || first.hasPrefix("~~~") {
            lines.removeFirst()
        }
        if let last = lines.last, last.isEmpty {
            lines.removeLast()
        }
        if let last = lines.last?.trimmingCharacters(in: .whitespaces),
           last.hasPrefix("```") || last.hasPrefix("~~~") {
            lines.removeLast()
        }

        return lines.joined(separator: "\n")
    }

    private func copyCodeBlock(at blockRange: NSRange) {
        let content = codeBlockCopyContent(for: blockRange)
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(content, forType: .string)

        copiedCodeBlockResetWorkItem?.cancel()
        copiedCodeBlockRange = blockRange
        updateCodeBlockToolTips()
        needsDisplay = true

        let workItem = DispatchWorkItem { [weak self] in
            self?.copiedCodeBlockRange = nil
            self?.updateCodeBlockToolTips()
            self?.needsDisplay = true
        }
        copiedCodeBlockResetWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: workItem)
    }

    private var codeBlockToolTips: [NSView.ToolTipTag: String] = [:]
    
    private func updateCodeBlockToolTips() {
        for tag in codeBlockToolTips.keys {
            removeToolTip(tag)
        }
        codeBlockToolTips.removeAll()

        guard !isRawModeEnabled,
              let storage = textStorage,
              storage.length > 0 else {
            return
        }

        storage.enumerateAttribute(.valentineCodeBlock, in: NSRange(location: 0, length: storage.length), options: []) { value, blockRange, _ in
            guard (value as? Bool) == true,
                  let iconRect = codeBlockCopyIconRect(for: blockRange) else {
                return
            }

            let hitRect = iconRect.insetBy(dx: -4, dy: -4)
            let isCopied = (copiedCodeBlockRange == blockRange)
            let message = isCopied ? "Code copié" : "Copier le code"
            let tag = addToolTip(hitRect, owner: self, userData: nil)
            codeBlockToolTips[tag] = message
        }
    }

    @objc func view(_ view: NSView, stringForToolTip tag: NSView.ToolTipTag, point: NSPoint, userData data: UnsafeMutableRawPointer?) -> String {
        return codeBlockToolTips[tag] ?? ""
    }

    private func drawCodeBlockCopyIcon(in dirtyRect: NSRect) {
        guard !isRawModeEnabled,
              let blockRange = hoveredCodeBlockRange ?? copiedCodeBlockRange,
              let iconRect = codeBlockCopyIconRect(for: blockRange),
              iconRect.insetBy(dx: -4, dy: -4).intersects(dirtyRect) else {
            return
        }

        let isCopied = (copiedCodeBlockRange == blockRange)
        let snapshot = ValentineTypographySettings.shared.snapshot
        let symbolName = isCopied ? "checkmark" : "doc.on.doc"
        let config = NSImage.SymbolConfiguration(pointSize: 12.0, weight: .medium)
        guard let icon = NSImage(
            systemSymbolName: symbolName,
            accessibilityDescription: isCopied ? "Code copié" : "Copier le code"
        )?.withSymbolConfiguration(config) else {
            return
        }
        icon.isTemplate = true

        let color = isCopied
            ? snapshot.accentColor
            : snapshot.secondaryTextColor.withAlphaComponent(0.95)

        let tinted = icon.copy() as! NSImage
        tinted.lockFocus()
        color.set()
        NSRect(origin: .zero, size: tinted.size).fill(using: .sourceAtop)
        tinted.unlockFocus()

        tinted.draw(in: iconRect)
    }
    
    private func linkIconRect(for labelRange: NSRange) -> NSRect? {
        guard let layoutManager, let textContainer else { return nil }
        let glyphRange = layoutManager.glyphRange(forCharacterRange: labelRange, actualCharacterRange: nil)
        guard glyphRange.length > 0 else { return nil }

        let rect = layoutManager.boundingRect(forGlyphRange: glyphRange, in: textContainer)
        let origin = textContainerOrigin
        let iconSize: CGFloat = 18.0
        let paddingLeft: CGFloat = 2.0

        return NSRect(
            x: origin.x + rect.maxX + paddingLeft,
            y: origin.y + rect.midY - (iconSize / 2.0),
            width: iconSize,
            height: iconSize
        )
    }

    func linkHit(at point: NSPoint) -> (link: ValentineRenderedLink, isIcon: Bool)? {
        guard !isRawModeEnabled,
              let storage = textStorage,
              let layoutManager,
              let textContainer,
              storage.length > 0 else {
            return nil
        }

        let origin = textContainerOrigin
        var found: (link: ValentineRenderedLink, isIcon: Bool)?

        storage.enumerateAttribute(.valentineLink, in: NSRange(location: 0, length: storage.length), options: []) { value, charRange, stop in
            guard let link = value as? ValentineRenderedLink else { return }

            if let iconRect = linkIconRect(for: charRange),
               iconRect.insetBy(dx: -3, dy: -3).contains(point) {
                found = (link, true)
                stop.pointee = true
                return
            }

            let glyphRange = layoutManager.glyphRange(forCharacterRange: charRange, actualCharacterRange: nil)
            guard glyphRange.length > 0 else { return }

            let textRect = layoutManager.boundingRect(forGlyphRange: glyphRange, in: textContainer)
                .offsetBy(dx: origin.x, dy: origin.y)
            if textRect.contains(point) {
                found = (link, false)
                stop.pointee = true
            }
        }

        return found
    }

    private func drawLinkIcons(in dirtyRect: NSRect) {
        guard !isRawModeEnabled,
              let storage = textStorage,
              let layoutManager,
              let textContainer,
              storage.length > 0 else {
            return
        }

        let origin = textContainerOrigin
        let visibleGlyphRange = layoutManager.glyphRange(
            forBoundingRectWithoutAdditionalLayout: dirtyRect.offsetBy(dx: -origin.x, dy: -origin.y),
            in: textContainer
        )
        let visibleCharRange = layoutManager.characterRange(forGlyphRange: visibleGlyphRange, actualGlyphRange: nil)
        guard visibleCharRange.length > 0 else { return }

        let config = NSImage.SymbolConfiguration(pointSize: 15.0, weight: .semibold)
        guard let icon = NSImage(systemSymbolName: "arrow.up.right.circle.fill", accessibilityDescription: "Ouvrir le lien")?
            .withSymbolConfiguration(config) else {
            return
        }
        icon.isTemplate = true

        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }

        storage.enumerateAttribute(.valentineLink, in: visibleCharRange, options: []) { value, charRange, _ in
            guard value is ValentineRenderedLink,
                  let iconRect = linkIconRect(for: charRange),
                  iconRect.insetBy(dx: -2, dy: -2).intersects(dirtyRect) else {
                return
            }

            let tinted = icon.copy() as! NSImage
            tinted.lockFocus()
            ValentinePalette.linkNS.set()
            NSRect(origin: .zero, size: tinted.size).fill(using: .sourceAtop)
            tinted.unlockFocus()

            tinted.draw(in: iconRect)
        }
    }

    private func clampedLocationSkippingHiddenHeadingMarker(_ location: Int, previousLocation: Int) -> Int {
        guard let storage = textStorage, storage.length > 0 else { return location }
        let safeLoc = min(max(0, location), storage.length)
        let probeLoc = min(safeLoc, storage.length - 1)

        guard let heading = storage.attribute(.valentineHeading, at: probeLoc, effectiveRange: nil) as? ValentineRenderedHeading else {
            return safeLoc
        }

        let markerStart = heading.markerRange.location
        let markerEnd = NSMaxRange(heading.markerRange)

        // Si le curseur tombe à l'intérieur du préfixe `# ` (ou juste devant au début de la ligne)
        guard safeLoc >= markerStart && safeLoc < markerEnd else {
            return safeLoc
        }

        // Si on arrive depuis la droite (flèche gauche), on saute à la fin de la ligne précédente
        if previousLocation >= markerEnd {
            return max(0, heading.lineRange.location - 1)
        }

        // Sinon (clic, flèche droite, flèche haut/bas), on place le curseur sur la première lettre du titre
        return min(markerEnd, storage.length)
    }
}

