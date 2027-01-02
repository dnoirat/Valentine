import SwiftUI
import AppKit
import Combine

// MARK: - Contrôleur d'état de recherche et remplacement

final class ValentineFindController: ObservableObject {
    @Published var isPresented: Bool = false
    @Published var isReplaceVisible: Bool = false
    @Published var searchQuery: String = "" {
        didSet {
            if oldValue != searchQuery {
                refreshMatches(selectNearestToCaret: true)
            }
        }
    }
    @Published var replaceQuery: String = ""
    @Published var isCaseSensitive: Bool = false {
        didSet {
            if oldValue != isCaseSensitive {
                refreshMatches(selectNearestToCaret: true)
            }
        }
    }
    @Published var isWholeWord: Bool = false {
        didSet {
            if oldValue != isWholeWord {
                refreshMatches(selectNearestToCaret: true)
            }
        }
    }
    @Published private(set) var matchRanges: [NSRange] = []
    @Published private(set) var currentMatchIndex: Int? = nil

    weak var textView: ValentineTextView?
    var focusRequestToken: UUID = UUID()

    var statusLabel: String {
        guard !searchQuery.isEmpty else { return "" }
        guard !matchRanges.isEmpty else { return "Aucun" }
        let current = (currentMatchIndex ?? 0) + 1
        return "\(current) / \(matchRanges.count)"
    }

    func open(showReplace: Bool = false) {
        isPresented = true
        if showReplace {
            isReplaceVisible = true
        }
        if let textView {
            let selection = textView.selectedRange()
            if selection.length > 0 {
                let nsText = textView.string as NSString
                let selectedText = nsText.substring(with: selection)
                if !selectedText.contains("\n") {
                    searchQuery = selectedText
                }
            }
        }
        focusRequestToken = UUID()
        refreshMatches(selectNearestToCaret: true)
    }

    func useSelectionForFind() {
        guard let textView else { return }
        let selection = textView.selectedRange()
        guard selection.length > 0 else { return }
        let selectedText = (textView.string as NSString).substring(with: selection)
        guard !selectedText.contains("\n") else { return }
        isPresented = true
        searchQuery = selectedText
        refreshMatches(selectNearestToCaret: false)
    }

    func close() {
        isPresented = false
        clearHighlights()
        if let textView {
            textView.window?.makeFirstResponder(textView)
        }
    }

    func refreshMatches(selectNearestToCaret: Bool) {
        guard isPresented,
              let textView,
              !searchQuery.isEmpty else {
            matchRanges = []
            currentMatchIndex = nil
            clearHighlights()
            return
        }

        let nsText = textView.string as NSString
        let totalLength = nsText.length
        guard totalLength > 0 else {
            matchRanges = []
            currentMatchIndex = nil
            clearHighlights()
            return
        }

        let options: NSString.CompareOptions = isCaseSensitive ? [] : [.caseInsensitive, .diacriticInsensitive]
        var found: [NSRange] = []
        var searchLocation = 0

        while searchLocation < totalLength {
            let searchRange = NSRange(location: searchLocation, length: totalLength - searchLocation)
            let range = nsText.range(of: searchQuery, options: options, range: searchRange)
            guard range.location != NSNotFound, range.length > 0 else { break }

            if !isWholeWord || isWholeWordBoundary(range, in: nsText) {
                found.append(range)
            }
            searchLocation = NSMaxRange(range)
        }

        matchRanges = found

        guard !found.isEmpty else {
            currentMatchIndex = nil
            syncHighlightsToTextView()
            return
        }

        if selectNearestToCaret {
            let caret = textView.selectedRange().location
            if let exactIndex = found.firstIndex(where: { $0 == textView.selectedRange() }) {
                currentMatchIndex = exactIndex
            } else if let nextIndex = found.firstIndex(where: { $0.location >= caret }) {
                currentMatchIndex = nextIndex
            } else {
                currentMatchIndex = 0
            }
            if let idx = currentMatchIndex {
                revealMatch(at: idx, moveSelection: false)
            }
        } else if let existing = currentMatchIndex, existing < found.count {
            syncHighlightsToTextView()
        } else {
            currentMatchIndex = 0
            syncHighlightsToTextView()
        }
    }

    private func isWholeWordBoundary(_ range: NSRange, in nsText: NSString) -> Bool {
        let wordChars = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "_"))

        if range.location > 0 {
            let prevChar = nsText.character(at: range.location - 1)
            if let scalar = UnicodeScalar(prevChar), wordChars.contains(scalar) {
                return false
            }
        }

        let end = NSMaxRange(range)
        if end < nsText.length {
            let nextChar = nsText.character(at: end)
            if let scalar = UnicodeScalar(nextChar), wordChars.contains(scalar) {
                return false
            }
        }

        return true
    }

    func findNext() {
        if !isPresented {
            open(showReplace: false)
            return
        }
        guard !matchRanges.isEmpty else { return }
        let next = ((currentMatchIndex ?? -1) + 1) % matchRanges.count
        currentMatchIndex = next
        revealMatch(at: next, moveSelection: true)
    }

    func findPrevious() {
        if !isPresented {
            open(showReplace: false)
            return
        }
        guard !matchRanges.isEmpty else { return }
        let prev = ((currentMatchIndex ?? 0) - 1 + matchRanges.count) % matchRanges.count
        currentMatchIndex = prev
        revealMatch(at: prev, moveSelection: true)
    }

    func replaceCurrent() {
        guard let textView,
              let storage = textView.textStorage,
              let idx = currentMatchIndex,
              idx < matchRanges.count else {
            return
        }

        let targetRange = matchRanges[idx]
        guard NSMaxRange(targetRange) <= storage.length else { return }

        if textView.shouldChangeText(in: targetRange, replacementString: replaceQuery) {
            storage.replaceCharacters(in: targetRange, with: replaceQuery)
            textView.didChangeText()
            let newCaret = targetRange.location + (replaceQuery as NSString).length
            textView.setSelectedRange(NSRange(location: newCaret, length: 0))
            refreshMatches(selectNearestToCaret: true)
            if let nextIdx = currentMatchIndex, nextIdx < matchRanges.count {
                revealMatch(at: nextIdx, moveSelection: true)
            }
        }
    }

    func replaceAll() {
        guard let textView,
              let storage = textView.textStorage,
              !matchRanges.isEmpty else {
            return
        }

        let fullRange = NSRange(location: 0, length: storage.length)
        let mutable = NSMutableString(string: textView.string)
        for range in matchRanges.reversed() where NSMaxRange(range) <= mutable.length {
            mutable.replaceCharacters(in: range, with: replaceQuery)
        }
        let updatedString = mutable as String

        if textView.shouldChangeText(in: fullRange, replacementString: updatedString) {
            storage.beginEditing()
            storage.replaceCharacters(in: fullRange, with: updatedString)
            storage.endEditing()
            textView.didChangeText()
            let safeCaret = min(textView.selectedRange().location, storage.length)
            textView.setSelectedRange(NSRange(location: safeCaret, length: 0))
            refreshMatches(selectNearestToCaret: false)
        }
    }

    private func revealMatch(at index: Int, moveSelection: Bool) {
        guard let textView, index >= 0, index < matchRanges.count else { return }
        let range = matchRanges[index]
        guard NSMaxRange(range) <= (textView.string as NSString).length else { return }

        _ = HeadingRenderer.unfoldSectionsContaining(range, in: textView)

        if moveSelection {
            textView.setSelectedRange(range)
            textView.updateNativeInsertionIndicatorVisibility()
        }

        if textView.isTypewriterScrollingEnabled {
            textView.centerCurrentLineIfNeeded(animated: true)
        } else {
            textView.scrollRangeToVisible(range)
        }

        syncHighlightsToTextView()
    }

    private func syncHighlightsToTextView() {
        guard let textView else { return }
        let activeRange: NSRange? = {
            guard let idx = currentMatchIndex, idx >= 0, idx < matchRanges.count else { return nil }
            return matchRanges[idx]
        }()
        textView.updateSearchHighlights(ranges: matchRanges, activeRange: activeRange)
    }

    private func clearHighlights() {
        textView?.updateSearchHighlights(ranges: [], activeRange: nil)
    }
}

// MARK: - Champ texte AppKit avec prise en charge de Entrée, Maj+Entrée et Échap

private struct ValentineSearchTextField: NSViewRepresentable {
    @Binding var text: String
    let placeholder: String
    let focusToken: UUID
    let shouldAutoFocus: Bool
    let onSubmit: (_ backwards: Bool) -> Void
    let onEscape: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField()
        field.placeholderString = placeholder
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 13)
        field.usesSingleLineMode = true
        field.lineBreakMode = .byTruncatingTail
        field.delegate = context.coordinator
        field.stringValue = text
        return field
    }

    func updateNSView(_ nsView: NSTextField, context: Context) {
        context.coordinator.parent = self
        if nsView.stringValue != text {
            nsView.stringValue = text
        }
        if shouldAutoFocus && context.coordinator.lastFocusToken != focusToken {
            context.coordinator.lastFocusToken = focusToken
            DispatchQueue.main.async {
                nsView.window?.makeFirstResponder(nsView)
                nsView.currentEditor()?.selectAll(nil)
            }
        }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: ValentineSearchTextField
        var lastFocusToken: UUID?

        init(_ parent: ValentineSearchTextField) {
            self.parent = parent
        }

        func controlTextDidChange(_ obj: Notification) {
            guard let field = obj.object as? NSTextField else { return }
            parent.text = field.stringValue
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            if commandSelector == #selector(NSResponder.insertNewline(_:)) {
                let shiftPressed = NSApp.currentEvent?.modifierFlags.contains(.shift) == true
                parent.onSubmit(shiftPressed)
                return true
            }
            if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
                parent.onEscape()
                return true
            }
            return false
        }
    }
}

// MARK: - Bandeau flottant Liquid Glass

struct ValentineFindReplaceBar: View {
    @ObservedObject var controller: ValentineFindController
    @ObservedObject private var typography = ValentineTypographySettings.shared

    private var activeAccent: Color {
        Color(nsColor: typography.snapshot.accentColor)
    }

    private let cornerRadius: CGFloat = 16

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Ligne 1 : Recherche
            HStack(spacing: 6) {
                Button {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        controller.isReplaceVisible.toggle()
                    }
                } label: {
                    Image(systemName: controller.isReplaceVisible ? "chevron.down" : "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 18, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(controller.isReplaceVisible ? "Masquer le remplacement" : "Afficher le remplacement")

                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)

                ValentineSearchTextField(
                    text: $controller.searchQuery,
                    placeholder: "Rechercher…",
                    focusToken: controller.focusRequestToken,
                    shouldAutoFocus: true,
                    onSubmit: { backwards in
                        if backwards {
                            controller.findPrevious()
                        } else {
                            controller.findNext()
                        }
                    },
                    onEscape: {
                        controller.close()
                    }
                )
                .frame(minWidth: 160, idealWidth: 200, maxWidth: 240)
                .frame(height: 20)

                if !controller.searchQuery.isEmpty {
                    Text(controller.statusLabel)
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundStyle(controller.matchRanges.isEmpty ? Color.red.opacity(0.85) : .secondary)
                        .padding(.horizontal, 4)

                    Button {
                        controller.searchQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Effacer la recherche")
                }

                Divider()
                    .frame(height: 14)

                Button {
                    controller.isCaseSensitive.toggle()
                } label: {
                    Text("Aa")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(controller.isCaseSensitive ? .primary : .secondary)
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 3)
                                                .background(
                                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                        .fill(controller.isCaseSensitive ? activeAccent.opacity(0.38) : Color.clear)
                                                )
                }
                .buttonStyle(.plain)
                .help("Respecter la casse")

                Button {
                    controller.isWholeWord.toggle()
                } label: {
                    Text("ab")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .underline(controller.isWholeWord)
                        .foregroundStyle(controller.isWholeWord ? .primary : .secondary)
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 3)
                                                .background(
                                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                        .fill(controller.isWholeWord ? activeAccent.opacity(0.38) : Color.clear)
                                                )
                }
                .buttonStyle(.plain)
                .help("Mot entier")

                Button {
                    controller.findPrevious()
                } label: {
                    Image(systemName: "chevron.up")
                        .font(.system(size: 11, weight: .semibold))
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(controller.matchRanges.isEmpty)
                .help("Occurrence précédente (⇧⌘G)")

                Button {
                    controller.findNext()
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(controller.matchRanges.isEmpty)
                .help("Occurrence suivante (⌘G)")

                Button {
                    controller.close()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Fermer (Échap)")
            }

            // Ligne 2 : Remplacer
            if controller.isReplaceVisible {
                HStack(spacing: 6) {
                    Spacer()
                        .frame(width: 18)

                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)

                    ValentineSearchTextField(
                        text: $controller.replaceQuery,
                        placeholder: "Remplacer par…",
                        focusToken: controller.focusRequestToken,
                        shouldAutoFocus: false,
                        onSubmit: { _ in
                            controller.replaceCurrent()
                        },
                        onEscape: {
                            controller.close()
                        }
                    )
                    .frame(minWidth: 160, idealWidth: 200, maxWidth: 240)
                    .frame(height: 20)

                    Spacer()

                    Button("Remplacer") {
                        controller.replaceCurrent()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(controller.matchRanges.isEmpty)

                    Button("Tout") {
                        controller.replaceAll()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(controller.matchRanges.isEmpty)
                    .help("Remplacer toutes les occurrences")
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background {
            GlassEffectContainer(spacing: 6) {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(.clear)
                    .glassEffect(.regular, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            }
        }
        .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(activeAccent.opacity(0.65), lineWidth: 1)
                )
        .shadow(color: .black.opacity(0.14), radius: 14, x: 0, y: 6)
    }
}
