import SwiftUI
import AppKit
import Combine

extension Notification.Name {
    static let valentineReplaceDocumentText = Notification.Name("valentineReplaceDocumentText")
}

struct ValentineEditorView: View {
    @Binding var text: String
    @Binding var isModified: Bool
    var fileURL: URL? = nil
    var isFocusModeEnabled: Bool = false
    var isPreviewModeEnabled: Bool = false
    var isRawModeEnabled: Bool = false
    @Binding var scrollProgress: Double

    init(
        text: Binding<String>,
        isModified: Binding<Bool>,
        fileURL: URL? = nil,
        isFocusModeEnabled: Bool = false,
        isPreviewModeEnabled: Bool = false,
        isRawModeEnabled: Bool = false,
        scrollProgress: Binding<Double> = .constant(0)
    ) {
        self._text = text
        self._isModified = isModified
        self.fileURL = fileURL
        self.isFocusModeEnabled = isFocusModeEnabled
        self.isPreviewModeEnabled = isPreviewModeEnabled
        self.isRawModeEnabled = isRawModeEnabled
        self._scrollProgress = scrollProgress
    }

    @StateObject private var selectionOverlay = ValentineSelectionOverlayState()
    @StateObject private var findController = ValentineFindController()
    @ObservedObject private var typography = ValentineTypographySettings.shared
    @State private var isQuickJumpPresented = false
    @State private var quickJumpHeadings: [QuickHeadingItem] = []

    var body: some View {
        ZStack(alignment: .topLeading) {
            ValentineEditorRepresentable(
                text: $text,
                isModified: $isModified,
                fileURL: fileURL,
                isPreviewModeEnabled: isPreviewModeEnabled,
                isRawModeEnabled: isRawModeEnabled,
                scrollProgress: $scrollProgress,
                selectionOverlay: selectionOverlay,
                findController: findController
            )

            if !isFocusModeEnabled && !isPreviewModeEnabled && selectionOverlay.titlebarHeight > 0 && selectionOverlay.titlebarGlassOpacity > 0.001 {
                ValentineTitlebarGlassOverlay(
                    height: selectionOverlay.titlebarHeight,
                    opacity: selectionOverlay.titlebarGlassOpacity
                )
                .animation(.easeInOut(duration: 0.35), value: selectionOverlay.titlebarGlassOpacity)
                .zIndex(10)
            }

            if findController.isPresented && !isPreviewModeEnabled {
                HStack {
                    Spacer()
                    ValentineFindReplaceBar(controller: findController)
                }
                .padding(.top, isFocusModeEnabled ? 20 : max(52, selectionOverlay.titlebarHeight + 8))
                .padding(.trailing, 18)
                .transition(.opacity.combined(with: .move(edge: .top)))
                .zIndex(30)
            }

            if isQuickJumpPresented && !isPreviewModeEnabled {
                Color.black.opacity(0.08)
                    .ignoresSafeArea()
                    .onTapGesture {
                        isQuickJumpPresented = false
                    }
                    .zIndex(35)

                VStack {
                    QuickHeadingJumpView(
                        headings: quickJumpHeadings,
                        currentCaretLocation: findController.textView?.selectedRange().location,
                        onSelect: { item in
                            isQuickJumpPresented = false
                            NotificationCenter.default.post(
                                name: .valentineNavigateToRange,
                                object: NSValue(range: item.lineRange)
                            )
                        },
                        onDismiss: {
                            isQuickJumpPresented = false
                        }
                    )
                    .padding(.top, isFocusModeEnabled ? 28 : max(60, selectionOverlay.titlebarHeight + 16))
                    Spacer()
                }
                .frame(maxWidth: .infinity)
                .transition(.opacity.combined(with: .scale(scale: 0.97, anchor: .top)))
                .zIndex(40)
            }

            bottomPaletteOverlay
        }
        .animation(.spring(response: 0.28, dampingFraction: 0.86), value: findController.isPresented)
        .animation(.easeOut(duration: 0.14), value: isQuickJumpPresented)
        .modifier(
            ValentineFindEventsModifier(
                findController: findController,
                text: text,
                fileURL: fileURL,
                isPreviewModeEnabled: isPreviewModeEnabled
            )
        )
        .onReceive(NotificationCenter.default.publisher(for: .valentineShowQuickHeadingJump)) { _ in
            guard !isPreviewModeEnabled else { return }
            if let tv = findController.textView {
                quickJumpHeadings = tv.extractQuickHeadings()
                isQuickJumpPresented.toggle()
            }
        }
        .onChange(of: fileURL) { _, _ in
            if isQuickJumpPresented {
                isQuickJumpPresented = false
            }
        }
        .onChange(of: isPreviewModeEnabled) { _, newValue in
            if newValue && isQuickJumpPresented {
                isQuickJumpPresented = false
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if !isPreviewModeEnabled {
                ValentineEditorStatusHUD(text: text)
                    .padding(.trailing, 18)
                    .padding(.bottom, 18)
            }
        }
    }

    private var bottomPaletteOverlay: some View {
        let isBarVisible = typography.isFormattingBarVisible && !isPreviewModeEnabled && !isRawModeEnabled

        return VStack {
            Spacer()
            HStack {
                Spacer()
                ValentineBottomFormattingPalette(overlay: selectionOverlay)
                    .offset(y: isBarVisible ? 0 : 64)
                    .opacity(isBarVisible ? 1 : 0)
                    .animation(
                        isBarVisible
                            ? .spring(response: 0.32, dampingFraction: 0.84)
                            : .easeInOut(duration: 0.45),
                        value: isBarVisible
                    )
                Spacer()
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 16)
        .allowsHitTesting(isBarVisible)
        .zIndex(20)
    }
}

private struct ValentineFindEventsModifier: ViewModifier {
    @ObservedObject var findController: ValentineFindController
    let text: String
    let fileURL: URL?
    let isPreviewModeEnabled: Bool

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .valentineShowFind)) { _ in
                guard !isPreviewModeEnabled else { return }
                findController.open(showReplace: false)
            }
            .onReceive(NotificationCenter.default.publisher(for: .valentineShowFindAndReplace)) { _ in
                guard !isPreviewModeEnabled else { return }
                findController.open(showReplace: true)
            }
            .onReceive(NotificationCenter.default.publisher(for: .valentineFindNext)) { _ in
                guard !isPreviewModeEnabled else { return }
                findController.findNext()
            }
            .onReceive(NotificationCenter.default.publisher(for: .valentineFindPrevious)) { _ in
                guard !isPreviewModeEnabled else { return }
                findController.findPrevious()
            }
            .onReceive(NotificationCenter.default.publisher(for: .valentineUseSelectionForFind)) { _ in
                guard !isPreviewModeEnabled else { return }
                findController.useSelectionForFind()
            }
            .onChange(of: text) { _, _ in
                if findController.isPresented {
                    findController.refreshMatches(selectNearestToCaret: false)
                }
            }
            .onChange(of: fileURL) { _, _ in
                if findController.isPresented {
                    findController.refreshMatches(selectNearestToCaret: true)
                }
            }
    }
}

private struct ValentineEditorRepresentable: NSViewRepresentable {
    @Binding var text: String
    @Binding var isModified: Bool
    var fileURL: URL? = nil
    var isPreviewModeEnabled: Bool
    var isRawModeEnabled: Bool
    @Binding var scrollProgress: Double
    @ObservedObject var selectionOverlay: ValentineSelectionOverlayState
    @ObservedObject var findController: ValentineFindController
    @ObservedObject var typography = ValentineTypographySettings.shared
    
    func makeCoordinator() -> Coordinator {
        Coordinator(
            self,
            typography: typography.snapshot,
            fileURL: fileURL,
            selectionOverlay: selectionOverlay
        )
    }
    
    fileprivate func makeDefaultParagraphStyle(for snapshot: ValentineTypographySnapshot) -> NSMutableParagraphStyle {
        let paragraphStyle = NSMutableParagraphStyle()
        let baseFont = snapshot.bodyFont(size: snapshot.fontSize, weight: .regular)
        let naturalHeight = ceil(baseFont.ascender - baseFont.descender + baseFont.leading)
        let targetLineHeight = naturalHeight + snapshot.lineSpacing
        
        paragraphStyle.minimumLineHeight = targetLineHeight
        paragraphStyle.maximumLineHeight = targetLineHeight
        paragraphStyle.lineSpacing = 0
        paragraphStyle.paragraphSpacing = snapshot.paragraphSpacing
        paragraphStyle.firstLineHeadIndent = snapshot.firstLineIndentPoints
        paragraphStyle.lineBreakMode = .byWordWrapping
        return paragraphStyle
    }
    
    fileprivate func scheduleWindowAppearanceUpdate(_ snapshot: ValentineTypographySnapshot, for textView: NSTextView) {
        DispatchQueue.main.async { [weak textView] in
            guard let window = textView?.window else { return }
            if !window.styleMask.contains(.fullSizeContentView) {
                window.styleMask.insert(.fullSizeContentView)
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
    
    fileprivate func applyTypography(
        _ snapshot: ValentineTypographySnapshot,
        to textView: ValentineTextView,
        in scrollView: NSScrollView
    ) {
        let paragraphStyle = makeDefaultParagraphStyle(for: snapshot)
        
        textView.appearance = snapshot.appearance
        textView.maxColumnWidth = snapshot.maxColumnWidth
        textView.editorBackgroundColor = snapshot.backgroundColor
        textView.defaultParagraphStyle = paragraphStyle
        textView.insertionPointColor = snapshot.insertionPointColor
        if !TableRenderer.isLocationInsideTable(textView.selectedRange().location, in: textView) {
            textView.selectedTextAttributes = [.backgroundColor: ValentinePalette.selectionFillNS]
        }
        textView.linkTextAttributes = [
            .foregroundColor: ValentinePalette.linkNS,
            .underlineStyle: NSUnderlineStyle.single.rawValue,
            .cursor: NSCursor.pointingHand
        ]
        
        scrollView.appearance = snapshot.appearance
        scrollView.drawsBackground = true
        scrollView.backgroundColor = snapshot.backgroundColor
        
        var typing = textView.typingAttributes
        typing[.paragraphStyle] = paragraphStyle
        typing[.font] = snapshot.bodyFont(size: snapshot.fontSize, weight: .regular)
        typing[.foregroundColor] = snapshot.textColor
        typing[.baselineOffset] = round(snapshot.lineSpacing / 2.0)
        textView.typingAttributes = typing
        
        textView.isTypewriterScrollingEnabled = snapshot.isTypewriterScrollingEnabled
        
        if let storage = textView.textStorage, storage.length > 0 {
            let fullRange = NSRange(location: 0, length: storage.length)
            storage.edited(.editedAttributes, range: fullRange, changeInLength: 0)
            textView.layoutManager?.invalidateGlyphs(forCharacterRange: fullRange, changeInLength: 0, actualCharacterRange: nil)
            textView.layoutManager?.invalidateLayout(forCharacterRange: fullRange, actualCharacterRange: nil)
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
        textView.activeDocumentURL = fileURL
        findController.textView = textView
        textView.onToggleHeadingFold = { [weak textView, weak coordinator = context.coordinator] viewPoint in
            guard let textView, let coordinator else { return false }
            return coordinator.toggleHeadingFold(at: viewPoint, in: textView)
        }
        textView.onRequestImageLayoutRefresh = { [weak textView, weak coordinator = context.coordinator] editedLineRange in
            guard let textView, let coordinator, let storage = textView.textStorage else { return }
            coordinator.highlighter.highlight(
                storage,
                editedRange: editedLineRange,
                selectedRange: textView.selectedRange(),
                editorColumnWidth: textView.maxColumnWidth,
                documentURL: coordinator.fileURL,
                in: textView,
                onAsyncImageReady: { [weak textView] in
                    textView?.needsDisplay = true
                    textView?.updateImageResizeHandles()
                }
            )
            textView.needsLayout = true
            textView.needsDisplay = true
            textView.updateImageResizeHandles()
        }
        scrollView.documentView = textView
        textView.wantsLayer = false
        
        let currentTypography = typography.snapshot
        context.coordinator.isFrenchQuotesEnabled = currentTypography.isFrenchQuotesEnabled
        context.coordinator.isTypographicApostropheEnabled = currentTypography.isTypographicApostropheEnabled
        context.coordinator.isSmartEllipsisEnabled = currentTypography.isSmartEllipsisEnabled
        context.coordinator.isSmartEmDashEnabled = currentTypography.isSmartEmDashEnabled
        context.coordinator.highlighter.isParagraphFocusEnabled = currentTypography.isTypewriterScrollingEnabled
        
        textView.delegate = context.coordinator
        if let layoutManager = textView.layoutManager {
            layoutManager.allowsNonContiguousLayout = false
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
            container.widthTracksTextView = false
            container.heightTracksTextView = false
            container.lineBreakMode = .byWordWrapping
            container.size = NSSize(
                width: currentTypography.maxColumnWidth,
                height: CGFloat.greatestFiniteMagnitude
            )
        }
        
        textView.textContainerInset = NSSize(width: 0, height: 28)
        textView.drawsBackground = false
        textView.backgroundColor = .clear
        
        applyTypography(currentTypography, to: textView, in: scrollView)
        
        let effectiveRawMode = isRawModeEnabled || fileURL?.pathExtension.lowercased() == "txt"
        textView.isRawModeEnabled = effectiveRawMode
        context.coordinator.highlighter.isRawModeEnabled = effectiveRawMode
        
        textView.string = text
        if let storage = textView.textStorage {
            let visibleCap = NSRange(location: 0, length: min(storage.length, 6_000))
            context.coordinator.highlighter.highlight(
                storage,
                editedRange: visibleCap,
                selectedRange: textView.selectedRange(),
                editorColumnWidth: currentTypography.maxColumnWidth,
                documentURL: fileURL,
                in: textView,
                onAsyncImageReady: { [weak textView] in
                    textView?.needsDisplay = true
                }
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
        let previewJustClosed = context.coordinator.wasPreviewModeEnabled && !isPreviewModeEnabled
        context.coordinator.wasPreviewModeEnabled = isPreviewModeEnabled
        context.coordinator.parent = self
        context.coordinator.updateFileURL(fileURL)
        guard let textView = nsView.documentView as? ValentineTextView else { return }
        textView.activeDocumentURL = fileURL
        findController.textView = textView
        
        if !fileChanged && textView.hasMarkedText() {
            return
        }
        
        let currentTypography = typography.snapshot
        context.coordinator.isFrenchQuotesEnabled = currentTypography.isFrenchQuotesEnabled
        context.coordinator.isTypographicApostropheEnabled = currentTypography.isTypographicApostropheEnabled
        context.coordinator.isSmartEllipsisEnabled = currentTypography.isSmartEllipsisEnabled
        context.coordinator.isSmartEmDashEnabled = currentTypography.isSmartEmDashEnabled
        context.coordinator.highlighter.isParagraphFocusEnabled = currentTypography.isTypewriterScrollingEnabled
        
        let typographyChanged = context.coordinator.highlighter.updateTypography(currentTypography)
        let effectiveRawMode = isRawModeEnabled || fileURL?.pathExtension.lowercased() == "txt"
        let rawModeChanged = textView.isRawModeEnabled != effectiveRawMode
        || context.coordinator.highlighter.isRawModeEnabled != effectiveRawMode
        let appearanceChanged = textView.appearance?.name != currentTypography.appearance?.name
        || nsView.appearance?.name != currentTypography.appearance?.name
        
        let textChanged: Bool
        if !fileChanged,
           let emitted = context.coordinator.lastEditorEmittedText,
           emitted == text {
            textChanged = false
        } else {
            textChanged = textView.string != text
        }
        context.coordinator.lastEditorEmittedText = nil
        
        if previewJustClosed {
            context.coordinator.applyScrollProgress(scrollProgress, to: textView)
            textView.window?.makeFirstResponder(textView)
        }
        
        guard fileChanged || typographyChanged || appearanceChanged || textChanged || rawModeChanged else { return }
        
        context.coordinator.isUpdatingFromSwiftUI = true
        defer { context.coordinator.isUpdatingFromSwiftUI = false }
        
        if fileChanged {
            HeadingRenderer.clearCollapsedState(in: textView)
            context.coordinator.resetForOpenedDocument()
        }
        
        if rawModeChanged {
            textView.isRawModeEnabled = effectiveRawMode
            context.coordinator.highlighter.isRawModeEnabled = effectiveRawMode
        }
        
        if typographyChanged || appearanceChanged || rawModeChanged {
            applyTypography(currentTypography, to: textView, in: nsView)
            if let storage = textView.textStorage, storage.length > 0 {
                let fullRange = NSRange(location: 0, length: storage.length)
                context.coordinator.highlighter.highlight(
                    storage,
                    editedRange: fullRange,
                    selectedRange: textView.selectedRange(),
                    editorColumnWidth: currentTypography.maxColumnWidth,
                    documentURL: fileURL,
                    in: textView,
                    onAsyncImageReady: { [weak textView] in
                        textView?.needsDisplay = true
                        textView?.updateImageResizeHandles()
                    }
                )
                textView.layoutManager?.invalidateDisplay(forCharacterRange: fullRange)
            }
            scheduleWindowAppearanceUpdate(currentTypography, for: textView)
        }
        
        if fileChanged || textChanged {
            let currentSelection = textView.selectedRange()
            if textView.string != text {
                textView.string = text
            }
            
            let nsLen = (textView.string as NSString).length
            let safeLocation = fileChanged ? 0 : min(currentSelection.location, nsLen)
            let safeRange = NSRange(location: safeLocation, length: 0)
            textView.setSelectedRange(safeRange)
            
            if let storage = textView.textStorage, storage.length > 0 {
                let visibleCap = NSRange(location: 0, length: min(nsLen, 6_000))
                context.coordinator.highlighter.highlight(
                    storage,
                    editedRange: visibleCap,
                    selectedRange: safeRange,
                    editorColumnWidth: currentTypography.maxColumnWidth,
                    documentURL: fileURL,
                    in: textView,
                    onAsyncImageReady: { [weak textView] in
                        textView?.needsDisplay = true
                        textView?.updateImageResizeHandles()
                    }
                )
            }
            
            if let layoutManager = textView.layoutManager, let textContainer = textView.textContainer {
                let origin = textView.textContainerOrigin
                let visibleRect = textView.visibleRect.offsetBy(dx: -origin.x, dy: -origin.y)
                layoutManager.ensureLayout(forBoundingRect: visibleRect, in: textContainer)
            }
            
            textView.updateCenteredColumnInset()
            textView.updateNativeInsertionIndicatorVisibility()
            textView.updateImageResizeHandles()
            textView.updateTableCellHandle()
            
            if fileChanged {
                textView.scrollRangeToVisible(safeRange)
                textView.window?.makeFirstResponder(textView)
            }
            textView.centerCurrentLineIfNeeded(animated: false)
            textView.needsLayout = true
            textView.needsDisplay = true
            context.coordinator.notifyDocumentReloaded(for: textView)
        }
        
        DispatchQueue.main.async { [weak textView] in
            guard let textView else { return }
            context.coordinator.updateTitlebarGlass(for: textView)
            context.coordinator.updateActiveFormats(for: textView)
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
        var wasPreviewModeEnabled = false
        var lastEditorEmittedText: String?
        
        private var navigationObserver: NSObjectProtocol?
        private var replaceDocumentObserver: NSObjectProtocol?
        private var insertImageObserver: NSObjectProtocol?
        private var boundsObserver: NSObjectProtocol?
        private var appearanceCancellable: AnyCancellable?
        private var isApplyingTypographicSubstitution = false
        private var previousCaretLineRange: NSRange?
        private var previousCaretParagraphRange: NSRange?
        private var lastHighlightedVisibleRange: NSRange?
        private var isHandlingTextChange = false
        
        init(
            _ parent: ValentineEditorRepresentable,
            typography: ValentineTypographySnapshot,
            fileURL: URL?,
            selectionOverlay: ValentineSelectionOverlayState
        ) {
            self.parent = parent
            self.highlighter = MarkdownHighlighter(typography: typography)
            self.highlighter.isParagraphFocusEnabled = typography.isTypewriterScrollingEnabled
            self.fileURL = fileURL
            self.selectionOverlay = selectionOverlay
            self.isFrenchQuotesEnabled = typography.isFrenchQuotesEnabled
            self.isTypographicApostropheEnabled = typography.isTypographicApostropheEnabled
            self.isSmartEllipsisEnabled = typography.isSmartEllipsisEnabled
            self.isSmartEmDashEnabled = typography.isSmartEmDashEnabled
            self.wasPreviewModeEnabled = parent.isPreviewModeEnabled
            super.init()
            
            appearanceCancellable = NSApp?.publisher(for: \.effectiveAppearance)
                .dropFirst()
                .receive(on: RunLoop.main)
                .sink { [weak self] _ in
                    self?.handleSystemAppearanceChange()
                }
            
            insertImageObserver = NotificationCenter.default.addObserver(
                forName: .valentineInsertImage,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                guard let self,
                      let textView = self.activeTextView as? ValentineTextView,
                      let window = textView.window,
                      window.isKeyWindow || window.isMainWindow else {
                    return
                }
                textView.presentImagePickerPanel()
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
                let safeLength = min(max(0, targetRange.length), maxLen - safeLocation)
                let caretRange = NSRange(location: safeLocation, length: safeLength)
                
                window.makeFirstResponder(textView)
                textView.setSelectedRange(caretRange)
                
                let didUnfold = HeadingRenderer.unfoldSectionsContaining(caretRange, in: textView)
                
                if let storage = textView.textStorage {
                    let highlightRange: NSRange
                    if didUnfold || self.highlighter.isParagraphFocusEnabled {
                        highlightRange = NSRange(location: 0, length: storage.length)
                    } else {
                        let highlightStart = max(0, safeLocation - 1_500)
                        let highlightEnd = min(storage.length, safeLocation + 1_500)
                        highlightRange = NSRange(location: highlightStart, length: highlightEnd - highlightStart)
                    }
                    self.highlighter.highlight(
                        storage,
                        editedRange: highlightRange,
                        selectedRange: caretRange,
                        editorColumnWidth: self.currentColumnWidth(for: textView),
                        documentURL: self.fileURL,
                        in: textView,
                        onAsyncImageReady: { [weak textView] in
                            textView?.needsDisplay = true
                        }
                    )
                }
                
                guard let valentineTextView = textView as? ValentineTextView else { return }
                valentineTextView.updateNativeInsertionIndicatorVisibility()
                if valentineTextView.isTypewriterScrollingEnabled {
                    valentineTextView.centerCurrentLineIfNeeded(animated: true)
                } else {
                    let visibleLength = min(targetRange.length, maxLen - safeLocation)
                    valentineTextView.scrollRangeToVisible(NSRange(location: safeLocation, length: visibleLength))
                }
                
                let nsText = textView.string as NSString
                var flashRange = nsText.lineRange(for: NSRange(location: safeLocation, length: 0))
                while flashRange.length > 0 {
                    let lastChar = nsText.character(at: NSMaxRange(flashRange) - 1)
                    if lastChar == 10 || lastChar == 13 {
                        flashRange.length -= 1
                    } else {
                        break
                    }
                }
                if flashRange.length > 0 {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak valentineTextView] in
                        valentineTextView?.flashMovedTaskGroup(at: flashRange)
                    }
                }
            }
            
            replaceDocumentObserver = NotificationCenter.default.addObserver(
                forName: .valentineReplaceDocumentText,
                object: nil,
                queue: .main
            ) { [weak self] notification in
                guard let self,
                      let textView = self.activeTextView,
                      let window = textView.window,
                      window.isKeyWindow || window.isMainWindow,
                      let payload = notification.object as? [String: Any],
                      let newText = payload["text"] as? String else {
                    return
                }
                
                let targetCaret = payload["caretLocation"] as? Int
                let fullRange = NSRange(location: 0, length: (textView.string as NSString).length)
                
                if textView.shouldChangeText(in: fullRange, replacementString: newText) {
                    HeadingRenderer.clearCollapsedState(in: textView)
                    textView.textStorage?.beginEditing()
                    textView.replaceCharacters(in: fullRange, with: newText)
                    textView.textStorage?.endEditing()
                    textView.didChangeText()
                    
                    let newMaxLen = (textView.string as NSString).length
                    let safeCaret = min(max(0, targetCaret ?? 0), newMaxLen)
                    let caretRange = NSRange(location: safeCaret, length: 0)
                    window.makeFirstResponder(textView)
                    textView.setSelectedRange(caretRange)
                    
                    if let storage = textView.textStorage {
                        self.highlighter.highlight(
                            storage,
                            editedRange: NSRange(location: 0, length: storage.length),
                            selectedRange: caretRange,
                            editorColumnWidth: self.currentColumnWidth(for: textView),
                            documentURL: self.fileURL,
                            in: textView,
                            onAsyncImageReady: { [weak textView] in
                                textView?.needsDisplay = true
                            }
                        )
                    }
                    
                    if let valentineTextView = textView as? ValentineTextView {
                        valentineTextView.updateNativeInsertionIndicatorVisibility()
                        if valentineTextView.isTypewriterScrollingEnabled {
                            valentineTextView.centerCurrentLineIfNeeded(animated: true)
                        } else {
                            textView.scrollRangeToVisible(caretRange)
                        }
                    }
                    
                    self.updateTitlebarGlass(for: textView)
                    self.updateActiveFormats(for: textView)
                    textView.needsDisplay = true
                }
            }
        }
        
        deinit {
            appearanceCancellable?.cancel()
            if let insertImageObserver {
                NotificationCenter.default.removeObserver(insertImageObserver)
            }
            if let navigationObserver {
                NotificationCenter.default.removeObserver(navigationObserver)
            }

            if let replaceDocumentObserver {
                NotificationCenter.default.removeObserver(replaceDocumentObserver)
            }
            if let boundsObserver {
                NotificationCenter.default.removeObserver(boundsObserver)
            }
        }
        
        private func handleSystemAppearanceChange() {
            let snapshot = parent.typography.snapshot
            guard let textView = activeTextView as? ValentineTextView,
                  let scrollView = textView.enclosingScrollView else {
                return
            }
            
            textView.appearance = snapshot.appearance
            parent.applyTypography(snapshot, to: textView, in: scrollView)
            parent.scheduleWindowAppearanceUpdate(snapshot, for: textView)
            
            if let storage = textView.textStorage, storage.length > 0 {
                highlighter.highlight(
                    storage,
                    editedRange: NSRange(location: 0, length: storage.length),
                    selectedRange: textView.selectedRange(),
                    editorColumnWidth: currentColumnWidth(for: textView),
                    documentURL: fileURL,
                    in: textView,
                    onAsyncImageReady: { [weak textView] in
                        textView?.needsDisplay = true
                    }
                )
            }
            textView.needsDisplay = true
        }
        
        func attach(textView: NSTextView) {
            activeTextView = textView
            selectionOverlay.textView = textView
            observeScrollBoundsIfNeeded(for: textView)
            updateTitlebarGlass(for: textView)
            updateActiveFormats(for: textView)
        }
        
        func toggleHeadingFold(at viewPoint: NSPoint, in textView: ValentineTextView) -> Bool {
            guard let storage = textView.textStorage else { return false }
            let didToggle = HeadingRenderer.toggleHeadingAt(point: viewPoint, in: textView) { [weak self, weak textView, weak storage] in
                guard let self, let textView, let storage else { return }
                let fullRange = NSRange(location: 0, length: storage.length)
                self.highlighter.highlight(
                    storage,
                    editedRange: fullRange,
                    selectedRange: textView.selectedRange(),
                    editorColumnWidth: self.currentColumnWidth(for: textView),
                    documentURL: self.fileURL,
                    in: textView,
                    onAsyncImageReady: { [weak textView] in
                        textView?.needsDisplay = true
                    }
                )
            }
            guard didToggle else { return false }
            
            textView.updateNativeInsertionIndicatorVisibility()
            textView.updateImageResizeHandles()
            textView.needsDisplay = true
            return true
        }
        
        func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            if commandSelector == #selector(NSResponder.insertTab(_:)) {
                if TableRenderer.handleNavigation(.nextCell, in: textView) { return true }
                return MarkdownFormatter.handleListIndentation(indent: true, in: textView)
            }
            if commandSelector == #selector(NSResponder.insertBacktab(_:)) {
                if TableRenderer.handleNavigation(.previousCell, in: textView) { return true }
                return MarkdownFormatter.handleListIndentation(indent: false, in: textView)
            }
            if commandSelector == #selector(NSResponder.insertNewline(_:)) {
                return MarkdownFormatter.handleNewline(in: textView)
            }
            return false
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
                self.publishScrollProgress(for: textView)
                if !textView.inLiveResize {
                    self.highlightVisibleRange(in: textView)
                }
            }
        }
        
        func resetForOpenedDocument() {
            previousCaretLineRange = nil
            previousCaretParagraphRange = nil
            lastHighlightedVisibleRange = nil
            lastEditorEmittedText = nil
        }
        
        func notifyDocumentReloaded(for textView: NSTextView) {
            postSelectionChangeImmediately(for: textView)
        }
        
        private func publishScrollProgress(for textView: NSTextView) {
            guard !parent.isPreviewModeEnabled,
                  let clipView = textView.enclosingScrollView?.contentView else { return }
            let topInset = clipView.contentInsets.top
            let bottomInset = clipView.contentInsets.bottom
            let minY = -topInset
            let maxY = max(minY, textView.bounds.height - clipView.bounds.height + bottomInset)
            let span = maxY - minY
            let progress: Double = span > 1 ? Double((clipView.bounds.origin.y - minY) / span) : 0
            let clamped = min(1.0, max(0.0, progress))
            if abs(parent.scrollProgress - clamped) > 0.004 {
                parent.scrollProgress = clamped
            }
        }
        
        func applyScrollProgress(_ progress: Double, to textView: NSTextView) {
            guard let scrollView = textView.enclosingScrollView else { return }
            let clipView = scrollView.contentView
            let topInset = clipView.contentInsets.top
            let bottomInset = clipView.contentInsets.bottom
            let minY = -topInset
            let maxY = max(minY, textView.bounds.height - clipView.bounds.height + bottomInset)
            let targetY = minY + CGFloat(min(1.0, max(0.0, progress))) * (maxY - minY)
            if abs(clipView.bounds.origin.y - targetY) > 1.0 {
                clipView.setBoundsOrigin(NSPoint(x: clipView.bounds.origin.x, y: round(targetY)))
                scrollView.reflectScrolledClipView(clipView)
                updateTitlebarGlass(for: textView)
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
            
            if let last = lastHighlightedVisibleRange,
               NSEqualRanges(last, paddedRange) {
                return
            }
            lastHighlightedVisibleRange = paddedRange
            
            highlighter.highlight(
                storage,
                editedRange: paddedRange,
                selectedRange: textView.selectedRange(),
                editorColumnWidth: currentColumnWidth(for: textView),
                documentURL: fileURL,
                in: textView,
                onAsyncImageReady: { [weak textView] in
                    textView?.needsDisplay = true
                }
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
            if abs(selectionOverlay.titlebarGlassOpacity - targetOpacity) > 0.005 {
                DispatchQueue.main.async { [weak selectionOverlay] in
                    guard let selectionOverlay,
                          abs(selectionOverlay.titlebarGlassOpacity - targetOpacity) > 0.005 else { return }
                    selectionOverlay.titlebarGlassOpacity = targetOpacity
                }
            }
        }
        
        func updateActiveFormats(for textView: NSTextView) {
            guard let storage = textView.textStorage else { return }
            let selection = textView.selectedRange()
            selectionOverlay.textView = textView
            
            let insideTable = MarkdownFormatter.isCursorInsideTable(in: textView)
            if selectionOverlay.isInsideTable != insideTable {
                selectionOverlay.isInsideTable = insideTable
            }
            
            if selection.length == 0 {
                let snapshot = parent.typography.snapshot
                var typing = textView.typingAttributes
                let targetFont: NSFont
                var targetParagraphStyle: NSParagraphStyle?
                var targetBaselineOffset: CGFloat?

                if storage.length > 0 {
                    let probeIndex = selection.location > 0 ? min(selection.location - 1, storage.length - 1) : 0
                    if let lineFont = storage.attribute(.font, at: probeIndex, effectiveRange: nil) as? NSFont,
                       lineFont.pointSize > 1.0 {
                        targetFont = lineFont
                    } else {
                        targetFont = snapshot.bodyFont(size: snapshot.fontSize, weight: .regular)
                    }
                    targetParagraphStyle = storage.attribute(.paragraphStyle, at: probeIndex, effectiveRange: nil) as? NSParagraphStyle
                    targetBaselineOffset = storage.attribute(.baselineOffset, at: probeIndex, effectiveRange: nil) as? CGFloat
                } else {
                    targetFont = snapshot.bodyFont(size: snapshot.fontSize, weight: .regular)
                }

                var didChangeTyping = false
                if (typing[.font] as? NSFont) != targetFont {
                    typing[.font] = targetFont
                    didChangeTyping = true
                }
                if let targetParagraphStyle, (typing[.paragraphStyle] as? NSParagraphStyle) != targetParagraphStyle {
                    typing[.paragraphStyle] = targetParagraphStyle
                    didChangeTyping = true
                }
                if let targetBaselineOffset, (typing[.baselineOffset] as? CGFloat) != targetBaselineOffset {
                    typing[.baselineOffset] = targetBaselineOffset
                    didChangeTyping = true
                }

                if didChangeTyping {
                    textView.typingAttributes = typing
                }
            }
            
            guard selection.length > 0, NSMaxRange(selection) <= storage.length else {
                if selectionOverlay.activeFormats != ValentineSelectionFormats() {
                    selectionOverlay.activeFormats = ValentineSelectionFormats()
                }
                return
            }
            
            let nsText = storage.string as NSString
            let formats = ValentineSelectionFormats.detect(in: nsText, range: selection)
            if selectionOverlay.activeFormats != formats {
                selectionOverlay.activeFormats = formats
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
            
            let delta = (replacementString as NSString).length - affectedCharRange.length
            HeadingRenderer.adjustCollapsedOffsets(in: textView, editedRange: affectedCharRange, changeInLength: delta)
            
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
            
            if isSmartEmDashEnabled, (replacementString == " " || replacementString == "\n") {
                let fullText = textStorage.string
                let nsText = fullText as NSString
                let loc = affectedCharRange.location
                
                var hyphenCount = 0
                while loc - hyphenCount > 0 && nsText.character(at: (loc - hyphenCount) - 1) == 45 {
                    hyphenCount += 1
                }
                
                if (2...4).contains(hyphenCount),
                   !isLocationInsideCode(loc, in: fullText, nsText: nsText),
                   !isTableLine(at: loc, in: nsText) {
                    if hyphenCount == 4 {
                        let lineRange = nsText.lineRange(for: NSRange(location: loc, length: 0))
                        let prefixBeforeHyphens = nsText.substring(
                            with: NSRange(location: lineRange.location, length: (loc - hyphenCount) - lineRange.location)
                        )
                        let isValidRulePrefix = prefixBeforeHyphens.allSatisfy { $0 == " " || $0 == "\t" || $0 == ">" }
                        guard isValidRulePrefix else { return true }
                        
                        let targetRange = NSRange(
                            location: loc - hyphenCount,
                            length: affectedCharRange.length + hyphenCount
                        )
                        applyTypographicReplacement("----\n\n", to: targetRange, in: textView, textStorage: textStorage)
                        return false
                    } else if replacementString == " " {
                        let replacement = (hyphenCount == 2) ? "– " : "— "
                        let targetRange = NSRange(
                            location: loc - hyphenCount,
                            length: affectedCharRange.length + hyphenCount
                        )
                        applyTypographicReplacement(replacement, to: targetRange, in: textView, textStorage: textStorage)
                        return false
                    }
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
            isHandlingTextChange = true
            defer { isHandlingTextChange = false }
            guard let textView = notification.object as? NSTextView else { return }
            let selection = textView.selectedRange()
            
            if textView.hasMarkedText() {
                return
            }
            
            let updatedString = textView.string
            lastEditorEmittedText = updatedString
            parent.text = updatedString
            setModified(true)
            
            highlightPreservingScroll(in: textView, selection: selection)
            
            if let valentineTextView = textView as? ValentineTextView {
                valentineTextView.updateNativeInsertionIndicatorVisibility()
                if valentineTextView.isTypewriterScrollingEnabled {
                    valentineTextView.centerCurrentLineIfNeeded(animated: false)
                } else {
                    valentineTextView.scrollRangeToVisible(selection)
                }
            }
            updateTitlebarGlass(for: textView)
            updateActiveFormats(for: textView)
            textView.needsDisplay = true
            
            postSelectionChangeImmediately(for: textView)
        }
        
        private func postSelectionChangeImmediately(for textView: NSTextView) {
            NotificationCenter.default.post(
                name: .valentineEditorSelectionDidChange,
                object: nil,
                userInfo: [
                    "location": textView.selectedRange().location,
                    "text": textView.string
                ]
            )
        }
        
        func textViewDidChangeSelection(_ notification: Notification) {
            guard !isUpdatingFromSwiftUI,
                  !isHandlingTextChange,
                  let textView = notification.object as? NSTextView else { return }
            let selectedRange = textView.selectedRange()

            let didUnfold = HeadingRenderer.unfoldSectionsContaining(selectedRange, in: textView)

            if let textStorage = textView.textStorage, textStorage.length > 0 {
                let nsText = textStorage.string as NSString
                let safeLoc = min(max(0, selectedRange.location), nsText.length)
                let currentLineRange = nsText.lineRange(for: NSRange(location: safeLoc, length: 0))
                let currentParagraphRange = nsText.paragraphRange(for: NSRange(location: safeLoc, length: 0))

                let paragraphChanged = previousCaretParagraphRange != currentParagraphRange
                previousCaretParagraphRange = currentParagraphRange

                var dirtyLineRange = currentLineRange
                if didUnfold || (highlighter.isParagraphFocusEnabled && paragraphChanged) {
                    dirtyLineRange = NSRange(location: 0, length: textStorage.length)
                } else if let prev = previousCaretLineRange, NSMaxRange(prev) <= nsText.length {
                    dirtyLineRange = NSUnionRange(dirtyLineRange, prev)
                }
                previousCaretLineRange = currentLineRange

                highlighter.highlight(
                    textStorage,
                    editedRange: dirtyLineRange,
                    selectedRange: selectedRange,
                    editorColumnWidth: currentColumnWidth(for: textView),
                    documentURL: fileURL,
                    in: textView,
                    onAsyncImageReady: { [weak textView] in
                        textView?.needsDisplay = true
                    }
                )

                if let lm = textView.layoutManager {
                    let safeDirty = NSIntersectionRange(dirtyLineRange, NSRange(location: 0, length: textStorage.length))
                    if safeDirty.length > 0 {
                        lm.invalidateGlyphs(forCharacterRange: safeDirty, changeInLength: 0, actualCharacterRange: nil)
                        lm.invalidateLayout(forCharacterRange: safeDirty, actualCharacterRange: nil)
                        lm.invalidateDisplay(forCharacterRange: safeDirty)
                    }
                }
                textView.needsLayout = true
                textView.needsDisplay = true
            } else {
                previousCaretLineRange = nil
                previousCaretParagraphRange = nil
            }

            if let valentineTextView = textView as? ValentineTextView {
                valentineTextView.updateNativeInsertionIndicatorVisibility()
                if valentineTextView.isTypewriterScrollingEnabled {
                    valentineTextView.centerCurrentLineIfNeeded(animated: !isHandlingTextChange)
                }
            }

            DispatchQueue.main.async { [weak self, weak textView] in
                guard let self, let textView else { return }
                self.updateActiveFormats(for: textView)
            }

            postSelectionChangeImmediately(for: textView)
        }
        
        private func highlightPreservingScroll(in textView: NSTextView, selection: NSRange) {
            guard let storage = textView.textStorage else { return }
            let scrollView = textView.enclosingScrollView
            let clipView = scrollView?.contentView
            let savedOrigin = clipView?.bounds.origin
            
            let fallbackRange: NSRange
            if storage.length > 0 {
                let nsText = storage.string as NSString
                let safeLoc = min(max(0, selection.location), nsText.length)
                let currentLineRange = nsText.lineRange(for: NSRange(location: safeLoc, length: 0))
                previousCaretLineRange = currentLineRange
                fallbackRange = currentLineRange
            } else {
                previousCaretLineRange = nil
                fallbackRange = selection
            }
            
            let edited = storage.editedRange.location != NSNotFound ? storage.editedRange : fallbackRange
            highlighter.highlight(
                storage,
                editedRange: edited,
                selectedRange: selection,
                editorColumnWidth: currentColumnWidth(for: textView),
                documentURL: fileURL,
                in: textView,
                onAsyncImageReady: { [weak textView] in
                    textView?.needsDisplay = true
                }
            )
            
            if let layoutManager = textView.layoutManager, let textContainer = textView.textContainer {
                let fullRange = NSRange(location: 0, length: storage.length)
                let safeDirty = NSIntersectionRange(edited, fullRange)
                if safeDirty.length > 0 {
                    layoutManager.invalidateGlyphs(forCharacterRange: safeDirty, changeInLength: 0, actualCharacterRange: nil)
                    layoutManager.invalidateLayout(forCharacterRange: safeDirty, actualCharacterRange: nil)
                    layoutManager.invalidateDisplay(forCharacterRange: safeDirty)
                }
                
                let origin = textView.textContainerOrigin
                let containerVisibleRect = textView.visibleRect.offsetBy(dx: -origin.x, dy: -origin.y)
                layoutManager.ensureLayout(forBoundingRect: containerVisibleRect, in: textContainer)
            }
            
            if let scrollView, let clipView, let savedOrigin,
               abs(clipView.bounds.origin.y - savedOrigin.y) > 0.5 {
                let maxScrollY = max(-clipView.contentInsets.top, textView.bounds.height - clipView.bounds.height + clipView.contentInsets.bottom)
                let clampedY = min(max(savedOrigin.y, -clipView.contentInsets.top), maxScrollY)
                clipView.setBoundsOrigin(NSPoint(x: savedOrigin.x, y: clampedY))
                scrollView.reflectScrolledClipView(clipView)
            }
        }
    }
}
