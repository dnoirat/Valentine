import AppKit

enum MarkdownFormattingAction {
    case bold
    case italic
    case underline
    case strikethrough
    case highlight
    case inlineCode
    case codeBlock
    case heading(level: Int)
    case blockquote
    case bulletList
    case numberedList
    case taskList
    case link
    case horizontalRule
    case table
    case footnote
    case comment
}

enum MarkdownFormatter {
    private static let headingPrefixRegex = try! NSRegularExpression(pattern: #"^(#{1,6})([ \t]+)"#)
    private static let blockquotePrefixRegex = try! NSRegularExpression(pattern: #"^([ \t]*>[ \t]?)"#)
    private static let taskPrefixRegex = try! NSRegularExpression(
        pattern: #"^([ \t]*(?:>[ \t]*)*)[-*+][ \t]+\[[ xX]\][ \t]+"#
    )
    private static let taskContinuationRegex = try! NSRegularExpression(
        pattern: #"^([ \t]*(?:>[ \t]*)*)([ \t]*)([-*+])([ \t]+)\[[ xX]\]([ \t]*)(.*)$"#
    )
    private static let bulletPrefixRegex = try! NSRegularExpression(pattern: #"^([ \t]*)[-*+][ \t]+"#)
    private static let numberedPrefixRegex = try! NSRegularExpression(pattern: #"^([ \t]*)\d+\.[ \t]+"#)
    private static let listContinuationRegex = try! NSRegularExpression(
        pattern: #"^([ \t]*(?:>[ \t]*)*)([ \t]*)([-*+]|(\d+)\.)([ \t\u00A0]+)(.*)$"#
    )
    private static let blockquoteContinuationRegex = try! NSRegularExpression(pattern: #"^([ \t]*>)([ \t]*)(.*)$"#)
    private static let hrLineRegex = try! NSRegularExpression(pattern: #"^[ \t]*([-*_])(?:\s*\1){2,}[ \t]*$"#)
    private static let footnoteNumberRegex = try! NSRegularExpression(pattern: #"\[\^(\d+)\]"#)
    private static let inlineLinkRegex = try! NSRegularExpression(pattern: #"(?<!!|\\)\[([^\]]*)\]\(([^)\s]+)\)"#)
    private static let exactLinkRegex = try! NSRegularExpression(pattern: #"^\[([^\]]*)\]\(([^)]*)\)$"#)

    static func apply(_ action: MarkdownFormattingAction, to textView: NSTextView) {
        guard let textStorage = textView.textStorage else { return }
        let selectedRange = textView.selectedRange()
        let nsString = textView.string as NSString

        switch action {
        case .bold:
            toggleInlinePair(open: "**", close: "**", in: textView, storage: textStorage, nsString: nsString, selectedRange: selectedRange, allowMultiline: true)

        case .italic:
            toggleInlinePair(open: "*", close: "*", in: textView, storage: textStorage, nsString: nsString, selectedRange: selectedRange, disallowAdjacentAsterisk: true, allowMultiline: true)

        case .underline:
            toggleInlinePair(open: "~", close: "~", in: textView, storage: textStorage, nsString: nsString, selectedRange: selectedRange, disallowAdjacentTilde: true, allowMultiline: true)

        case .strikethrough:
            toggleInlinePair(open: "~~", close: "~~", in: textView, storage: textStorage, nsString: nsString, selectedRange: selectedRange, allowMultiline: true)

        case .highlight:
            toggleInlinePair(open: "==", close: "==", in: textView, storage: textStorage, nsString: nsString, selectedRange: selectedRange, allowMultiline: true)

        case .inlineCode:
            toggleInlinePair(open: "`", close: "`", in: textView, storage: textStorage, nsString: nsString, selectedRange: selectedRange, disallowAdjacentBacktick: true)

        case .comment:
            toggleInlinePair(open: "%%", close: "%%", in: textView, storage: textStorage, nsString: nsString, selectedRange: selectedRange, allowMultiline: true)

        case .codeBlock:
            toggleCodeBlock(in: textView, storage: textStorage, nsString: nsString, selectedRange: selectedRange)

        case .heading(let level):
            toggleHeading(level: level, in: textView, storage: textStorage, nsString: nsString, selectedRange: selectedRange)

        case .blockquote:
            toggleBlockquote(in: textView, storage: textStorage, nsString: nsString, selectedRange: selectedRange)

        case .bulletList:
            toggleBulletList(in: textView, storage: textStorage, nsString: nsString, selectedRange: selectedRange)

        case .numberedList:
            toggleNumberedList(in: textView, storage: textStorage, nsString: nsString, selectedRange: selectedRange)

        case .taskList:
            toggleTaskList(in: textView, storage: textStorage, nsString: nsString, selectedRange: selectedRange)

        case .link:
            toggleLink(in: textView, storage: textStorage, nsString: nsString, selectedRange: selectedRange)

        case .horizontalRule:
            toggleHorizontalRule(in: textView, storage: textStorage, nsString: nsString, selectedRange: selectedRange)

        case .table:
            guard !isCursorInsideTable(in: textView) else { return }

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
            let cursorOffset = (leading as NSString).length + 2
            replace(range: selectedRange, with: replacement, in: textView, storage: textStorage, newSelection: NSRange(location: selectedRange.location + cursorOffset, length: 0))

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
        }
    }

    static func isCursorInsideTable(in textView: NSTextView) -> Bool {
        let selectedRange = textView.selectedRange()
        if TableRenderer.isLocationInsideTable(selectedRange.location, in: textView) {
            return true
        }
        if selectedRange.length > 0,
           TableRenderer.isLocationInsideTable(max(0, NSMaxRange(selectedRange) - 1), in: textView) {
            return true
        }
        let nsString = textView.string as NSString
        guard nsString.length > 0 else { return false }
        let safeLoc = min(selectedRange.location, nsString.length)
        let lineRange = nsString.lineRange(for: NSRange(location: safeLoc, length: 0))
        let trimmedLine = nsString.substring(with: lineRange).trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedLine.hasPrefix("|")
    }

    // MARK: - Indentation / désindentation des listes (Tab / Maj+Tab)

    static func handleListIndentation(indent: Bool, in textView: NSTextView) -> Bool {
        guard let textStorage = textView.textStorage else { return false }
        let selectedRange = textView.selectedRange()
        let nsString = textView.string as NSString
        guard nsString.length > 0 else { return false }

        let codeBlocks = CodeBlockRenderer.findCodeBlockRanges(in: textView.string)
        if codeBlocks.contains(where: { NSIntersectionRange($0, selectedRange).length > 0 || NSLocationInRange(selectedRange.location, $0) }) {
            return false
        }

        let lineRange = nsString.lineRange(for: selectedRange)
        let blockText = nsString.substring(with: lineRange)
        let hasTrailingNewline = blockText.hasSuffix("\n")
        let body = hasTrailingNewline ? String(blockText.dropLast()) : blockText
        let lines = body.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)

        let anyListLine = lines.contains { line in
            let ns = line as NSString
            let r = NSRange(location: 0, length: ns.length)
            return taskPrefixRegex.firstMatch(in: line, range: r) != nil
                || bulletPrefixRegex.firstMatch(in: line, range: r) != nil
                || numberedPrefixRegex.firstMatch(in: line, range: r) != nil
        }
        guard anyListLine else { return false }

        let indentUnit = "  " // 2 espaces par niveau
        var updatedLines: [String] = []
        var firstLineDelta = 0
        var totalDelta = 0

        for (idx, line) in lines.enumerated() {
            let ns = line as NSString
            let r = NSRange(location: 0, length: ns.length)
            let isList = taskPrefixRegex.firstMatch(in: line, range: r) != nil
                || bulletPrefixRegex.firstMatch(in: line, range: r) != nil
                || numberedPrefixRegex.firstMatch(in: line, range: r) != nil

            guard isList else {
                updatedLines.append(line)
                continue
            }

            if indent {
                updatedLines.append(indentUnit + line)
                if idx == 0 { firstLineDelta = 2 }
                totalDelta += 2
            } else {
                if line.hasPrefix("\t") {
                    updatedLines.append(String(line.dropFirst()))
                    if idx == 0 { firstLineDelta = -1 }
                    totalDelta -= 1
                } else {
                    let spacesToRemove = min(2, line.prefix(while: { $0 == " " }).count)
                    updatedLines.append(String(line.dropFirst(spacesToRemove)))
                    if idx == 0 { firstLineDelta = -spacesToRemove }
                    totalDelta -= spacesToRemove
                }
            }
        }

        var replacement = updatedLines.joined(separator: "\n")
        if hasTrailingNewline { replacement += "\n" }

        let newSelection: NSRange
        if selectedRange.length == 0 {
            let newLoc = max(lineRange.location, selectedRange.location + firstLineDelta)
            newSelection = NSRange(location: newLoc, length: 0)
        } else {
            let newLoc = max(lineRange.location, selectedRange.location + firstLineDelta)
            let newLen = max(0, selectedRange.length + (totalDelta - firstLineDelta))
            newSelection = NSRange(location: newLoc, length: newLen)
        }

        replace(range: lineRange, with: replacement, in: textView, storage: textStorage, newSelection: newSelection)
        return true
    }

    // MARK: - Continuation et sortie de liste / tâche / citation (Entrée / double Entrée)

    static func handleNewline(in textView: NSTextView) -> Bool {
        guard let textStorage = textView.textStorage else { return false }
        let selectedRange = textView.selectedRange()
        guard selectedRange.length == 0 else { return false }

        let nsString = textView.string as NSString
        let caret = selectedRange.location

        let codeBlocks = CodeBlockRenderer.findCodeBlockRanges(in: textView.string)
        if codeBlocks.contains(where: { NSLocationInRange(caret, $0) }) {
            return false
        }

        let lineRange = nsString.lineRange(for: NSRange(location: caret, length: 0))
        let rawLine = nsString.substring(with: lineRange)
        let hasTrailingNewline = rawLine.hasSuffix("\n") || rawLine.hasSuffix("\r")
        let cleanLine = rawLine.trimmingCharacters(in: .newlines)
        let cleanLineNS = cleanLine as NSString

        // 1. Continuation et sortie de liste de tâches (- [ ] / - [x])
        if let taskMatch = taskContinuationRegex.firstMatch(
            in: cleanLine,
            range: NSRange(location: 0, length: cleanLineNS.length)
        ) {
            let quotePrefix = cleanLineNS.substring(with: taskMatch.range(at: 1))
            let indent = cleanLineNS.substring(with: taskMatch.range(at: 2))
            let marker = cleanLineNS.substring(with: taskMatch.range(at: 3))
            let beforeBoxSpacing = cleanLineNS.substring(with: taskMatch.range(at: 4))
            let rawAfterBoxSpacing = cleanLineNS.substring(with: taskMatch.range(at: 5))
            let afterBoxSpacing = rawAfterBoxSpacing.isEmpty ? " " : rawAfterBoxSpacing
            let body = cleanLineNS.substring(with: taskMatch.range(at: 6))

            if body.trimmingCharacters(in: .whitespaces).isEmpty {
                if !indent.isEmpty {
                    let reducedIndent = indent.hasSuffix("\t")
                        ? String(indent.dropLast())
                        : String(indent.dropLast(min(2, indent.count)))
                    let outdented = "\(quotePrefix)\(reducedIndent)\(marker)\(beforeBoxSpacing)[ ]\(afterBoxSpacing)" + (hasTrailingNewline ? "\n" : "")
                    let newCaret = lineRange.location + (outdented as NSString).length - (hasTrailingNewline ? 1 : 0)
                    replace(range: lineRange, with: outdented, in: textView, storage: textStorage, newSelection: NSRange(location: newCaret, length: 0))
                    return true
                }
                let replacement = quotePrefix + (hasTrailingNewline ? "\n" : "")
                let newCaret = lineRange.location + (quotePrefix as NSString).length
                replace(range: lineRange, with: replacement, in: textView, storage: textStorage, newSelection: NSRange(location: newCaret, length: 0))
                return true
            }

            let insertion = "\n\(quotePrefix)\(indent)\(marker)\(beforeBoxSpacing)[ ]\(afterBoxSpacing)"
            let newCaret = caret + (insertion as NSString).length
            replace(
                range: selectedRange,
                with: insertion,
                in: textView,
                storage: textStorage,
                newSelection: NSRange(location: newCaret, length: 0)
            )
            return true
        }

        // 2. Continuation et sortie de liste à puces ou numérotée (y compris dans une citation)
        guard let match = listContinuationRegex.firstMatch(
            in: cleanLine,
            range: NSRange(location: 0, length: cleanLineNS.length)
        ) else {
            // 3. Continuation et sortie de citation (> ) sur double Entrée
            if let quoteMatch = blockquoteContinuationRegex.firstMatch(
                in: cleanLine,
                range: NSRange(location: 0, length: cleanLineNS.length)
            ) {
                let prefix = cleanLineNS.substring(with: quoteMatch.range(at: 1))
                let rawSpacing = cleanLineNS.substring(with: quoteMatch.range(at: 2))
                let spacing = rawSpacing.isEmpty ? " " : rawSpacing
                let body = cleanLineNS.substring(with: quoteMatch.range(at: 3))

                if body.trimmingCharacters(in: .whitespaces).isEmpty {
                    let replacement = hasTrailingNewline ? "\n" : ""
                    replace(
                        range: lineRange,
                        with: replacement,
                        in: textView,
                        storage: textStorage,
                        newSelection: NSRange(location: lineRange.location, length: 0)
                    )
                    return true
                }

                let insertion = "\n\(prefix)\(spacing)"
                let newCaret = caret + (insertion as NSString).length
                replace(
                    range: selectedRange,
                    with: insertion,
                    in: textView,
                    storage: textStorage,
                    newSelection: NSRange(location: newCaret, length: 0)
                )
                return true
            }

            return false
        }

        let quotePrefix = cleanLineNS.substring(with: match.range(at: 1))
        let indent = cleanLineNS.substring(with: match.range(at: 2))
        let marker = cleanLineNS.substring(with: match.range(at: 3))
        let spacing = cleanLineNS.substring(with: match.range(at: 5))
        let body = cleanLineNS.substring(with: match.range(at: 6))

        // Second appui sur Entrée sur une ligne de liste vide -> désindenter d'un niveau ou arrêter la liste
        if body.trimmingCharacters(in: .whitespaces).isEmpty {
            if !indent.isEmpty {
                let reducedIndent = indent.hasSuffix("\t")
                    ? String(indent.dropLast())
                    : String(indent.dropLast(min(2, indent.count)))
                let outdented = "\(quotePrefix)\(reducedIndent)\(marker)\(spacing)" + (hasTrailingNewline ? "\n" : "")
                let newCaret = lineRange.location + (outdented as NSString).length - (hasTrailingNewline ? 1 : 0)
                replace(
                    range: lineRange,
                    with: outdented,
                    in: textView,
                    storage: textStorage,
                    newSelection: NSRange(location: newCaret, length: 0)
                )
                return true
            }

            let replacement = quotePrefix + (hasTrailingNewline ? "\n" : "")
            let newCaret = lineRange.location + (quotePrefix as NSString).length
            replace(
                range: lineRange,
                with: replacement,
                in: textView,
                storage: textStorage,
                newSelection: NSRange(location: newCaret, length: 0)
            )
            return true
        }

        // Premier appui sur Entrée -> continuer la liste avec le marqueur suivant
        let nextMarker: String
        if match.range(at: 4).location != NSNotFound,
           let currentNumber = Int(cleanLineNS.substring(with: match.range(at: 4))) {
            nextMarker = "\(currentNumber + 1)."
        } else {
            nextMarker = marker
        }

        let insertion = "\n\(quotePrefix)\(indent)\(nextMarker)\(spacing)"
        let newCaret = caret + (insertion as NSString).length
        replace(
            range: selectedRange,
            with: insertion,
            in: textView,
            storage: textStorage,
            newSelection: NSRange(location: newCaret, length: 0)
        )
        return true
    }

    // MARK: - Balises inline (ON/OFF)

    private static func toggleInlinePair(
        open: String,
        close: String,
        in textView: NSTextView,
        storage: NSTextStorage,
        nsString: NSString,
        selectedRange: NSRange,
        disallowAdjacentAsterisk: Bool = false,
        disallowAdjacentBacktick: Bool = false,
        disallowAdjacentTilde: Bool = false,
        allowMultiline: Bool = false
    ) {
        let openLen = (open as NSString).length
        let closeLen = (close as NSString).length

        // 1. Cas avec texte sélectionné
        if selectedRange.length > 0 {
            let selectedText = nsString.substring(with: selectedRange)

            // Cas spécifique : sélection incluant "***mot***" lors d'un toggle Italique -> repasser à "**mot**"
            if open == "*",
               selectedRange.length > 6,
               selectedText.hasPrefix("***"),
               selectedText.hasSuffix("***"),
               !selectedText.hasPrefix("****"),
               !selectedText.hasSuffix("****") {
                let innerRange = NSRange(location: selectedRange.location + 1, length: selectedRange.length - 2)
                let innerText = nsString.substring(with: innerRange)
                replace(range: selectedRange, with: innerText, in: textView, storage: storage, newSelection: NSRange(location: selectedRange.location, length: innerRange.length))
                return
            }

            // 1a. La sélection inclut déjà les balises ouvrante et fermante : "**mot**" -> "mot"
            if selectedRange.length >= openLen + closeLen,
               selectedText.hasPrefix(open),
               selectedText.hasSuffix(close),
               !hasForbiddenNeighbor(
                   in: nsString,
                   openLocation: selectedRange.location,
                   closeEnd: NSMaxRange(selectedRange),
                   asterisk: disallowAdjacentAsterisk,
                   backtick: disallowAdjacentBacktick,
                   tilde: disallowAdjacentTilde
               ) {
                let innerRange = NSRange(
                    location: selectedRange.location + openLen,
                    length: selectedRange.length - openLen - closeLen
                )
                let innerText = nsString.substring(with: innerRange)
                let finalSelection = NSRange(location: selectedRange.location, length: innerRange.length)
                replace(range: selectedRange, with: innerText, in: textView, storage: storage, newSelection: finalSelection)
                return
            }

            // 1b. Les balises encadrent immédiatement la sélection : **[mot]** -> "mot"
            if let surrounding = matchingSurroundingRange(
                around: selectedRange,
                open: open,
                close: close,
                in: nsString,
                disallowAdjacentAsterisk: disallowAdjacentAsterisk,
                disallowAdjacentBacktick: disallowAdjacentBacktick,
                disallowAdjacentTilde: disallowAdjacentTilde
            ) {
                let finalSelection = NSRange(location: surrounding.location, length: selectedRange.length)
                replace(range: surrounding, with: selectedText, in: textView, storage: storage, newSelection: finalSelection)
                return
            }

            // 1c. Sélection multi-lignes (hors commentaires %%...%%) : balisage / débalisage ligne par ligne
                        if !allowMultiline || open != "%%", selectedText.contains("\n") {
                            let rawLines = selectedText.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
                            let prefixRegexes = [taskPrefixRegex, bulletPrefixRegex, numberedPrefixRegex, blockquotePrefixRegex]

                            // Découpe chaque ligne en (préfixe, contenu, espaces finaux)
                            let parts: [(prefix: String, content: String, trailing: String)] = rawLines.map { line in
                                let nsLine = line as NSString
                                var start = 0
                                var end = nsLine.length

                                // Espaces initiaux
                                while start < end, let scalar = UnicodeScalar(nsLine.character(at: start)),
                                      CharacterSet.whitespaces.contains(scalar) {
                                    start += 1
                                }
                                // Préfixe de liste / tâche / citation éventuel
                                if start < end {
                                    let tail = nsLine.substring(from: start)
                                    let tailNS = tail as NSString
                                    let tailRange = NSRange(location: 0, length: tailNS.length)
                                    for regex in prefixRegexes {
                                        if let match = regex.firstMatch(in: tail, range: tailRange) {
                                            start += match.range.length
                                            break
                                        }
                                    }
                                }
                                // Espaces finaux
                                while end > start, let scalar = UnicodeScalar(nsLine.character(at: end - 1)),
                                      CharacterSet.whitespaces.contains(scalar) {
                                    end -= 1
                                }

                                let prefix = nsLine.substring(to: start)
                                let content = start < end ? nsLine.substring(with: NSRange(location: start, length: end - start)) : ""
                                let trailing = end < nsLine.length ? nsLine.substring(from: end) : ""
                                return (prefix, content, trailing)
                            }

                            let nonEmptyContents = parts.map(\.content).filter { !$0.isEmpty }
                            let shouldUnwrap = !nonEmptyContents.isEmpty && nonEmptyContents.allSatisfy { content in
                                content.count >= openLen + closeLen && content.hasPrefix(open) && content.hasSuffix(close)
                            }

                            let transformed = parts.map { part -> String in
                                guard !part.content.isEmpty else { return part.prefix + part.trailing }
                                if shouldUnwrap {
                                    let nsContent = part.content as NSString
                                    let inner = nsContent.substring(with: NSRange(location: openLen, length: nsContent.length - openLen - closeLen))
                                    return part.prefix + inner + part.trailing
                                } else {
                                    return part.prefix + open + part.content + close + part.trailing
                                }
                            }.joined(separator: "\n")

                            let finalSelection = NSRange(location: selectedRange.location, length: (transformed as NSString).length)
                            replace(range: selectedRange, with: transformed, in: textView, storage: storage, newSelection: finalSelection)
                            return
                        }

                        // 1d. Sélection mono-ligne : on applique la balise autour du contenu utile (sans inclure les espaces/préfixes de bord)
                        let trimSet = CharacterSet.whitespacesAndNewlines
                        var trimStart = selectedRange.location
                        var trimEnd = NSMaxRange(selectedRange)

                        while trimStart < trimEnd,
                              let scalar = UnicodeScalar(nsString.character(at: trimStart)),
                              trimSet.contains(scalar) {
                            trimStart += 1
                        }
                        while trimEnd > trimStart,
                              let scalar = UnicodeScalar(nsString.character(at: trimEnd - 1)),
                              trimSet.contains(scalar) {
                            trimEnd -= 1
                        }

                        if trimStart < trimEnd {
                            let candidateText = nsString.substring(with: NSRange(location: trimStart, length: trimEnd - trimStart))
                            let candidateNS = candidateText as NSString
                            let candidateRange = NSRange(location: 0, length: candidateNS.length)
                            let prefixRegexes = [taskPrefixRegex, bulletPrefixRegex, numberedPrefixRegex, blockquotePrefixRegex]

                            for regex in prefixRegexes {
                                if let match = regex.firstMatch(in: candidateText, range: candidateRange) {
                                    trimStart += match.range.length
                                    break
                                }
                            }
                        }

                        let targetRange = (trimStart < trimEnd)
                            ? NSRange(location: trimStart, length: trimEnd - trimStart)
                            : selectedRange
                        let targetText = nsString.substring(with: targetRange)
                        let wrapped = "\(open)\(targetText)\(close)"
                        let finalSelection = NSRange(location: targetRange.location + openLen, length: targetRange.length)
                        replace(range: targetRange, with: wrapped, in: textView, storage: storage, newSelection: finalSelection)
                        return       }

        // 2. Cas sans sélection (curseur simple)
        let caret = selectedRange.location

        // 2a. Le curseur est directement entre les deux balises : "**|**" -> ""
        if let emptyPairRange = matchingSurroundingRange(
            around: selectedRange,
            open: open,
            close: close,
            in: nsString,
            disallowAdjacentAsterisk: disallowAdjacentAsterisk,
            disallowAdjacentBacktick: disallowAdjacentBacktick,
            disallowAdjacentTilde: disallowAdjacentTilde
        ) {
            let finalSelection = NSRange(location: emptyPairRange.location, length: 0)
            replace(range: emptyPairRange, with: "", in: textView, storage: storage, newSelection: finalSelection)
            return
        }

        // 2b. Le curseur est à l'intérieur d'un segment déjà balisé : "**mo|t**" -> "mo|t"
        if let enclosing = findEnclosingInlinePair(
            at: caret,
            open: open,
            close: close,
            in: nsString,
            disallowAdjacentAsterisk: disallowAdjacentAsterisk,
            disallowAdjacentBacktick: disallowAdjacentBacktick,
            disallowAdjacentTilde: disallowAdjacentTilde,
            allowMultiline: allowMultiline
        ) {
            let innerRange = NSRange(
                location: enclosing.location + openLen,
                length: enclosing.length - openLen - closeLen
            )
            let innerText = nsString.substring(with: innerRange)
            let relativeCaret = max(0, min(caret - innerRange.location, innerRange.length))
            let finalSelection = NSRange(location: enclosing.location + relativeCaret, length: 0)
            replace(range: enclosing, with: innerText, in: textView, storage: storage, newSelection: finalSelection)
            return
        }

        // 2c. Sinon, insertion des balises ouvrante + fermante avec curseur placé au centre
        let pair = "\(open)\(close)"
        let finalSelection = NSRange(location: caret + openLen, length: 0)
        replace(range: selectedRange, with: pair, in: textView, storage: storage, newSelection: finalSelection)
    }

    private static func matchingSurroundingRange(
        around range: NSRange,
        open: String,
        close: String,
        in nsString: NSString,
        disallowAdjacentAsterisk: Bool,
        disallowAdjacentBacktick: Bool,
        disallowAdjacentTilde: Bool = false
    ) -> NSRange? {
        let openLen = (open as NSString).length
        let closeLen = (close as NSString).length
        let end = NSMaxRange(range)

        guard range.location >= openLen, end + closeLen <= nsString.length else { return nil }

        let beforeRange = NSRange(location: range.location - openLen, length: openLen)
        let afterRange = NSRange(location: end, length: closeLen)

        guard nsString.substring(with: beforeRange) == open,
              nsString.substring(with: afterRange) == close else {
            return nil
        }

        let fullRange = NSRange(location: beforeRange.location, length: openLen + range.length + closeLen)
        if hasForbiddenNeighbor(
            in: nsString,
            openLocation: fullRange.location,
            closeEnd: NSMaxRange(fullRange),
            asterisk: disallowAdjacentAsterisk,
            backtick: disallowAdjacentBacktick,
            tilde: disallowAdjacentTilde
        ) {
            return nil
        }

        return fullRange
    }

    private static func findEnclosingInlinePair(
        at caret: Int,
        open: String,
        close: String,
        in nsString: NSString,
        disallowAdjacentAsterisk: Bool,
        disallowAdjacentBacktick: Bool,
        disallowAdjacentTilde: Bool = false,
        allowMultiline: Bool
    ) -> NSRange? {
        guard nsString.length > 0 else { return nil }
        let safeCaret = max(0, min(caret, nsString.length))
        let searchBounds = allowMultiline
            ? NSRange(location: 0, length: nsString.length)
            : nsString.lineRange(for: NSRange(location: safeCaret, length: 0))

        let openLen = (open as NSString).length
        let closeLen = (close as NSString).length

        var searchStart = searchBounds.location
        let searchEnd = NSMaxRange(searchBounds)

        while searchStart + openLen + closeLen <= searchEnd {
            let openSearchRange = NSRange(location: searchStart, length: searchEnd - searchStart)
            let foundOpen = nsString.range(of: open, options: [], range: openSearchRange)
            guard foundOpen.location != NSNotFound else { break }

            let afterOpen = NSMaxRange(foundOpen)
            guard afterOpen + closeLen <= searchEnd else { break }

            let closeSearchRange = NSRange(location: afterOpen, length: searchEnd - afterOpen)
            let foundClose = nsString.range(of: close, options: [], range: closeSearchRange)
            guard foundClose.location != NSNotFound else { break }

            let candidate = NSRange(location: foundOpen.location, length: NSMaxRange(foundClose) - foundOpen.location)
            let forbidden = hasForbiddenNeighbor(
                in: nsString,
                openLocation: candidate.location,
                closeEnd: NSMaxRange(candidate),
                asterisk: disallowAdjacentAsterisk,
                backtick: disallowAdjacentBacktick,
                tilde: disallowAdjacentTilde
            )

            if !forbidden, safeCaret >= candidate.location, safeCaret <= NSMaxRange(candidate) {
                return candidate
            }

            searchStart = foundOpen.location + 1
        }

        return nil
    }

    private static func hasForbiddenNeighbor(
        in nsString: NSString,
        openLocation: Int,
        closeEnd: Int,
        asterisk: Bool,
        backtick: Bool,
        tilde: Bool = false
    ) -> Bool {
        if asterisk {
            let prevIsStar = openLocation > 0 && nsString.character(at: openLocation - 1) == 42
            let nextIsStar = closeEnd < nsString.length && nsString.character(at: closeEnd) == 42

            if prevIsStar || nextIsStar {
                let prevHasDoubleExtraStar = openLocation >= 2
                    && nsString.character(at: openLocation - 1) == 42
                    && nsString.character(at: openLocation - 2) == 42
                    && (openLocation < 3 || nsString.character(at: openLocation - 3) != 42)
                let nextHasDoubleExtraStar = closeEnd + 1 < nsString.length
                    && nsString.character(at: closeEnd) == 42
                    && nsString.character(at: closeEnd + 1) == 42
                    && (closeEnd + 2 >= nsString.length || nsString.character(at: closeEnd + 2) != 42)

                if !(prevHasDoubleExtraStar && nextHasDoubleExtraStar) {
                    return true
                }
            }
        }
        if backtick {
            if openLocation > 0 && nsString.character(at: openLocation - 1) == 96 { return true }
            if closeEnd < nsString.length && nsString.character(at: closeEnd) == 96 { return true }
        }
        if tilde {
            if openLocation > 0 && nsString.character(at: openLocation - 1) == 126 { return true }
            if closeEnd < nsString.length && nsString.character(at: closeEnd) == 126 { return true }
        }
        return false
    }

    // MARK: - Bloc de code (ON/OFF)

    private static func toggleCodeBlock(
        in textView: NSTextView,
        storage: NSTextStorage,
        nsString: NSString,
        selectedRange: NSRange
    ) {
        let openFence = "```\n"
        let closeFence = "\n```"
        let openLen = (openFence as NSString).length
        let closeLen = (closeFence as NSString).length

        if selectedRange.length > 0 {
            let selectedText = nsString.substring(with: selectedRange)

            if selectedText.hasPrefix(openFence), selectedText.hasSuffix(closeFence), selectedRange.length >= openLen + closeLen {
                let innerRange = NSRange(location: selectedRange.location + openLen, length: selectedRange.length - openLen - closeLen)
                let innerText = nsString.substring(with: innerRange)
                replace(range: selectedRange, with: innerText, in: textView, storage: storage, newSelection: NSRange(location: selectedRange.location, length: innerRange.length))
                return
            }

            if let surrounding = matchingSurroundingRange(
                around: selectedRange,
                open: openFence,
                close: closeFence,
                in: nsString,
                disallowAdjacentAsterisk: false,
                disallowAdjacentBacktick: false
            ) {
                replace(range: surrounding, with: selectedText, in: textView, storage: storage, newSelection: NSRange(location: surrounding.location, length: selectedRange.length))
                return
            }

            let wrapped = "\(openFence)\(selectedText)\(closeFence)"
            replace(range: selectedRange, with: wrapped, in: textView, storage: storage, newSelection: NSRange(location: selectedRange.location + openLen, length: selectedRange.length))
            return
        }

        if let emptyBlock = matchingSurroundingRange(
            around: selectedRange,
            open: openFence,
            close: closeFence,
            in: nsString,
            disallowAdjacentAsterisk: false,
            disallowAdjacentBacktick: false
        ) {
            replace(range: emptyBlock, with: "", in: textView, storage: storage, newSelection: NSRange(location: emptyBlock.location, length: 0))
            return
        }

        let codeBlocks = CodeBlockRenderer.findCodeBlockRanges(in: nsString as String)
        if let existingBlock = codeBlocks.first(where: { NSLocationInRange(selectedRange.location, $0) || selectedRange.location == NSMaxRange($0) }) {
            let blockText = nsString.substring(with: existingBlock)
            var lines = blockText.components(separatedBy: "\n")
            if lines.count >= 2 {
                lines.removeFirst()
                if lines.last?.trimmingCharacters(in: .whitespaces).isEmpty == true, lines.count >= 2 {
                    lines.removeLast()
                }
                if lines.last?.trimmingCharacters(in: .whitespaces).hasPrefix("```") == true {
                    lines.removeLast()
                }
                let unwrapped = lines.joined(separator: "\n") + (blockText.hasSuffix("\n") ? "\n" : "")
                let newCursor = min(existingBlock.location, existingBlock.location + (unwrapped as NSString).length)
                replace(range: existingBlock, with: unwrapped, in: textView, storage: storage, newSelection: NSRange(location: newCursor, length: 0))
                return
            }
        }

        let template = "\(openFence)\(closeFence)"
        replace(range: selectedRange, with: template, in: textView, storage: storage, newSelection: NSRange(location: selectedRange.location + openLen, length: 0))
    }

    // MARK: - Lien (ON/OFF & Édition au clic)

    static func editLink(at charIndex: Int, in textView: NSTextView) {
        guard let storage = textView.textStorage else { return }
        let nsString = textView.string as NSString
        guard nsString.length > 0 else { return }

        let safeIndex = max(0, min(charIndex, nsString.length - 1))
        let lineRange = nsString.lineRange(for: NSRange(location: safeIndex, length: 0))
        let matches = inlineLinkRegex.matches(in: textView.string, range: lineRange)

        guard let matchedLink = matches.first(where: { NSLocationInRange(safeIndex, $0.range) }) else {
            toggleLink(in: textView, storage: storage, nsString: nsString, selectedRange: textView.selectedRange())
            return
        }

        let fullLinkRange = matchedLink.range
        let existingLabel = nsString.substring(with: matchedLink.range(at: 1))
        let existingURL = nsString.substring(with: matchedLink.range(at: 2))

        promptForLink(
            in: textView,
            askForLabel: true,
            initialLabel: existingLabel,
            initialURL: existingURL,
            isEditing: true
        ) { updatedLabel, rawURL in
            guard let activeStorage = textView.textStorage,
                  NSMaxRange(fullLinkRange) <= activeStorage.length else { return }

            let normalizedURL = normalizeLinkURL(rawURL)
            let trimmedLabel = updatedLabel.trimmingCharacters(in: .whitespacesAndNewlines)
            let finalLabel = trimmedLabel.isEmpty ? rawURL : trimmedLabel
            let replacement = "[\(finalLabel)](\(normalizedURL))"
            let endCaret = fullLinkRange.location + (replacement as NSString).length

            replace(
                range: fullLinkRange,
                with: replacement,
                in: textView,
                storage: activeStorage,
                newSelection: NSRange(location: endCaret, length: 0)
            )
        }
    }

    private static func toggleLink(
        in textView: NSTextView,
        storage: NSTextStorage,
        nsString: NSString,
        selectedRange: NSRange
    ) {
        if selectedRange.length > 0 {
            let selectedText = nsString.substring(with: selectedRange)
            let fullMatchRange = NSRange(location: 0, length: (selectedText as NSString).length)

            if let match = exactLinkRegex.firstMatch(in: selectedText, range: fullMatchRange) {
                let label = (selectedText as NSString).substring(with: match.range(at: 1))
                replace(range: selectedRange, with: label, in: textView, storage: storage, newSelection: NSRange(location: selectedRange.location, length: (label as NSString).length))
                return
            }

            if selectedRange.location >= 1,
               nsString.character(at: selectedRange.location - 1) == 91 { // '['
                let afterStart = NSMaxRange(selectedRange)
                let tailRange = NSRange(location: afterStart, length: nsString.length - afterStart)
                let tail = nsString.substring(with: tailRange)
                if tail.hasPrefix("]("), let closeParen = tail.firstIndex(of: ")") {
                    let suffixLen = tail.distance(from: tail.startIndex, to: closeParen) + 1
                    let fullLinkRange = NSRange(location: selectedRange.location - 1, length: 1 + selectedRange.length + suffixLen)
                    replace(range: fullLinkRange, with: selectedText, in: textView, storage: storage, newSelection: NSRange(location: fullLinkRange.location, length: selectedRange.length))
                    return
                }
            }
        } else {
            if let emptyDefaultLink = matchingSurroundingRange(
                around: selectedRange,
                open: "[",
                close: "](https://)",
                in: nsString,
                disallowAdjacentAsterisk: false,
                disallowAdjacentBacktick: false
            ) {
                replace(range: emptyDefaultLink, with: "", in: textView, storage: storage, newSelection: NSRange(location: emptyDefaultLink.location, length: 0))
                return
            }

            if let emptyLink = matchingSurroundingRange(
                around: selectedRange,
                open: "[",
                close: "]()",
                in: nsString,
                disallowAdjacentAsterisk: false,
                disallowAdjacentBacktick: false
            ) {
                replace(range: emptyLink, with: "", in: textView, storage: storage, newSelection: NSRange(location: emptyLink.location, length: 0))
                return
            }
        }

        let hasSelection = selectedRange.length > 0
        promptForLink(in: textView, askForLabel: !hasSelection) { labelInput, rawURL in
            guard let activeStorage = textView.textStorage else { return }
            let currentSelection = textView.selectedRange()
            let currentNSString = textView.string as NSString
            let normalizedURL = normalizeLinkURL(rawURL)

            let finalLabel: String
            if currentSelection.length > 0 {
                finalLabel = currentNSString.substring(with: currentSelection)
            } else {
                let trimmedLabel = labelInput.trimmingCharacters(in: .whitespacesAndNewlines)
                finalLabel = trimmedLabel.isEmpty ? rawURL : trimmedLabel
            }

            let replacement = "[\(finalLabel)](\(normalizedURL))"
            let endCaret = currentSelection.location + (replacement as NSString).length
            replace(
                range: currentSelection,
                with: replacement,
                in: textView,
                storage: activeStorage,
                newSelection: NSRange(location: endCaret, length: 0)
            )
        }
    }

    private static func promptForLink(
        in textView: NSTextView,
        askForLabel: Bool,
        initialLabel: String = "",
        initialURL: String? = nil,
        isEditing: Bool = false,
        completion: @escaping (_ label: String, _ url: String) -> Void
    ) {
        let alert = NSAlert()
        alert.messageText = isEditing ? "Modifier le lien" : "Insérer un lien"
        alert.informativeText = askForLabel
            ? "Renseignez le texte du lien et son adresse web :"
            : "Collez ou saisissez uniquement l’adresse web de destination :"
        alert.alertStyle = .informational
        alert.addButton(withTitle: isEditing ? "Enregistrer" : "Insérer")
        alert.addButton(withTitle: "Annuler")

        let urlField = NSTextField()
        urlField.placeholderString = "apple.com"
        urlField.bezelStyle = .roundedBezel
        urlField.usesSingleLineMode = true
        urlField.lineBreakMode = .byTruncatingTail

        if let initialURL {
            urlField.stringValue = initialURL
        } else if let pasteboardString = NSPasteboard.general.string(forType: .string)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
                  let candidateURL = URL(string: pasteboardString),
                  let scheme = candidateURL.scheme?.lowercased(),
                  ["http", "https", "mailto"].contains(scheme) {
            urlField.stringValue = pasteboardString
        }

        let labelField = NSTextField()
        labelField.placeholderString = "Mon lien"
        labelField.stringValue = initialLabel
        labelField.bezelStyle = .roundedBezel
        labelField.usesSingleLineMode = true
        labelField.lineBreakMode = .byTruncatingTail

        if askForLabel {
            let stack = NSStackView()
            stack.orientation = .vertical
            stack.alignment = .leading
            stack.spacing = 6
            stack.frame = NSRect(x: 0, y: 0, width: 320, height: 96)

            let labelCaption = NSTextField(labelWithString: "Texte affiché :")
            labelCaption.font = .systemFont(ofSize: 12, weight: .medium)
            labelField.frame = NSRect(x: 0, y: 0, width: 320, height: 24)

            let urlCaption = NSTextField(labelWithString: "Adresse URL :")
            urlCaption.font = .systemFont(ofSize: 12, weight: .medium)
            urlField.frame = NSRect(x: 0, y: 0, width: 320, height: 24)

            stack.addArrangedSubview(labelCaption)
            stack.addArrangedSubview(labelField)
            stack.addArrangedSubview(urlCaption)
            stack.addArrangedSubview(urlField)

            alert.accessoryView = stack
            alert.window.initialFirstResponder = labelField
        } else {
            urlField.frame = NSRect(x: 0, y: 0, width: 320, height: 24)
            alert.accessoryView = urlField
            alert.window.initialFirstResponder = urlField
        }

        let handleResponse: (NSApplication.ModalResponse) -> Void = { response in
            guard response == .alertFirstButtonReturn else { return }
            let trimmedURL = urlField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedURL.isEmpty else { return }
            completion(labelField.stringValue, trimmedURL)
        }

        if let window = textView.window {
            alert.beginSheetModal(for: window, completionHandler: handleResponse)
        } else {
            handleResponse(alert.runModal())
        }
    }

    private static func normalizeLinkURL(_ rawURL: String) -> String {
        if rawURL.contains("://") || rawURL.hasPrefix("mailto:") || rawURL.hasPrefix("#") || rawURL.hasPrefix("/") {
            return rawURL
        }
        return "https://\(rawURL)"
    }

    // MARK: - Titres, citations, listes et règle horizontale (ON/OFF)

    private static func toggleHeading(
        level: Int,
        in textView: NSTextView,
        storage: NSTextStorage,
        nsString: NSString,
        selectedRange: NSRange
    ) {
        let clampedLevel = max(1, min(6, level))
        let targetPrefix = String(repeating: "#", count: clampedLevel) + " "
        let lineRange = nsString.lineRange(for: selectedRange)
        let lineText = nsString.substring(with: lineRange)
        let lineNS = lineText as NSString
        let fullLineNSRange = NSRange(location: 0, length: lineNS.length)

        let replacement: String
        let delta: Int

        if let match = headingPrefixRegex.firstMatch(in: lineText, range: fullLineNSRange) {
            let existingHashes = lineNS.substring(with: match.range(at: 1))
            let cleanedLine = lineNS.substring(from: NSMaxRange(match.range))

            if existingHashes.count == clampedLevel {
                replacement = cleanedLine
                delta = -match.range.length
            } else {
                replacement = targetPrefix + cleanedLine
                delta = (targetPrefix as NSString).length - match.range.length
            }
        } else {
            replacement = targetPrefix + lineText
            delta = (targetPrefix as NSString).length
        }

        let newCaret = max(lineRange.location, min(selectedRange.location + delta, lineRange.location + (replacement as NSString).length))
        replace(range: lineRange, with: replacement, in: textView, storage: storage, newSelection: NSRange(location: newCaret, length: selectedRange.length))
    }

    private static func toggleBlockquote(
        in textView: NSTextView,
        storage: NSTextStorage,
        nsString: NSString,
        selectedRange: NSRange
    ) {
        toggleLinePrefixes(
            in: textView,
            storage: storage,
            nsString: nsString,
            selectedRange: selectedRange,
            matchesExisting: { line in
                let ns = line as NSString
                return blockquotePrefixRegex.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)) != nil
            },
            stripExisting: { line in
                let ns = line as NSString
                return blockquotePrefixRegex.stringByReplacingMatches(in: line, range: NSRange(location: 0, length: ns.length), withTemplate: "")
            },
            addPrefix: { _, line in "> \(line)" }
        )
    }

    private static func toggleBulletList(
        in textView: NSTextView,
        storage: NSTextStorage,
        nsString: NSString,
        selectedRange: NSRange
    ) {
        toggleLinePrefixes(
            in: textView,
            storage: storage,
            nsString: nsString,
            selectedRange: selectedRange,
            matchesExisting: { line in
                let ns = line as NSString
                return bulletPrefixRegex.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)) != nil
            },
            stripExisting: { line in
                let ns = line as NSString
                return bulletPrefixRegex.stringByReplacingMatches(in: line, range: NSRange(location: 0, length: ns.length), withTemplate: "$1")
            },
            addPrefix: { _, line in "- \(line)" }
        )
    }

    private static func toggleNumberedList(
        in textView: NSTextView,
        storage: NSTextStorage,
        nsString: NSString,
        selectedRange: NSRange
    ) {
        toggleLinePrefixes(
            in: textView,
            storage: storage,
            nsString: nsString,
            selectedRange: selectedRange,
            matchesExisting: { line in
                let ns = line as NSString
                return numberedPrefixRegex.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)) != nil
            },
            stripExisting: { line in
                let ns = line as NSString
                return numberedPrefixRegex.stringByReplacingMatches(in: line, range: NSRange(location: 0, length: ns.length), withTemplate: "$1")
            },
            addPrefix: { index, line in "\(index + 1). \(line)" }
        )
    }

    private static func toggleTaskList(
        in textView: NSTextView,
        storage: NSTextStorage,
        nsString: NSString,
        selectedRange: NSRange
    ) {
        toggleLinePrefixes(
            in: textView,
            storage: storage,
            nsString: nsString,
            selectedRange: selectedRange,
            matchesExisting: { line in
                let ns = line as NSString
                return taskPrefixRegex.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)) != nil
            },
            stripExisting: { line in
                let ns = line as NSString
                return taskPrefixRegex.stringByReplacingMatches(in: line, range: NSRange(location: 0, length: ns.length), withTemplate: "$1")
            },
            addPrefix: { _, line in
                let ns = line as NSString
                let range = NSRange(location: 0, length: ns.length)
                if bulletPrefixRegex.firstMatch(in: line, range: range) != nil {
                    return bulletPrefixRegex.stringByReplacingMatches(in: line, range: range, withTemplate: "$1- [ ] ")
                }
                return "- [ ] \(line)"
            }
        )
    }

    private static func toggleLinePrefixes(
        in textView: NSTextView,
        storage: NSTextStorage,
        nsString: NSString,
        selectedRange: NSRange,
        matchesExisting: (String) -> Bool,
        stripExisting: (String) -> String,
        addPrefix: (Int, String) -> String
    ) {
        let lineRange = nsString.lineRange(for: selectedRange)
        let lineText = nsString.substring(with: lineRange)
        let hasTrailingNewline = lineText.hasSuffix("\n")
        let bodyText = hasTrailingNewline ? String(lineText.dropLast()) : lineText
        let lines = bodyText.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)

        let nonEmptyLines = lines.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        let shouldRemove = !nonEmptyLines.isEmpty && nonEmptyLines.allSatisfy(matchesExisting)

        var formattedLines: [String] = []
        var prefixCounter = 0

        for line in lines {
            if shouldRemove {
                formattedLines.append(stripExisting(line))
            } else if lines.count > 1 && line.trimmingCharacters(in: .whitespaces).isEmpty {
                formattedLines.append(line)
            } else {
                formattedLines.append(addPrefix(prefixCounter, line))
                prefixCounter += 1
            }
        }

        var formatted = formattedLines.joined(separator: "\n")
        if hasTrailingNewline {
            formatted += "\n"
        }

        let formattedLen = (formatted as NSString).length
        let newSelection: NSRange
        if selectedRange.length == 0 {
            let delta = formattedLen - lineRange.length
            let newCaret = max(lineRange.location, min(selectedRange.location + delta, lineRange.location + formattedLen))
            newSelection = NSRange(location: newCaret, length: 0)
        } else {
            let visibleLen = hasTrailingNewline ? max(0, formattedLen - 1) : formattedLen
            newSelection = NSRange(location: lineRange.location, length: visibleLen)
        }

        replace(range: lineRange, with: formatted, in: textView, storage: storage, newSelection: newSelection)
    }

    private static func toggleHorizontalRule(
        in textView: NSTextView,
        storage: NSTextStorage,
        nsString: NSString,
        selectedRange: NSRange
    ) {
        let lineRange = nsString.lineRange(for: selectedRange)
        let lineText = nsString.substring(with: lineRange)
        let trimmed = lineText.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedNS = trimmed as NSString

        if !trimmed.isEmpty,
           hrLineRegex.firstMatch(in: trimmed, range: NSRange(location: 0, length: trimmedNS.length)) != nil {
            replace(range: lineRange, with: "", in: textView, storage: storage, newSelection: NSRange(location: lineRange.location, length: 0))
            return
        }

        let needsLeadingNewline: Bool = {
            guard selectedRange.location > 0 else { return false }
            let prevChar = nsString.character(at: selectedRange.location - 1)
            return prevChar != 10 && prevChar != 13
        }()
        let leading = needsLeadingNewline ? "\n" : ""
        let replacement = "\(leading)---\n"
        let newCaret = selectedRange.location + (replacement as NSString).length
        replace(range: selectedRange, with: replacement, in: textView, storage: storage, newSelection: NSRange(location: newCaret, length: 0))
    }

    // MARK: - Helpers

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
            newSelection: NSRange
        ) {
            guard textView.shouldChangeText(in: range, replacementString: string) else { return }
            storage.replaceCharacters(in: range, with: string)
            textView.didChangeText()

            let maxLen = storage.length
            let safeLoc = max(0, min(newSelection.location, maxLen))
            let safeLen = max(0, min(newSelection.length, maxLen - safeLoc))
            textView.setSelectedRange(NSRange(location: safeLoc, length: safeLen))

            // Force le recalcul immédiat de la géométrie du paragraphe (évite le saut vertical sur les titres vides)
            if let lm = textView.layoutManager, let tc = textView.textContainer {
                lm.ensureLayout(for: tc)
            }
            if let valentineTextView = textView as? ValentineTextView {
                valentineTextView.syncHeadingTypingAttributesIfNeeded()
            }
            textView.needsDisplay = true
        }
}
