import AppKit
import Quartz
import UniformTypeIdentifiers

final class ValentineTextView: NSTextView, QLPreviewPanelDataSource, QLPreviewPanelDelegate {
    var activeDocumentURL: URL?
    var onRequestImageLayoutRefresh: ((NSRange) -> Void)?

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

    private let minimumHorizontalInset: CGFloat = 32
    private let defaultVerticalInset: CGFloat = 28
    private var columnOriginX: CGFloat = 48
    private var cachedDefaultSelectedTextAttributes: [NSAttributedString.Key: Any]?
    private var quickLookImageURL: URL?

    // Poignée contextuelle de cellule active/survolée dans les tableaux
    private var hoveredTableCellContext: ActiveTableCellContext?
    private lazy var tableCellHandleView: ValentineTableCellHandleView = {
        let view = ValentineTableCellHandleView()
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
    }

    override init(frame frameRect: NSRect, textContainer container: NSTextContainer?) {
        super.init(frame: frameRect, textContainer: container)
        configureImageDragAndDrop()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configureImageDragAndDrop()
    }

    private func configureImageDragAndDrop() {
        registerForDraggedTypes([
            .fileURL,
            .png,
            .tiff
        ])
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
        if TaskListRenderer.taskItemForCheckboxClick(at: point, in: self) != nil {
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

        if abs(textContainerInset.height - targetInsetY) > 1.0 {
            textContainerInset = NSSize(width: 0, height: targetInsetY)
        }
    }

    // MARK: - Poignée contextuelle de cellule de tableau

    func updateTableCellHandle() {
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

    // MARK: - Poignées Liquid Glass de redimensionnement

    func updateImageResizeHandles() {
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
                let created = ValentineImageResizeHandleView()
                addSubview(created)
                imageResizeHandles[key] = created
                handleView = created
                cursorRectsNeedUpdate = true
            }

            handleView.renderedImage = layout.rendered
                        handleView.updateAppearance()
            handleView.onDragBegan = { [weak self] rendered, windowPoint in
                self?.beginImageResize(for: rendered, at: windowPoint)
            }
            handleView.onDragChanged = { [weak self] windowPoint in
                self?.updateImageResize(at: windowPoint)
            }
            handleView.onDragEnded = { [weak self] in
                self?.endImageResize()
            }
            handleView.onDoubleClickReset = { [weak self] rendered in
                self?.resetImageSize(for: rendered)
            }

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
            let isResizing = activeResizeSession?.baseRendered.rawPath == key
            let shouldShow = isSelected || isHovered || isResizing

            let wasHidden = handleView.isHidden
            handleView.setHandleVisible(shouldShow, animated: !isResizing)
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

        activeResizeSession = ActiveImageResizeSession(
            baseRendered: rendered,
            startWindowPoint: windowPoint,
            startSize: rendered.imageSize,
            aspectRatio: ratio,
            maxAllowedWidth: maxAllowedWidth,
            currentSize: rendered.imageSize
        )
        updateImageResizeHandles()
        needsDisplay = true
    }

    private func updateImageResize(at windowPoint: NSPoint) {
        guard var session = activeResizeSession else { return }

        let deltaX = windowPoint.x - session.startWindowPoint.x
        let deltaY = session.startWindowPoint.y - windowPoint.y
        let projectedDelta = max(deltaX, deltaY / max(0.25, session.aspectRatio))

        let rawTargetWidth = session.startSize.width + projectedDelta
        let updatedRendered = session.baseRendered.withUpdatedDisplayWidth(
            rawTargetWidth,
            maxAllowedWidth: session.maxAllowedWidth
        )
        let newSize = updatedRendered.imageSize
        guard newSize != session.currentSize else { return }

        session.currentSize = newSize
        activeResizeSession = session

        applyLiveImageResizeLayout(updatedRendered)
        updateImageResizeHandles()
        needsDisplay = true
    }

    private func applyLiveImageResizeLayout(_ updatedRendered: ValentineRenderedImage) {
        guard let storage = textStorage,
              let layoutManager = layoutManager else {
            return
        }

        let range = NSIntersectionRange(updatedRendered.lineRange, NSRange(location: 0, length: storage.length))
        guard range.length > 0 else { return }

        let lineSpacing = ValentineTypographySettings.shared.snapshot.lineSpacing
        let paragraphStyle = ImageRenderer.makeParagraphStyle(for: updatedRendered, lineSpacing: lineSpacing)

        storage.beginEditing()
        storage.addAttributes([
            .valentineImage: updatedRendered,
            .paragraphStyle: paragraphStyle
        ], range: range)
        storage.endEditing()

        let invalidationRange = NSRange(location: range.location, length: storage.length - range.location)
        layoutManager.invalidateLayout(forCharacterRange: invalidationRange, actualCharacterRange: nil)
        layoutManager.ensureLayout(forCharacterRange: range)
        layoutManager.invalidateDisplay(forCharacterRange: invalidationRange)
    }

    private func endImageResize() {
        guard let session = activeResizeSession else { return }
        activeResizeSession = nil

        ValentineImageStore.shared.setCustomDisplayWidth(
            session.currentSize.width,
            for: session.baseRendered.rawPath
        )

        let updatedRendered = session.baseRendered.withUpdatedDisplayWidth(
            session.currentSize.width,
            maxAllowedWidth: session.maxAllowedWidth
        )
        applyLiveImageResizeLayout(updatedRendered)
        onRequestImageLayoutRefresh?(updatedRendered.lineRange)
        updateImageResizeHandles()
        window?.invalidateCursorRects(for: self)
        needsDisplay = true
    }

    private func resetImageSize(for rendered: ValentineRenderedImage) {
        ValentineImageStore.shared.setCustomDisplayWidth(nil, for: rendered.rawPath)
        onRequestImageLayoutRefresh?(rendered.lineRange)
        if let storage = textStorage, let layoutManager {
            let range = NSIntersectionRange(rendered.lineRange, NSRange(location: 0, length: storage.length))
            if range.length > 0 {
                let invalidationRange = NSRange(location: range.location, length: storage.length - range.location)
                layoutManager.invalidateLayout(forCharacterRange: invalidationRange, actualCharacterRange: nil)
                layoutManager.ensureLayout(forCharacterRange: range)
            }
        }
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

    // MARK: - Collage et glisser-déposer d'images (JPG / PNG)

    override func paste(_ sender: Any?) {
        if handleImagesFromPasteboard(NSPasteboard.general, at: selectedRange()) {
            return
        }
        super.paste(sender)
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        if canReadImageFromPasteboard(sender.draggingPasteboard) {
            return .copy
        }
        return super.draggingEntered(sender)
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        if canReadImageFromPasteboard(sender.draggingPasteboard) {
            let point = convert(sender.draggingLocation, from: nil)
            let dropCharIndex = characterIndexForInsertion(at: point)
            setSelectedRange(NSRange(location: dropCharIndex, length: 0))
            return .copy
        }
        return super.draggingUpdated(sender)
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let point = convert(sender.draggingLocation, from: nil)
        let dropCharIndex = characterIndexForInsertion(at: point)
        let targetRange = NSRange(location: dropCharIndex, length: 0)

        if handleImagesFromPasteboard(sender.draggingPasteboard, at: targetRange) {
            window?.makeFirstResponder(self)
            return true
        }
        return super.performDragOperation(sender)
    }

    func presentImagePickerPanel() {
        let panel = NSOpenPanel()
        panel.title = "Insérer une image"
        panel.prompt = "Insérer"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.png, .jpeg]

        let handleSelection: ([URL]) -> Void = { [weak self] urls in
            guard let self, !urls.isEmpty else { return }
            self.window?.makeFirstResponder(self)
            self.importAndInsertImageFiles(urls, at: self.selectedRange())
        }

        if let window {
            panel.beginSheetModal(for: window) { response in
                if response == .OK {
                    handleSelection(panel.urls)
                }
            }
        } else if panel.runModal() == .OK {
            handleSelection(panel.urls)
        }
    }

    private func canReadImageFromPasteboard(_ pasteboard: NSPasteboard) -> Bool {
        if let urls = supportedImageURLs(from: pasteboard), !urls.isEmpty {
            return true
        }
        return pasteboard.canReadObject(forClasses: [NSImage.self], options: nil)
    }

    private func supportedImageURLs(from pasteboard: NSPasteboard) -> [URL]? {
        let options: [NSPasteboard.ReadingOptionKey: Any] = [
            .urlReadingFileURLsOnly: true
        ]
        guard let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: options) as? [URL] else {
            return nil
        }
        let supported = urls.filter { ValentineImageStore.isSupportedImageURL($0) }
        return supported.isEmpty ? nil : supported
    }

    private func handleImagesFromPasteboard(_ pasteboard: NSPasteboard, at range: NSRange) -> Bool {
        if let fileURLs = supportedImageURLs(from: pasteboard) {
            importAndInsertImageFiles(fileURLs, at: range)
            return true
        }

        guard let images = pasteboard.readObjects(forClasses: [NSImage.self], options: nil) as? [NSImage],
              let firstImage = images.first else {
            return false
        }

        let preferredExt: String = {
            if let types = pasteboard.types,
               types.contains(NSPasteboard.PasteboardType("public.jpeg")),
               !types.contains(.png) {
                return "jpg"
            }
            return "png"
        }()

        guard let saved = try? ValentineImageStore.shared.saveImage(
            firstImage,
            preferredExtension: preferredExt,
            for: activeDocumentURL
        ) else {
            return false
        }

        insertMarkdownImageLinks([saved.relativeMarkdownPath], at: range)
        ValentineWorkspaceManager.shared.refresh()
        return true
    }

    private func importAndInsertImageFiles(_ urls: [URL], at range: NSRange) {
        var markdownPaths: [String] = []
        for url in urls where ValentineImageStore.isSupportedImageURL(url) {
            if let saved = try? ValentineImageStore.shared.importImageFile(from: url, for: activeDocumentURL) {
                markdownPaths.append(saved.relativeMarkdownPath)
            }
        }
        guard !markdownPaths.isEmpty else { return }
        insertMarkdownImageLinks(markdownPaths, at: range)
        ValentineWorkspaceManager.shared.refresh()
    }

    private func insertMarkdownImageLinks(_ relativePaths: [String], at range: NSRange) {
        guard let storage = textStorage else { return }
        let nsText = storage.string as NSString
        let safeLoc = min(max(0, range.location), nsText.length)
        let safeLength = min(range.length, nsText.length - safeLoc)
        let targetRange = NSRange(location: safeLoc, length: safeLength)

        let needsLeadingNewline = safeLoc > 0 && nsText.character(at: safeLoc - 1) != 10
        let afterLoc = safeLoc + safeLength
        let needsTrailingNewline = afterLoc < nsText.length && nsText.character(at: afterLoc) != 10

        let prefix = needsLeadingNewline ? "\n" : ""
        let suffix = needsTrailingNewline ? "\n" : ""
        let linksBlock = relativePaths.map { "![](\($0))" }.joined(separator: "\n")
        let insertion = "\(prefix)\(linksBlock)\(suffix)"

        if shouldChangeText(in: targetRange, replacementString: insertion) {
            storage.replaceCharacters(in: targetRange, with: insertion)
            didChangeText()
            let caretLocation = targetRange.location + (insertion as NSString).length
            setSelectedRange(NSRange(location: caretLocation, length: 0))
            scrollRangeToVisible(NSRange(location: caretLocation, length: 0))
            DispatchQueue.main.async { [weak self] in
                self?.updateImageResizeHandles()
                self?.needsDisplay = true
            }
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
            TaskListRenderer.drawCheckboxes(in: self, dirtyRect: dirtyRect)

            let resizeOverride: (rawPath: String, size: CGSize)? = activeResizeSession.map {
                (rawPath: $0.baseRendered.rawPath, size: $0.currentSize)
            }
            ImageRenderer.drawImages(in: self, dirtyRect: dirtyRect, activeResizeOverride: resizeOverride)

            super.draw(dirtyRect)
        }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)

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
        
        if event.clickCount == 1,
           let targetLocation = TableRenderer.insertionLocation(forClickAt: point, in: self) {
            window?.makeFirstResponder(self)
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

    override func keyDown(with event: NSEvent) {
            if event.keyCode == 49,
               selectedRange().length > 0,
               let selectedImage = ImageRenderer.selectedRenderedImage(in: self),
               selectedRange() == selectedImage.lineRange {
                openQuickLook(for: selectedImage.resolvedURL)
                return
            }

            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)

            // ⌥↑ / ⌥↓ : Déplacer la ligne ou la sélection vers le haut / bas
            if flags == [.option, .numericPad, .function] || flags == [.option, .function] || flags == [.option] {
                if event.keyCode == 126 { // Flèche haut
                    if moveSelectedLines(direction: .up) {
                        return
                    }
                } else if event.keyCode == 125 { // Flèche bas
                    if moveSelectedLines(direction: .down) {
                        return
                    }
                }
            }

            // ⌘/ (AZERTY Shift+⌘+: ou clavier QWERTY ⌘/) : Commenter / décommenter (%% ... %%)
            if flags.contains(.command),
               !flags.contains(.option),
               !flags.contains(.control),
               event.charactersIgnoringModifiers == "/" || event.characters == "/" {
                if toggleMarkdownComment() {
                    return
                }
            }

        // Auto-fermeture intelligente des paires (, [, {, «, ` (y compris via Option sur clavier AZERTY)
                if flags.subtracting([.shift, .option, .capsLock]).isEmpty,
                   let typed = event.characters,
                   typed.count == 1,
                   handleSmartPairTyping(typed) {
                    return
                }

            super.keyDown(with: event)
        }
    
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

        updateTableCellHandle()
    }

    // MARK: - Quick Look & actions contextuelles d'image

    private func openQuickLook(for url: URL) {
        quickLookImageURL = url
        guard let panel = QLPreviewPanel.shared() else { return }
        if panel.isVisible {
            panel.reloadData()
        } else {
            panel.makeKeyAndOrderFront(nil)
        }
    }

    override func acceptsPreviewPanelControl(_ panel: QLPreviewPanel!) -> Bool {
        true
    }

    override func beginPreviewPanelControl(_ panel: QLPreviewPanel!) {
        panel.dataSource = self
        panel.delegate = self
    }

    override func endPreviewPanelControl(_ panel: QLPreviewPanel!) {
        panel.dataSource = nil
        panel.delegate = nil
    }

    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int {
        quickLookImageURL != nil ? 1 : 0
    }

    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> (any QLPreviewItem)! {
        quickLookImageURL as NSURL?
    }

    private func promptEditCaption(for rendered: ValentineRenderedImage) {
        let alert = NSAlert()
        alert.messageText = "Légende de l'image"
        alert.informativeText = "Ce texte s'affiche sous l'image et sert d'attribut alt en Markdown."
        alert.addButton(withTitle: "Enregistrer")
        alert.addButton(withTitle: "Annuler")

        let textField = NSTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
        textField.stringValue = rendered.altText
        textField.placeholderString = "Description ou légende…"
        alert.accessoryView = textField

        let applyCaption: () -> Void = { [weak self] in
            guard let self, let storage = self.textStorage else { return }
            let cleanCaption = textField.stringValue
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "]", with: "")
                .replacingOccurrences(of: "\n", with: " ")

            let replacement = "![\(cleanCaption)](\(rendered.rawPath))"
            if self.shouldChangeText(in: rendered.lineRange, replacementString: replacement) {
                storage.replaceCharacters(in: rendered.lineRange, with: replacement)
                self.didChangeText()
            }
        }

        if let window {
            alert.beginSheetModal(for: window) { response in
                if response == .alertFirstButtonReturn {
                    applyCaption()
                }
            }
        } else if alert.runModal() == .alertFirstButtonReturn {
            applyCaption()
        }
    }

    @objc private func revealContextImageInFinder(_ sender: NSMenuItem) {
        guard let url = sender.representedObject as? URL else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    @objc private func copyContextImage(_ sender: NSMenuItem) {
        guard let url = sender.representedObject as? URL,
              let image = NSImage(contentsOf: url) else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.writeObjects([image])
    }

    @objc private func editContextImageCaption(_ sender: NSMenuItem) {
        guard let selected = ImageRenderer.selectedRenderedImage(in: self) else { return }
        promptEditCaption(for: selected)
    }

    @objc private func resetContextImageSize(_ sender: NSMenuItem) {
        guard let selected = ImageRenderer.selectedRenderedImage(in: self) else { return }
        resetImageSize(for: selected)
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let point = convert(event.locationInWindow, from: nil)
        let clickedImage = ImageRenderer.renderedImage(at: point, in: self)
        if let clickedImage {
            window?.makeFirstResponder(self)
            setSelectedRange(clickedImage.lineRange)
            updateImageResizeHandles()
            needsDisplay = true
        }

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

        if let clickedImage {
            let captionItem = NSMenuItem(
                title: "Modifier la légende…",
                action: #selector(editContextImageCaption(_:)),
                keyEquivalent: ""
            )
            captionItem.target = self

            let resetSizeItem = NSMenuItem(
                title: "Taille par défaut",
                action: #selector(resetContextImageSize(_:)),
                keyEquivalent: ""
            )
            resetSizeItem.target = self
            resetSizeItem.isEnabled = ValentineImageStore.shared.customDisplayWidth(for: clickedImage.rawPath) != nil

            let copyImageItem = NSMenuItem(
                title: "Copier l'image",
                action: #selector(copyContextImage(_:)),
                keyEquivalent: ""
            )
            copyImageItem.target = self
            copyImageItem.representedObject = clickedImage.resolvedURL

            let revealItem = NSMenuItem(
                title: "Révéler dans le Finder",
                action: #selector(revealContextImageInFinder(_:)),
                keyEquivalent: ""
            )
            revealItem.target = self
            revealItem.representedObject = clickedImage.resolvedURL

            menu.insertItem(NSMenuItem.separator(), at: 0)
            menu.insertItem(revealItem, at: 0)
            menu.insertItem(copyImageItem, at: 0)
            menu.insertItem(resetSizeItem, at: 0)
            menu.insertItem(captionItem, at: 0)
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

// MARK: - Raccourcis clavier d'édition (⌥↑ / ⌥↓, ⌘/ et auto-fermeture)

private extension ValentineTextView {
    enum LineMoveDirection {
        case up
        case down
    }
    
    @discardableResult
    func moveSelectedLines(direction: LineMoveDirection) -> Bool {
        guard isEditable, let storage = textStorage else { return false }
        
        let nsText = storage.string as NSString
        guard nsText.length > 0 else { return false }
        
        let selection = selectedRange()
        guard !TableRenderer.isLocationInsideTable(selection.location, in: self) else {
            return false
        }
        
        let blockRange = nsText.lineRange(for: selection)
        let selectionOffsetInBlock = selection.location - blockRange.location
        
        switch direction {
        case .up:
            guard blockRange.location > 0 else { return true }
            let prevLineRange = nsText.lineRange(for: NSRange(location: blockRange.location - 1, length: 0))
            let combinedRange = NSRange(location: prevLineRange.location, length: prevLineRange.length + blockRange.length)
            
            let prevText = nsText.substring(with: prevLineRange)
            let blockText = nsText.substring(with: blockRange)
            
            let swappedText: String
            let newBlockStart: Int
            if blockText.hasSuffix("\n") {
                swappedText = blockText + prevText
                newBlockStart = prevLineRange.location
            } else {
                // La ligne déplacée était la dernière du document (sans \n final)
                let cleanPrev = prevText.hasSuffix("\n") ? String(prevText.dropLast()) : prevText
                swappedText = blockText + "\n" + cleanPrev
                newBlockStart = prevLineRange.location
            }
            
            if shouldChangeText(in: combinedRange, replacementString: swappedText) {
                storage.replaceCharacters(in: combinedRange, with: swappedText)
                didChangeText()
                let newSelection = NSRange(location: newBlockStart + selectionOffsetInBlock, length: selection.length)
                setSelectedRange(newSelection)
                scrollRangeToVisible(newSelection)
                centerCurrentLineIfNeeded(animated: false)
            }
            return true
            
        case .down:
            let blockEnd = NSMaxRange(blockRange)
            guard blockEnd < nsText.length else { return true }
            let nextLineRange = nsText.lineRange(for: NSRange(location: blockEnd, length: 0))
            let combinedRange = NSRange(location: blockRange.location, length: blockRange.length + nextLineRange.length)
            
            let blockText = nsText.substring(with: blockRange)
            let nextText = nsText.substring(with: nextLineRange)
            
            let swappedText: String
            let newBlockStart: Int
            if nextText.hasSuffix("\n") {
                swappedText = nextText + blockText
                newBlockStart = blockRange.location + (nextText as NSString).length
            } else {
                // La ligne suivante est la dernière du document (sans \n final)
                let cleanBlock = blockText.hasSuffix("\n") ? String(blockText.dropLast()) : blockText
                swappedText = nextText + "\n" + cleanBlock
                newBlockStart = blockRange.location + (nextText as NSString).length + 1
            }
            
            if shouldChangeText(in: combinedRange, replacementString: swappedText) {
                storage.replaceCharacters(in: combinedRange, with: swappedText)
                didChangeText()
                let newSelection = NSRange(location: newBlockStart + selectionOffsetInBlock, length: selection.length)
                setSelectedRange(newSelection)
                scrollRangeToVisible(newSelection)
                centerCurrentLineIfNeeded(animated: false)
            }
            return true
        }
    }
    
    @discardableResult
    func toggleMarkdownComment() -> Bool {
        guard isEditable, let storage = textStorage else { return false }
        
        let nsText = storage.string as NSString
        let selection = selectedRange()
        
        // Cas 1 : Sélection active -> entoure ou retire %% ... %%
        if selection.length > 0 {
            let selectedText = nsText.substring(with: selection)
            
            // Déjà encadré à l'intérieur de la sélection
            if selectedText.hasPrefix("%%") && selectedText.hasSuffix("%%") && selectedText.count >= 4 {
                let inner = String(selectedText.dropFirst(2).dropLast(2))
                if shouldChangeText(in: selection, replacementString: inner) {
                    storage.replaceCharacters(in: selection, with: inner)
                    didChangeText()
                    setSelectedRange(NSRange(location: selection.location, length: (inner as NSString).length))
                }
                return true
            }
            
            // Déjà encadré juste à l'extérieur de la sélection
            if selection.location >= 2 && NSMaxRange(selection) + 2 <= nsText.length {
                let outerRange = NSRange(location: selection.location - 2, length: selection.length + 4)
                let outerText = nsText.substring(with: outerRange)
                if outerText.hasPrefix("%%") && outerText.hasSuffix("%%") {
                    if shouldChangeText(in: outerRange, replacementString: selectedText) {
                        storage.replaceCharacters(in: outerRange, with: selectedText)
                        didChangeText()
                        setSelectedRange(NSRange(location: outerRange.location, length: selection.length))
                    }
                    return true
                }
            }
            
            let wrapped = "%%\(selectedText)%%"
            if shouldChangeText(in: selection, replacementString: wrapped) {
                storage.replaceCharacters(in: selection, with: wrapped)
                didChangeText()
                setSelectedRange(NSRange(location: selection.location + 2, length: selection.length))
            }
            return true
        }
        
        // Cas 2 : Curseur sans sélection -> commente ou décommente la ligne courante
        let lineRange = nsText.lineRange(for: selection)
        let rawLine = nsText.substring(with: lineRange)
        let hasNewline = rawLine.hasSuffix("\n")
        let lineBody = hasNewline ? String(rawLine.dropLast()) : rawLine
        let trimmed = lineBody.trimmingCharacters(in: .whitespaces)
        
        let leadingSpacesCount = lineBody.prefix(while: { $0 == " " || $0 == "\t" }).count
        let leadingSpaces = String(lineBody.prefix(leadingSpacesCount))
        
        let newLineBody: String
        let caretDelta: Int
        if trimmed.hasPrefix("%%") && trimmed.hasSuffix("%%") && trimmed.count >= 4 {
            let uncommented = String(trimmed.dropFirst(2).dropLast(2)).trimmingCharacters(in: .whitespaces)
            newLineBody = leadingSpaces + uncommented
            caretDelta = -2
        } else {
            newLineBody = "\(leadingSpaces)%%\(trimmed)%%"
            caretDelta = 2
        }
        
        let replacement = hasNewline ? (newLineBody + "\n") : newLineBody
        if shouldChangeText(in: lineRange, replacementString: replacement) {
            storage.replaceCharacters(in: lineRange, with: replacement)
            didChangeText()
            let maxCaret = lineRange.location + (newLineBody as NSString).length
            let nextCaret = min(max(lineRange.location, selection.location + caretDelta), maxCaret)
            setSelectedRange(NSRange(location: nextCaret, length: 0))
        }
        return true
    }
    
    func handleSmartPairTyping(_ char: String) -> Bool {
            guard isEditable, let storage = textStorage else { return false }
            
            let pairs: [String: String] = [
                "[": "]",
                "{": "}",
                "`": "`"
            ]
            let wrapOnlyPairs: [String: String] = [
                "(": ")",
                "\"": "\"",
                "'": "'",
                "«": "»"
            ]
            let closingChars: Set<String> = ["]", "}", "`"]
            
            let nsText = storage.string as NSString
            let selection = selectedRange()
            
            // 1. Saut par-dessus le caractère fermant pour ], }, `
            if selection.length == 0,
               closingChars.contains(char),
               selection.location < nsText.length {
                let nextChar = nsText.substring(with: NSRange(location: selection.location, length: 1))
                if nextChar == char {
                    setSelectedRange(NSRange(location: selection.location + 1, length: 0))
                    return true
                }
            }
            
        // 2. Guillemets typographiques français « … » lors de la frappe de "
                if char == "\"", ValentineTypographySettings.shared.isFrenchQuotesEnabled {
                    let opening = "«"
                    let closing = "»"
                    let innerPadding = "\u{00A0}" // Espace insécable typographique française
                    
                    if selection.length > 0 {
                        let selectedText = nsText.substring(with: selection)
                        let wrapped = "\(opening)\(innerPadding)\(selectedText)\(innerPadding)\(closing)"
                        if shouldChangeText(in: selection, replacementString: wrapped) {
                            storage.replaceCharacters(in: selection, with: wrapped)
                            didChangeText()
                            let offset = (opening as NSString).length + (innerPadding as NSString).length
                            setSelectedRange(NSRange(location: selection.location + offset, length: selection.length))
                        }
                    } else {
                        // Vérifie s'il existe un « non fermé sur la ligne courante avant le curseur
                        let lineRange = nsText.lineRange(for: NSRange(location: selection.location, length: 0))
                        let beforeLength = selection.location - lineRange.location
                        let textBeforeCaret = beforeLength > 0
                            ? nsText.substring(with: NSRange(location: lineRange.location, length: beforeLength))
                            : ""
                        let lastOpen = textBeforeCaret.range(of: opening, options: .backwards)?.lowerBound
                        let lastClose = textBeforeCaret.range(of: closing, options: .backwards)?.lowerBound
                        let hasUnclosedFrenchQuote: Bool = {
                            guard let lastOpen else { return false }
                            guard let lastClose else { return true }
                            return lastOpen > lastClose
                        }()
                        
                        if hasUnclosedFrenchQuote {
                            // Évite un double espace si l'utilisateur a déjà tapé un espace avant de fermer
                            let endsWithSpace = textBeforeCaret.hasSuffix(" ") || textBeforeCaret.hasSuffix(innerPadding)
                            let closingText = endsWithSpace ? closing : "\(innerPadding)\(closing)"
                            if shouldChangeText(in: selection, replacementString: closingText) {
                                storage.replaceCharacters(in: selection, with: closingText)
                                didChangeText()
                                let offset = (closingText as NSString).length
                                setSelectedRange(NSRange(location: selection.location + offset, length: 0))
                            }
                        } else {
                            let openingText = "\(opening)\(innerPadding)"
                            if shouldChangeText(in: selection, replacementString: openingText) {
                                storage.replaceCharacters(in: selection, with: openingText)
                                didChangeText()
                                let offset = (openingText as NSString).length
                                setSelectedRange(NSRange(location: selection.location + offset, length: 0))
                            }
                        }
                    }
                    return true
                }
            
            // 3. Encadrement d'une sélection active avec (, ", ' ou « (sans auto-fermeture sans sélection)
            if let wrapClosing = wrapOnlyPairs[char] {
                guard selection.length > 0 else { return false }
                let selectedText = nsText.substring(with: selection)
                let wrapped = "\(char)\(selectedText)\(wrapClosing)"
                if shouldChangeText(in: selection, replacementString: wrapped) {
                    storage.replaceCharacters(in: selection, with: wrapped)
                    didChangeText()
                    let offset = (char as NSString).length
                    setSelectedRange(NSRange(location: selection.location + offset, length: selection.length))
                }
                return true
            }
            
            // 4. Auto-fermeture des paires restantes ([, {, `)
            guard let closing = pairs[char] else { return false }
            
            if selection.length > 0 {
                let selectedText = nsText.substring(with: selection)
                let wrapped = "\(char)\(selectedText)\(closing)"
                if shouldChangeText(in: selection, replacementString: wrapped) {
                    storage.replaceCharacters(in: selection, with: wrapped)
                    didChangeText()
                    let offset = (char as NSString).length
                    setSelectedRange(NSRange(location: selection.location + offset, length: selection.length))
                }
                return true
            } else {
                // Évite le triple backtick (blocs de code ```) si deux backticks précèdent déjà
                if char == "`", selection.location >= 2 {
                    let prevTwo = nsText.substring(with: NSRange(location: selection.location - 2, length: 2))
                    if prevTwo == "``" {
                        return false
                    }
                }
                
                let pairText = "\(char)\(closing)"
                if shouldChangeText(in: selection, replacementString: pairText) {
                    storage.replaceCharacters(in: selection, with: pairText)
                    didChangeText()
                    let offset = (char as NSString).length
                    setSelectedRange(NSRange(location: selection.location + offset, length: 0))
                }
                return true
            }
        }
    
    // MARK: - Bouton contextuel de cellule de tableau
    
    private final class ValentineTableCellHandleView: NSView {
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
        
        private var activeAccentColor: NSColor {
            ValentineTypographySettings.shared.snapshot.accentColor
        }
        
        private var isDosBlue: Bool {
            ValentineTypographySettings.shared.backgroundPreset == .dosBlue
        }
        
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
        
        private var activePreset: ValentineBackgroundPreset {
                    ValentineTypographySettings.shared.backgroundPreset
                }
                
                func updateAppearance() {
                    let accent = activeAccentColor
                    let preset = activePreset
                    let isHighlighted = isHovered || isPressed || isMenuOpen
                    
                    effectiveAppearance.performAsCurrentDrawingAppearance {
                        switch preset {
                        case .dosBlue:
                            let dosNavy = NSColor(calibratedRed: 0.0, green: 0.0, blue: 0.45, alpha: 1.0)
                            let dosBg = NSColor(calibratedRed: 0.0, green: 0.0, blue: 0.667, alpha: 1.0)
                            let yellowHighlight = NSColor(calibratedRed: 1.0, green: 1.0, blue: 0.333, alpha: 1.0)
                            
                            if isPressed || isMenuOpen {
                                applyBackgroundTint(yellowHighlight, borderColor: yellowHighlight, iconColor: dosBg)
                            } else if isHovered {
                                applyBackgroundTint(accent, borderColor: .white, iconColor: dosBg)
                            } else {
                                applyBackgroundTint(dosNavy.withAlphaComponent(0.92), borderColor: accent.withAlphaComponent(0.65), iconColor: accent)
                            }
                            
                        case .wordStar:
                            let wsBar = NSColor(calibratedWhite: 0.12, alpha: 1.0)
                            let wsBlack = NSColor(calibratedWhite: 0.0, alpha: 1.0)
                            let wsLightGray = NSColor(calibratedWhite: 0.667, alpha: 1.0)
                            
                            if isHighlighted {
                                let activeFill = (isPressed || isMenuOpen) ? accent : NSColor(calibratedWhite: 0.84, alpha: 1.0)
                                applyBackgroundTint(activeFill, borderColor: accent, iconColor: wsBlack)
                            } else {
                                applyBackgroundTint(wsBar.withAlphaComponent(0.94), borderColor: wsLightGray.withAlphaComponent(0.60), iconColor: wsLightGray)
                            }
                            
                        case .greenPhosphor:
                            let crtBar = NSColor(calibratedRed: 0.035, green: 0.085, blue: 0.045, alpha: 1.0)
                            let crtBg = NSColor(calibratedRed: 0.020, green: 0.047, blue: 0.024, alpha: 1.0)
                            let phosphor = NSColor(calibratedRed: 0.200, green: 1.0, blue: 0.400, alpha: 1.0)
                            
                            if isHighlighted {
                                let activeFill = (isPressed || isMenuOpen) ? accent : phosphor
                                applyBackgroundTint(activeFill, borderColor: accent, iconColor: crtBg)
                            } else {
                                applyBackgroundTint(crtBar.withAlphaComponent(0.94), borderColor: phosphor.withAlphaComponent(0.55), iconColor: accent)
                            }
                            
                        case .amberTerminal:
                            let crtBar = NSColor(calibratedRed: 0.105, green: 0.065, blue: 0.015, alpha: 1.0)
                            let crtBg = NSColor(calibratedRed: 0.059, green: 0.035, blue: 0.008, alpha: 1.0)
                            let amber = NSColor(calibratedRed: 1.0, green: 0.690, blue: 0.0, alpha: 1.0)
                            
                            if isHighlighted {
                                let activeFill = (isPressed || isMenuOpen) ? accent : amber
                                applyBackgroundTint(activeFill, borderColor: accent, iconColor: crtBg)
                            } else {
                                applyBackgroundTint(crtBar.withAlphaComponent(0.94), borderColor: amber.withAlphaComponent(0.55), iconColor: accent)
                            }
                            
                        case .macintosh1984:
                            if isHighlighted {
                                applyBackgroundTint(.black, borderColor: .black, iconColor: .white)
                            } else {
                                applyBackgroundTint(.white, borderColor: NSColor.black.withAlphaComponent(0.55), iconColor: .black)
                            }
                            
                        case .valentine:
                            let ivory = NSColor(calibratedRed: 0.969, green: 0.953, blue: 0.910, alpha: 0.95)
                            if isHighlighted {
                                applyBackgroundTint(accent, borderColor: accent, iconColor: .white)
                            } else {
                                applyBackgroundTint(ivory, borderColor: accent.withAlphaComponent(0.45), iconColor: accent)
                            }
                            
                        case .system:
                            if #available(macOS 26.0, *), let glass = glassEffectView as? NSGlassEffectView {
                                glass.tintColor = nil
                            }
                            if isPressed || isMenuOpen {
                                layer?.backgroundColor = accent.withAlphaComponent(0.18).cgColor
                                layer?.borderColor = accent.withAlphaComponent(0.65).cgColor
                                button.contentTintColor = accent
                            } else if isHovered {
                                layer?.backgroundColor = accent.withAlphaComponent(0.11).cgColor
                                layer?.borderColor = accent.withAlphaComponent(0.45).cgColor
                                button.contentTintColor = accent
                            } else {
                                layer?.backgroundColor = NSColor.controlBackgroundColor.withAlphaComponent(0.82).cgColor
                                layer?.borderColor = NSColor.labelColor.withAlphaComponent(0.22).cgColor
                                button.contentTintColor = .labelColor
                            }
                        }
                    }
                }
                
                private func applyBackgroundTint(_ fillColor: NSColor, borderColor: NSColor, iconColor: NSColor) {
                    layer?.backgroundColor = fillColor.cgColor
                    layer?.borderColor = borderColor.cgColor
                    button.contentTintColor = iconColor
                    if #available(macOS 26.0, *), let glass = glassEffectView as? NSGlassEffectView {
                        glass.tintColor = fillColor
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
    
    // MARK: - Bouton poignée Liquid Glass (images)
        
        private final class ValentineImageResizeHandleView: NSView {
            var renderedImage: ValentineRenderedImage?
            var onDragBegan: ((ValentineRenderedImage, NSPoint) -> Void)?
            var onDragChanged: ((NSPoint) -> Void)?
            var onDragEnded: (() -> Void)?
            var onDoubleClickReset: ((ValentineRenderedImage) -> Void)?
            
            private(set) var isPointerInside = false
            private var isDragging = false
            private var trackingArea: NSTrackingArea?
            private let iconView = NSImageView()
            private var glassEffectView: NSView?
            private var visualEffectView: NSVisualEffectView?
            
            private var activeAccentColor: NSColor {
                ValentineTypographySettings.shared.snapshot.accentColor
            }
            
            private var activePreset: ValentineBackgroundPreset {
                ValentineTypographySettings.shared.backgroundPreset
            }
            
            static var grabHoverCursor: NSCursor { .openHand }
            static var grabbingDragCursor: NSCursor { .closedHand }
            
            convenience init() {
                self.init(frame: .zero)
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
                alphaValue = 0
                isHidden = true
                toolTip = "Glisser pour redimensionner (double-clic pour réinitialiser)"
                
                let cornerRadius = ImageRenderer.handleSize / 2
                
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
                    visualEffect.material = .hudWindow
                    visualEffect.blendingMode = .withinWindow
                    visualEffect.state = .active
                    visualEffect.wantsLayer = true
                    visualEffect.layer?.cornerRadius = cornerRadius
                    visualEffect.layer?.masksToBounds = true
                    addSubview(visualEffect)
                    visualEffectView = visualEffect
                }
                
                layer?.cornerRadius = cornerRadius
                layer?.borderWidth = 0.75
                layer?.shadowColor = NSColor.black.cgColor
                layer?.shadowOpacity = 0.16
                layer?.shadowRadius = 3.0
                layer?.shadowOffset = CGSize(width: 0, height: -1)
                
                let symbolConfig = NSImage.SymbolConfiguration(pointSize: 10.5, weight: .semibold)
                iconView.image = NSImage(
                    systemSymbolName: "arrow.up.left.and.arrow.down.right",
                    accessibilityDescription: "Redimensionner l'image"
                )?.withSymbolConfiguration(symbolConfig)
                iconView.translatesAutoresizingMaskIntoConstraints = false
                addSubview(iconView)
                
                NSLayoutConstraint.activate([
                    iconView.centerXAnchor.constraint(equalTo: centerXAnchor),
                    iconView.centerYAnchor.constraint(equalTo: centerYAnchor)
                ])
                
                updateAppearance()
            }
            
            override func viewDidChangeEffectiveAppearance() {
                super.viewDidChangeEffectiveAppearance()
                updateAppearance()
            }
            
            func updateAppearance() {
                let accent = activeAccentColor
                let preset = activePreset
                let isHighlighted = isPointerInside || isDragging
                
                effectiveAppearance.performAsCurrentDrawingAppearance {
                    switch preset {
                    case .dosBlue:
                        let dosNavy = NSColor(calibratedRed: 0.0, green: 0.0, blue: 0.45, alpha: 1.0)
                        let dosBg = NSColor(calibratedRed: 0.0, green: 0.0, blue: 0.667, alpha: 1.0)
                        let yellowHighlight = NSColor(calibratedRed: 1.0, green: 1.0, blue: 0.333, alpha: 1.0)
                        
                        if isDragging {
                            applyBackgroundTint(yellowHighlight, borderColor: yellowHighlight, iconColor: dosBg)
                        } else if isPointerInside {
                            applyBackgroundTint(accent, borderColor: .white, iconColor: dosBg)
                        } else {
                            applyBackgroundTint(dosNavy.withAlphaComponent(0.92), borderColor: accent.withAlphaComponent(0.75), iconColor: accent)
                        }
                        
                    case .wordStar:
                        let wsBar = NSColor(calibratedWhite: 0.12, alpha: 1.0)
                        let wsBlack = NSColor(calibratedWhite: 0.0, alpha: 1.0)
                        let wsLightGray = NSColor(calibratedWhite: 0.667, alpha: 1.0)
                        
                        if isHighlighted {
                            let fill = isDragging ? accent : NSColor(calibratedWhite: 0.84, alpha: 1.0)
                            applyBackgroundTint(fill, borderColor: accent, iconColor: wsBlack)
                        } else {
                            applyBackgroundTint(wsBar.withAlphaComponent(0.94), borderColor: wsLightGray.withAlphaComponent(0.65), iconColor: wsLightGray)
                        }
                        
                    case .greenPhosphor:
                        let crtBar = NSColor(calibratedRed: 0.035, green: 0.085, blue: 0.045, alpha: 1.0)
                        let crtBg = NSColor(calibratedRed: 0.020, green: 0.047, blue: 0.024, alpha: 1.0)
                        let phosphor = NSColor(calibratedRed: 0.200, green: 1.0, blue: 0.400, alpha: 1.0)
                        
                        if isHighlighted {
                            let fill = isDragging ? accent : phosphor
                            applyBackgroundTint(fill, borderColor: accent, iconColor: crtBg)
                        } else {
                            applyBackgroundTint(crtBar.withAlphaComponent(0.94), borderColor: phosphor.withAlphaComponent(0.55), iconColor: accent)
                        }
                        
                    case .amberTerminal:
                        let crtBar = NSColor(calibratedRed: 0.105, green: 0.065, blue: 0.015, alpha: 1.0)
                        let crtBg = NSColor(calibratedRed: 0.059, green: 0.035, blue: 0.008, alpha: 1.0)
                        let amber = NSColor(calibratedRed: 1.0, green: 0.690, blue: 0.0, alpha: 1.0)
                        
                        if isHighlighted {
                            let fill = isDragging ? accent : amber
                            applyBackgroundTint(fill, borderColor: accent, iconColor: crtBg)
                        } else {
                            applyBackgroundTint(crtBar.withAlphaComponent(0.94), borderColor: amber.withAlphaComponent(0.55), iconColor: accent)
                        }
                        
                    case .macintosh1984:
                        if isHighlighted {
                            applyBackgroundTint(.black, borderColor: .black, iconColor: .white)
                        } else {
                            applyBackgroundTint(.white, borderColor: NSColor.black.withAlphaComponent(0.55), iconColor: .black)
                        }
                        
                    case .valentine:
                        let ivory = NSColor(calibratedRed: 0.969, green: 0.953, blue: 0.910, alpha: 0.95)
                        if isHighlighted {
                            applyBackgroundTint(accent, borderColor: accent, iconColor: .white)
                        } else {
                            applyBackgroundTint(ivory, borderColor: accent.withAlphaComponent(0.45), iconColor: accent)
                        }
                        
                    case .system:
                        if #available(macOS 26.0, *), let glass = glassEffectView as? NSGlassEffectView {
                            glass.tintColor = nil
                        }
                        if isDragging {
                            layer?.backgroundColor = accent.withAlphaComponent(0.20).cgColor
                            layer?.borderColor = accent.withAlphaComponent(0.70).cgColor
                            iconView.contentTintColor = accent
                        } else if isPointerInside {
                            layer?.backgroundColor = accent.withAlphaComponent(0.12).cgColor
                            layer?.borderColor = accent.withAlphaComponent(0.50).cgColor
                            iconView.contentTintColor = accent
                        } else {
                            layer?.backgroundColor = NSColor.controlBackgroundColor.withAlphaComponent(0.84).cgColor
                            layer?.borderColor = NSColor.labelColor.withAlphaComponent(0.22).cgColor
                            iconView.contentTintColor = .labelColor
                        }
                    }
                }
            }
            
            private func applyBackgroundTint(_ fillColor: NSColor, borderColor: NSColor, iconColor: NSColor) {
                layer?.backgroundColor = fillColor.cgColor
                layer?.borderColor = borderColor.cgColor
                iconView.contentTintColor = iconColor
                if #available(macOS 26.0, *), let glass = glassEffectView as? NSGlassEffectView {
                    glass.tintColor = fillColor
                }
            }
            
            func setHandleVisible(_ visible: Bool, animated: Bool) {
                let targetAlpha: CGFloat = visible ? 1.0 : 0.0
                guard abs(alphaValue - targetAlpha) > 0.01 || isHidden == visible else { return }
                
                if visible {
                    isHidden = false
                }
                
                if animated {
                    NSAnimationContext.runAnimationGroup { context in
                        context.duration = 0.16
                        context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                        self.animator().alphaValue = targetAlpha
                    } completionHandler: { [weak self] in
                        if targetAlpha == 0 {
                            self?.isHidden = true
                        }
                    }
                } else {
                    alphaValue = targetAlpha
                    isHidden = !visible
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
                addCursorRect(bounds, cursor: Self.grabHoverCursor)
            }
            
            override func cursorUpdate(with event: NSEvent) {
                Self.grabHoverCursor.set()
            }
            
            override func mouseEntered(with event: NSEvent) {
                isPointerInside = true
                updateAppearance()
                Self.grabHoverCursor.set()
                (superview as? ValentineTextView)?.updateImageResizeHandles()
            }
            
            override func mouseExited(with event: NSEvent) {
                isPointerInside = false
                updateAppearance()
                NSCursor.iBeam.set()
                (superview as? ValentineTextView)?.updateImageResizeHandles()
            }
            
            override func mouseDown(with event: NSEvent) {
                guard let renderedImage else { return }
                if event.clickCount == 2 {
                    onDoubleClickReset?(renderedImage)
                    return
                }
                
                isDragging = true
                updateAppearance()
                Self.grabbingDragCursor.push()
                defer { NSCursor.pop() }
                
                onDragBegan?(renderedImage, event.locationInWindow)
                
                guard let window else { return }
                var keepTracking = true
                while keepTracking {
                    guard let nextEvent = window.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) else { break }
                    switch nextEvent.type {
                    case .leftMouseDragged:
                        Self.grabbingDragCursor.set()
                        onDragChanged?(nextEvent.locationInWindow)
                    case .leftMouseUp:
                        keepTracking = false
                    default:
                        break
                    }
                }
                
                isDragging = false
                updateAppearance()
                onDragEnded?()
            }
        }
    }
