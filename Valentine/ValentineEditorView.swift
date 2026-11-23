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

    override func draw(_ dirtyRect: NSRect) {
        NSColor.textBackgroundColor.setFill()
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
    @ObservedObject var typography = ValentineTypographySettings.shared
    @FocusedValue(\.textView) private var focusedTextView

    func makeCoordinator() -> Coordinator {
        Coordinator(self, typography: typography.snapshot)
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
        textView.maxColumnWidth = currentTypography.maxColumnWidth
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

        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineSpacing = currentTypography.lineSpacing
        paragraphStyle.lineBreakMode = .byWordWrapping
        textView.defaultParagraphStyle = paragraphStyle

        textView.string = text
        if let storage = textView.textStorage {
            context.coordinator.highlighter.highlight(storage, selectedRange: textView.selectedRange())
        }
        textView.needsDisplay = true

        DispatchQueue.main.async {
            context.coordinator.activeTextView = textView
            textView.window?.makeFirstResponder(textView)
        }

        return scrollView
    }

    func updateNSView(_ nsView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let textView = nsView.documentView as? ValentineTextView else { return }

        let currentTypography = typography.snapshot
        let typographyChanged = context.coordinator.highlighter.updateTypography(currentTypography)
        if typographyChanged {
            textView.maxColumnWidth = currentTypography.maxColumnWidth
            let paragraphStyle = NSMutableParagraphStyle()
            paragraphStyle.lineSpacing = currentTypography.lineSpacing
            paragraphStyle.lineBreakMode = .byWordWrapping
            textView.defaultParagraphStyle = paragraphStyle

            if let storage = textView.textStorage {
                context.coordinator.highlighter.highlight(storage, selectedRange: textView.selectedRange())
            }
            textView.needsDisplay = true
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

        init(_ parent: ValentineEditorView, typography: ValentineTypographySnapshot) {
            self.parent = parent
            self.highlighter = MarkdownHighlighter(typography: typography)
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            parent.text = textView.string

            if let storage = textView.textStorage {
                let edited = storage.editedRange.location != NSNotFound ? storage.editedRange : textView.selectedRange()
                highlighter.highlight(storage, selectedRange: textView.selectedRange(), editedRange: edited)
            }
            (textView as? ValentineTextView)?.updateNativeInsertionIndicatorVisibility()
            textView.needsDisplay = true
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
