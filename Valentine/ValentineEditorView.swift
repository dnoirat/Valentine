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

    private let minimumHorizontalInset: CGFloat = 32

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

        if abs(textContainerInset.width - targetInsetX) > 0.5 {
            textContainerInset = NSSize(width: targetInsetX, height: textContainerInset.height)
            needsDisplay = true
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
            needsDisplay = true
            return
        }
        super.mouseDown(with: event)
    }

    override func insertTab(_ sender: Any?) {
        if TableRenderer.handleNavigation(.nextCell, in: self) {
            updateNativeInsertionIndicatorVisibility()
            return
        }
        super.insertTab(sender)
    }

    override func insertBacktab(_ sender: Any?) {
        if TableRenderer.handleNavigation(.previousCell, in: self) {
            updateNativeInsertionIndicatorVisibility()
            return
        }
        super.insertBacktab(sender)
    }

    override func insertNewline(_ sender: Any?) {
        if TableRenderer.handleNavigation(.newRowOrExit, in: self) {
            updateNativeInsertionIndicatorVisibility()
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

        textView.delegate = context.coordinator
        textView.isRichText = false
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
        }

        return scrollView
    }

    func updateNSView(_ nsView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.updateFileURL(fileURL)
        guard let textView = nsView.documentView as? ValentineTextView else { return }

        let currentTypography = typography.snapshot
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
            textView.needsDisplay = true
        }
    }

    class Coordinator: NSObject, NSTextViewDelegate {
        var parent: ValentineEditorView
        let highlighter: MarkdownHighlighter
        weak var activeTextView: NSTextView?
        var fileURL: URL?

        private var autosaveTimer: Timer?
        private var resignObserver: NSObjectProtocol?
        private var documentEditedObservation: NSKeyValueObservation?
        private let autosaveDelay: TimeInterval = 1.5

        init(_ parent: ValentineEditorView, typography: ValentineTypographySnapshot, fileURL: URL?) {
            self.parent = parent
            self.highlighter = MarkdownHighlighter(typography: typography)
            self.fileURL = fileURL
            super.init()

            resignObserver = NotificationCenter.default.addObserver(
                forName: NSApplication.willResignActiveNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.flushPendingAutosave()
            }
        }

        deinit {
            autosaveTimer?.invalidate()
            documentEditedObservation?.invalidate()
            if let resignObserver {
                NotificationCenter.default.removeObserver(resignObserver)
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

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            observeDocumentIfNeeded(for: textView)
            parent.text = textView.string
            setModified(true)

            if let storage = textView.textStorage {
                let edited = storage.editedRange.location != NSNotFound ? storage.editedRange : textView.selectedRange()
                highlighter.highlight(storage, selectedRange: textView.selectedRange(), editedRange: edited)
            }
            (textView as? ValentineTextView)?.updateNativeInsertionIndicatorVisibility()
            textView.needsDisplay = true

            scheduleAutosave(for: textView)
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
            highlighter.highlight(storage, selectedRange: textView.selectedRange(), editedRange: textView.selectedRange())
            (textView as? ValentineTextView)?.updateNativeInsertionIndicatorVisibility()
            textView.needsDisplay = true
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
