import AppKit

final class MarkdownHighlighter {
    private static let headingRegex = try! NSRegularExpression(pattern: #"^(#{1,6})([ \t]+)(.*)$"#, options: [.anchorsMatchLines])
    private static let hrRegex = try! NSRegularExpression(pattern: #"^[ \t]*([-*_])(?:\s*\1){2,}[ \t]*$"#, options: [.anchorsMatchLines])
    private static let bulletListRegex = try! NSRegularExpression(pattern: #"^([ \t]*)([-*+])([ \t]+)(.*)$"#, options: [.anchorsMatchLines])
    private static let numberedListRegex = try! NSRegularExpression(pattern: #"^([ \t]*\d+\.)([ \t]+)(.*)$"#, options: [.anchorsMatchLines])
    private static let blockquoteRegex = try! NSRegularExpression(pattern: #"^(>)([ \t]+)(.*)$"#, options: [.anchorsMatchLines])
    private static let footnoteDefRegex = try! NSRegularExpression(pattern: #"^(\[\^[^\]]+\]:)(.*)$"#, options: [.anchorsMatchLines])
    private static let footnoteRefRegex = try! NSRegularExpression(pattern: #"(\[\^[^\]]+\])(?!:)"#, options: [.anchorsMatchLines])
    private static let linkRegex = try! NSRegularExpression(pattern: #"(\[)([^\]]+)(\]\()([^)\s]+)(\))"#, options: [.anchorsMatchLines])
    private static let highlightRegex = try! NSRegularExpression(pattern: #"(==)([^=\n]+)(==)"#, options: [.anchorsMatchLines])
    private static let strikethroughRegex = try! NSRegularExpression(pattern: #"(~~)([^~\n]+)(~~)"#, options: [.anchorsMatchLines])
    private static let boldRegex = try! NSRegularExpression(pattern: #"(\*\*)([^\*\n]+?)(\*\*)"#, options: [.anchorsMatchLines])
    private static let italicRegex = try! NSRegularExpression(pattern: #"(?<!\*|_)(\*|_)(?!\*|_|\s)([^\*_\n]+?)(?<!\*|_|\s)(\1)(?!\*|_)"#, options: [.anchorsMatchLines])
    private static let inlineCodeRegex = try! NSRegularExpression(pattern: #"(?<!`)`([^`\n]+)`(?!`)"#, options: [.anchorsMatchLines])
    private static let commentRegex = try! NSRegularExpression(pattern: #"(%%)([\s\S]+?)(%%)"#, options: [.anchorsMatchLines])

    private var typography: ValentineTypographySnapshot
    private var baseFont: NSFont
    private var boldFont: NSFont
    private var italicFont: NSFont
    private var boldItalicFont: NSFont
    private var footnoteRefFont: NSFont
    private var headingFonts: [Int: NSFont]
    private var defaultParagraphStyle: NSParagraphStyle
    private var flatParagraphStyle: NSParagraphStyle
    private var codeBlockParagraphStyle: NSParagraphStyle
    private var blockquoteParagraphStyle: NSParagraphStyle

    private var textColor: NSColor
    private var syntaxColor: NSColor
    private var secondaryColor: NSColor
    private var codeFillColor: NSColor
    private let hiddenMarkerFont = NSFont.systemFont(ofSize: 0.01)
    private let accentColor = NSColor(calibratedRed: 0.85, green: 0.18, blue: 0.16, alpha: 1.0)
    private let highlightFillColor = NSColor(calibratedRed: 0.85, green: 0.18, blue: 0.16, alpha: 0.16)

    private var previousActiveLineRange: NSRange?

    init(typography: ValentineTypographySnapshot = .default) {
        self.typography = typography
        self.baseFont = typography.fontFamily.makeFont(size: typography.fontSize, weight: .regular)
        self.boldFont = typography.fontFamily.makeFont(size: typography.fontSize, weight: .bold)
        self.italicFont = typography.fontFamily.makeFont(size: typography.fontSize, weight: .regular, italic: true)
        self.boldItalicFont = typography.fontFamily.makeFont(size: typography.fontSize, weight: .bold, italic: true)
        self.footnoteRefFont = typography.fontFamily.makeFont(size: max(11, typography.fontSize - 2), weight: .bold)
        self.headingFonts = Self.buildHeadingFonts(for: typography)
        self.defaultParagraphStyle = Self.buildParagraphStyle(
            lineSpacing: typography.lineSpacing,
            firstLineIndent: typography.firstLineIndentPoints
        )
        self.flatParagraphStyle = Self.buildParagraphStyle(lineSpacing: typography.lineSpacing)
        self.codeBlockParagraphStyle = Self.buildParagraphStyle(lineSpacing: typography.lineSpacing, headIndent: 16, tailIndent: -16)
        self.blockquoteParagraphStyle = Self.buildParagraphStyle(lineSpacing: typography.lineSpacing, headIndent: 16)
        self.textColor = typography.textColor
        self.syntaxColor = typography.syntaxColor
        self.secondaryColor = typography.secondaryTextColor
        self.codeFillColor = typography.codeFillColor
    }

    @discardableResult
    func updateTypography(_ newTypography: ValentineTypographySnapshot) -> Bool {
        guard newTypography != typography else { return false }
        typography = newTypography
        baseFont = newTypography.fontFamily.makeFont(size: newTypography.fontSize, weight: .regular)
        boldFont = newTypography.fontFamily.makeFont(size: newTypography.fontSize, weight: .bold)
        italicFont = newTypography.fontFamily.makeFont(size: newTypography.fontSize, weight: .regular, italic: true)
        boldItalicFont = newTypography.fontFamily.makeFont(size: newTypography.fontSize, weight: .bold, italic: true)
        footnoteRefFont = newTypography.fontFamily.makeFont(size: max(11, newTypography.fontSize - 2), weight: .bold)
        headingFonts = Self.buildHeadingFonts(for: newTypography)
        defaultParagraphStyle = Self.buildParagraphStyle(
            lineSpacing: newTypography.lineSpacing,
            firstLineIndent: newTypography.firstLineIndentPoints
        )
        flatParagraphStyle = Self.buildParagraphStyle(lineSpacing: newTypography.lineSpacing)
        codeBlockParagraphStyle = Self.buildParagraphStyle(lineSpacing: newTypography.lineSpacing, headIndent: 16, tailIndent: -16)
        blockquoteParagraphStyle = Self.buildParagraphStyle(lineSpacing: newTypography.lineSpacing, headIndent: 16)
        textColor = newTypography.textColor
        syntaxColor = newTypography.syntaxColor
        secondaryColor = newTypography.secondaryTextColor
        codeFillColor = newTypography.codeFillColor
        return true
    }

    func highlight(
        _ textStorage: NSTextStorage,
        selectedRange: NSRange? = nil,
        editedRange: NSRange? = nil,
        editorColumnWidth: CGFloat? = nil
    ) {
        let fullLength = textStorage.length
        let fullRange = NSRange(location: 0, length: fullLength)
        guard fullLength > 0 else {
            previousActiveLineRange = nil
            return
        }

        let text = textStorage.string
        let nsText = text as NSString
        let currentActiveLine = activeLineRange(in: nsText, selectedRange: selectedRange)

        let codeBlockRanges = CodeBlockRenderer.findCodeBlockRanges(in: text)
        let effectiveColumnWidth = editorColumnWidth ?? typography.maxColumnWidth
        let tables = TableRenderer.findTables(
            in: text,
            excluding: codeBlockRanges,
            regularFont: baseFont,
            headerFont: boldFont,
            editorColumnWidth: effectiveColumnWidth
        )

        let targetRange: NSRange
        if let editedRange = editedRange, fullLength > 2_000 {
            var dirty = editedRange
            if let currentActiveLine = currentActiveLine {
                dirty = NSUnionRange(dirty, currentActiveLine)
            }
            if let previous = previousActiveLineRange, NSMaxRange(previous) <= fullLength {
                dirty = NSUnionRange(dirty, previous)
            }

            let contextStart = max(0, dirty.location - 400)
            let contextEnd = min(fullLength, NSMaxRange(dirty) + 400)
            var expanded = nsText.lineRange(for: NSRange(location: contextStart, length: contextEnd - contextStart))

            // Étend la plage cible si elle coupe un bloc multiligne (code, tableau ou commentaire %% ... %%)
            for blockRange in codeBlockRanges where rangesOverlapOrTouch(blockRange, expanded) {
                expanded = NSUnionRange(expanded, blockRange)
            }
            for table in tables where rangesOverlapOrTouch(table.fullRange, expanded) {
                expanded = NSUnionRange(expanded, table.fullRange)
            }
            Self.commentRegex.enumerateMatches(in: text, options: [], range: fullRange) { match, _, _ in
                guard let match else { return }
                if rangesOverlapOrTouch(match.range, expanded) {
                    expanded = NSUnionRange(expanded, match.range)
                }
            }

            let clampedStart = max(0, min(expanded.location, fullLength))
            let clampedEnd = max(clampedStart, min(NSMaxRange(expanded), fullLength))
            targetRange = nsText.lineRange(for: NSRange(location: clampedStart, length: clampedEnd - clampedStart))
        } else {
            targetRange = fullRange
        }

        previousActiveLineRange = currentActiveLine

        textStorage.beginEditing()

        // 1. Style de base sur la plage cible
        textStorage.setAttributes([
            .font: baseFont,
            .foregroundColor: textColor,
            .paragraphStyle: defaultParagraphStyle,
            .strikethroughStyle: 0,
            .underlineStyle: 0,
            .valentineCodeBlock: false,
            .valentineBlockquote: false,
            .valentineHorizontalRule: false
        ], range: targetRange)
        textStorage.removeAttribute(.link, range: targetRange)
        textStorage.removeAttribute(.attachment, range: targetRange)
        textStorage.removeAttribute(.valentineTable, range: targetRange)

        // 2. Blocs de code clôturés (``` ... ```)
        for blockRange in codeBlockRanges {
            let intersection = NSIntersectionRange(blockRange, targetRange)
            guard intersection.length > 0 else { continue }
            textStorage.addAttributes([
                .font: baseFont,
                .foregroundColor: secondaryColor,
                .paragraphStyle: codeBlockParagraphStyle,
                .strikethroughStyle: 0,
                .underlineStyle: 0,
                .valentineCodeBlock: true
            ], range: intersection)
        }

        // 2 bis. Tableaux Markdown
        var renderedTableRanges: [NSRange] = []

        for table in tables {
            renderedTableRanges.append(table.fullRange)
            let tableParagraphStyle = TableRenderer.makeParagraphStyle(lineSpacing: typography.lineSpacing)

            let fullIntersection = NSIntersectionRange(table.fullRange, targetRange)
            guard fullIntersection.length > 0 else { continue }

            textStorage.addAttributes([
                .valentineTable: table,
                .paragraphStyle: tableParagraphStyle,
                .font: baseFont,
                .foregroundColor: NSColor.clear
            ], range: fullIntersection)

            let headerIntersection = NSIntersectionRange(table.headerRow.lineRange, targetRange)
            if headerIntersection.length > 0 {
                textStorage.addAttribute(.font, value: boldFont, range: headerIntersection)
            }

            let sepBodyLength = max(0, table.separatorLineRange.length - 1)
            if sepBodyLength > 0 {
                hideRange(NSRange(location: table.separatorLineRange.location, length: sepBodyLength), in: textStorage)
            }

            TableRenderer.applyRowLayout(table.headerRow, table: table, to: textStorage, hiddenMarkerFont: hiddenMarkerFont)
            for bodyRow in table.bodyRows {
                TableRenderer.applyRowLayout(bodyRow, table: table, to: textStorage, hiddenMarkerFont: hiddenMarkerFont)
            }
        }

        let excludedRanges = codeBlockRanges + renderedTableRanges

        // 3. Titres (# Titre) — sans alinéa
        applyRegex(Self.headingRegex, in: text, searchRange: targetRange, excluding: excludedRanges) { match in
            let hashesRange = match.range(at: 1)
            let spaceRange = match.range(at: 2)
            let titleTextRange = match.range(at: 3)

            let level = hashesRange.length
            let headingFont = self.headingFonts[level] ?? self.boldFont

            textStorage.addAttribute(.paragraphStyle, value: self.flatParagraphStyle, range: match.range)
            textStorage.addAttribute(.font, value: headingFont, range: titleTextRange)

            let reveal = shouldRevealMarkers(for: match.range, selectedRange: selectedRange, activeLineRange: currentActiveLine)
            if reveal {
                textStorage.addAttribute(.font, value: headingFont, range: hashesRange)
                textStorage.addAttribute(.foregroundColor, value: self.accentColor, range: hashesRange)
            } else {
                hideRange(hashesRange, in: textStorage)
                hideRange(spaceRange, in: textStorage)
            }
        }

        // 4. Règles horizontales (---, ***, ___) — sans alinéa
        applyRegex(Self.hrRegex, in: text, searchRange: targetRange, excluding: excludedRanges) { match in
            let reveal = shouldRevealMarkers(for: match.range, selectedRange: selectedRange, activeLineRange: currentActiveLine)
            textStorage.addAttributes([
                .valentineHorizontalRule: true,
                .paragraphStyle: self.flatParagraphStyle
            ], range: match.range)

            if reveal {
                textStorage.addAttribute(.foregroundColor, value: self.accentColor, range: match.range)
            } else {
                hideRange(match.range, in: textStorage)
            }
        }

        // 5. Listes à puces (- / * / +) — sans alinéa
        applyRegex(Self.bulletListRegex, in: text, searchRange: targetRange, excluding: excludedRanges) { match in
            textStorage.addAttribute(.paragraphStyle, value: self.flatParagraphStyle, range: match.range)
            textStorage.addAttribute(.foregroundColor, value: self.accentColor, range: match.range(at: 2))
        }

        // 6. Listes numérotées (1. ) — sans alinéa
        applyRegex(Self.numberedListRegex, in: text, searchRange: targetRange, excluding: excludedRanges) { match in
            textStorage.addAttribute(.paragraphStyle, value: self.flatParagraphStyle, range: match.range)
            textStorage.addAttribute(.foregroundColor, value: self.accentColor, range: match.range(at: 1))
        }

        // 7. Citations (> texte)
        applyRegex(Self.blockquoteRegex, in: text, searchRange: targetRange, excluding: excludedRanges) { match in
            let markerRange = match.range(at: 1)
            let spaceRange = match.range(at: 2)
            let contentRange = match.range(at: 3)
            let reveal = shouldRevealMarkers(for: match.range, selectedRange: selectedRange, activeLineRange: currentActiveLine)

            textStorage.addAttributes([
                .valentineBlockquote: true,
                .paragraphStyle: self.blockquoteParagraphStyle
            ], range: match.range)

            textStorage.addAttribute(.foregroundColor, value: self.secondaryColor, range: contentRange)

            if reveal {
                textStorage.addAttribute(.foregroundColor, value: self.accentColor, range: markerRange)
            } else {
                hideRange(markerRange, in: textStorage)
                hideRange(spaceRange, in: textStorage)
            }
        }

        // 8. Définitions de notes de bas de page ([^1]: note) — sans alinéa
        applyRegex(Self.footnoteDefRegex, in: text, searchRange: targetRange, excluding: excludedRanges) { match in
            textStorage.addAttribute(.paragraphStyle, value: self.flatParagraphStyle, range: match.range)
            textStorage.addAttribute(.foregroundColor, value: self.accentColor, range: match.range(at: 1))
            textStorage.addAttribute(.foregroundColor, value: self.secondaryColor, range: match.range(at: 2))
        }

        // 9. Références inline de notes de bas de page ([^1])
        applyRegex(Self.footnoteRefRegex, in: text, searchRange: targetRange, excluding: excludedRanges) { match in
            textStorage.addAttribute(.foregroundColor, value: self.accentColor, range: match.range(at: 1))
            textStorage.addAttribute(.font, value: self.footnoteRefFont, range: match.range(at: 1))
        }

        // 10. Liens ([texte](url))
        applyRegex(Self.linkRegex, in: text, searchRange: targetRange, excluding: excludedRanges) { match in
            let fullLinkRange = match.range(at: 0)
            let openBracket = match.range(at: 1)
            let labelRange = match.range(at: 2)
            let middleAndUrlRange = NSRange(
                location: match.range(at: 3).location,
                length: NSMaxRange(match.range(at: 5)) - match.range(at: 3).location
            )
            let urlString = nsText.substring(with: match.range(at: 4))

            textStorage.addAttribute(.foregroundColor, value: self.accentColor, range: labelRange)
            textStorage.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: labelRange)

            if let url = URL(string: urlString) {
                textStorage.addAttribute(.link, value: url, range: fullLinkRange)
            }

            let reveal = shouldRevealMarkers(for: fullLinkRange, selectedRange: selectedRange, activeLineRange: currentActiveLine)
            if reveal {
                textStorage.addAttribute(.foregroundColor, value: self.syntaxColor, range: openBracket)
                textStorage.addAttribute(.foregroundColor, value: self.syntaxColor, range: match.range(at: 3))
                textStorage.addAttribute(.foregroundColor, value: self.secondaryColor, range: match.range(at: 4))
                textStorage.addAttribute(.foregroundColor, value: self.syntaxColor, range: match.range(at: 5))
            } else {
                hideRange(openBracket, in: textStorage)
                hideRange(middleAndUrlRange, in: textStorage)
            }
        }

        // 11. Surlignage (==texte==)
        applyRegex(Self.highlightRegex, in: text, searchRange: targetRange, excluding: excludedRanges) { match in
            let openMarker = match.range(at: 1)
            let contentRange = match.range(at: 2)
            let closeMarker = match.range(at: 3)
            let reveal = shouldRevealMarkers(for: match.range, selectedRange: selectedRange, activeLineRange: currentActiveLine)

            textStorage.addAttribute(.backgroundColor, value: self.highlightFillColor, range: contentRange)
            textStorage.addAttribute(.foregroundColor, value: self.accentColor, range: contentRange)

            if reveal {
                textStorage.addAttribute(.foregroundColor, value: self.accentColor, range: openMarker)
                textStorage.addAttribute(.foregroundColor, value: self.accentColor, range: closeMarker)
            } else {
                hideRange(openMarker, in: textStorage)
                hideRange(closeMarker, in: textStorage)
            }
        }

        // 12. Biffé (~~texte~~)
        applyRegex(Self.strikethroughRegex, in: text, searchRange: targetRange, excluding: excludedRanges) { match in
            let openMarker = match.range(at: 1)
            let contentRange = match.range(at: 2)
            let closeMarker = match.range(at: 3)
            let reveal = shouldRevealMarkers(for: match.range, selectedRange: selectedRange, activeLineRange: currentActiveLine)

            textStorage.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: contentRange)
            textStorage.addAttribute(.foregroundColor, value: self.secondaryColor, range: contentRange)

            if reveal {
                textStorage.addAttribute(.foregroundColor, value: self.accentColor, range: openMarker)
                textStorage.addAttribute(.foregroundColor, value: self.accentColor, range: closeMarker)
            } else {
                hideRange(openMarker, in: textStorage)
                hideRange(closeMarker, in: textStorage)
            }
        }

        // 13. Gras (**texte**)
        applyRegex(Self.boldRegex, in: text, searchRange: targetRange, excluding: excludedRanges) { match in
            let openMarker = match.range(at: 1)
            let contentRange = match.range(at: 2)
            let closeMarker = match.range(at: 3)
            let reveal = shouldRevealMarkers(for: match.range, selectedRange: selectedRange, activeLineRange: currentActiveLine)

            textStorage.addAttribute(.font, value: self.boldFont, range: contentRange)

            if reveal {
                textStorage.addAttribute(.foregroundColor, value: self.accentColor, range: openMarker)
                textStorage.addAttribute(.foregroundColor, value: self.accentColor, range: closeMarker)
            } else {
                hideRange(openMarker, in: textStorage)
                hideRange(closeMarker, in: textStorage)
            }
        }

        // 14. Italique (*texte* ou _texte_)
        applyRegex(Self.italicRegex, in: text, searchRange: targetRange, excluding: excludedRanges) { match in
            let openMarker = match.range(at: 1)
            let contentRange = match.range(at: 2)
            let closeMarker = match.range(at: 3)
            let reveal = shouldRevealMarkers(for: match.range, selectedRange: selectedRange, activeLineRange: currentActiveLine)

            let existingFont = textStorage.attribute(.font, at: contentRange.location, effectiveRange: nil) as? NSFont
            let isAlreadyBold = existingFont?.fontDescriptor.symbolicTraits.contains(.bold) ?? false
            textStorage.addAttribute(.font, value: isAlreadyBold ? self.boldItalicFont : self.italicFont, range: contentRange)

            if reveal {
                textStorage.addAttribute(.foregroundColor, value: self.accentColor, range: openMarker)
                textStorage.addAttribute(.foregroundColor, value: self.accentColor, range: closeMarker)
            } else {
                hideRange(openMarker, in: textStorage)
                hideRange(closeMarker, in: textStorage)
            }
        }

        // 15. Code inline (`code`)
        applyRegex(Self.inlineCodeRegex, in: text, searchRange: targetRange, excluding: excludedRanges) { match in
            textStorage.addAttribute(.foregroundColor, value: self.accentColor, range: match.range(at: 0))
            textStorage.addAttribute(.backgroundColor, value: self.codeFillColor, range: match.range(at: 0))
        }

        // 16. Commentaires (%%texte%%)
        applyRegex(Self.commentRegex, in: text, searchRange: targetRange, excluding: excludedRanges) { match in
            let openMarker = match.range(at: 1)
            let commentBodyRange = match.range(at: 2)
            let closeMarker = match.range(at: 3)
            let reveal = shouldRevealMarkers(for: match.range, selectedRange: selectedRange, activeLineRange: currentActiveLine)

            textStorage.addAttributes([
                .font: self.italicFont,
                .foregroundColor: self.secondaryColor
            ], range: commentBodyRange)

            if reveal {
                textStorage.addAttribute(.foregroundColor, value: self.syntaxColor, range: openMarker)
                textStorage.addAttribute(.foregroundColor, value: self.syntaxColor, range: closeMarker)
            } else {
                hideRange(openMarker, in: textStorage)
                hideRange(closeMarker, in: textStorage)
            }
        }

        textStorage.endEditing()
    }

    private func rangesOverlapOrTouch(_ lhs: NSRange, _ rhs: NSRange) -> Bool {
        if NSIntersectionRange(lhs, rhs).length > 0 {
            return true
        }
        return NSMaxRange(lhs) == rhs.location || NSMaxRange(rhs) == lhs.location
    }

    private static func buildHeadingFonts(for typography: ValentineTypographySnapshot) -> [Int: NSFont] {
        var result: [Int: NSFont] = [:]
        for level in 1...6 {
            let scaleOffset = CGFloat(7 - level) * 2
            let size = typography.fontSize + max(1, scaleOffset)
            result[level] = typography.fontFamily.makeFont(size: size, weight: .bold)
        }
        return result
    }

    private static func buildParagraphStyle(
        lineSpacing: CGFloat,
        firstLineIndent: CGFloat = 0,
        headIndent: CGFloat = 0,
        tailIndent: CGFloat = 0
    ) -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = lineSpacing
        style.lineBreakMode = .byWordWrapping
        if headIndent != 0 {
            style.firstLineHeadIndent = headIndent
            style.headIndent = headIndent
        } else if firstLineIndent != 0 {
            style.firstLineHeadIndent = firstLineIndent
        }
        if tailIndent != 0 {
            style.tailIndent = tailIndent
        }
        return style
    }

    private func activeLineRange(in nsText: NSString, selectedRange: NSRange?) -> NSRange? {
        guard let selectedRange = selectedRange, nsText.length > 0 else { return nil }
        let safeLocation = min(max(0, selectedRange.location), nsText.length)
        return nsText.lineRange(for: NSRange(location: safeLocation, length: 0))
    }

    private func shouldRevealMarkers(for elementRange: NSRange, selectedRange: NSRange?, activeLineRange: NSRange?) -> Bool {
        if let selectedRange = selectedRange {
            let expandedSelection = NSRange(
                location: max(0, selectedRange.location - 1),
                length: selectedRange.length + 2
            )
            if NSIntersectionRange(elementRange, expandedSelection).length > 0 {
                return true
            }
        }
        if let activeLineRange = activeLineRange, NSIntersectionRange(elementRange, activeLineRange).length > 0 {
            return true
        }
        return false
    }

    private func hideRange(_ range: NSRange, in textStorage: NSTextStorage) {
        guard range.length > 0, NSMaxRange(range) <= textStorage.length else { return }
        textStorage.addAttributes([
            .font: hiddenMarkerFont,
            .foregroundColor: NSColor.clear
        ], range: range)
    }

    private func applyRegex(
        _ regex: NSRegularExpression,
        in text: String,
        searchRange: NSRange,
        excluding excludedRanges: [NSRange],
        handler: (NSTextCheckingResult) -> Void
    ) {
        regex.enumerateMatches(in: text, options: [], range: searchRange) { match, _, _ in
            guard let match = match else { return }
            let intersectsExcluded = excludedRanges.contains { NSIntersectionRange($0, match.range).length > 0 }
            if !intersectsExcluded {
                handler(match)
            }
        }
    }
}
