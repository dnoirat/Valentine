import AppKit

enum MarkdownFormattingAction {
    case bold
    case italic
    case strikethrough
    case highlight
    case inlineCode
    case codeBlock
    case heading(level: Int)
    case blockquote
    case bulletList
    case numberedList
    case link
    case horizontalRule
    case table
    case footnote
    case comment
}

enum MarkdownFormatter {
    private static let headingPrefixRegex = try! NSRegularExpression(pattern: #"^#{1,6}\s+"#)
    private static let footnoteNumberRegex = try! NSRegularExpression(pattern: #"\[\^(\d+)\]"#)

    static func apply(_ action: MarkdownFormattingAction, to textView: NSTextView) {
        guard let textStorage = textView.textStorage else { return }
        let selectedRange = textView.selectedRange()
        let nsString = textView.string as NSString
        let selectedText = selectedRange.length > 0 ? nsString.substring(with: selectedRange) : ""

        switch action {
        case .bold:
            let inner = selectedText.isEmpty ? "texte en gras" : selectedText
            let replacement = "**\(inner)**"
            let offset = selectedText.isEmpty ? 2 : (replacement as NSString).length
            replace(range: selectedRange, with: replacement, in: textView, storage: textStorage, cursorOffset: offset)

        case .italic:
            let inner = selectedText.isEmpty ? "texte en italique" : selectedText
            let replacement = "*\(inner)*"
            let offset = selectedText.isEmpty ? 1 : (replacement as NSString).length
            replace(range: selectedRange, with: replacement, in: textView, storage: textStorage, cursorOffset: offset)

        case .strikethrough:
            let inner = selectedText.isEmpty ? "texte biffé" : selectedText
            let replacement = "~~\(inner)~~"
            let offset = selectedText.isEmpty ? 2 : (replacement as NSString).length
            replace(range: selectedRange, with: replacement, in: textView, storage: textStorage, cursorOffset: offset)

        case .highlight:
            let inner = selectedText.isEmpty ? "texte surligné" : selectedText
            let replacement = "==\(inner)=="
            let offset = selectedText.isEmpty ? 2 : (replacement as NSString).length
            replace(range: selectedRange, with: replacement, in: textView, storage: textStorage, cursorOffset: offset)

        case .inlineCode:
            let inner = selectedText.isEmpty ? "code" : selectedText
            let replacement = "`\(inner)`"
            let offset = selectedText.isEmpty ? 1 : (replacement as NSString).length
            replace(range: selectedRange, with: replacement, in: textView, storage: textStorage, cursorOffset: offset)

        case .codeBlock:
            let inner = selectedText.isEmpty ? "code" : selectedText
            let replacement = "```\n\(inner)\n```"
            let offset = selectedText.isEmpty ? 4 : (replacement as NSString).length
            replace(range: selectedRange, with: replacement, in: textView, storage: textStorage, cursorOffset: offset)

        case .heading(let level):
            let clampedLevel = max(1, min(6, level))
            let prefix = String(repeating: "#", count: clampedLevel) + " "
            let lineRange = nsString.lineRange(for: selectedRange)
            let lineText = nsString.substring(with: lineRange)
            let cleanedLine = headingPrefixRegex.stringByReplacingMatches(
                in: lineText,
                range: NSRange(location: 0, length: (lineText as NSString).length),
                withTemplate: ""
            )
            replace(range: lineRange, with: prefix + cleanedLine, in: textView, storage: textStorage)

        case .blockquote:
            prefixEachLine(in: textView, storage: textStorage, nsString: nsString, selectedRange: selectedRange) { _ in
                "> "
            }

        case .bulletList:
            prefixEachLine(in: textView, storage: textStorage, nsString: nsString, selectedRange: selectedRange) { _ in
                "- "
            }

        case .numberedList:
            prefixEachLine(in: textView, storage: textStorage, nsString: nsString, selectedRange: selectedRange) { index in
                "\(index + 1). "
            }

        case .link:
            if selectedText.isEmpty {
                let replacement = "[texte du lien](https://)"
                replace(range: selectedRange, with: replacement, in: textView, storage: textStorage, cursorOffset: 1)
            } else {
                let replacement = "[\(selectedText)](https://)"
                let offset = (replacement as NSString).length - 1
                replace(range: selectedRange, with: replacement, in: textView, storage: textStorage, cursorOffset: offset)
            }

        case .horizontalRule:
            let replacement = "\n---\n"
            let offset = (replacement as NSString).length
            replace(range: selectedRange, with: replacement, in: textView, storage: textStorage, cursorOffset: offset)

        case .table:
            let needsLeadingNewline: Bool = {
                guard selectedRange.location > 0 else { return false }
                let prevChar = nsString.character(at: selectedRange.location - 1)
                return prevChar != 10 && prevChar != 13
            }()
            let leading = needsLeadingNewline ? "\n\n" : ""

            let endIndex = NSMaxRange(selectedRange)
            let needsTrailingNewline: Bool = {
                guard endIndex < nsString.length else { return true }
                let nextChar = nsString.character(at: endIndex)
                return nextChar != 10 && nextChar != 13
            }()
            let trailing = needsTrailingNewline ? "\n" : ""

            let template = """
            |  |  |  |
            | --- | --- | --- |
            |  |  |  |
            """
            let replacement = leading + template + trailing
            // Place le curseur au centre de la première cellule d'en-tête ("|  |")
            let cursorOffset = (leading as NSString).length + 2
            replace(range: selectedRange, with: replacement, in: textView, storage: textStorage, cursorOffset: cursorOffset)

        case .footnote:
            let existingNumbers = extractFootnoteNumbers(from: textStorage.string)
            let nextNumber = (existingNumbers.max() ?? 0) + 1
            let reference = "[^\(nextNumber)]"
            let definition = "\n\n\(reference): "

            guard textView.shouldChangeText(in: selectedRange, replacementString: reference) else { return }
            textStorage.replaceCharacters(in: selectedRange, with: reference)
            textView.didChangeText()

            let endRange = NSRange(location: textStorage.length, length: 0)
            if textView.shouldChangeText(in: endRange, replacementString: definition) {
                textStorage.replaceCharacters(in: endRange, with: definition)
                textView.didChangeText()
            }

            textView.setSelectedRange(NSRange(location: textStorage.length, length: 0))

        case .comment:
            let inner = selectedText.isEmpty ? "commentaire" : selectedText
            let replacement = "%%\(inner)%%"
            let offset = selectedText.isEmpty ? 2 : (replacement as NSString).length
            replace(range: selectedRange, with: replacement, in: textView, storage: textStorage, cursorOffset: offset)
        }
    }

    private static func prefixEachLine(
        in textView: NSTextView,
        storage: NSTextStorage,
        nsString: NSString,
        selectedRange: NSRange,
        prefixProvider: (Int) -> String
    ) {
        let lineRange = nsString.lineRange(for: selectedRange)
        let lineText = nsString.substring(with: lineRange)
        let hasTrailingNewline = lineText.hasSuffix("\n")
        let bodyText = hasTrailingNewline ? String(lineText.dropLast()) : lineText
        let lines = bodyText.split(separator: "\n", omittingEmptySubsequences: false)
        var formatted = lines.enumerated().map { index, line in
            "\(prefixProvider(index))\(line)"
        }.joined(separator: "\n")
        if hasTrailingNewline {
            formatted += "\n"
        }
        replace(range: lineRange, with: formatted, in: textView, storage: storage)
    }

    private static func extractFootnoteNumbers(from text: String) -> [Int] {
        let nsText = text as NSString
        let range = NSRange(location: 0, length: nsText.length)
        return footnoteNumberRegex.matches(in: text, range: range).compactMap { match in
            guard match.numberOfRanges > 1 else { return nil }
            return Int(nsText.substring(with: match.range(at: 1)))
        }
    }

    private static func replace(
        range: NSRange,
        with string: String,
        in textView: NSTextView,
        storage: NSTextStorage,
        cursorOffset: Int? = nil
    ) {
        guard textView.shouldChangeText(in: range, replacementString: string) else { return }
        storage.replaceCharacters(in: range, with: string)
        textView.didChangeText()

        let nsString = string as NSString
        let targetLocation: Int
        if let offset = cursorOffset {
            targetLocation = range.location + offset
        } else {
            targetLocation = range.location + nsString.length
        }

        let safeLocation = max(0, min(targetLocation, storage.length))
        textView.setSelectedRange(NSRange(location: safeLocation, length: 0))
    }
}
